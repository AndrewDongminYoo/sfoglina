class_name SheetVisual
extends RefCounted

## Pure builders from SheetModel and SagGrid to render data. They do not touch the
## scene tree, so tests can check them headless. SheetMesh applies their output.
##
## SagGrid nodes are the bottom surface of the sheet. The top surface is each node
## moved along its normal by the local thickness. Walls join the two along the
## outline. At rest the sheet lies on the XZ plane, centered on the origin: X goes
## across the width, Z goes along the length, and Y is up.
##
## UV maps the sheet to the state image. UV2.x is 1 on the edge walls and 0 on the
## top and bottom faces. UV2.y is the height fraction on a wall (0 bottom, 1 top).
## COLOR.a is the opacity: a thin sheet in the air (hanging or lifted) lets what
## is behind it show through.

## Opacity of a sheet in the air: 1 down to SEE_THROUGH_FROM thick, falling to
## 1 - MAX_SEE_THROUGH at SEE_THROUGH_FULL and below. Tuning values, not
## measurements.
const SEE_THROUGH_FROM := 0.0012
const SEE_THROUGH_FULL := 0.0004
const MAX_SEE_THROUGH := 0.55

## Neighbors an empty cell takes its state from, nearest first.
const _NEIGHBORS: Array[Vector2i] = [
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(-1, -1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(1, 1),
]


## One pixel per cell. R is moisture, G is 1 for a laminated cell, B is 1 for a
## broken cell, and A is the kneading value. The mesh does not draw empty cells,
## but the texture filter blends across the outline, so an empty cell shows the
## state of a neighbor with dough.
static func build_state_image(sheet: SheetModel) -> Image:
	var image := Image.create_empty(
		sheet.width_cells, sheet.length_cells, false, Image.FORMAT_RGBA8
	)
	for row in sheet.length_cells:
		for column in sheet.width_cells:
			var i := _state_cell(sheet, row, column)
			image.set_pixel(
				column,
				row,
				Color(
					sheet.moisture[i],
					float(sheet.laminated[i]),
					float(sheet.broken[i]),
					sheet.kneading[i]
				)
			)
	return image


static func _state_cell(sheet: SheetModel, row: int, column: int) -> int:
	var i := sheet.index(row, column)
	if sheet.present[i] == 1:
		return i
	for step in _NEIGHBORS:
		var r := row + step.x
		var c := column + step.y
		if r >= 0 and r < sheet.length_cells and c >= 0 and c < sheet.width_cells:
			if sheet.present[sheet.index(r, c)] == 1:
				return sheet.index(r, c)
	return i


static func build_mesh_arrays(grid: SagGrid) -> Array:
	var out := {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"uv2s": PackedVector2Array(),
		"colors": PackedColorArray(),
	}
	var count := grid.position.size()
	var bottom := grid.position
	var top := PackedVector3Array()
	var up := PackedVector3Array()
	var uv := PackedVector2Array()
	top.resize(count)
	up.resize(count)
	uv.resize(count)
	var filled := _filled_quads(grid)
	var height := _node_heights(grid, filled)
	var tint := PackedColorArray()
	tint.resize(count)
	for row in grid.rows:
		for column in grid.columns:
			var i := grid.index(row, column)
			var in_air := grid.air.size() == count and grid.air[i] == 1
			up[i] = thickness_up(grid, row, column, in_air)
			top[i] = bottom[i] + up[i] * height[i]
			uv[i] = grid.uv_at(i)
			tint[i] = Color(1.0, 1.0, 1.0, opacity(height[i]) if in_air else 1.0)
	out["tint"] = tint

	var stride := grid.columns + 1
	for row in grid.rows - 1:
		for column in grid.columns - 1:
			if filled[(row + 1) * stride + column + 1] == 0:
				continue
			var quad := [
				grid.index(row, column),
				grid.index(row, column + 1),
				grid.index(row + 1, column),
				grid.index(row + 1, column + 1),
			]
			for corners in [[quad[0], quad[1], quad[2]], [quad[1], quad[3], quad[2]]]:
				var facing: Vector3 = up[corners[0]] + up[corners[1]] + up[corners[2]]
				_add_triangle(
					out,
					[top[corners[0]], top[corners[1]], top[corners[2]]],
					[up[corners[0]], up[corners[1]], up[corners[2]]],
					[uv[corners[0]], uv[corners[1]], uv[corners[2]]],
					[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
					[tint[corners[0]], tint[corners[1]], tint[corners[2]]],
					facing
				)
				_add_triangle(
					out,
					[bottom[corners[0]], bottom[corners[1]], bottom[corners[2]]],
					[-up[corners[0]], -up[corners[1]], -up[corners[2]]],
					[uv[corners[0]], uv[corners[1]], uv[corners[2]]],
					[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
					[tint[corners[0]], tint[corners[1]], tint[corners[2]]],
					-facing
				)

	# Each wall segment: two outline nodes and the two nodes just inside them. A
	# wall stands on every side of a drawn quad that has no drawn quad next to it.
	for row in grid.rows - 1:
		for column in grid.columns - 1:
			var at := (row + 1) * stride + column + 1
			if filled[at] == 0:
				continue
			if filled[at - stride] == 0:
				_add_wall(out, grid, top, bottom, uv, [row, column], [row, column + 1], [1, 0])
			if filled[at + stride] == 0:
				_add_wall(
					out, grid, top, bottom, uv, [row + 1, column], [row + 1, column + 1], [-1, 0]
				)
			if filled[at - 1] == 0:
				_add_wall(out, grid, top, bottom, uv, [row, column], [row + 1, column], [0, 1])
			if filled[at + 1] == 0:
				_add_wall(
					out, grid, top, bottom, uv, [row, column + 1], [row + 1, column + 1], [0, -1]
				)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = out["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = out["uvs"]
	arrays[Mesh.ARRAY_TEX_UV2] = out["uv2s"]
	arrays[Mesh.ARRAY_COLOR] = out["colors"]
	return arrays


## Opacity of a sheet of `thickness` in the air.
static func opacity(thickness: float) -> float:
	var thin := clampf(
		(SEE_THROUGH_FROM - thickness) / (SEE_THROUGH_FROM - SEE_THROUGH_FULL), 0.0, 1.0
	)
	return 1.0 - MAX_SEE_THROUGH * thin


## One flag per grid quad: 1 when a cell the quad covers has dough, so dough in
## cells smaller than a quad is not dropped. Quads over empty cells only are not
## drawn. A border of zeros one quad wide goes around the flags, so quad (row,
## column) is at (row + 1) * (grid.columns + 1) + column + 1 and each of its four
## neighbors can be read without a bounds check.
static func _filled_quads(grid: SagGrid) -> PackedByteArray:
	var sheet := grid.sheet
	var stride := grid.columns + 1
	var spans := _quad_spans(grid)
	var filled := PackedByteArray()
	filled.resize((grid.rows + 1) * stride)
	for row in grid.rows - 1:
		for column in grid.columns - 1:
			filled[(row + 1) * stride + column + 1] = _any_present(
				sheet, spans[0][row], spans[1][column]
			)
	return filled


## Thickness of the top face at each grid node. A node takes its corner height;
## a node of a drawn quad with no dough cell at its corner takes the mean
## thickness of the dough in the drawn quads around it, so dough between nodes
## keeps its thickness.
static func _node_heights(grid: SagGrid, filled: PackedByteArray) -> PackedFloat32Array:
	var sheet := grid.sheet
	var stride := grid.columns + 1
	var spans := _quad_spans(grid)
	var height := PackedFloat32Array()
	var total := PackedFloat32Array()
	var count := PackedInt32Array()
	height.resize(grid.position.size())
	total.resize(height.size())
	count.resize(height.size())
	for i in height.size():
		height[i] = grid.thickness_at(i)
	for row in grid.rows - 1:
		for column in grid.columns - 1:
			if filled[(row + 1) * stride + column + 1] == 0:
				continue
			var mean := _mean_thickness(sheet, spans[0][row], spans[1][column])
			for i in [
				grid.index(row, column),
				grid.index(row, column + 1),
				grid.index(row + 1, column),
				grid.index(row + 1, column + 1),
			]:
				total[i] += mean
				count[i] += 1
	for i in height.size():
		if height[i] <= 0.0 and count[i] > 0:
			height[i] = total[i] / count[i]
	return height


## The cells each quad row covers along the sheet and each quad column covers
## across it, as [row spans, column spans]. A quad's V range depends only on its
## row and its U range only on its column.
static func _quad_spans(grid: SagGrid) -> Array:
	var sheet := grid.sheet
	var row_spans: Array[Vector2i] = []
	for row in grid.rows - 1:
		row_spans.append(
			_covered_cells(
				grid.uv_at(grid.index(row, 0)).y,
				grid.uv_at(grid.index(row + 1, 0)).y,
				sheet.length_cells
			)
		)
	var column_spans: Array[Vector2i] = []
	for column in grid.columns - 1:
		column_spans.append(
			_covered_cells(
				grid.uv_at(grid.index(0, column)).x,
				grid.uv_at(grid.index(0, column + 1)).x,
				sheet.width_cells
			)
		)
	return [row_spans, column_spans]


## The first and last cell, of `cells`, that the UV range [a, b] covers. A range
## that only touches a cell edge does not cover the cell past that edge.
static func _covered_cells(a: float, b: float, cells: int) -> Vector2i:
	var low := minf(a, b) * cells
	var high := maxf(a, b) * cells
	var first := clampi(floori(low + 1e-4), 0, cells - 1)
	var last := clampi(ceili(high - 1e-4) - 1, 0, cells - 1)
	return Vector2i(first, maxi(first, last))


static func _any_present(sheet: SheetModel, rows: Vector2i, columns: Vector2i) -> int:
	for row in range(rows.x, rows.y + 1):
		for column in range(columns.x, columns.y + 1):
			if sheet.present[sheet.index(row, column)] == 1:
				return 1
	return 0


## Mean thickness of the cells with dough in the given cell ranges, 0 when none.
static func _mean_thickness(sheet: SheetModel, rows: Vector2i, columns: Vector2i) -> float:
	var total := 0.0
	var count := 0
	for row in range(rows.x, rows.y + 1):
		for column in range(columns.x, columns.y + 1):
			var i := sheet.index(row, column)
			if sheet.present[i] == 1:
				total += sheet.thickness[i]
				count += 1
	return total / count if count > 0 else 0.0


## Thickness at a cell corner: the mean of the cells with dough that touch it, so
## the outline keeps its full height. 0 when no cell with dough touches it.
static func corner_height(sheet: SheetModel, row: int, column: int) -> float:
	var total := 0.0
	var count := 0
	for r in [row - 1, row]:
		for c in [column - 1, column]:
			if r >= 0 and r < sheet.length_cells and c >= 0 and c < sheet.width_cells:
				var i := sheet.index(r, c)
				if sheet.present[i] == 1:
					total += sheet.thickness[i]
					count += 1
	return total / count if count > 0 else 0.0


## Upward normal of the bent bottom surface at a node, from its neighbors.
## The way the thickness of the sheet goes from grid node (row, column), whose
## position is the bottom face. It is the same in the air as on the bench.
static func thickness_up(grid: SagGrid, row: int, column: int, in_air: bool) -> Vector3:
	var up := _surface_normal(grid, row, column)
	# A plain sheet laid from row 0 toward -Z has its rows the other way round.
	if grid.rows_reversed:
		up = -up
	# So does a layer of a stack laid back over the one under it; on the bench or
	# the stack its thickness still goes up.
	if not in_air and up.y < 0.0:
		up = -up
	return up


static func _surface_normal(grid: SagGrid, row: int, column: int) -> Vector3:
	var p := grid.position
	var across := (
		p[grid.index(row, mini(column + 1, grid.columns - 1))]
		- p[grid.index(row, maxi(column - 1, 0))]
	)
	var along := (
		p[grid.index(mini(row + 1, grid.rows - 1), column)]
		- p[grid.index(maxi(row - 1, 0), column)]
	)
	var normal := along.cross(across)
	return normal.normalized() if normal.length() > 1e-12 else Vector3.UP


## A wall between outline nodes `a` and `b` ([row, column]). `inward` is the
## [row, column] step to the nodes just inside, so the wall faces away from them.
static func _add_wall(
	out: Dictionary,
	grid: SagGrid,
	top: PackedVector3Array,
	bottom: PackedVector3Array,
	uv: PackedVector2Array,
	a: Array,
	b: Array,
	inward: Array
) -> void:
	var ia := grid.index(a[0], a[1])
	var ib := grid.index(b[0], b[1])
	var inner_a := grid.index(a[0] + inward[0], a[1] + inward[1])
	var inner_b := grid.index(b[0] + inward[0], b[1] + inward[1])
	var outward := (bottom[ia] + bottom[ib]) - (bottom[inner_a] + bottom[inner_b])
	var face := (bottom[ib] - bottom[ia]).cross(top[ia] - bottom[ia])
	if face.dot(outward) < 0.0:
		face = -face
	face = face.normalized()
	var low := Vector2(1.0, 0.0)
	var high := Vector2(1.0, 1.0)
	var tint: PackedColorArray = out["tint"]
	var ca := tint[ia]
	var cb := tint[ib]
	for triangle in [
		[[bottom[ia], uv[ia], low, ca], [bottom[ib], uv[ib], low, cb], [top[ia], uv[ia], high, ca]],
		[[bottom[ib], uv[ib], low, cb], [top[ib], uv[ib], high, cb], [top[ia], uv[ia], high, ca]],
	]:
		_add_triangle(
			out,
			[triangle[0][0], triangle[1][0], triangle[2][0]],
			[face, face, face],
			[triangle[0][1], triangle[1][1], triangle[2][1]],
			[triangle[0][2], triangle[1][2], triangle[2][2]],
			[triangle[0][3], triangle[1][3], triangle[2][3]],
			face
		)


## Godot draws clockwise triangles as front faces. This orders each triangle so that
## its front faces `facing`, so no caller has to get the winding right by hand.
static func _add_triangle(
	out: Dictionary,
	points: Array,
	normals: Array,
	uvs: Array,
	uv2s: Array,
	colors: Array,
	facing: Vector3
) -> void:
	var order := [0, 1, 2]
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	if (c - a).cross(b - a).dot(facing) < 0.0:
		order = [0, 2, 1]
	for k in order:
		out["colors"].append(colors[k])
		out["vertices"].append(points[k])
		out["normals"].append(normals[k])
		out["uvs"].append(uvs[k])
		out["uv2s"].append(uv2s[k])
