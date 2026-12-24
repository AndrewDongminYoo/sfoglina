extends RefCounted

## Short arc-flight animation that carries packed sheets or bundles toward the counter bag.

const FRAMES := 14
const DISCARD_FRAMES := 12
const TARGET := Vector3(0.32, 0.16, 0.55)

var _flights: Array[Dictionary] = []


func start(owner: Node3D, piece: Node3D, delay: int = 0) -> void:
	owner.add_child(piece)
	(
		_flights
		. append(
			{
				"arc": 0.08,
				"delay": delay,
				"frames_left": FRAMES,
				"from_pos": piece.position,
				"from_scale": piece.scale,
				"piece": piece,
				"spin": 0.0,
				"target": TARGET,
				"total_frames": FRAMES,
			}
		)
	)


func start_discard(owner: Node3D, piece: Node3D) -> void:
	owner.add_child(piece)
	(
		_flights
		. append(
			{
				"arc": 0.03,
				"delay": 0,
				"frames_left": DISCARD_FRAMES,
				"from_pos": piece.position,
				"from_scale": piece.scale,
				"piece": piece,
				"spin": 0.14,
				"target": piece.position + Vector3(-0.08, -0.26, 0.04),
				"total_frames": DISCARD_FRAMES,
			}
		)
	)


func advance() -> void:
	var kept: Array[Dictionary] = []
	for flight in _flights:
		var raw: Variant = flight["piece"]
		if not is_instance_valid(raw):
			continue
		var piece := raw as Node3D
		var wait: int = flight["delay"]
		if wait > 0:
			flight["delay"] = wait - 1
			kept.append(flight)
			continue
		var left: int = flight["frames_left"] - 1
		flight["frames_left"] = left
		if left <= 0:
			piece.queue_free()
			continue
		var total: int = flight["total_frames"]
		var t := smoothstep(0.0, 1.0, 1.0 - float(left) / float(total))
		var from_pos: Vector3 = flight["from_pos"]
		var from_scale: Vector3 = flight["from_scale"]
		var target: Vector3 = flight["target"]
		var arc := Vector3(0.0, sin(PI * t) * float(flight["arc"]), 0.0)
		piece.position = from_pos.lerp(target, t) + arc
		piece.scale = from_scale.lerp(from_scale * 0.25, t)
		var spin: float = flight["spin"]
		if spin != 0.0:
			piece.rotation.z += spin
		kept.append(flight)
	_flights = kept


func clear() -> void:
	for flight in _flights:
		var raw: Variant = flight["piece"]
		if is_instance_valid(raw):
			(raw as Node3D).queue_free()
	_flights.clear()


func size() -> int:
	return _flights.size()


func is_empty() -> bool:
	return _flights.is_empty()


static func configure_outline(outline: MeshInstance3D) -> void:
	outline.name = "SelectionOutline"
	var border := ImmediateMesh.new()
	border.surface_begin(Mesh.PRIMITIVE_LINES)
	for h in [0.5, 0.485]:
		var cs := [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]
		for i in 4:
			border.surface_add_vertex(Vector3(cs[i].x, 0.0, cs[i].y))
			border.surface_add_vertex(Vector3(cs[(i + 1) % 4].x, 0.0, cs[(i + 1) % 4].y))
	border.surface_end()
	outline.mesh = border
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.98, 0.72, 0.22)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.material_override = ink
	outline.hide()


## Frame a selected sheet with the outline and lay the ruler left of every piece.
static func place_on_piece(
	outline: MeshInstance3D, measure: Node3D, piece: SheetMesh, pieces: Array[SheetMesh]
) -> void:
	var frame := piece.global_transform.orthonormalized()
	var bounds := SaleModel.footprint(piece.sheet)
	var cell := Vector2(piece.sheet.cell_width, piece.sheet.cell_length)
	var size := Vector2(bounds.size) * cell
	var center := (
		(Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * cell
		- Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
	)
	outline.transform = frame
	outline.scale = Vector3(size.x + 0.004, 1.0, size.y + 0.004)
	outline.position = frame * Vector3(center.x, piece.sheet.thickest() + 0.001, center.y)
	if piece.filled is StampedPiece:
		outline.scale = Vector3(1.0, 1.0, 1.0) * (DoughLayers.STAMP_RADIUS * 2.0 + 0.004)
		outline.position = frame * Vector3(0.0, 0.0035, 0.0)
	var start := -piece.sheet.length() * 0.5 + bounds.position.y * piece.sheet.cell_length
	measure.transform = frame
	measure.position = frame * Vector3(0.0, 0.003, start + 0.15)
	var left := INF
	for other in pieces:
		left = minf(left, other.global_position.x - other.reach().x)
	measure.position.x = left - 0.02


static func place_on_bundle(outline: MeshInstance3D, node: Node3D, length: float) -> void:
	outline.transform = node.global_transform.orthonormalized()
	outline.scale = Vector3(ExtruderRig.BUNDLE_HIT_WIDTH + 0.004, 1.0, length + 0.004)
	outline.position = node.global_position + Vector3(0.0, 0.004, 0.0)
