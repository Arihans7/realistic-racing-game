class_name Pool
extends Node
## A fixed number of copies of one scene, handed out again and again. Nothing is created while driving.

var _free: Array[Node] = []
var _used: Array[Node] = []    # oldest first

func _init(scene: PackedScene, size: int) -> void:
	for i in size:
		var n := scene.instantiate()
		add_child(n)
		_free.append(n)

## A spare copy, or the one that has been out longest.
func take() -> Node:
	var n: Node = _used.pop_front() if _free.is_empty() else _free.pop_back()
	_used.append(n)
	return n

func give(n: Node) -> void:
	if n in _used:
		_used.erase(n)
		_free.append(n)
