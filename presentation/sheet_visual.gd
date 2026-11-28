class_name SheetVisual
extends RefCounted

## Pure builders from SheetModel to render data. They do not touch the scene tree,
## so tests can check them headless. SheetMesh applies their output.
##
## The sheet lies on the XZ plane, centered on the origin: X goes across the width,
## Z goes along the length, and Y is the thickness. The bottom face is not built,
## because the sheet lies on the bench.
##
## UV maps the sheet to the state image. UV2.x is 1 on the edge walls and 0 on the
## top face. UV2.y is the height fraction on a wall (0 at the bench, 1 at the top).


## One pixel per cell. R is moisture, G is 1 for a laminated cell.
static func build_state_image(sheet: SheetModel) -> Image:
	var image := Image.create_empty(sheet.width_cells, sheet.length_cells, false, Image.FORMAT_RG8)
	for row in sheet.length_cells:
		for column in sheet.width_cells:
			var i := sheet.index(row, column)
			image.set_pixel(column, row, Color(sheet.moisture[i], float(sheet.laminated[i]), 0.0))
	return image


static func build_mesh_arrays(sheet: SheetModel) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var columns := sheet.width_cells
	var rows := sheet.length_cells

	for row in rows:
		for column in columns:
			var a := _corner(sheet, row, column)
			var b := _corner(sheet, row, column + 1)
			var c := _corner(sheet, row + 1, column)
			var d := _corner(sheet, row + 1, column + 1)
			for triangle in [[a, b, c], [b, d, c]]:
				_add_triangle(sheet, triangle, Vector3.UP, false, vertices, normals, uvs, uv2s)

	for column in columns:
		_add_wall(
			sheet,
			_corner(sheet, 0, column),
			_corner(sheet, 0, column + 1),
			Vector3.FORWARD,
			vertices,
			normals,
			uvs,
			uv2s
		)
		_add_wall(
			sheet,
			_corner(sheet, rows, column),
			_corner(sheet, rows, column + 1),
			Vector3.BACK,
			vertices,
			normals,
			uvs,
			uv2s
		)
	for row in rows:
		_add_wall(
			sheet,
			_corner(sheet, row, 0),
			_corner(sheet, row + 1, 0),
			Vector3.LEFT,
			vertices,
			normals,
			uvs,
			uv2s
		)
		_add_wall(
			sheet,
			_corner(sheet, row, columns),
			_corner(sheet, row + 1, columns),
			Vector3.RIGHT,
			vertices,
			normals,
			uvs,
			uv2s
		)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	return arrays


## Corner position. Height is the mean thickness of the cells that touch the corner.
static func _corner(sheet: SheetModel, row: int, column: int) -> Vector3:
	var total := 0.0
	var count := 0
	for r in [row - 1, row]:
		for c in [column - 1, column]:
			if r >= 0 and r < sheet.length_cells and c >= 0 and c < sheet.width_cells:
				total += sheet.thickness[sheet.index(r, c)]
				count += 1
	var x := (column - sheet.width_cells * 0.5) * sheet.cell_width
	var z := (row - sheet.length_cells * 0.5) * sheet.cell_length
	return Vector3(x, total / count, z)


## A wall from the bench up to the top edge between two corners.
static func _add_wall(
	sheet: SheetModel,
	top_a: Vector3,
	top_b: Vector3,
	normal: Vector3,
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	uv2s: PackedVector2Array
) -> void:
	var bottom_a := Vector3(top_a.x, 0.0, top_a.z)
	var bottom_b := Vector3(top_b.x, 0.0, top_b.z)
	for triangle in [[bottom_a, bottom_b, top_a], [bottom_b, top_b, top_a]]:
		_add_triangle(sheet, triangle, normal, true, vertices, normals, uvs, uv2s)


## Godot draws clockwise triangles as front faces. This orders each triangle so that
## its front faces `normal`, so no caller has to get the winding right by hand.
static func _add_triangle(
	sheet: SheetModel,
	triangle: Array,
	normal: Vector3,
	wall: bool,
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	uv2s: PackedVector2Array
) -> void:
	var a: Vector3 = triangle[0]
	var b: Vector3 = triangle[1]
	var c: Vector3 = triangle[2]
	if (c - a).cross(b - a).dot(normal) < 0.0:
		var swap := b
		b = c
		c = swap
	var width := sheet.width_cells * sheet.cell_width
	var length := sheet.length_cells * sheet.cell_length
	for point in [a, b, c]:
		vertices.append(point)
		normals.append(normal)
		uvs.append(Vector2(point.x / width + 0.5, point.z / length + 0.5))
		if wall:
			var top := _corner_height_at(sheet, point)
			uv2s.append(Vector2(1.0, point.y / top if top > 0.0 else 0.0))
		else:
			uv2s.append(Vector2.ZERO)


## Wall top height at a wall vertex, so that UV2.y runs from 0 to 1 on every wall.
static func _corner_height_at(sheet: SheetModel, point: Vector3) -> float:
	var column := roundi(point.x / sheet.cell_width + sheet.width_cells * 0.5)
	var row := roundi(point.z / sheet.cell_length + sheet.length_cells * 0.5)
	return _corner(sheet, row, column).y
