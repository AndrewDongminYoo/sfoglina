class_name RollerRig
extends Node3D

## The hand-cranked pasta machine, from assets/pasta_machine.glb (built by
## tools/blender/pasta_machine.py). This node's origin is on the bench top under
## the middle of the rollers. The rollers sit side by side along X with a vertical
## gap at the Nip: the sheet goes in from the top and comes out at the bottom,
## toward +Z. The crank turns the front roller on the +X side; the dial is on -X.

const MACHINE := preload("res://assets/pasta_machine.glb")
## Hub axis to handle axis, as in the Blender script (an estimate).
const CRANK_ARM := 0.110
## Pointer points closer than this to the hub, in the knob's plane, turn nothing:
## the angle there is noise.
const CRANK_DEAD_RADIUS := 0.01

var _front: Node3D
var _back: Node3D
var _crank_arm: Node3D
var _crank_knob: Node3D
var _dial: Node3D
var _nip: Node3D


func _init() -> void:
	var machine := MACHINE.instantiate()
	add_child(machine)
	_front = _part(machine, "RollerFront")
	_back = _part(machine, "RollerBack")
	_crank_arm = _part(machine, "Crank")
	_crank_knob = _part(machine, "CrankKnob")
	_dial = _part(machine, "Dial")
	_nip = _part(machine, "Nip")


## A part the game moves. A renamed part in the Blender script fails here, loudly,
## instead of leaving a crank that never turns.
func _part(machine: Node, part_name: String) -> Node3D:
	var node := machine.find_child(part_name, true, false) as Node3D
	if node == null:
		push_error("pasta_machine.glb has no part named %s" % part_name)
		assert(false, "missing machine part %s" % part_name)
	return node


## Turn the crank and rollers to `angle` radians in total. Forward feeds the sheet
## down through the gap; seen from the crank side the crank turns clockwise.
func set_crank_angle(angle: float, _camera: Camera3D = null) -> void:
	_crank_arm.rotation.x = -angle
	_front.rotation.x = -angle
	_back.rotation.x = angle


## Turn the dial to `angle` radians.
func set_dial_angle(angle: float) -> void:
	_dial.rotation.x = angle


## The middle of the roller gap, where the sheet passes.
func nip_position() -> Vector3:
	return _nip.global_position


## World position of the knob when the crank has turned `angle` radians.
func knob_position_at(angle: float) -> Vector3:
	var saved := _crank_arm.rotation.x
	_crank_arm.rotation.x = -angle
	var point := _crank_knob.global_position
	_crank_arm.rotation.x = saved
	return point


func crank_axis_position() -> Vector3:
	return _crank_arm.to_global(Vector3(_crank_knob.position.x, 0.0, 0.0))


## Map the pointer into the knob orbit as the screen shows it, in local Z/Y meters.
## Unstretching the projected orbit keeps the visible knob under a pointer that
## follows it and gives a point for every screen position. Intersecting the
## pointer ray with the rotation plane lost the drag wherever a wide circle left
## the plane's side of the view. A round drag still turns the crank unevenly,
## faster where the ellipse is narrow; RollerModel queues the bursts.
func crank_point(camera: Camera3D, screen_position: Vector2) -> Vector2:
	var center := crank_axis_position()
	var origin := camera.unproject_position(center)
	var along_z := (
		camera.unproject_position(center + global_basis.z.normalized() * CRANK_ARM) - origin
	)
	var along_y := (
		camera.unproject_position(center + global_basis.y.normalized() * CRANK_ARM) - origin
	)
	var determinant := along_z.cross(along_y)
	if is_zero_approx(determinant):
		return Vector2.INF
	var offset := screen_position - origin
	var z := offset.cross(along_y) / determinant
	var y := along_z.cross(offset) / determinant
	return Vector2(z, y) * CRANK_ARM


## Crank turn for a pointer move, in radians; forward is positive. A knob turned by
## `angle` moves by the same angle in crank_point's Z/Y plane, whichever side the
## camera is on.
func crank_gesture(camera: Camera3D, previous: Vector2, current: Vector2) -> float:
	var a := crank_point(camera, previous)
	var b := crank_point(camera, current)
	if not a.is_finite() or not b.is_finite():
		return 0.0
	if minf(a.length(), b.length()) < CRANK_DEAD_RADIUS:
		return 0.0
	return a.angle_to(b)


func dial_position() -> Vector3:
	return _dial.global_position
