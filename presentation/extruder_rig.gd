class_name ExtruderRig
extends Node3D

## Low-profile Arcobaleno-style pasta extruder with brass die, forward-then-cliff-drop
## strand curves, vertical 30 cm length ruler, and bench-side extruded bundle lane.

signal bundle_discarded(node: Node3D)

const EXTRUDER_MODEL := preload("res://assets/pasta_extruder.glb")
const RULER_LENGTH := 0.30
const CURVE_RADIUS := 0.042
const CURVE_SEGMENTS := 12
const BUNDLE_LANE_X := -0.17
const BUNDLE_LANE_X_STEP := 0.042
const BUNDLE_LANE_Z_ROWS := [0.22, -0.18, -0.50, 0.50]
const BUNDLE_HIT_WIDTH := 0.032
const DEFAULT_BENCH := Rect2(-0.225, -0.7, 0.5, 1.4)

var bundles: Array[Node3D] = []
var selected_bundle: Node3D = null
## The machine, its hanging strands, and its ruler, without the cut bundles on the bench.
var machine := Node3D.new()
var _nozzle: Node3D
var _hopper_dough: MeshInstance3D
var _strands_root := Node3D.new()
var _tangle_blob: MeshInstance3D
var _ruler := MeasuringRuler.new()
var _dough_mat := StandardMaterial3D.new()
var _tangled_mat := StandardMaterial3D.new()
var _dry_mat := StandardMaterial3D.new()
var _strand_segments: Array[Array] = []
var _strands_die := -1
var _dragged_bundle: Node3D = null
var _drag_start := Vector3.ZERO
var _drag_press := Vector2.ZERO
var _drag_pointer := Vector2.ZERO
var _drop_flights: Array[Dictionary] = []


func _init() -> void:
	_dough_mat.albedo_color = Color(0.95, 0.84, 0.56)
	_dough_mat.roughness = 0.65
	_tangled_mat.albedo_color = Color(0.84, 0.72, 0.45)
	_tangled_mat.roughness = 0.8
	_dry_mat.albedo_color = Color(0.93, 0.90, 0.79)
	_dry_mat.roughness = 0.92
	_build_body()


func _build_body() -> void:
	var model := EXTRUDER_MODEL.instantiate() as Node3D
	add_child(machine)
	machine.add_child(model)
	_nozzle = model.find_child("Nozzle", true, false) as Node3D
	var nozzle_pos := _nozzle.position if _nozzle != null else Vector3(0.0, 0.125, 0.185)

	_hopper_dough = MeshInstance3D.new()
	var dough_box := BoxMesh.new()
	dough_box.size = Vector3(0.105, 0.045, 0.115)
	_hopper_dough.mesh = dough_box
	_hopper_dough.material_override = _dough_mat
	_hopper_dough.position = Vector3(0.0, 0.21, 0.0)
	_hopper_dough.hide()
	machine.add_child(_hopper_dough)

	_strands_root.position = nozzle_pos
	machine.add_child(_strands_root)

	_tangle_blob = MeshInstance3D.new()
	var blob_mesh := SphereMesh.new()
	blob_mesh.radius = 0.022
	blob_mesh.height = 0.022
	_tangle_blob.mesh = blob_mesh
	_tangle_blob.material_override = _tangled_mat
	_tangle_blob.position = nozzle_pos + Vector3(0.0, -0.31, CURVE_RADIUS)
	_tangle_blob.hide()
	machine.add_child(_tangle_blob)

	_ruler.set_length(RULER_LENGTH)
	_ruler.position = nozzle_pos + Vector3(0.058, -RULER_LENGTH * 0.5, CURVE_RADIUS)
	_ruler.rotation = Vector3(PI * 0.5, 0.35, 0.0)
	machine.add_child(_ruler)


func sync(model: ExtruderModel) -> void:
	_hopper_dough.visible = model.hopper_grams > 1e-6
	if _hopper_dough.visible:
		var fill := clampf(model.hopper_grams / ExtruderModel.MAX_HOPPER_GRAMS, 0.2, 1.0)
		_hopper_dough.scale = Vector3(1.0, fill, 1.0)
	if _strands_die != model.die:
		_rebuild_strands(model.die)
	var visible_len := minf(model.hanging_length, ExtruderModel.TANGLE_STOP_LENGTH)
	_strands_root.visible = visible_len > 0.002
	if _strands_root.visible:
		_update_strand_curves(visible_len, model.hanging_tangled)
	_tangle_blob.visible = model.hanging_tangled


func _rebuild_strands(die: int) -> void:
	_strands_die = die
	_strand_segments.clear()
	for child in _strands_root.get_children():
		_strands_root.remove_child(child)
		child.queue_free()
	var count := 6 if die == ExtruderModel.Die.LINGUINE else 8
	for _i in count:
		var segs: Array[MeshInstance3D] = []
		for _s in CURVE_SEGMENTS:
			var seg := MeshInstance3D.new()
			if die == ExtruderModel.Die.LINGUINE:
				var box := BoxMesh.new()
				box.size = Vector3(0.0036, 1.0, 0.0014)
				seg.mesh = box
			else:
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.0012
				cyl.bottom_radius = 0.0012
				cyl.height = 1.0
				seg.mesh = cyl
			seg.material_override = _dough_mat
			_strands_root.add_child(seg)
			segs.append(seg)
		_strand_segments.append(segs)


func _update_strand_curves(total_len: float, tangled: bool) -> void:
	var mat := _tangled_mat if tangled else _dough_mat
	var count := _strand_segments.size()
	var span := 0.030
	var seg_len := total_len / float(CURVE_SEGMENTS)
	for i in count:
		var t := (float(i) / maxf(1.0, float(count - 1))) - 0.5
		var x_offset := t * span
		var segs: Array = _strand_segments[i]
		for s in CURVE_SEGMENTS:
			var seg: MeshInstance3D = segs[s]
			var s0 := float(s) * seg_len
			var s1 := float(s + 1) * seg_len
			var p0 := _curve_point(s0)
			var p1 := _curve_point(s1)
			var mid := (p0 + p1) * 0.5
			var dir := p1 - p0
			var length := maxf(dir.length(), 0.0005)
			seg.position = Vector3(x_offset, mid.y, mid.x)
			seg.scale = Vector3(1.0, length + 0.0015, 1.0)
			# Rotate around X so local +Y aligns with the forward-to-downward tangent.
			var pitch := atan2(dir.x, -dir.y)
			seg.rotation = Vector3(-pitch, 0.0, 0.0)
			seg.material_override = mat


## Map arc length `s` from the brass die into (forward Z, vertical Y):
## exits horizontally forward along +Z, then curves over the bench cliff downward.
static func _curve_point(s: float) -> Vector2:
	var arc_quarter := PI * 0.5 * CURVE_RADIUS
	if s <= arc_quarter:
		var angle := s / CURVE_RADIUS
		return Vector2(CURVE_RADIUS * sin(angle), -CURVE_RADIUS * (1.0 - cos(angle)))
	return Vector2(CURVE_RADIUS, -CURVE_RADIUS - (s - arc_quarter))


func nozzle_world_position() -> Vector3:
	return _strands_root.global_position + Vector3(0.0, -0.06, CURVE_RADIUS)


func find_free_spot(
	bundle_length: float, bench: Rect2 = DEFAULT_BENCH, sheets: Array[SheetMesh] = []
) -> Vector3:
	var half_w := BUNDLE_HIT_WIDTH * 0.5
	var half_l := maxf(bundle_length * 0.5, 0.04)
	var min_x := bench.position.x + half_w + 0.01
	var max_x := bench.end.x - half_w - 0.01
	var min_z := bench.position.y + half_l + 0.02
	var max_z := bench.end.y - half_l - 0.02
	if min_x > max_x or min_z > max_z:
		return Vector3.INF
	var rows: Array[float] = []
	for raw_z in BUNDLE_LANE_Z_ROWS:
		var z := clampf(float(raw_z), min_z, max_z)
		var duplicate := false
		for seen in rows:
			if absf(seen - z) < 0.01:
				duplicate = true
				break
		if not duplicate:
			rows.append(z)
	for z in rows:
		var x := maxf(BUNDLE_LANE_X, min_x)
		while x <= max_x + 1e-6:
			var cand := Rect2(x - half_w, z - half_l, BUNDLE_HIT_WIDTH, half_l * 2.0)
			if _spot_clear(cand, sheets):
				return Vector3(x, 0.004, z)
			x += BUNDLE_LANE_X_STEP
	return Vector3.INF


func _spot_clear(cand: Rect2, sheets: Array[SheetMesh]) -> bool:
	for other in bundle_areas():
		if cand.intersects(other.grow(0.004)):
			return false
	for piece in sheets:
		if not is_instance_valid(piece) or piece.sheet == null:
			continue
		# A cover can reach past the lower sheet.
		var half := piece.reach()
		var p := piece.global_position
		var rect := Rect2(p.x - half.x, p.z - half.y, half.x * 2.0, half.y * 2.0)
		if cand.intersects(rect.grow(0.008)):
			return false
	return true


## Where the bundles lie on the bench, as (X, Z) rectangles. A dropping one is where it lands.
func bundle_areas() -> Array[Rect2]:
	var areas: Array[Rect2] = []
	for existing in bundles:
		if not is_instance_valid(existing):
			continue
		var data := bundle_data(existing)
		if data == null:
			continue
		var pos: Vector3 = existing.get_meta("target_pos", existing.position)
		var half_l := maxf(data.length * 0.5, 0.04)
		areas.append(
			Rect2(pos.x - BUNDLE_HIT_WIDTH * 0.5, pos.z - half_l, BUNDLE_HIT_WIDTH, half_l * 2.0)
		)
	return areas


func add_bench_bundle(
	bundle: ExtruderModel.ExtrudedBundle,
	parent: Node3D,
	bench: Rect2 = DEFAULT_BENCH,
	sheets: Array[SheetMesh] = []
) -> Node3D:
	var target_pos := find_free_spot(bundle.length, bench, sheets)
	if not target_pos.is_finite():
		return null
	var node := Node3D.new()
	node.name = "ExtrudedBundle"
	node.set_meta("bundle", bundle)
	node.set_meta("target_pos", target_pos)
	node.position = target_pos
	_populate_bundle_visual(node, bundle)
	parent.add_child(node)
	bundles.append(node)
	var from_pos := nozzle_world_position()
	node.position = from_pos
	(
		_drop_flights
		. append(
			{
				"frames_left": 14,
				"from_pos": from_pos,
				"node": node,
				"target_pos": target_pos,
			}
		)
	)
	return node


func advance_drops() -> void:
	var kept: Array[Dictionary] = []
	for flight in _drop_flights:
		var raw: Variant = flight["node"]
		if not is_instance_valid(raw):
			continue
		var node := raw as Node3D
		if not bundles.has(node):
			continue
		var left: int = flight["frames_left"] - 1
		flight["frames_left"] = left
		var target_pos: Vector3 = flight["target_pos"]
		if left <= 0:
			node.position = target_pos
			continue
		var t := smoothstep(0.0, 1.0, 1.0 - float(left) / 14.0)
		var from_pos: Vector3 = flight["from_pos"]
		node.position = from_pos.lerp(target_pos, t) + Vector3(0.0, sin(PI * t) * 0.04, 0.0)
		kept.append(flight)
	_drop_flights = kept


func _populate_bundle_visual(node: Node3D, bundle: ExtruderModel.ExtrudedBundle) -> void:
	var mat := _bundle_material(bundle)
	var count := 6 if bundle.die == ExtruderModel.Die.LINGUINE else 8
	var span := 0.024
	for i in count:
		var t := (float(i) / maxf(1.0, float(count - 1))) - 0.5
		var strand := MeshInstance3D.new()
		var box := BoxMesh.new()
		var w := 0.0034 if bundle.die == ExtruderModel.Die.LINGUINE else 0.0022
		var h := 0.0016 if bundle.die == ExtruderModel.Die.LINGUINE else 0.0022
		box.size = Vector3(w, h, bundle.length)
		strand.mesh = box
		strand.position = Vector3(t * span, 0.0, 0.0)
		if bundle.tangled:
			strand.rotation.y = t * 0.45
		strand.material_override = mat
		node.add_child(strand)


func _bundle_material(bundle: ExtruderModel.ExtrudedBundle) -> StandardMaterial3D:
	if bundle.broken:
		return _dry_mat
	if bundle.tangled:
		return _tangled_mat
	return _dough_mat


func dry_bundles(seconds: float) -> void:
	for node in bundles:
		if not is_instance_valid(node):
			continue
		var bundle: ExtruderModel.ExtrudedBundle = node.get_meta("bundle")
		var was_broken := bundle.broken
		bundle.dry(seconds)
		if bundle.broken != was_broken:
			var mat := _bundle_material(bundle)
			for child in node.get_children():
				var mesh_node := child as MeshInstance3D
				if mesh_node != null:
					mesh_node.material_override = mat


func bundle_data(node: Node3D) -> ExtruderModel.ExtrudedBundle:
	if not is_instance_valid(node) or not node.has_meta("bundle"):
		return null
	return node.get_meta("bundle") as ExtruderModel.ExtrudedBundle


func has_bundles() -> bool:
	return not bundles.is_empty()


func busy() -> bool:
	return _dragged_bundle != null


func press_bench(point: Vector2) -> bool:
	if not point.is_finite() or bundles.is_empty():
		return false
	var target := _bundle_at(point)
	if target == null or _is_dropping(target):
		return false
	selected_bundle = target
	_dragged_bundle = target
	_drag_start = target.position
	_drag_press = point
	_drag_pointer = point
	return true


func _is_dropping(node: Node3D) -> bool:
	for flight in _drop_flights:
		if flight["node"] == node:
			return true
	return false


func motion_bench(point: Vector2) -> void:
	if _dragged_bundle == null:
		return
	_drag_pointer = point
	if point.is_finite():
		var moved := point - _drag_press
		_dragged_bundle.position = _drag_start + Vector3(moved.x, 0.0, moved.y)


func release_bench(bench_rect: Rect2) -> void:
	if _dragged_bundle == null:
		return
	var node := _dragged_bundle
	_dragged_bundle = null
	if _drag_pointer.is_finite() and bench_rect.has_point(_drag_pointer):
		node.position = _drag_start
	else:
		if selected_bundle == node:
			selected_bundle = null
		bundles.erase(node)
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		if bundle_discarded.get_connections().is_empty():
			node.queue_free()
		else:
			bundle_discarded.emit(node)


func take_bundle(node: Node3D) -> bool:
	if busy() or not is_instance_valid(node) or not bundles.has(node):
		return false
	bundles.erase(node)
	if selected_bundle == node:
		selected_bundle = null
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	return true


func clear_bundles() -> void:
	selected_bundle = null
	_dragged_bundle = null
	_drop_flights.clear()
	for node in bundles:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
	bundles.clear()


func _bundle_at(point: Vector2) -> Node3D:
	for node in bundles:
		if not is_instance_valid(node):
			continue
		var data := bundle_data(node)
		if data == null:
			continue
		var dx := absf(point.x - node.global_position.x)
		var dz := absf(point.y - node.global_position.z)
		if dx <= BUNDLE_HIT_WIDTH * 0.5 and dz <= data.length * 0.5:
			return node
	return null
