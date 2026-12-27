class_name PlayerInput
extends Node
## Keyboard and gamepad to car controls. Keyboard steering is eased, because keys are only on or off.

var car: Car
var enabled := true
var _steer := 0.0

func _physics_process(dt: float) -> void:
	if car == null:
		return
	if not enabled:
		release()
		return
	var gas := maxf(_key(KEY_W, KEY_UP), _trigger(JOY_AXIS_TRIGGER_RIGHT))
	var stop := maxf(_key(KEY_S, KEY_DOWN), _trigger(JOY_AXIS_TRIGGER_LEFT))
	var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	stick = signf(stick) * pow(maxf(0.0, absf(stick) - 0.08) / 0.92, 1.6)
	apply(dt, gas, stop, _key(KEY_D, KEY_RIGHT) - _key(KEY_A, KEY_LEFT), stick, maxf(_key(KEY_SPACE, KEY_SPACE), float(Input.is_joy_button_pressed(0, JOY_BUTTON_A))))
	_rumble()

func apply(dt: float, gas: float, stop: float, keys: float, stick: float, hand: float) -> void:
	if absf(stick) > 0.01:
		_steer = stick
	else:
		var rate := lerpf(5.0, 2.4, clampf(car.speed_mps / 50.0, 0.0, 1.0))
		if keys == 0.0 or keys * _steer < 0.0:
			rate *= 2.0
		_steer = move_toward(_steer, keys, rate * dt)
	car.steer = _steer
	car.throttle = move_toward(car.throttle, gas, dt * (6.0 if gas > car.throttle else 12.0))
	car.brake = move_toward(car.brake, stop, dt * (7.0 if stop > car.brake else 14.0))
	car.handbrake = hand

func release() -> void:
	_steer = 0.0
	car.throttle = 0.0
	car.brake = 0.0
	car.steer = 0.0
	car.handbrake = 0.0
	Input.stop_joy_vibration(0)

func _key(a: Key, b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0

func _trigger(axis: JoyAxis) -> float:
	return maxf(0.0, Input.get_joy_axis(0, axis))

func _rumble() -> void:
	if Input.get_connected_joypads().is_empty():
		return
	var slide := 0.0
	var rough := 0.0
	for w in car.wheels:
		slide = maxf(slide, clampf((w.slip - 1.0) * 0.4, 0.0, 0.5))
		if w.contact: rough = maxf(rough, float(w.surf.rough) * 25.0 * clampf(absf(car.speed_mps) / 20.0, 0.0, 1.0))
	var hit := clampf(car.impact / 6.0, 0.0, 1.0)
	if slide + rough + hit > 0.05:
		Input.start_joy_vibration(0, clampf(slide + rough, 0.0, 1.0), hit, 0.1)
