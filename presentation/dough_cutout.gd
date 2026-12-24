class_name DoughCutout
extends RefCounted

## Pure builders for the toothed round outline that the ravioli stamp leaves: the holes in a
## drawn sheet, with their walls. The teeth are only drawn; the simulation uses the circle.

const RADIUS := DoughLayers.STAMP_RADIUS
const TEETH := 40
## How far a tooth reaches from the circle, to both sides.
const DEPTH := 0.0008
## Geometry2D rounds its points, so polygons are clipped in millimeters.
const _CLIP_SCALE := 1000.0
## What a point of the dough mesh has.
const CHANNELS: Array[int] = [
	Mesh.ARRAY_VERTEX,
	Mesh.ARRAY_NORMAL,
	Mesh.ARRAY_TEX_UV,
	Mesh.ARRAY_TEX_UV2,
	Mesh.ARRAY_COLOR,
]


static func outline(center := Vector2.ZERO, radius := RADIUS) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in TEETH * 2:
		var reach := radius + (DEPTH if k % 2 == 0 else -DEPTH)
		points.append(center + Vector2.from_angle(PI * k / TEETH) * reach)
	return points


## Surface `arrays` of a flat sheet, as from SheetVisual.build_mesh_arrays, without the dough
## inside the hole at each of `centers`. The mesh is read once: each triangle is clipped only
## by the holes near it.
static func cut(arrays: Array, centers: PackedVector2Array) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var holes: Array[PackedVector2Array] = []
	for center in centers:
		var hole := PackedVector2Array()
		for point in outline(center):
			hole.append(point * _CLIP_SCALE)
		holes.append(hole)
	var out := empty_arrays()
	# Most triangles are clear of every hole; each run of them is copied at once.
	var run := 0
	for i in range(0, vertices.size(), 3):
		var flat := PackedVector2Array()
		var low := Vector2.INF
		var high := -Vector2.INF
		for k in 3:
			var point := Vector2(vertices[i + k].x, vertices[i + k].z)
			flat.append(point * _CLIP_SCALE)
			low = low.min(point)
			high = high.max(point)
		var near: Array[int] = []
		var inside := false
		for h in centers.size():
			var center := centers[h]
			if center.clamp(low, high).distance_to(center) >= RADIUS + DEPTH:
				continue
			near.append(h)
			var farthest := 0.0
			for k in 3:
				farthest = maxf(farthest, center.distance_to(flat[k] / _CLIP_SCALE))
			inside = inside or farthest <= RADIUS - DEPTH * 2.0
		if near.is_empty():
			continue
		_copy(arrays, out, run, i)
		run = i + 3
		if inside:
			continue
		var area := (flat[1] - flat[0]).cross(flat[2] - flat[0])
		if absf(area) < 1e-6:
			# A wall stands upright, along the outline of the dough.
			var middle := (flat[0] + flat[1] + flat[2]) / 3.0
			var kept := true
			for h in near:
				kept = kept and not Geometry2D.is_point_in_polygon(middle, holes[h])
			if kept:
				_copy(arrays, out, i, i + 3)
			continue
		# What is left of the triangle after each hole near it.
		var parts: Array[PackedVector2Array] = [flat]
		for h in near:
			var rest: Array[PackedVector2Array] = []
			for part in parts:
				rest.append_array(Geometry2D.clip_polygons(part, holes[h]))
			parts = rest
		for part: PackedVector2Array in parts:
			var order := Geometry2D.triangulate_polygon(part)
			for t in range(0, order.size(), 3):
				var corners := [part[order[t]], part[order[t + 1]], part[order[t + 2]]]
				var turned: float = (corners[1] - corners[0]).cross(corners[2] - corners[0])
				if turned * area < 0.0:
					corners.reverse()
				for corner: Vector2 in corners:
					var b := (corner - flat[0]).cross(flat[2] - flat[0]) / area
					var c := (flat[1] - flat[0]).cross(corner - flat[0]) / area
					_blend(arrays, out, i, Vector3(1.0 - b - c, b, c))
	_copy(arrays, out, run, vertices.size())
	return out


## Add the wall of the hole at `center` to the mesh of `sheet`, in the frame of its grid.
## Segments whose midpoint lies outside the dough of `sheet` (after a cut through the hole)
## are skipped so no wall floats past the piece.
static func add_hole_wall(out: Array, sheet: SheetModel, center: Vector2) -> void:
	var points := outline(center)
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var uvs := PackedVector2Array()
	low.resize(points.size())
	for point in points:
		high.append(thickness_at(sheet, point))
		uvs.append(uv_at(sheet, point))
	for k in points.size():
		var n := (k + 1) % points.size()
		var middle := (points[k] + points[n]) * 0.5
		if DoughLayers.cell_at(sheet, Vector2.ZERO, middle) < 0:
			continue
		var along := points[n] - points[k]
		var normal := Vector3(-along.y, 0.0, along.x).normalized()
		var a := Vector3(points[k].x, low[k], points[k].y)
		var b := Vector3(points[n].x, low[n], points[n].y)
		var c := Vector3(points[n].x, high[n], points[n].y)
		var d := Vector3(points[k].x, high[k], points[k].y)
		for corner: Array in [
			[a, k, 0.0], [c, n, 1.0], [b, n, 0.0], [a, k, 0.0], [d, k, 1.0], [c, n, 1.0]
		]:
			add_point(out, corner[0], normal, uvs[corner[1]], corner[2])


## Thickness of the dough at `point` from the middle of the grid; that of the thickest cell
## where a tooth reaches past the dough.
static func thickness_at(sheet: SheetModel, point: Vector2) -> float:
	var cell := DoughLayers.cell_at(sheet, Vector2.ZERO, point)
	return sheet.thickness[cell] if cell >= 0 else sheet.thickest()


## The place of `point` on the state image of `sheet`.
static func uv_at(sheet: SheetModel, point: Vector2) -> Vector2:
	return point / Vector2(sheet.width(), sheet.length()) + Vector2(0.5, 0.5)


## Arrays with every channel of the dough mesh and no points.
static func empty_arrays() -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	out[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	out[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	out[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	out[Mesh.ARRAY_COLOR] = PackedColorArray()
	return out


static func _copy(from: Array, out: Array, first: int, end: int) -> void:
	for channel: int in CHANNELS:
		out[channel].append_array(from[channel].slice(first, end))


## Add the point of the triangle at `first` that has the share `at` of each of its corners.
static func _blend(from: Array, out: Array, first: int, at: Vector3) -> void:
	for channel: int in CHANNELS:
		var values: Variant = from[channel]
		out[channel].append(
			values[first] * at.x + values[first + 1] * at.y + values[first + 2] * at.z
		)


## Add one point. `wall` is the height on a wall, or -1 on a face.
static func add_point(
	out: Array, point: Vector3, normal: Vector3, uv: Vector2, wall := -1.0, tint := Color.WHITE
) -> void:
	out[Mesh.ARRAY_VERTEX].append(point)
	out[Mesh.ARRAY_NORMAL].append(normal)
	out[Mesh.ARRAY_TEX_UV].append(uv)
	out[Mesh.ARRAY_TEX_UV2].append(Vector2.ZERO if wall < 0.0 else Vector2(1.0, wall))
	out[Mesh.ARRAY_COLOR].append(tint)


## Add an upright strip along the closed line `points`, between `low` and `high` at each of
## them. It faces away from the middle, or toward it for the wall of a hole.
static func add_wall(
	out: Array,
	points: PackedVector2Array,
	low: PackedFloat32Array,
	high: PackedFloat32Array,
	uvs: PackedVector2Array,
	inward := false
) -> void:
	for k in points.size():
		var n := (k + 1) % points.size()
		var along := points[n] - points[k]
		# The outline runs from X toward Z, so this points away from the middle.
		var normal := Vector3(along.y, 0.0, -along.x).normalized() * (-1.0 if inward else 1.0)
		var a := Vector3(points[k].x, low[k], points[k].y)
		var b := Vector3(points[n].x, low[n], points[n].y)
		var c := Vector3(points[n].x, high[n], points[n].y)
		var d := Vector3(points[k].x, high[k], points[k].y)
		for corner: Array in (
			[[a, k, 0.0], [c, n, 1.0], [b, n, 0.0], [a, k, 0.0], [d, k, 1.0], [c, n, 1.0]]
			if inward
			else [[a, k, 0.0], [b, n, 0.0], [c, n, 1.0], [a, k, 0.0], [c, n, 1.0], [d, k, 1.0]]
		):
			add_point(out, corner[0], normal, uvs[corner[1]], corner[2])
