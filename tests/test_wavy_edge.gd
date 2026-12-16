extends "res://tests/harness.gd"

## The zigzag outline of wavy sides: how the pieces of a cut fit together, and the mesh.

## Wavy sides as [first row, last row, first column, last column].
const STRAIGHT := [0, 0, 0, 0]
const LONG_WAVY := [0, 0, 1, 1]
const ALL_WAVY := [1, 1, 1, 1]


func run(tree: SceneTree) -> void:
	_teeth_fit_together()
	_slivers_fit_their_neighbors()
	_no_cut_through_teeth()
	_original_edge_stays_straight()
	_cut_span_moves_with_the_sheet()
	await _teeth_lie_where_the_pieces_do(tree)
	_teeth_fit_at_a_corner()
	_teeth_stay_after_later_cuts()
	_teeth_stay_after_a_cut_between_rows()
	_narrow_ribbon_keeps_its_width()
	_outline_holds_its_points()
	_wavy_mesh_is_closed()
	_small_corners_do_not_fold()
	_straight_mesh_has_no_teeth()


func _sheet(columns: int, rows: int, wavy: Array = STRAIGHT) -> SheetModel:
	var sheet := SheetModel.create(columns, rows, 0.005, 0.0009, 1.0, 1.0)
	sheet.wavy = PackedByteArray(wavy)
	return sheet


## The outline points of a side, as {position along the cut: distance from the cut line}, in
## units of 0.01 mm. `start` is where the first cell of the piece lay. The top face, the
## bottom face, and the wall are read apart, and all three must have this one outline.
func _outline(sheet: SheetModel, side: int, start := Vector2.ZERO) -> Dictionary:
	var arrays := SheetVisual.build_mesh_arrays(SagGrid.new(sheet))
	var columns := side >= SheetModel.Border.FIRST_COLUMN
	var last := side == SheetModel.Border.LAST_ROW or side == SheetModel.Border.LAST_COLUMN
	var half := Vector2(sheet.width(), sheet.length()) * 0.5
	var surfaces := {"top": {}, "bottom": {}, "wall": {}}
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var split := 0
	for i in vertices.size():
		var uv := uvs[i].x if columns else uvs[i].y
		if not is_equal_approx(uv, 1.0 if last else 0.0):
			continue
		var at := Vector2(vertices[i].x, vertices[i].z) + half
		if columns:
			at = Vector2(at.y + start.y, at.x - (sheet.width() if last else 0.0))
		else:
			at = Vector2(at.x + start.x, at.y - (sheet.length() if last else 0.0))
		# Only a wall has UV2.x = 1.
		var face := "top" if normals[i].y > 0.0 else "bottom"
		var points: Dictionary = surfaces["wall" if uv2s[i].x > 0.5 else face]
		# The small step keeps a point that is exactly between two units from going to
		# one of them on the top and to the other on the bottom.
		var along := roundi(at.x * 1e5 + 0.01)
		var off := roundi(at.y * 1e5 + 0.01)
		if points.get(along, off) != off:
			split += 1
		points[along] = off
	expect(split == 0, "side %d has one outline on each surface" % side)
	expect(not surfaces["wall"].is_empty(), "side %d has a wall" % side)
	for face: String in ["top", "bottom"]:
		expect(
			surfaces[face] == surfaces["wall"], "the %s of side %d meets its wall" % [face, side]
		)
	return surfaces["wall"]


func _teeth_fit_together() -> void:
	var sheet := _sheet(10, 20)
	var pairs := [
		[sheet.cut_along(4, true), SheetModel.Border.LAST_COLUMN, SheetModel.Border.FIRST_COLUMN],
		[sheet.cut_across(0.045, true), SheetModel.Border.LAST_ROW, SheetModel.Border.FIRST_ROW],
	]
	for pair: Array in pairs:
		var a := _outline(pair[0][0], pair[1])
		var b := _outline(pair[0][1], pair[2])
		expect(a == b, "both pieces of a cut have the same zigzag: %s / %s" % [a, b])
		expect(
			(
				a.values().max() == roundi(WavyEdge.DEPTH * 1e5)
				and a.values().min() == -a.values().max()
			),
			"the teeth reach as far to both sides of the line"
		)


## Where a piece is narrower than a tooth, the teeth of both pieces stop before its far
## side, so the two outlines of the cut are still one.
func _slivers_fit_their_neighbors() -> void:
	for sliver: float in [0.004, 0.002, 0.001]:
		for first: bool in [true, false]:
			var label := "%s mm sliver, first=%s" % [sliver * 1000.0, first]
			var pieces := _sheet(10, 20).cut_across(sliver if first else 0.1 - sliver, true)
			var reach := _expect_one_line(pieces, label)
			var stop := roundi(minf(WavyEdge.DEPTH, sliver * WavyEdge.MAX_SHARE) * 1e5)
			expect(reach == stop, "%s: teeth reach %d, not %d" % [label, reach, stop])
			for piece in pieces:
				piece.reverse_rows()
			pieces.reverse()
			_expect_one_line(pieces, label + ", reversed")
	# A sliver between two pinked cuts, whose first cut has its own sliver: each line keeps
	# the teeth that its two pieces agreed on.
	var outer := _sheet(10, 20).cut_across(0.001, true)
	var inner := outer[1].cut_across(0.0005, true)
	_expect_one_line([outer[0], inner[0]], "the first cut")
	_expect_one_line(inner, "the second cut")


## The two pieces of a cut across have the same outline there, and no point lies in both.
## Returns how far the teeth reach, in units of 0.01 mm.
func _expect_one_line(pieces: Array[SheetModel], label: String) -> int:
	var above := _outline(pieces[0], SheetModel.Border.LAST_ROW)
	var below := _outline(pieces[1], SheetModel.Border.FIRST_ROW)
	var off := _points_off(above, below) + _points_off(below, above)
	expect(off == 0, "%s: %d points off the other outline" % [label, off])
	var shared := 0
	for x in range(-24, 25):
		for y in range(-39, 40):
			var at := Vector2(x * 0.001, y * 0.00005 + 0.00001)
			var up := at + Vector2(0.0, pieces[0].length() * 0.5)
			var down := at - Vector2(0.0, pieces[1].length() * 0.5)
			if WavyEdge.has_point(pieces[0], up) and WavyEdge.has_point(pieces[1], down):
				shared += 1
	expect(shared == 0, "%s: %d points lie in both pieces" % [label, shared])
	return above.values().max()


## The points of an _outline() that are not on the line through the points of `other`.
func _points_off(outline: Dictionary, other: Dictionary) -> int:
	var places := other.keys()
	places.sort()
	var off := 0
	for at: int in outline:
		var k := clampi(places.bsearch(at), 1, places.size() - 1)
		var from: int = places[k - 1]
		var to: int = places[k]
		var line := remap(at, from, to, other[from], other[to])
		# The place and the distance are both rounded to 0.01 mm.
		if absf(outline[at] - line) > 1.5:
			off += 1
	return off


## A straight cut that would run through the teeth of a wavy side cuts nothing: the dough past
## it would lie under the teeth of the piece on the other side of the first cut.
func _no_cut_through_teeth() -> void:
	var halves := _sheet(10, 20).cut_across(0.05, true)
	var lower := halves[1]
	var closest := WavyEdge.DEPTH / WavyEdge.MAX_SHARE
	expect(_cut(lower, closest - 1e-5).is_empty(), "no straight cut through the teeth")
	expect(_cut(lower, 0.0005).is_empty(), "nor next to their line")
	expect(_cut(halves[0], halves[0].length() - 0.0005).is_empty(), "nor on the other piece")
	var parts := _cut(lower, closest + 1e-5)
	expect(parts.size() == 2, "a straight cut past the teeth cuts")
	if parts.size() == 2:
		_expect_one_line([halves[0], parts[0]], "a thin piece and its neighbor")
		_expect_one_line(parts, "the straight cut beside it")
		# The far piece must not lie under the teeth of the first one either.
		var under := 0
		for x in range(-24, 25):
			for y in 40:
				var at := Vector2(x * 0.001, y * 0.00005 + 0.00001)
				var up := at + Vector2(0.0, halves[0].length() * 0.5)
				var down := at - Vector2(0.0, parts[0].length() + parts[1].length() * 0.5)
				if WavyEdge.has_point(halves[0], up) and WavyEdge.has_point(parts[1], down):
					under += 1
		expect(under == 0, "%d points lie under the teeth of the first piece" % under)
	# The teeth of a second pinked cut run parallel to the first ones, so they have room.
	var pinked := _cut(lower, 0.0005, true)
	expect(pinked.size() == 2, "a pinked cut beside a wavy side cuts")
	if pinked.size() == 2:
		_expect_one_line([halves[0], pinked[0]], "the first line beside a pinked cut")
		_expect_one_line(pinked, "the pinked cut beside it")
		expect(_cut(pinked[0], 0.00025).is_empty(), "no straight cut in a wavy sliver")
		expect(_cut_along(pinked[0]).size() == 2, "a cut along a wavy sliver still cuts")
	expect(_cut(_sheet(10, 20), 0.0005).size() == 2, "a straight edge allows a thin piece")
	# After a turn, the wavy side is a column, with cells narrower than a tooth.
	var turned := _sheet(10, 20, [1, 0, 0, 0])
	turned.cell_length = 0.0015
	expect(turned.turn() and turned.wavy[SheetModel.Border.LAST_COLUMN] == 1, "fixture turns")
	expect(_cut_along(turned, 19).is_empty(), "no straight cut along through the teeth")
	expect(_cut_along(turned, 18).size() == 2, "a cut along past them cuts")


## Cut across `sheet`, `at` meters from its first row, as a tool on the bench does.
## A sheet whose first ten rows are one column narrower on both sides, as near a round end.
func _stepped() -> SheetModel:
	var sheet := _sheet(10, 20)
	for row in 10:
		sheet.clear_cell(sheet.index(row, 0))
		sheet.clear_cell(sheet.index(row, 9))
	return sheet


## Where the cut line runs on beside the dough it parts nothing, so the original edge of the
## sheet there stays straight, in the outline and in the kind of the side.
func _original_edge_stays_straight() -> void:
	var pieces := _stepped().cut_along(9, true)
	var left := _outline(pieces[0], SheetModel.Border.LAST_COLUMN)
	var right := _outline(pieces[1], SheetModel.Border.FIRST_COLUMN)
	var moved := 0
	var teeth := 0
	for at: int in left:
		if left[at] != 0:
			moved += 1 if at < 5000 else 0
			teeth += 1 if at > 5000 else 0
	expect(moved == 0, "%d points moved on the original edge" % moved)
	expect(teeth >= 10, "the cut has its teeth: %d" % teeth)
	expect(left.get(5000, 1) == 0, "the teeth start from the corner of the original edge")
	var cut_part := {}
	for at: int in left:
		if at >= 5000:
			cut_part[at] = left[at]
	expect(cut_part == right, "past it both pieces have one zigzag: %s / %s" % [cut_part, right])
	for piece in pieces:
		expect(_flipped(piece) == 0, "no triangle folds where the teeth start")
	var ends := pieces[0].cut_across(0.04)
	expect(not ends[0].wavy.has(1), "a piece with only the original edge is straight")
	expect(ends[1].wavy[SheetModel.Border.LAST_COLUMN] == 1, "the piece with the cut is wavy")
	for rest: float in [0.0005, 0.002]:
		var short := pieces[0].cut_across(0.05 + rest)[0]
		var wavy := short.wavy[SheetModel.Border.LAST_COLUMN] == 1
		expect(wavy == (rest > 0.001), "%s m of the cut: wavy=%s" % [rest, wavy])
	var crumb := _sheet(10, 20).cut_along(4, true)[0].cut_across(0.0008)[0]
	expect(crumb.wavy[SheetModel.Border.LAST_COLUMN] == 1, "a crumb cut on all its side is wavy")
	# In a ribbon of two columns, the original edge can be the line between them.
	var ribbon := _sheet(2, 20, [0, 0, 1, 1])
	for row in 10:
		ribbon.clear_cell(ribbon.index(row, 1))
	var arrays := SheetVisual.build_mesh_arrays(SagGrid.new(ribbon))
	var middle := 0.0
	for i: int in arrays[Mesh.ARRAY_VERTEX].size():
		if is_equal_approx(arrays[Mesh.ARRAY_TEX_UV][i].x, 0.5):
			middle = maxf(middle, absf(arrays[Mesh.ARRAY_VERTEX][i].x))
	expect(middle < 1e-6, "the line between two columns moves by %f" % middle)
	# Across, on both sides of the row where the sheet gets wider.
	for at: float in [0.0455, 0.0495, 0.05, 0.0505]:
		var parts := _stepped().cut_across(at, true)
		var wide := at > 0.0501
		var span := SheetModel.WHOLE_SIDE if wide else Vector2(0.005, 0.045)
		for k in 2:
			var side := SheetModel.Border.LAST_ROW if k == 0 else SheetModel.Border.FIRST_ROW
			expect(
				parts[k].cut_span[side].is_equal_approx(span), "span of piece %d at %s" % [k, at]
			)
			expect(_flipped(parts[k]) == 0, "piece %d at %s does not fold" % [k, at])
	# The end of the cut can come at any place of a tooth.
	for step in 20:
		var sheet := _sheet(10, 20)
		sheet.wavy[SheetModel.Border.LAST_COLUMN] = 1
		sheet.cut_span[SheetModel.Border.LAST_COLUMN] = Vector2(0.03 + step * 0.0005, 0.07)
		var outline := _outline(sheet, SheetModel.Border.LAST_COLUMN)
		var far := 0
		for at in range(0, 10001, 10):
			far += _points_off({at: roundi(_drawn(sheet, at * 1e-5) * 1e5)}, outline)
		expect(far == 0, "step %d: the mesh misses %d places of the zigzag" % [step, far])
		expect(_flipped(sheet) == 0, "step %d does not fold" % step)


## How far the last column of `sheet` is drawn from its straight line at `along`.
func _drawn(sheet: SheetModel, along: float) -> float:
	return WavyEdge._lines(sheet, false, 0, 2)[1].offset(along)


## The bench puts the pieces of a cut across at the line. Where the rows hold different dough
## the lengths of the pieces change, and the teeth must stay where the pieces lie.
func _teeth_lie_where_the_pieces_do(tree: SceneTree) -> void:
	for at: float in [0.0465, 0.0485, 0.0515]:
		var place := CuttingPlace.new()
		tree.root.add_child(place)
		place._add_piece(_stepped(), Vector3.ZERO)
		# A piece is turned on the bench: row 0 lies at +Z.
		var line := Vector2(0.1, 0.05 - at)
		expect(place.cut(Vector2(0.005, -0.1), Vector2(0.005, 0.1), true), "fixture cuts along")
		expect(place.cut(Vector2(-line.x, line.y), line), "fixture cuts across")
		expect(place.pieces.size() == 4, "fixture has four pieces")
		for piece in place.pieces:
			var start := 0.05 - piece.position.z - piece.sheet.length() * 0.5
			expect(
				absf(start - piece.sheet.cut_from.y) < 1e-6,
				(
					"cut at %s: the piece lies at %f, its teeth at %f"
					% [at, start, piece.sheet.cut_from.y]
				)
			)
		place.queue_free()
		await tree.process_frame


func _cut_span_moves_with_the_sheet() -> void:
	for turned: bool in [false, true]:
		for side in 4:
			var pieces := _stepped().cut_along(9, true)
			var sheet := pieces[0]
			if side % 2 == 1:
				sheet.reverse_rows()
			if side >= 2:
				expect(sheet.turn(1.0), "fixture turns")
			if turned:
				expect(sheet.turn(1.0), "fixture turns")
			var now := sheet.wavy.find(1)
			var columns := now >= SheetModel.Border.FIRST_COLUMN
			# The half with the cut keeps the wavy side, the other half is straight.
			var halves := sheet.cut_across(0.05) if columns else sheet.cut_along(10)
			var kept := int(halves[0].wavy.has(1)) + int(halves[1].wavy.has(1))
			expect(kept == 1, "case %d, turned=%s: %d halves are wavy" % [side, turned, kept])
			var filled := halves[0] if halves[0].wavy.has(1) else halves[1]
			var empty := halves[1] if halves[0].wavy.has(1) else halves[0]
			expect(filled.volume() > empty.volume(), "the wide half has the cut")


func _cut(sheet: SheetModel, at: float, pinked := false) -> Array[SheetModel]:
	var line := at - sheet.length() * 0.5
	return CutLine.cut(sheet, Vector2(-0.1, line), Vector2(0.1, line), pinked)


func _cut_along(sheet: SheetModel, column := 4) -> Array[SheetModel]:
	var line := column * sheet.cell_width - sheet.width() * 0.5
	return CutLine.cut(sheet, Vector2(line, -0.1), Vector2(line, 0.1))


## Where two pinked cuts meet, each outline still lies on the zigzag of its own cut.
func _teeth_fit_at_a_corner() -> void:
	for at: float in [0.05, 0.0412]:
		var lower := _sheet(10, 20).cut_across(at, true)[1]
		for piece: SheetModel in lower.cut_along(1, true) + lower.cut_along(4, true):
			var sides: Array[int] = [SheetModel.Border.FIRST_ROW]
			for side in [SheetModel.Border.FIRST_COLUMN, SheetModel.Border.LAST_COLUMN]:
				if piece.wavy[side] == 1:
					sides.append(side)
			expect(sides.size() == 2, "fixture has a wavy corner")
			for side in sides:
				var outline := _outline(piece, side, piece.cut_from)
				var off := 0
				for along: int in outline:
					var wave := WavyEdge.wave(along * 1e-5 / WavyEdge.TOOTH) * WavyEdge.DEPTH
					# The place and the distance are both rounded to 0.01 mm.
					if absf(outline[along] - wave * 1e5) > 1.0:
						off += 1
				expect(off == 0, "side %d cut at %s: %d points off the zigzag" % [side, at, off])


func _teeth_stay_after_later_cuts() -> void:
	var lower := _sheet(10, 20).cut_across(0.05, true)[1]
	var whole := _outline(lower, SheetModel.Border.FIRST_ROW)
	var right := lower.cut_along(3)[1]
	var kept := _outline(right, SheetModel.Border.FIRST_ROW, Vector2(0.015, 0.0))
	expect(kept.size() > 5, "the later piece has teeth")
	for x: int in kept:
		expect(whole.get(x, INF) == kept[x], "the tooth at %d did not move" % x)
	var side := _sheet(10, 20).cut_along(4, true)[1]
	whole = _outline(side, SheetModel.Border.FIRST_COLUMN)
	kept = _outline(side.cut_across(0.035)[1], SheetModel.Border.FIRST_COLUMN, Vector2(0.0, 0.035))
	for y: int in kept:
		expect(whole.get(y, INF) == kept[y], "nor did the tooth at %d along" % y)


## A cut off the cell grid gives both pieces a new cell length. The tips of the teeth keep
## their places, and so their pitch.
func _teeth_stay_after_a_cut_between_rows() -> void:
	var side := SheetModel.Border.FIRST_COLUMN
	var piece := _sheet(10, 20).cut_along(4, true)[1]
	var whole := _tips(_outline(piece, side))
	expect(whole.size() == 20, "the whole side has a tip on each 5 mm")
	for at: float in [0.037, 0.0412]:
		var parts := piece.cut_across(at)
		expect(not is_equal_approx(parts[0].cell_length, 0.005), "the cut changes the cells")
		var kept := _tips(_outline(parts[0], side))
		kept.merge(_tips(_outline(parts[1], side, Vector2(0.0, at))))
		expect(kept == whole, "no tip moves at a cut at %s: %s / %s" % [at, kept, whole])
		# A second cut counts on from the first one.
		var last := parts[1].cut_across(0.0215)[1]
		var later := _tips(_outline(last, side, Vector2(0.0, at + 0.0215)))
		expect(later.size() > 5, "the last piece has teeth")
		for y: int in later:
			expect(whole.get(y, INF) == later[y], "nor the tip at %d at a second cut" % y)


## The points of an _outline() that are as far from the line as a tooth reaches.
func _tips(outline: Dictionary) -> Dictionary:
	var tips := {}
	for at: int in outline:
		if abs(outline[at]) == roundi(WavyEdge.DEPTH * 1e5):
			tips[at] = outline[at]
	return tips


func _narrow_ribbon_keeps_its_width() -> void:
	for columns in [1, 2]:
		var ribbon := _sheet(columns, 20, LONG_WAVY)
		var low := _outline(ribbon, SheetModel.Border.FIRST_COLUMN)
		var high := _outline(ribbon, SheetModel.Border.LAST_COLUMN)
		expect(low.values().max() > 100, "a %d mm ribbon has teeth over 1 mm" % (columns * 5))
		for y: int in low:
			expect(low[y] == high.get(y, INF), "the two sides stay apart at %d" % y)
	var sliver := _sheet(1, 20, [0, 0, 1, 0])
	sliver.cell_width = 0.002
	var teeth := _outline(sliver, SheetModel.Border.FIRST_COLUMN)
	expect(teeth.values().max() < 200, "a sliver with one wavy side keeps dough at each tooth")


## has_point() agrees with the outline that is drawn: each point of it, moved a little in
## or out across its side, is inside or outside.
func _outline_holds_its_points() -> void:
	var sliver := _sheet(1, 20, [0, 0, 1, 0])
	sliver.cell_width = 0.001
	for sheet: SheetModel in [
		_sheet(5, 9), _sheet(2, 20, LONG_WAVY), _sheet(5, 9, ALL_WAVY), sliver
	]:
		sheet.cut_from = Vector2(0.0013, 0.0037)
		var half := Vector2(sheet.width(), sheet.length()) * 0.5
		for side in 4:
			var by_row := side < 2
			var outward := -1.0 if side % 2 == 0 else 1.0
			var edge := (half.y if by_row else half.x) * outward
			var end := half.x if by_row else half.y
			var outline := _outline(sheet, side)
			var wrong := 0
			for along: int in outline:
				var place := along * 1e-5 - end
				# At a corner, the next side decides too.
				if absf(place) > end - WavyEdge.DEPTH * 1.5:
					continue
				for out: float in [-4e-5, 4e-5]:
					var off: float = edge + outline[along] * 1e-5 + out * outward
					var point := Vector2(place, off) if by_row else Vector2(off, place)
					if WavyEdge.has_point(sheet, point) != (out < 0.0):
						wrong += 1
			expect(wrong == 0, "side %d of %s: %d wrong points" % [side, sheet.wavy, wrong])


## The zigzag folds nothing over, also where two wavy sides meet.
func _wavy_mesh_is_closed() -> void:
	for size: Array in [[1, 6], [2, 20], [5, 9], [10, 7]]:
		var sheet := _sheet(size[0], size[1], ALL_WAVY)
		for from: Vector2 in [Vector2.ZERO, Vector2(0.005, 0.005), Vector2(0.0013, 0.0037)]:
			sheet.cut_from = from
			var flipped := _flipped(sheet)
			expect(flipped == 0, "%s from %s folds %d triangles" % [size, from, flipped])


## Corners of small pieces, at every place of the teeth.
func _small_corners_do_not_fold() -> void:
	var folded: Array[String] = []
	for size: Vector2 in [
		Vector2(0.005, 0.03), Vector2(0.005, 0.005), Vector2(0.0125, 0.0125), Vector2(0.02, 0.001)
	]:
		for wavy: Array in [[1, 0, 1, 0], [0, 1, 1, 0], [1, 1, 0, 1], ALL_WAVY]:
			var sheet := _sheet(1, 2, wavy)
			sheet.cell_width = size.x
			sheet.cell_length = size.y * 0.5
			for x in 8:
				for y in 8:
					sheet.cut_from = Vector2(x, y) * 0.00125
					if _flipped(sheet) > 0:
						folded.append("%s %s %s" % [size, wavy, sheet.cut_from])
	expect(folded.is_empty(), "%d corners fold: %s" % [folded.size(), folded.slice(0, 5)])


## Seen from above, the triangles of the top face that do not turn the way their UVs do.
func _flipped(sheet: SheetModel) -> int:
	var arrays := SheetVisual.build_mesh_arrays(SagGrid.new(sheet))
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var flipped := 0
	for i in range(0, vertices.size(), 3):
		if uv2s[i].x > 0.5 or normals[i].y < 0.0:
			continue
		var p := vertices[i + 1] - vertices[i]
		var q := vertices[i + 2] - vertices[i]
		var u := uvs[i + 1] - uvs[i]
		var v := uvs[i + 2] - uvs[i]
		if (p.x * q.z - p.z * q.x) * u.cross(v) <= 0.0:
			flipped += 1
	return flipped


func _straight_mesh_has_no_teeth() -> void:
	var arrays := SheetVisual.build_mesh_arrays(SagGrid.new(_sheet(4, 6)))
	# Two faces of two triangles for each of 24 quads, and two triangles for each of 20 walls.
	expect(arrays[Mesh.ARRAY_VERTEX].size() == (24 * 4 + 20 * 2) * 3, "a straight sheet as before")
	for side in 4:
		expect(
			_outline(_sheet(4, 6), side).values().all(func(d: int) -> bool: return d == 0),
			"straight side %d lies on its line" % side
		)
