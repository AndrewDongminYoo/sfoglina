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
	_empty_cells_are_not_drawn()
	_thin_sheet_in_the_air_shows_through()
	_reversed_sheet_lifted_keeps_its_thickness_up()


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
	expect(image.get_pixel(1, 2).b == 0.0, "blue is zero for a whole cell")
	sheet.kneading[sheet.index(4, 3)] = 0.6
	image = SheetVisual.build_state_image(sheet)
	expect(absf(image.get_pixel(3, 4).a - 0.6) <= 1.0 / 255.0, "alpha is the cell kneading")
	expect(image.get_pixel(0, 0).a == 0.0, "other cells keep their kneading")
	sheet.moisture[sheet.index(3, 2)] = 0.5
	sheet.bend(PackedInt32Array([sheet.index(3, 2)]), 100.0)
	image = SheetVisual.build_state_image(sheet)
	expect(image.get_pixel(2, 3).b == 1.0, "blue is one for a broken cell")


func _triangles_face_their_normals() -> void:
	var flat := SagGrid.new(_sheet())
	_expect_facing(SheetVisual.build_mesh_arrays(flat), "flat sheet")
	var lifted := SagGrid.new(SheetModel.create(16, 24, CELL, THICKNESS, 1.0))
	lifted.lift_edge(0.03, 120)
	_expect_facing(SheetVisual.build_mesh_arrays(lifted), "lifted sheet")


func _expect_facing(arrays: Array, label: String) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	expect(vertices.size() % 3 == 0 and vertices.size() > 0, "%s: mesh is a triangle list" % label)
	var facing := true
	var down_faces := 0
	for start in range(0, vertices.size(), 3):
		var a := vertices[start]
		var b := vertices[start + 1]
		var c := vertices[start + 2]
		var average := normals[start] + normals[start + 1] + normals[start + 2]
		# Godot front faces are clockwise: (c - a) x (b - a) points out of the front.
		if (c - a).cross(b - a).dot(average) <= 0.0:
			facing = false
		if average.y < -0.5:
			down_faces += 1
	expect(facing, "%s: every triangle is front-facing toward its normals" % label)
	expect(down_faces > 0, "%s: the bottom face is built" % label)


func _walls_are_marked_and_reach_the_top() -> void:
	var grid := SagGrid.new(_sheet())
	var arrays := SheetVisual.build_mesh_arrays(grid)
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
	var segments := (grid.columns - 1) * 2 + (grid.rows - 1) * 2
	expect(wall_vertices == segments * 6, "every outline segment has a wall")
	expect(wall_fraction_ok, "wall UV2.y is the height fraction")
	expect(absf(top_height - THICKNESS) <= 1e-6, "the top face is at the sheet thickness")


func _folded_sheet_marks_laminated_cells() -> void:
	var sheet := SheetModel.create(4, 6, CELL, THICKNESS, SheetModel.BOND_MOISTURE - 0.1)
	sheet.fold(3)
	var image := SheetVisual.build_state_image(sheet)
	expect(image.get_pixel(0, 0).g == 1.0, "green is one for a laminated cell")


## The mesh leaves out empty cells and closes the outline with walls, so a round
## disc shows as a disc with its edge standing, not as a rectangle.
func _empty_cells_are_not_drawn() -> void:
	var sheet := SheetModel.create_hand_made(16, 12, CELL, 0.008, 1.0)
	var grid := SagGrid.new(sheet)
	var arrays := SheetVisual.build_mesh_arrays(grid)
	_expect_facing(arrays, "round disc")
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var corner := grid.position[grid.index(0, 0)]
	var in_corner := 0
	var walls := 0
	var inner_walls := 0
	for i in vertices.size():
		var near_corner := (
			Vector2(vertices[i].x, vertices[i].z).distance_to(Vector2(corner.x, corner.z)) < 0.006
		)
		if near_corner:
			in_corner += 1
		if uv2s[i].x == 1.0:
			walls += 1
			var p := vertices[i]
			var on_border := (
				absf(absf(p.x) - sheet.width() * 0.5) < 1e-6
				or absf(absf(p.z) - sheet.length() * 0.5) < 1e-6
			)
			if not on_border:
				inner_walls += 1
	expect(in_corner == 0, "no part of the mesh lies in an empty corner (%d)" % in_corner)
	expect(inner_walls > 0, "walls stand along the round outline inside the grid")
	expect(walls % 6 == 0, "every wall segment is two triangles")
	var image := SheetVisual.build_state_image(sheet)
	var empty := sheet.index(0, 3)
	expect(
		sheet.present[empty] == 0 and sheet.present[sheet.index(1, 3)] == 1,
		"setup: an empty cell next to dough"
	)
	sheet.moisture.fill(0.6)
	sheet.moisture[empty] = 1.0
	image = SheetVisual.build_state_image(sheet)
	expect(
		absf(image.get_pixel(3, 0).r - 0.6) <= 1.0 / 255.0,
		"an empty cell next to dough takes its state, so filtering does not blend in junk"
	)
	# Cells smaller than a quad: a strip of dough one cell wide, away from every quad
	# center, must still be drawn.
	var fine := SheetModel.create(20, 20, 0.001, THICKNESS, 1.0)
	for row in fine.length_cells:
		for column in range(1, fine.width_cells):
			fine.clear_cell(fine.index(row, column))
	var fine_arrays := SheetVisual.build_mesh_arrays(SagGrid.new(fine))
	var fine_vertices: PackedVector3Array = fine_arrays[Mesh.ARRAY_VERTEX]
	expect(fine_vertices.size() > 0, "dough smaller than a mesh quad is drawn")
	# A band one cell wide between mesh nodes touches no node corner, and it must
	# still have its thickness.
	var band := SheetModel.create(20, 20, 0.001, THICKNESS, 1.0)
	for row in band.length_cells:
		for column in band.width_cells:
			if column != 2:
				band.clear_cell(band.index(row, column))
	var band_grid := SagGrid.new(band)
	var band_vertices: PackedVector3Array = SheetVisual.build_mesh_arrays(band_grid)[
		Mesh.ARRAY_VERTEX
	]
	var band_low := INF
	var band_high := -INF
	for p in band_vertices:
		band_low = minf(band_low, p.y)
		band_high = maxf(band_high, p.y)
	expect(
		band_vertices.size() > 0 and absf(band_high - band_low - THICKNESS) < 1e-6,
		(
			"a band of dough between mesh nodes keeps its thickness (%f, want %f)"
			% [band_high - band_low, THICKNESS]
		)
	)


## A thin sheet lets what is behind it show through where it is in the air, and
## only there: the same sheet lying on the bench, and a thick sheet lifted, stay
## opaque.
func _thin_sheet_in_the_air_shows_through() -> void:
	for case in [["thin", 0.0006], ["thick", THICKNESS]]:
		var grid := SagGrid.new(SheetModel.create(16, 24, CELL, case[1], 1.0))
		var flat := _lowest_opacity(SheetVisual.build_mesh_arrays(grid))
		expect(flat == 1.0, "%s sheet on the bench is opaque (%.2f)" % [case[0], flat])
		grid.lift_edge(0.03, 120)
		var lifted := _lowest_opacity(SheetVisual.build_mesh_arrays(grid))
		if case[0] == "thin":
			expect(lifted < 0.8, "a lifted thin sheet shows the bench through (%.2f)" % lifted)
		else:
			expect(lifted == 1.0, "a lifted thick sheet is opaque (%.2f)" % lifted)
	expect(
		SheetVisual.opacity(0.0005) < SheetVisual.opacity(0.0008),
		"a thinner sheet shows more through"
	)


func _lowest_opacity(arrays: Array) -> float:
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var lowest := 1.0
	for color in colors:
		lowest = minf(lowest, color.a)
	return lowest if not colors.is_empty() else -1.0


## A straight sheet laid at the end of a pass has its rows reversed (row 0 at the
## machine end). Lifted by row 0, its thickness goes up from the bottom face in the
## air as on the bench, as for the same sheet laid flat the usual way.
func _reversed_sheet_lifted_keeps_its_thickness_up() -> void:
	var path := PackedVector2Array(
		[Vector2(0.0, 0.105), Vector2(0.0, 0.14), Vector2(0.04, 0.145), Vector2(0.2, 0.0)]
	)
	var sheet := SheetModel.create(16, 24, CELL, THICKNESS, 1.0)
	sheet.roll(0.0006)
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = -0.75
	# A crank at half its top speed, as in the preview.
	var per_frame := RollerModel.ROLLER_RADIUS * RollerModel.MAX_CRANK_SPEED * 0.5 / 60.0
	var fed := 0.0
	while fed < sheet.length() - 0.01:
		fed = minf(sheet.length() - 0.01, fed + per_frame)
		grid.feed(path, fed)
		grid.step(1.0 / 60.0)
	grid.release()
	for frame in 90:
		grid.step(1.0 / 60.0)
	grid.lift_edge(grid.max_lift(), 240)
	expect(grid.rows_reversed, "setup: the laid sheet has its rows reversed")
	var in_air := 0
	var down := 0
	for row in grid.rows:
		for column in grid.columns:
			if grid.air[grid.index(row, column)] == 1:
				in_air += 1
				if SheetVisual.thickness_up(grid, row, column, true).y < 0.0:
					down += 1
	expect(in_air > 0, "setup: part of the sheet is in the air (%d nodes)" % in_air)
	expect(down == 0, "in the air the thickness goes up (%d of %d nodes down)" % [down, in_air])
