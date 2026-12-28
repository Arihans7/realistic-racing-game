class_name TrafficDriver
extends RefCounted
## One driver's head: how fast to go and where on the road, worked out from numbers alone.
## Speed follows the Intelligent Driver Model (Treiber): press on towards the wished speed, hold back the closer the car in front is.
## A neighbour is {gap: metres between the bumpers, v: its speed the way it drives, length}. Those ahead drive the same way,
## those oncoming towards us. What stands about, a wreck or the player, is also {still: true, left, right}: its edges in metres right
## of the centre line as we see it. Nobody drives into what lies between those edges, forwards or sideways.

const LANE := 3.0             # metres from the middle of the road to the middle of a lane
const ACCEL := 1.6
const COMFORT := 2.2          # braking nobody minds
const HARDEST := 9.0          # with all four tyres, on dry tarmac
const TIME_GAP := 1.5
const WET_TIME_GAP := 2.5
const STANDSTILL := 2.0       # metres left when both stand
const SIGNAL := 1.2           # seconds the indicator blinks before a move
const BERTH := 9.5            # and behind a wreck: enough to steer round it
const FAR_BERTH := 21.0       # the most it takes, for something lying across the road
const BESIDE := 0.35          # metres to spare beside a wreck
const CREEP := 9.0            # m/s past a wreck
const SPARE := 2.0            # seconds the other lane must stay free after we are back
const SIDEWAYS := 1.5         # metres a second across
const SLANT := 0.45           # metres across for each metre along, at walking pace
const TIGHT := 250.0          # no overtaking in bends below this radius
const BEND := 2.4             # m/s2 sideways that passengers put up with

enum Move { NONE, SIGNAL_OUT, OUT, SIGNAL_IN, IN }

var s := 0.0                  # metres round the lap
var way := 1                  # +1 with the lap, -1 against it
var v := 0.0
var wish := 25.0
var side := LANE              # metres right of the centre line, seen along the lap
var blink := 0                # -1 left, +1 right, as the driver sees it
var braking := false
var passing := false          # from the first signal until back in the lane
var length := 4.5
var wide := 0.95              # half our width
var room := 4.8               # metres from the centre line we may use
var radius := 1.0e9           # of the bend here and just ahead
var limit := INF              # what the road allows here, m/s in the dry
var may_pass := true          # false in the tunnel; a wreck may be passed anywhere, the others make way
var chased := false           # somebody is overtaking us
var accel := 0.0
var held := 0.0               # seconds stuck behind something slower
var pleading := false         # waits at a wreck to be let through
var yielded := 0.0            # seconds spent letting others through
var _move := Move.NONE
var _t := 0.0
var _nimble := 1.0            # how well it steers on this road

func _init(at := 0.0, direction := 1, wished := 25.0) -> void:
	s = at
	way = direction
	wish = wished
	side = LANE * way

## Metres from a to b the way we drive, the short way round: less than 0 is behind.
static func gap(a: float, b: float, direction: int, lap: float) -> float:
	return wrapf((b - a) * direction, -lap * 0.5, lap * 0.5)

func step(dt: float, ahead: Array, oncoming: Array, lap: float, grip: float) -> void:
	var bad := grip < 0.95
	_nimble = clampf(grip * 1.1, 0.6, 1.0)
	var want := wish * (0.8 if bad else 1.0)
	want = minf(want, minf(limit, sqrt(BEND * radius)) * sqrt(minf(grip * 1.1, 1.0)))
	var lead := {}
	for a in ahead:
		if a.gap > -(a.length + length) and (lead.is_empty() or a.gap < lead.gap): lead = a
	_steer(dt, lead, ahead, oncoming, want, grip)

	if _move == Move.OUT and lead.get("still", false): want = minf(want, CREEP)
	var own_lane := side * way
	var most := _follow(want, {}, bad)
	# beside the slower car it no longer holds us back
	if not lead.is_empty() and lead.gap > -0.5 and own_lane > _clear(lead): most = minf(most, _follow(want, lead, bad))
	if _move == Move.OUT and (lead.is_empty() or lead.gap > _to_clear(lead)): most = maxf(most, minf(ACCEL * 1.6, want * 1.12 - v))
	for o in oncoming:        # on the wrong side: stop for whatever stands or drives ahead there
		if o.gap > 0.0 and o.gap < 60.0 and o.v < 1.0 and not o.get("still", false) and _in_way(o, own_lane, -4.0, -2.0): most = minf(most, _squeeze(want, o, own_lane, bad))
	for all: Array in [ahead, oncoming]:
		for o in all:
			if o != lead and o.get("still", false) and o.gap > -0.5 and _in_way(o, own_lane): most = minf(most, _squeeze(want, o, own_lane, bad))
	if _move == Move.IN and _beside(lead): most = minf(most, -HARDEST * 0.8 if v > lead.v - 4.0 else 0.0)      # fall back behind it first
	accel = clampf(most, -HARDEST * grip, ACCEL * 1.8)
	v = maxf(v + accel * dt, 0.0)
	if v < 0.05 and accel < 0.05: v = 0.0
	braking = accel < -0.7 or (v < 0.3 and not lead.is_empty() and lead.gap < FAR_BERTH + 3.0)
	s = fposmod(s + v * dt * way, lap)

func _follow(want: float, lead: Dictionary, bad: bool) -> float:
	var free := ACCEL * (1.0 - pow(v / maxf(want, 0.5), 4.0))
	if v > want: free = maxf(free, -COMFORT)
	if lead.is_empty(): return free
	var closing: float = v - lead.v
	var stand := _berth(lead) if lead.get("still", false) else lead.get("stand", STANDSTILL) as float
	var need := stand + maxf(0.0, v * (WET_TIME_GAP if bad else TIME_GAP) + v * closing / (2.0 * sqrt(ACCEL * COMFORT)))
	var room := maxf(lead.gap, 0.1)
	var held_back := minf(free, ACCEL * (1.0 - pow(v / maxf(want, 0.5), 4.0) - pow(need / room, 2.0)))
	# what it takes to be as slow as the one in front with the standstill gap left
	var must := closing * closing / (2.0 * maxf(room - stand, 0.1)) if closing > 0.0 else 0.0
	return minf(held_back, -must) if must > COMFORT else held_back

## How far right of the centre line we may be and still get past it on the left.
func _clear(lead: Dictionary) -> float:
	return minf(0.2, lead.get("left", 2.0) - wide - BESIDE) if lead.get("still", false) else 0.2

func _aim(lead: Dictionary) -> float:
	return minf(-0.4, _clear(lead) - 0.15)

## Metres to stop behind a wreck, so that it can be steered round later.
func _berth(lead: Dictionary) -> float:
	return clampf((LANE - _aim(lead)) / SLANT / _nimble + 2.0, BERTH, FAR_BERTH) if _passable(lead) else BERTH

func _passable(lead: Dictionary) -> bool:
	return _aim(lead) >= -room and (LANE - _aim(lead)) / SLANT / _nimble < 19.0

## Whether we would touch it when we drive on, so far right of the centre line.
func _in_way(o: Dictionary, at: float, left := 2.0, right := 4.0) -> bool:
	return at + wide + 0.2 > o.get("left", left) and at - wide - 0.2 < o.get("right", right)

## Behind something in our way. Who is on the way back into the lane creeps on as long as there is room to steer past it:
## a car that stands cannot steer, and would block the middle of the road for good.
func _squeeze(want: float, o: Dictionary, at: float, bad: bool) -> float:
	var needs: float = (o.get("right", -2.0) + wide + 0.2 - at) / SLANT / _nimble
	if _move == Move.IN and o.gap > needs * 1.15 + 0.3 + v * v / 12.0: return _follow(minf(want, 3.0), {}, bad)
	return _follow(want, {"gap": o.gap, "v": -o.v if not o.get("still", false) else 0.0}, bad)

## Metres to the one in front that we use up before we are beside its lane.
func _to_clear(lead: Dictionary) -> float:
	var across := maxf(side * way - _aim(lead), 0.0) / _nimble
	var closing := maxf(v - lead.v, 0.0)
	return maxf(across / SIDEWAYS * closing, across / SLANT * (closing / maxf(v, 0.1) if lead.v > 1.0 else 1.0)) + (1.0 if across > 0.0 else -1000.0)

## From pulling out until the other lane is clear again: x seconds, y metres of our own.
func pass_plan(lead: Dictionary, want: float) -> Vector2:
	var wreck: bool = lead.get("still", false)
	var quicker := maxf(want * 1.12 - lead.v, 0.5) if not wreck else CREEP
	var start := clampf(v - lead.v, 0.0, quicker)
	var gain: float = maxf(lead.gap, 0.0) + lead.length + length + maxf(lead.v * 0.45, 3.0)      # metres to win on the slower one
	var a := ACCEL * 1.5
	var t := (sqrt(start * start + 2.0 * a * gain) - start) / a
	var end := start + a * t
	if end > quicker:
		t = (quicker - start) / a
		t += (gain - (start + quicker) * 0.5 * t) / quicker
		end = quicker
	var back := (0.0 if wreck else SIGNAL) + LANE * 1.3 / SIDEWAYS
	return Vector2(t + back, lead.v * (t + back) + gain + end * back)

## Whether the other lane stays empty for so many seconds, in which we come so many metres nearer ourselves.
func _free(oncoming: Array, secs: float, metres: float) -> bool:
	var first := {}
	for o in oncoming: if o.gap > 0.0 and (first.is_empty() or o.gap < first.gap): first = o
	var held_up: bool = not first.is_empty() and absf(first.v) < 1.0 and not first.get("still", false) and first.gap > metres      # whoever is behind it cannot come either
	for o in oncoming:
		if held_up and o.gap > 0.0: continue
		if o.gap > -(o.length + length) and o.gap < maxf(o.v, 0.0) * secs + metres: return false
	return true

func _room_to_pass(lead: Dictionary, ahead: Array, oncoming: Array, want: float, more: float) -> bool:
	for a in ahead:      # there must be a gap to go back into
		if a.gap > lead.gap and a.gap - lead.gap - lead.length < length + 12.0 + maxf(lead.v, 0.0): return false
	var plan := pass_plan(lead, want)
	return _free(oncoming, plan.x + more, plan.y + v * more)

## Level with the slower car, or as good as, and not in its lane.
func _beside(lead: Dictionary) -> bool:
	return not lead.is_empty() and lead.gap < 2.0 and side * way < 0.9

func _steer(dt: float, lead: Dictionary, ahead: Array, oncoming: Array, want: float, grip: float) -> void:
	_t += dt
	var stuck: bool = not lead.is_empty() and lead.gap > 0.0 and lead.v < want * 0.82 and lead.gap < maxf(v, 4.0) * 2.6 + 12.0
	held = held + dt if stuck else 0.0
	var wreck: bool = not lead.is_empty() and lead.get("still", false)
	var allowed := not chased and (_passable(lead) if wreck else may_pass and radius >= TIGHT)
	pleading = wreck and allowed and lead.gap > -lead.length and held > 3.0 and _move != Move.IN
	match _move:
		Move.NONE:
			blink = 0
			if stuck and held > 1.0 and allowed and lead.gap > (_to_clear(lead) if wreck else 3.0) and _room_to_pass(lead, ahead, oncoming, want, SIGNAL + SPARE):
				_go(Move.SIGNAL_OUT)
		Move.SIGNAL_OUT:
			blink = -1
			if lead.is_empty() or not allowed or not _room_to_pass(lead, ahead, oncoming, want, SPARE): _go(Move.IN)
			elif _t >= SIGNAL: _go(Move.OUT)
		Move.OUT:
			blink = -1 if side * way > -LANE + 0.3 else 0
			var both: float = lead.length + length if not lead.is_empty() else 0.0
			var past: bool = lead.is_empty() or lead.gap < -both - maxf(lead.v * 0.45, 3.0)
			var danger := not _free(oncoming, 3.6, v * 3.6)
			if past or (danger and lead.gap < -both - 1.5): _go(Move.IN if v < CREEP * 1.2 else Move.SIGNAL_IN)      # past a wreck it signals while it steers
			elif not wreck and not allowed and lead.gap > 5.0 + maxf(v - lead.v, 0.0) * 1.5: _go(Move.IN)      # not past the next one as well
			elif danger and lead.gap > -both * 0.6 and not (lead.get("still", false) and side * way < 0.9): _go(Move.IN)      # break off: brake and tuck in behind
		Move.SIGNAL_IN:
			blink = 1
			if _t >= SIGNAL or not _free(oncoming, 4.0, v * 4.0): _go(Move.IN)
		Move.IN:
			if wreck and _beside(lead): _go(Move.OUT)      # there is no falling back behind it: on past it
			elif absf(side * way - LANE) < 0.03:
				_go(Move.NONE)
				held = -4.0          # not again at once
				blink = 0
			elif side * way < LANE - 0.3: blink = 1
			else: blink = 0
	passing = _move != Move.NONE
	var goal := -LANE if _move == Move.OUT or _move == Move.SIGNAL_IN else LANE
	if goal < 0.0 and wreck: goal = maxf(minf(goal, _clear(lead) - 0.5), -room)
	if _move == Move.IN and _beside(lead): goal = 0.3      # in the middle there is room for three
	var hurry := 1.7 if _move == Move.IN and not _free(oncoming, 4.0, v * 4.0) else 1.0
	var speed := minf(SIDEWAYS * hurry, v * SLANT) * _nimble
	var left := goal - side * way
	var over := signf(left) * minf(absf(left), speed * clampf(absf(left) * 1.5, 0.3, 1.0) * dt)
	for all: Array in [ahead, oncoming]:
		for o in all:
			if o.get("still", false) and o.gap > -(o.length + length) - 0.5 and o.gap < 1.5 + v * 0.4 + v * v / 12.0 and not _in_way(o, side * way) and _in_way(o, side * way + over): over = 0.0
	side += way * over

## Somebody has hit the car: nothing it was up to counts any more.
func stop() -> void:
	v = 0.0
	blink = 0
	pleading = false
	passing = false
	_go(Move.NONE)

func _go(to: Move) -> void:
	_move = to
	_t = 0.0
