class_name RollerRig
extends Node3D

## The hand-cranked pasta roller at the far end of the bench, drawn with primitive
## meshes: two rollers between two side plates, a crank on the +X side and a dial
## on the -X side. The rollers sit on the line z = 0 of this node; the lower roller
## is sunk into the bench so the sheet passes at bench height.

const PLATE_X := 0.065
const ROLLER_LENGTH := 0.12
const CRANK_ARM := 0.035

var _upper := MeshInstance3D.new()
var _lower := MeshInstance3D.new()
var _crank_arm := Node3D.new()
var _crank_knob := MeshInstance3D.new()
var _dial := MeshInstance3D.new()
var _dial_pivot := Node3D.new()


func _init() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.78, 0.79, 0.8)
	steel.metallic = 0.9
	steel.roughness = 0.25
	var radius := RollerModel.ROLLER_RADIUS
	for roller in [_upper, _lower]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = ROLLER_LENGTH
		roller.mesh = mesh
		roller.material_override = steel
		roller.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		add_child(roller)
	_upper.position.y = radius
	_lower.position.y = -radius

	for side in [-1.0, 1.0]:
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(0.006, 0.07, 0.05)
		var plate := MeshInstance3D.new()
		plate.mesh = plate_mesh
		plate.material_override = steel
		plate.position = Vector3(side * PLATE_X, 0.02, 0.0)
		add_child(plate)

	_crank_arm.position = Vector3(PLATE_X + 0.01, radius, 0.0)
	add_child(_crank_arm)
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.004, 0.006, CRANK_ARM)
	var arm := MeshInstance3D.new()
	arm.mesh = arm_mesh
	arm.material_override = steel
	arm.position.z = CRANK_ARM * 0.5
	_crank_arm.add_child(arm)
	var knob_mesh := CylinderMesh.new()
	knob_mesh.top_radius = 0.005
	knob_mesh.bottom_radius = 0.005
	knob_mesh.height = 0.02
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.36, 0.2)
	wood.roughness = 0.7
	_crank_knob.mesh = knob_mesh
	_crank_knob.material_override = wood
	_crank_knob.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_crank_knob.position = Vector3(0.012, 0.0, CRANK_ARM)
	_crank_arm.add_child(_crank_knob)

	# The dial turns on a pivot; a notch on its face shows the setting.
	_dial_pivot.position = Vector3(-PLATE_X - 0.008, 0.035, 0.0)
	add_child(_dial_pivot)
	var dial_mesh := CylinderMesh.new()
	dial_mesh.top_radius = 0.012
	dial_mesh.bottom_radius = 0.012
	dial_mesh.height = 0.008
	_dial.mesh = dial_mesh
	_dial.material_override = steel
	_dial.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_dial_pivot.add_child(_dial)
	var notch_mesh := BoxMesh.new()
	notch_mesh.size = Vector3(0.002, 0.008, 0.002)
	var notch := MeshInstance3D.new()
	notch.mesh = notch_mesh
	notch.material_override = wood
	notch.position = Vector3(-0.005, 0.007, 0.0)
	_dial_pivot.add_child(notch)


## Turn the crank and rollers to `angle` radians in total.
func set_crank_angle(angle: float, camera: Camera3D = null) -> void:
	# Both preview cameras interpret forward as clockwise on screen.
	_crank_arm.rotation.x = -angle * (_camera_side(camera) if camera != null else 1.0)
	_upper.rotation.x = -angle
	_lower.rotation.x = angle


## Turn the dial to `angle` radians.
func set_dial_angle(angle: float) -> void:
	_dial_pivot.rotation.x = angle


func crank_hub_position() -> Vector3:
	return _crank_arm.global_position


func crank_axis_position() -> Vector3:
	return _crank_arm.to_global(Vector3(_crank_knob.position.x, 0.0, 0.0))


func _camera_side(camera: Camera3D) -> float:
	return signf((camera.global_position - crank_axis_position()).dot(global_basis.x))


## Intersect the pointer ray with the knob's rotation plane.
## Local Z/Y coordinates keep even an edge-on projected orbit usable.
func crank_point(camera: Camera3D, screen_position: Vector2) -> Vector2:
	var normal := global_basis.x.normalized()
	var plane := Plane(normal, normal.dot(crank_axis_position()))
	var hit: Variant = plane.intersects_ray(
		camera.project_ray_origin(screen_position), camera.project_ray_normal(screen_position)
	)
	if hit == null:
		return Vector2.INF
	var local := to_local(hit) - to_local(crank_hub_position())
	return Vector2(local.z, local.y)


func crank_gesture(camera: Camera3D, previous: Vector2, current: Vector2) -> float:
	var a := crank_point(camera, previous)
	var b := crank_point(camera, current)
	if not a.is_finite() or not b.is_finite() or minf(a.length(), b.length()) < 0.005:
		return 0.0
	return a.angle_to(b) * _camera_side(camera)


func dial_position() -> Vector3:
	return _dial_pivot.global_position
