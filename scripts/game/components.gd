class_name Components
extends RefCounted
## On/off switches for the graphics components (design section 4). Used by the switch panel and the frame-time tool.

static var _setters := {}
static var _on := {}      # the player's choices; they outlive the map

static func register(id: StringName, setter: Callable) -> void:
	_setters[id] = setter
	if not _on.has(id): _on[id] = true
	setter.call(_on[id])

static func set_on(id: StringName, on: bool) -> bool:
	if not _setters.has(id) or not _setters[id].is_valid():
		push_warning("no graphics component called '%s'" % id)
		return false
	_on[id] = on
	_setters[id].call(on)
	return true

static func is_on(id: StringName) -> bool:
	return _on.get(id, false)

static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in _setters:
		if _setters[id].is_valid(): out.append(id)
	return out

## Before another map: forgets the components, not what the player switched off.
static func clear() -> void:
	_setters.clear()
