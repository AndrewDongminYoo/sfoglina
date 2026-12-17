class_name PinkingWheel
extends Node3D

## The pinking wheel in the hand: a small toothed disc that rolls along local Z, on an
## axle in a wooden handle. The origin is where the rim touches the bench.

const RADIUS := 0.021
const TOOTH := 0.0035
const TEETH := 18
const THICKNESS := 0.003
const HANDLE_LENGTH := 0.1
const HANDLE_RADIUS := 0.009
## How far the handle leans back from the vertical, toward +Z.
const HANDLE_LEAN := 0.95


func _init() -> void:
	var steel := material(Color(0.8, 0.81, 0.83), 0.75, 0.28)
	var brass := material(Color(0.84, 0.69, 0.24), 0.4, 0.38)
	var wood := material(Color(0.5, 0.2, 0.1), 0.0, 0.5)
	var hub := Vector3(0.0, RADIUS, 0.0)
	var disc := _part("Disc", _disc(), steel)
	disc.position = hub
	var axle := _part("Axle", rod(0.005, THICKNESS * 3.0), brass)
	axle.position = hub
	axle.rotation.z = PI * 0.5
	var lean := Vector3(0.0, cos(HANDLE_LEAN), sin(HANDLE_LEAN))
	# The neck stands beside the disc and the handle goes on from its end.
	var neck := _part("Neck", rod(0.0025, RADIUS * 1.6), brass)
	neck.position = hub + lean * RADIUS * 0.8 + Vector3(THICKNESS * 1.2, 0.0, 0.0)
	neck.rotation.x = HANDLE_LEAN
	var handle := _part("Handle", rod(HANDLE_RADIUS, HANDLE_LENGTH), wood)
	handle.position = hub + lean * (RADIUS * 1.5 + HANDLE_LENGTH * 0.5)
	handle.rotation.x = HANDLE_LEAN


func _part(part_name: String, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = surface
	add_child(part)
	return part


static func material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.metallic = metallic
	surface.roughness = roughness
	return surface


static func rod(radius: float, length: float) -> CylinderMesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = length
	return cylinder


## The disc in the YZ plane about its center, with its rim a zigzag.
static func _disc() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := Vector3(THICKNESS * 0.5, 0.0, 0.0)
	for k in TEETH * 2:
		var a := _rim(k)
		var b := _rim(k + 1)
		# Godot draws clockwise triangles as front faces.
		for triangle: Array in [
			[half, a + half, b + half],
			[-half, b - half, a - half],
			[a - half, b + half, a + half],
			[a - half, b - half, b + half],
		]:
			var normal: Vector3 = (triangle[2] - triangle[0]).cross(triangle[1] - triangle[0])
			tool.set_normal(normal.normalized())
			for point: Vector3 in triangle:
				tool.add_vertex(point)
	return tool.commit()


## Point `k` of the rim: the tips are even and lie on RADIUS.
static func _rim(k: int) -> Vector3:
	var angle := PI * k / TEETH
	var radius := RADIUS - (TOOTH if k % 2 == 1 else 0.0)
	return Vector3(0.0, -cos(angle) * radius, sin(angle) * radius)
