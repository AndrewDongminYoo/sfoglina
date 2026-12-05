class_name BenchRulers
extends Node3D

## Two movable pastry rulers toggled on and off like the cutter:
## both meet at 0 cm near the front-left corner of the bench without overlapping the roller.

const HORIZONTAL_LENGTH := 0.30
const VERTICAL_LENGTH := 0.60
const HORIZONTAL_HOME := Vector3(-0.06, 0.002, 0.635)
const VERTICAL_HOME := Vector3(-0.225, 0.002, 0.32)
const HIT_PADDING := 0.012

var horizontal := MeasuringRuler.new()
var vertical := MeasuringRuler.new()
var _dragged: MeasuringRuler = null
var _drag_start := Vector3.ZERO
var _drag_press := Vector2.ZERO


func _init() -> void:
	horizontal.name = "HorizontalRuler30"
	horizontal.set_length(HORIZONTAL_LENGTH)
	horizontal.rotation.y = PI * 0.5
	add_child(horizontal)
	vertical.name = "VerticalRuler60"
	vertical.set_length(VERTICAL_LENGTH)
	# Rotate 180 deg so 0 cm starts at the front-left corner (+Z) and climbs toward the back.
	vertical.rotation.y = PI
	add_child(vertical)
	hide()
	reset()


func reset() -> void:
	_dragged = null
	horizontal.position = HORIZONTAL_HOME
	vertical.position = VERTICAL_HOME


func busy() -> bool:
	return _dragged != null


func press(point: Vector2) -> bool:
	if not visible or not point.is_finite():
		return false
	var target := _ruler_at(point)
	if target == null:
		return false
	_dragged = target
	_drag_start = target.position
	_drag_press = point
	return true


func motion(point: Vector2, bench: Rect2) -> void:
	if _dragged == null or not point.is_finite():
		return
	var moved := point - _drag_press
	var next_x := clampf(_drag_start.x + moved.x, bench.position.x + 0.02, bench.end.x - 0.02)
	var next_z := clampf(_drag_start.z + moved.y, bench.position.y + 0.02, bench.end.y - 0.02)
	_dragged.position = Vector3(next_x, _drag_start.y, next_z)


func release() -> void:
	_dragged = null


func _ruler_at(point: Vector2) -> MeasuringRuler:
	var half_w := MeasuringRuler.WIDTH * 0.5 + HIT_PADDING
	if (
		absf(point.x - horizontal.position.x) <= HORIZONTAL_LENGTH * 0.5
		and absf(point.y - horizontal.position.z) <= half_w
	):
		return horizontal
	if (
		absf(point.x - vertical.position.x) <= half_w
		and absf(point.y - vertical.position.z) <= VERTICAL_LENGTH * 0.5
	):
		return vertical
	return null
