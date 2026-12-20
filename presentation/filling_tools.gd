class_name FillingTools
extends Node3D

## What the hand holds over the bench for filled pasta: a spoon with a dollop, a finger, or
## the round stamp. The origin is where it touches the dough.

const BAND_HEIGHT := 0.012
const HANDLE_HEIGHT := 0.045
const FINGER_RADIUS := FilledSheet.FINGER_RADIUS

var spoon := Node3D.new()
var finger := Node3D.new()
var stamp := Node3D.new()


func _init() -> void:
	for entry: Array in [[spoon, "Spoon"], [finger, "Finger"], [stamp, "RoundStamp"]]:
		entry[0].name = entry[1]
		entry[0].hide()
		add_child(entry[0])
	_build_spoon()
	_build_finger()
	_build_stamp()


## Show only `model`, at `point` on the bench. With no model, or a point that is not finite,
## nothing shows.
func show_at(model: Node3D, point: Vector2) -> void:
	for other: Node3D in [spoon, finger, stamp]:
		other.visible = other == model and point.is_finite()
	if model != null and point.is_finite():
		model.position = Vector3(point.x, 0.0, point.y)


func _build_spoon() -> void:
	var steel := PinkingWheel.material(Color(0.8, 0.81, 0.83), 0.75, 0.28)
	var filling := _part(spoon, FillingMesh.build(), FillingMesh.material())
	filling.position.y = 0.016
	var bowl := SphereMesh.new()
	bowl.radius = 0.0115
	bowl.height = 0.011
	_part(spoon, bowl, steel).position.y = 0.0135
	var handle := _part(spoon, PinkingWheel.rod(0.0018, 0.09), steel)
	handle.position = Vector3(0.0, 0.033, 0.047)
	handle.rotation.x = 1.15


func _build_finger() -> void:
	var skin := PinkingWheel.material(Color(0.87, 0.64, 0.5), 0.0, 0.6)
	var shape := CapsuleMesh.new()
	shape.radius = FINGER_RADIUS
	shape.height = 0.06
	var part := _part(finger, shape, skin)
	var lean := Vector3(0.0, cos(0.9), sin(0.9))
	part.position = lean * (0.03 - FINGER_RADIUS) + Vector3(0.0, FINGER_RADIUS + 0.002, 0.0)
	part.rotation.x = 0.9


func _build_stamp() -> void:
	var brass := PinkingWheel.material(Color(0.84, 0.69, 0.24), 0.4, 0.38)
	var wood := PinkingWheel.material(Color(0.5, 0.2, 0.1), 0.0, 0.5)
	var out := DoughCutout.empty_arrays()
	for inner: bool in [false, true]:
		var points := DoughCutout.outline(
			Vector2.ZERO, DoughCutout.RADIUS + float(not inner) * 0.0015
		)
		var low := PackedFloat32Array()
		var high := PackedFloat32Array()
		var uvs := PackedVector2Array()
		low.resize(points.size())
		low.fill(0.002)
		high.resize(points.size())
		high.fill(0.002 + BAND_HEIGHT)
		uvs.resize(points.size())
		DoughCutout.add_wall(out, points, low, high, uvs, inner)
	var band := ArrayMesh.new()
	band.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	_part(stamp, band, brass).name = "Band"
	# An open bow, so that the filling under the stamp stays in sight.
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * DoughCutout.RADIUS, BAND_HEIGHT, 0.0)
		var top := Vector3(side * 0.006, HANDLE_HEIGHT, 0.0)
		var post := _part(stamp, PinkingWheel.rod(0.0014, foot.distance_to(top)), brass)
		post.position = (foot + top) * 0.5
		post.rotation.z = atan2(foot.x - top.x, top.y - foot.y)
	var knob := _part(stamp, PinkingWheel.rod(0.008, 0.022), wood)
	knob.position.y = HANDLE_HEIGHT + 0.009


static func _part(parent: Node3D, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = surface
	parent.add_child(part)
	return part
