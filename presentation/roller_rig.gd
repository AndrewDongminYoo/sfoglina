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

	var dial_mesh := CylinderMesh.new()
	dial_mesh.top_radius = 0.012
	dial_mesh.bottom_radius = 0.012
	dial_mesh.height = 0.008
	_dial.mesh = dial_mesh
	_dial.material_override = steel
	_dial.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_dial.position = Vector3(-PLATE_X - 0.008, 0.035, 0.0)
	add_child(_dial)


## Turn the crank and rollers to `angle` radians in total.
func set_crank_angle(angle: float) -> void:
	_crank_arm.rotation.x = angle
	_upper.rotation.x = -angle
	_lower.rotation.x = angle


func crank_hub_position() -> Vector3:
	return _crank_arm.global_position


func crank_knob_position() -> Vector3:
	return _crank_knob.global_position


func dial_position() -> Vector3:
	return _dial.global_position
