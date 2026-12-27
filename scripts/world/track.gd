class_name Track
extends Node3D
## What every map offers: a closed lap, its road and a place to start.

var curve: Curve3D
var half_width := 6.0
var spawn := Transform3D.IDENTITY
var light: WorldLight
var first_weather: StringName = &"sunny"      # until the player chooses

func length() -> float:
	return curve.get_baked_length()

## Sideways lean of the road at this distance round the lap, in radians; + leans right.
func bank(_offset: float) -> float:
	return 0.0

## On the road's centre line: -Z along the lap, Y straight out of the tarmac.
func road_transform(offset: float) -> Transform3D:
	var full := length()
	var d := fposmod(offset, full)
	var here := curve.sample_baked(d, true)
	var ahead := curve.sample_baked(fposmod(d + 1.0, full), true)
	var back := curve.sample_baked(fposmod(d - 1.0, full), true)
	var dir := (ahead - back).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP).rotated(dir, bank(d)), here)

## Points along the middle of a tunnel: no rain falls there and the road stays dry.
func roof() -> PackedVector3Array:
	return PackedVector3Array()

## What a map changes by itself when the weather does.
func take_weather(_w: Dictionary) -> void:
	pass

## Where a lost car goes back to.
func recover(from: Vector3) -> Transform3D:
	return road_transform(curve.get_closest_offset(from)) if from.is_finite() else spawn

func is_lost(at: Vector3) -> bool:
	return not at.is_finite() or at.y < -20.0
