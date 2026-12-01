class_name MeasuringRuler
extends MeshInstance3D

## A centimeter scale in world meters, starting at the negative Z end.
## Mark geometry is reused while a drag changes the ruler length.
const WIDTH := 0.03
const HEIGHT := 0.003

var _marks := Node3D.new()
var _ink := StandardMaterial3D.new()
var _ticks: Array[MeshInstance3D] = []


func _init() -> void:
	mesh = BoxMesh.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.78, 0.79, 0.8)
	steel.metallic = 0.6
	steel.roughness = 0.35
	material_override = steel
	_ink.albedo_color = Color(0.06, 0.06, 0.06)
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marks.name = "Marks"
	add_child(_marks)


func set_length(length: float) -> void:
	(mesh as BoxMesh).size = Vector3(WIDTH, HEIGHT, maxf(length, 0.001))
	_marks.position.z = -length * 0.5
	var count := floori(length * 100.0 + 1e-6) + 1
	while _ticks.size() < count:
		_add_tick(_ticks.size())
	for i in _ticks.size():
		_ticks[i].visible = i < count


func _add_tick(cm: int) -> void:
	var major := cm % 5 == 0
	var tick := MeshInstance3D.new()
	tick.name = "Cm%d" % cm
	var box := BoxMesh.new()
	box.size = Vector3(0.014 if major else 0.007, 0.0002, 0.0005)
	tick.mesh = box
	tick.material_override = _ink
	tick.position = Vector3(WIDTH * 0.5 - box.size.x * 0.5, HEIGHT * 0.5 + 0.0002, cm * 0.01)
	_marks.add_child(tick)
	_ticks.append(tick)
	if major:
		var number := Label3D.new()
		number.text = str(cm)
		number.font_size = 40
		number.pixel_size = 0.00035
		number.modulate = Color(0.06, 0.06, 0.06)
		number.outline_size = 0
		number.no_depth_test = false
		number.position = Vector3(-0.015, 0.0002, 0.0)
		number.rotation.x = -PI * 0.5
		tick.add_child(number)
