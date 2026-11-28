extends "res://tests/harness.gd"

## SheetVisual builders: the state image mirrors the model, every triangle faces
## its normal, and the edge walls carry the wall marker in UV2.

const CELL := 0.005
const THICKNESS := 0.003


func run(_tree: SceneTree) -> void:
	_state_image_mirrors_model()
	_triangles_face_their_normals()
	_walls_are_marked_and_reach_the_top()
	_folded_sheet_marks_laminated_cells()


func _sheet() -> SheetModel:
	return SheetModel.create(4, 6, CELL, THICKNESS, 1.0)


func _state_image_mirrors_model() -> void:
	var sheet := _sheet()
	sheet.moisture[sheet.index(2, 1)] = 0.4
	var image := SheetVisual.build_state_image(sheet)
	expect(image.get_width() == 4 and image.get_height() == 6, "one pixel per cell")
	expect(absf(image.get_pixel(1, 2).r - 0.4) <= 1.0 / 255.0, "red is the cell moisture")
	expect(absf(image.get_pixel(0, 0).r - 1.0) <= 1.0 / 255.0, "other cells keep their moisture")
	expect(image.get_pixel(1, 2).g == 0.0, "green is zero for a bonded cell")


func _triangles_face_their_normals() -> void:
	var arrays := SheetVisual.build_mesh_arrays(_sheet())
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	expect(vertices.size() % 3 == 0 and vertices.size() > 0, "mesh is a triangle list")
	var facing := true
	for start in range(0, vertices.size(), 3):
		var a := vertices[start]
		var b := vertices[start + 1]
		var c := vertices[start + 2]
		# Godot front faces are clockwise: (c - a) x (b - a) points out of the front.
		if (c - a).cross(b - a).dot(normals[start]) <= 0.0:
			facing = false
	expect(facing, "every triangle is front-facing toward its normal")


func _walls_are_marked_and_reach_the_top() -> void:
	var arrays := SheetVisual.build_mesh_arrays(_sheet())
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var wall_vertices := 0
	var top_height := 0.0
	var wall_fraction_ok := true
	for i in vertices.size():
		if uv2s[i].x == 1.0:
			wall_vertices += 1
			var expected := vertices[i].y / THICKNESS
			if absf(uv2s[i].y - expected) > 1e-4:
				wall_fraction_ok = false
		else:
			top_height = maxf(top_height, vertices[i].y)
	# 4 columns x 2 ends + 6 rows x 2 sides = 20 walls, 6 vertices each.
	expect(wall_vertices == 20 * 6, "every edge cell has a wall")
	expect(wall_fraction_ok, "wall UV2.y is the height fraction")
	expect(absf(top_height - THICKNESS) <= 1e-6, "the top face is at the sheet thickness")


func _folded_sheet_marks_laminated_cells() -> void:
	var sheet := SheetModel.create(4, 6, CELL, THICKNESS, SheetModel.BOND_MOISTURE - 0.1)
	sheet.fold(3)
	var image := SheetVisual.build_state_image(sheet)
	expect(image.get_pixel(0, 0).g == 1.0, "green is one for a laminated cell")
