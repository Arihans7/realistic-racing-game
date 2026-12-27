class_name GraphicsPanel
extends PanelContainer
## F1: switches for every graphics component, motion blur strength and quality. Mouse only, so driving keys stay free.

var switches := {}
var blur := HSlider.new()
var quality := CheckButton.new()
var game: Node
var _list := VBoxContainer.new()

func _init(main: Node) -> void:
	game = main
	visible = false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_CENTER_LEFT, PRESET_MODE_MINSIZE, 40)
	grow_vertical = GROW_DIRECTION_BOTH
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.02, 0.025, 0.03, 0.82)
	plate.set_content_margin_all(20)
	add_theme_stylebox_override("panel", plate)
	var all := VBoxContainer.new()
	add_child(all)
	var title := Label.new()
	title.text = "Graphics (F1 closes)"
	title.add_theme_font_size_override("font_size", 26)
	all.add_child(title)
	quality.text = "Ultra quality"
	quality.focus_mode = FOCUS_NONE
	quality.toggled.connect(func(_on): apply())
	all.add_child(quality)
	var label := Label.new()
	label.text = "Motion blur strength"
	all.add_child(label)
	blur.max_value = 1.0
	blur.step = 0.05
	blur.value = 0.6
	blur.focus_mode = FOCUS_NONE
	blur.custom_minimum_size.x = 320
	blur.value_changed.connect(func(_v): apply())
	all.add_child(blur)
	all.add_child(HSeparator.new())
	all.add_child(_list)

## Puts blur and quality on the current map; also called after a map change.
func apply() -> void:
	game.track.light.blur.strength = blur.value
	GraphicsPreset.apply(&"ultra" if quality.button_pressed else &"high", get_viewport(), game.track.light.env)

func toggle() -> void:
	visible = not visible
	if visible: _fill()

func _fill() -> void:
	for b in switches.values():
		_list.remove_child(b)
		b.queue_free()
	switches.clear()
	for id in Components.ids():
		var b := CheckButton.new()
		b.text = String(id).capitalize()
		b.focus_mode = FOCUS_NONE
		b.set_pressed_no_signal(Components.is_on(id))
		b.toggled.connect(func(on): Components.set_on(id, on))
		_list.add_child(b)
		switches[id] = b
