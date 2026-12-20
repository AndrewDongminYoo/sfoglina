extends "res://tests/harness.gd"

## Filled pasta: the layers, the seal and the stamped piece in the model, and the work on the
## bench in free sale through real pointer input.

const Actions := preload("res://tests/workbench_actions.gd")
const BatchPack := preload("res://presentation/batch_pack.gd")
const Experiment := preload("res://scenes/experiment_1.gd")
const FilledCopy := preload("res://presentation/filled_copy.gd")
const Play := preload("res://scenes/play.gd")
const SaleCopy := preload("res://presentation/sale_copy.gd")
const FILLING := CuttingPlace.Tool.FILLING
const PRESSING := CuttingPlace.Tool.PRESSING
const STAMP := CuttingPlace.Tool.ROUND_STAMP
const NO_TOOL := CuttingPlace.Tool.NONE
const SEALED := FilledSheet.Press.SEALED
const TOO_DRY := FilledSheet.Press.TOO_DRY
const NOTHING := FilledSheet.Press.NOTHING
## Where the test sheet with filling and its cover lie on the bench.
const LOWER_AT := Vector2(0.0, 0.3)
const COVER_AT := Vector2(-0.13, 0.3)


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_good_round_piece()
	_weight_reads_the_dough()
	_dollops_go_down_and_up()
	_covers()
	_halves_of_a_rolled_sheet_fit()
	_air_left_inside()
	_pressing_places()
	_dry_dough_does_not_seal()
	_both_layers_dry()
	_stamp_cuts_the_filling()
	_refused_stamps()
	_two_pieces_from_one_sheet()
	_two_dollops_in_one_piece()
	_patch_keeps_the_cells()
	_cutout_geometry()
	_bulge_shows_the_ring()
	_open_seam_shows()
	await _opens_with_chapter_two(tree)
	await _one_thing_in_hand(tree)
	await _work_by_input(tree)
	await _refusals_say_why(tree)
	await _filled_things_are_refused(tree)
	await _whole_sheet_stays_out_of_the_rollers(tree)
	await _work_stays_and_clears(tree)
	await _no_stuck_press(tree)
	await _thrown_away(tree)


func _sheet(columns: int, rows: int, thick := 0.0008, moist := 1.0) -> SheetModel:
	return SheetModel.create(columns, rows, 0.005, thick, moist, 1.0)


## A covered sheet with a dollop at each of `points`.
func _covered(
	columns: int, rows: int, points: Array[Vector2], thick := 0.0008, moist := 1.0
) -> FilledSheet:
	var filled := FilledSheet.new(_sheet(columns, rows, thick, moist))
	for point in points:
		expect(filled.add_dollop(point), "fixture puts a dollop down")
	expect(filled.lay_cover(_sheet(columns, rows, thick, moist)), "fixture covers the sheet")
	return filled


## Draw the finger around `center`, from `from` to `to` as shares of a full turn.
func _press_around(filled: FilledSheet, center: Vector2, from := 0.0, to := 1.0) -> int:
	var result := 0
	var last := center + Vector2.from_angle(TAU * from) * 0.015
	for step in 41:
		var angle := TAU * lerpf(from, to, step / 40.0)
		var next := center + Vector2.from_angle(angle) * 0.015
		result = maxi(result, filled.press(last, next))
		last = next
	return result


func _volume(filled: FilledSheet) -> float:
	return filled.lower.volume() + (filled.cover.volume() if filled.cover != null else 0.0)


func _good_round_piece() -> void:
	var filled := _covered(16, 16, [Vector2.ZERO])
	expect(_press_around(filled, Vector2.ZERO) == SEALED, "pressing moist dough seals it")
	var before := _volume(filled)
	var piece := filled.stamp(Vector2.ZERO)
	expect(piece != null and piece.is_sound(), "a dollop pressed all around gives a sound piece")
	expect(absf(piece.grams() - 4.52) < 0.03, "it weighs about 4.5 g: %.3f" % piece.grams())
	expect(filled.holes == PackedVector2Array([Vector2.ZERO]), "the sheet keeps the hole")
	expect(filled.dollops.is_empty(), "and the filling went with the piece")
	expect(
		(
			DoughLayers.cell_at(filled.lower, filled.lower_at, Vector2.ZERO) < 0
			and DoughLayers.cell_at(filled.cover, filled.cover_at, Vector2.ZERO) < 0
			and _volume(filled) < before
		),
		"the dough in the hole left both layers"
	)
	expect(
		not filled.two_layers_at(Vector2(0.029, 0.0)) and filled.two_layers_at(Vector2(0.031, 0.0)),
		"the hole ends at the stamp"
	)


func _weight_reads_the_dough() -> void:
	for at: Vector2 in [Vector2(0.0013, 0.0021), Vector2(-0.0062, 0.0048)]:
		var filled := _covered(16, 16, [at])
		var piece := filled.stamp(at)
		expect(absf(piece.grams() - 4.52) < 0.03, "whole cells do not change the weight")
	var uneven := FilledSheet.new(_sheet(16, 16))
	for i in uneven.lower.thickness.size():
		if i % 16 >= 8:
			uneven.lower.thickness[i] = 0.0009
	uneven.add_dollop(Vector2.ZERO)
	uneven.lay_cover(_sheet(16, 16))
	# Half of one layer is an eighth thicker.
	var heavier := uneven.stamp(Vector2.ZERO).grams()
	expect(absf(heavier - 4.52 * (1.0 + 1.0 / 32.0)) < 0.03, "thicker dough weighs more")


func _dollops_go_down_and_up() -> void:
	var filled := FilledSheet.new(_sheet(16, 30))
	expect(filled.add_dollop(Vector2(0.0, 0.02)), "a dollop goes down")
	expect(filled.dollop_reason(Vector2(0.0, 0.039)) == "filling_overlap", "19 mm apart overlaps")
	expect(filled.dollop_reason(Vector2(0.0, 0.0401)) == "", "20 mm apart does not")
	expect(filled.dollop_reason(Vector2(0.031, -0.02)) == "filling_edge", "over the side")
	expect(filled.dollop_reason(Vector2(0.0299, -0.02)) == "", "up to the side is fine")
	expect(filled.dollop_reason(Vector2(0.0, 0.09)) == "filling_edge", "beside the dough")
	expect(not filled.add_dollop(Vector2(0.031, -0.02)), "a refused dollop")
	expect(filled.dollops.size() == 1, "does not lie there")
	expect(not filled.take_dollop(Vector2(0.0, 0.0)), "beside the dollop nothing is taken")
	expect(filled.take_dollop(Vector2(0.006, 0.02)), "a click on it takes it away")
	expect(filled.dollops.is_empty(), "and it is gone")
	var notched := _sheet(16, 16)
	notched.clear_cell(notched.index(8, 8))
	expect(
		FilledSheet.new(notched).dollop_reason(Vector2.ZERO) == "filling_edge",
		"not over a gap in the dough"
	)
	var covered := _covered(16, 16, [Vector2.ZERO])
	expect(covered.dollop_reason(Vector2(0.0, 0.025)) == "filling_covered", "not on a cover")
	expect(not covered.take_dollop(Vector2.ZERO), "and none is taken from under it")


func _covers() -> void:
	var lower := FilledSheet.new(_sheet(16, 40))
	lower.add_dollop(Vector2.ZERO)
	var before := lower.lower.thickness.duplicate()
	expect(lower.cover_reason(_sheet(16, 30)) == "cover_small", "8 × 15 cm is too small")
	expect(lower.cover_reason(_sheet(14, 40)) == "cover_small", "and so is a narrow one")
	expect(not lower.lay_cover(_sheet(16, 30)), "a small cover is refused")
	expect(lower.cover == null and lower.dollops.size() == 1, "the filling stays")
	expect(lower.lower.thickness == before, "and the sheet too")
	expect(lower.cover_reason(_sheet(16, 39)) == "", "one cell short is the rounding of a cut")
	expect(lower.cover_reason(_sheet(20, 50)) == "", "a larger one covers it")
	# 7.5 cm over 8 cm is one cell short; a dollop 11 mm from the side would be left open.
	var near_edge := FilledSheet.new(_sheet(16, 40))
	expect(near_edge.add_dollop(Vector2(-0.029, 0.0)), "fixture puts a dollop near the side")
	expect(not near_edge.lay_cover(_sheet(15, 40)), "a short cover over it is refused")
	expect(near_edge.cover_reason(_sheet(15, 40)) == "cover_filling", "as it leaves filling open")
	expect(lower.cover_reason(_sheet(15, 40)) == "", "a short cover takes a dollop in the middle")
	expect(lower.cover_reason(_sheet(16, 40, 0.0006)) == "cover_thickness", "0.8 and 0.6 mm")
	var thick_cover := FilledSheet.new(_sheet(16, 40, 0.0006))
	expect(thick_cover.cover_reason(_sheet(16, 40)) == "cover_thickness", "0.6 and 0.8 mm")
	expect(thick_cover.cover_reason(_sheet(16, 40, 0.0005)) == "", "0.6 and 0.5 mm fit")
	var heavy := FilledSheet.new(_sheet(16, 40, 0.0012))
	expect(heavy.cover_reason(_sheet(16, 40, 0.0012)) == "cover_thick", "1.2 mm is not rolled thin")
	expect(heavy.dollop_reason(Vector2.ZERO) == "filling_thick", "and takes no filling")
	expect(not heavy.add_dollop(Vector2.ZERO) and heavy.dollops.is_empty(), "none goes down")
	expect(lower.cover_reason(_sheet(16, 40, 0.001)) == "cover_thick", "1 mm is not thinner")
	var thin := FilledSheet.new(_sheet(16, 40, 0.0004))
	expect(thin.cover_reason(_sheet(16, 40, 0.0004)) == "cover_thin", "0.4 mm tears")
	expect(thin.dollop_reason(Vector2.ZERO) == "filling_thin", "and takes no filling")
	var finest := FilledSheet.new(_sheet(16, 40, 0.0005))
	expect(finest.dollop_reason(Vector2.ZERO) == "", "0.5 mm takes filling")
	var bow := _sheet(8, 8)
	bow.pinched = true
	expect(lower.cover_reason(bow) == "cover_pinched", "a pinched piece is no cover")
	expect(lower.lay_cover(_sheet(16, 40)), "a fitting cover is laid")
	expect(lower.cover_reason(_sheet(16, 40)) == "cover_twice", "only one")


## The two halves of a hand-made sheet have their round ends on opposite sides.
func _halves_of_a_rolled_sheet_fit() -> void:
	var sheet := SheetModel.create_hand_made(16, 12, 0.005, 0.008, 1.0)
	for gap: float in [0.0048, 0.0025, 0.0012, 0.0008]:
		sheet.roll(gap)
	var halves := sheet.cut_across(sheet.length() * 0.5)
	for first: int in [0, 1]:
		var lower := halves[first]
		var cover := halves[1 - first]
		var filled := FilledSheet.new(lower)
		expect(filled.cover_reason(cover) == "", "half %d takes the other half" % first)
	var kept := halves[1].volume()
	var pair := FilledSheet.new(halves[0])
	expect(pair.lay_cover(halves[1]), "it is laid")
	expect(is_equal_approx(pair.cover.volume(), kept), "with all its dough")
	var open := 0
	for row in pair.lower.length_cells:
		for column in pair.lower.width_cells:
			var at := Vector2(
				(column + 0.5) * pair.lower.cell_width - pair.lower.width() * 0.5,
				(row + 0.5) * pair.lower.cell_length - pair.lower.length() * 0.5
			)
			if pair.lower.present[pair.lower.index(row, column)] == 1:
				open += int(not pair.two_layers_at(at))
	expect(open <= 8, "round end over round end: %d cells open" % open)
	var third := sheet.cut_across(sheet.length() * 0.35)
	expect(
		FilledSheet.new(third[1]).cover_reason(third[0]) == "cover_small",
		"a smaller part does not cover the larger one"
	)


func _air_left_inside() -> void:
	var filled := _covered(16, 16, [Vector2.ZERO])
	_press_around(filled, Vector2.ZERO, 0.0, 0.8)
	var open := filled.stamp(Vector2.ZERO)
	expect(open.seam_reason == "air", "a part that is not pressed opens the seam")
	expect(absf(open.grams() - 4.52) < 0.03, "its dough weighs the same")
	var again := _covered(16, 16, [Vector2.ZERO])
	_press_around(again, Vector2.ZERO, 0.0, 0.8)
	_press_around(again, Vector2.ZERO, 0.75, 1.05)
	expect(again.stamp(Vector2.ZERO).is_sound(), "pressing the missed place seals it")


func _pressing_places() -> void:
	var filled := _covered(16, 30, [Vector2(0.0, -0.03), Vector2(0.0, 0.03)])
	var first := filled.dollops[0]
	expect(filled.press(Vector2(0.0, -0.03), Vector2(0.0, -0.022)) == NOTHING, "on the filling")
	expect(first.sealed.count(1) == 0, "pressing the dollop seals nothing")
	filled.press(Vector2(0.015, -0.03), Vector2(0.015, -0.03))
	var sealed := first.sealed.count(1)
	expect(first.sealed[0] == 1 and sealed > 3 and sealed < 12, "only where the finger is")
	expect(first.sealed[24] == 0, "the far side stays open")
	expect(filled.dollops[1].sealed.count(1) == 0, "and the other dollop too")
	filled.press(Vector2(0.03, -0.03), Vector2(0.03, -0.03))
	expect(first.sealed.count(1) == sealed, "too far out seals nothing")
	# One fast move from side to side, past the near edge of the dollop.
	filled.press(Vector2(-0.03, -0.045), Vector2(0.03, -0.045))
	expect(first.sealed[36] == 1, "a fast move seals all that it passes")
	var beside := _covered(16, 16, [Vector2(0.025, 0.0)])
	var outside := Vector2(0.045, 0.0)
	expect(not beside.two_layers_at(outside), "fixture presses beside the dough")
	expect(beside.press(outside, outside) == NOTHING, "pressing beside the dough")
	expect(beside.dollops[0].sealed.count(1) == 0, "seals nothing inside")
	var open := FilledSheet.new(_sheet(16, 16))
	open.add_dollop(Vector2.ZERO)
	expect(_press_around(open, Vector2.ZERO) == NOTHING, "nothing to seal without a cover")
	expect(open.dollops[0].sealed.count(1) == 0, "so the ring stays open")


func _dry_dough_does_not_seal() -> void:
	for dry_layer in 2:
		var filled := _covered(16, 16, [Vector2.ZERO])
		var dry: SheetModel = [filled.lower, filled.cover][dry_layer]
		dry.moisture.fill(SheetModel.BOND_MOISTURE - 0.01)
		expect(_press_around(filled, Vector2.ZERO) == TOO_DRY, "one dry layer does not seal")
		expect(filled.dollops[0].sealed.count(1) == 0, "nothing sealed")
		expect(filled.stamp(Vector2.ZERO).seam_reason == "air", "so the seam opens")
	var limit := _covered(16, 16, [Vector2.ZERO], 0.0008, SheetModel.BOND_MOISTURE + 0.001)
	expect(_press_around(limit, Vector2.ZERO) == SEALED, "just above the limit still seals")
	for layer: SheetModel in [limit.lower, limit.cover]:
		layer.moisture.fill(0.5)
	expect(limit.stamp(Vector2.ZERO).is_sound(), "a sealed place stays sealed on dry dough")
	var partly := _covered(16, 16, [Vector2.ZERO])
	for i in partly.cover.moisture.size():
		if i % 16 >= 8:
			partly.cover.moisture[i] = 0.5
	expect(_press_around(partly, Vector2.ZERO) == TOO_DRY, "half dry says so")
	var ring := partly.dollops[0].sealed
	expect(ring[24] == 1 and ring[0] == 0, "and seals only the moist half")


func _both_layers_dry() -> void:
	var filled := _covered(16, 16, [Vector2.ZERO])
	var alone := _sheet(16, 16)
	alone.dry(300.0, false)
	filled.dry(300.0)
	expect(filled.lower.moisture == alone.moisture, "the lower layer dries as an open sheet")
	expect(filled.cover.moisture == alone.moisture, "and the cover too")
	var piece := filled.stamp(Vector2.ZERO)
	var lower := piece.lower.mean_moisture()
	var cover := piece.cover.mean_moisture()
	piece.dry(60.0)
	expect(piece.lower.mean_moisture() < lower, "a stamped piece goes on drying")
	expect(piece.cover.mean_moisture() < cover, "in both layers")


func _stamp_cuts_the_filling() -> void:
	for pair: Array in [[0.025, "cut"], [0.0201, "cut"], [0.0199, ""]]:
		var filled := _covered(30, 30, [Vector2.ZERO])
		_press_around(filled, Vector2.ZERO)
		var piece := filled.stamp(Vector2(pair[0], 0.0))
		expect(piece.seam_reason == pair[1], "%.4f m off gives '%s'" % pair)
		expect(piece.dollops.size() == 1, "the piece has filling")
		expect(filled.dollops.size() == int(pair[1] == "cut"), "a cut dollop stays on both sides")
	var other := _covered(30, 30, [Vector2(-0.02, 0.0), Vector2(0.02, 0.0)])
	for dollop in other.dollops:
		_press_around(other, dollop.at)
	expect(other.stamp(Vector2(-0.02, 0.0)).is_sound(), "a neighbor 40 mm away is not touched")


func _refused_stamps() -> void:
	var open := FilledSheet.new(_sheet(16, 16))
	open.add_dollop(Vector2.ZERO)
	expect(open.stamp_reason(Vector2.ZERO) == "stamp_uncovered", "one layer is not stamped")
	var filled := _covered(16, 40, [Vector2(0.0, -0.06)])
	var volume := _volume(filled)
	for pair: Array in [
		[Vector2(0.0, 0.05), "stamp_empty"],
		[Vector2(0.011, -0.06), "stamp_off"],
		[Vector2(0.0, -0.071), "stamp_off"],
	]:
		expect(filled.stamp_reason(pair[0]) == pair[1], "%s at %s" % [pair[1], pair[0]])
		expect(filled.stamp(pair[0]) == null, "the stamp does nothing")
	expect(filled.holes.is_empty() and filled.dollops.size() == 1, "the sheet is whole")
	expect(_volume(filled) == volume, "with all its dough")
	expect(filled.stamp_reason(Vector2(0.01, -0.07)) == "", "up to the edge is fine")
	var larger := FilledSheet.new(_sheet(16, 16))
	larger.add_dollop(Vector2.ZERO)
	larger.lay_cover(_sheet(30, 30))
	expect(larger.stamp_reason(Vector2(0.015, 0.0)) == "stamp_off", "the cover alone is one layer")


func _two_pieces_from_one_sheet() -> void:
	var a := Vector2(0.0, -0.031)
	var b := Vector2(0.0, 0.031)
	var filled := _covered(16, 30, [a, b])
	_press_around(filled, a)
	var first := filled.stamp(a)
	expect(first.is_sound(), "the pressed one is sound")
	expect(filled.dollops.size() == 1 and filled.dollops[0].at == b, "the other is still there")
	expect(filled.stamp_reason(Vector2(0.0, 0.02)) == "stamp_hole", "over the hole is refused")
	expect(filled.stamp(Vector2(0.0, 0.02)) == null, "and does nothing")
	_press_around(filled, b)
	var second := filled.stamp(b)
	expect(second.is_sound() and first.is_sound(), "both are sound")
	expect(absf(second.grams() - 4.52) < 0.03, "the second one has its whole weight")
	var kept := second.lower.mean_moisture()
	first.dry(600.0)
	expect(second.lower.mean_moisture() == kept, "they share no dough")
	var touching := _covered(40, 40, [Vector2.ZERO, Vector2(0.06, 0.0)])
	expect(touching.stamp(Vector2.ZERO) != null, "fixture stamps the first piece")
	expect(touching.stamp_reason(Vector2(0.06, 0.0)) == "", "a stamp may touch the hole beside it")
	var mixed := _covered(16, 30, [a, b])
	_press_around(mixed, b)
	expect(mixed.stamp(a).seam_reason == "air", "the ring of one dollop")
	expect(mixed.stamp(b).is_sound(), "says nothing about the other")


func _two_dollops_in_one_piece() -> void:
	var points: Array[Vector2] = [Vector2(-0.0101, 0.0), Vector2(0.0101, 0.0)]
	var filled := _covered(20, 20, points)
	for point in points:
		_press_around(filled, point)
	expect(filled.stamp(Vector2.ZERO).is_sound(), "two dollops side by side share one pocket")
	var half := _covered(20, 20, points)
	_press_around(half, points[0])
	expect(half.stamp(Vector2.ZERO).seam_reason == "air", "both need their ring")


func _patch_keeps_the_cells() -> void:
	var sheet := _sheet(6, 8)
	sheet.wavy = PackedByteArray([1, 1, 1, 1])
	for i in sheet.thickness.size():
		sheet.thickness[i] = 0.001 + i * 1e-6
	var patch := sheet.patch(Vector2i(1, 4), Vector2i(2, 7))
	expect(patch.width_cells == 3 and patch.length_cells == 5, "a patch has the asked cells")
	expect(patch.thickness[0] == sheet.thickness[sheet.index(2, 1)], "from the first one")
	expect(patch.thickness[-1] == sheet.thickness[sheet.index(6, 3)], "to the last one")
	expect(not patch.wavy.has(1) and sheet.wavy.count(1) == 4, "and no wavy side of the sheet")
	var origin := sheet.cut_from + Vector2(sheet.cell_width, 2 * sheet.cell_length)
	expect(patch.cut_from.is_equal_approx(origin), "and starts where its first cell was")


func _area(arrays: Array, up: bool) -> float:
	var total := 0.0
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(0, points.size(), 3):
		# Godot draws clockwise triangles as front faces.
		var face := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]) * 0.5
		if up == (face.y > 0.0):
			total += absf(face.y)
	return total


func _cutout_geometry() -> void:
	var sheet := _sheet(16, 16)
	var whole := SheetVisual.build_mesh_arrays(SagGrid.new(sheet))
	var hole := absf(_polygon_area(DoughCutout.outline()))
	for center: Vector2 in [Vector2.ZERO, Vector2(0.0071, -0.0043)]:
		var cut := DoughCutout.cut(whole, PackedVector2Array([center]))
		for up: bool in [true, false]:
			var gone := _area(whole, up) - _area(cut, up)
			expect(absf(gone - hole) < hole * 0.005, "the hole is gone from each face")
		var inside := 0
		for point: Vector3 in cut[Mesh.ARRAY_VERTEX]:
			if Vector2(point.x, point.z).distance_to(center) < DoughLayers.STAMP_RADIUS * 0.96:
				inside += 1
		expect(inside == 0, "and no point is left in it")
	expect(absf(hole - PI * 0.0009) < PI * 0.0009 * 0.01, "teeth do not change the size")
	# Two holes 2 mm apart: some triangles lie near both, and are clipped by each.
	var wide := SheetVisual.build_mesh_arrays(SagGrid.new(_sheet(32, 16)))
	var pair := PackedVector2Array([Vector2(-0.031, 0.0), Vector2(0.031, 0.0)])
	var both := DoughCutout.cut(wide, pair)
	for up: bool in [true, false]:
		var gone := _area(wide, up) - _area(both, up)
		expect(absf(gone - hole * 2.0) < hole * 0.01, "both holes are gone from each face")
	var left := 0
	for point: Vector3 in both[Mesh.ARRAY_VERTEX]:
		for center in pair:
			if Vector2(point.x, point.z).distance_to(center) < DoughLayers.STAMP_RADIUS * 0.96:
				left += 1
	expect(left == 0, "and no point is left in either")
	var piece := _covered(16, 16, [Vector2.ZERO])
	_press_around(piece, Vector2.ZERO)
	var stamped := piece.stamp(Vector2.ZERO)
	var top := _area(FilledVisual.piece_cover(stamped), true)
	expect(absf(top - hole) < hole * 0.001, "the piece fits its hole")
	var clearest := 1.0
	for color: Color in FilledVisual.piece_cover(stamped)[Mesh.ARRAY_COLOR]:
		clearest = minf(clearest, color.a)
	expect(
		is_equal_approx(clearest, SheetVisual.opacity(0.0008)),
		"the filling shows through the cover of a piece as through the sheet: %.3f" % clearest
	)


func _polygon_area(points: PackedVector2Array) -> float:
	var total := 0.0
	for k in points.size():
		total += points[k - 1].cross(points[k]) * 0.5
	return total


## Highest point of the bulge about 18 mm from the middle of a dollop in the direction `way`.
func _height_toward(filled: FilledSheet, way: Vector2) -> float:
	var highest := 0.0
	var arrays := FilledVisual.bulge_arrays(filled, filled.dollops[0])
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if Vector2(point.x, point.z).distance_to(way * 0.0137) < 0.001:
			highest = maxf(highest, point.y)
	return highest


func _bulge_shows_the_ring() -> void:
	var filled := _covered(16, 16, [Vector2.ZERO])
	var before := _height_toward(filled, Vector2.RIGHT)
	filled.press(Vector2(0.015, 0.0), Vector2(0.015, 0.0))
	var after := _height_toward(filled, Vector2.RIGHT)
	expect(before - after > 0.002, "pressed dough goes flat: %.4f to %.4f" % [before, after])
	expect(absf(after - 0.0016) < 0.0004, "down to the two layers")
	expect(
		is_equal_approx(_height_toward(filled, Vector2.LEFT), before), "the far side is still full"
	)
	var edge := _covered(16, 16, [Vector2(0.029, 0.0)])
	var beside := 0
	for point: Vector3 in FilledVisual.bulge_arrays(edge, edge.dollops[0])[Mesh.ARRAY_VERTEX]:
		beside += int(point.x > 0.0405)
	expect(beside == 0, "a bulge ends with the dough")


func _open_seam_shows() -> void:
	var filled := _covered(30, 16, [Vector2(-0.035, 0.0), Vector2(0.035, 0.0)])
	_press_around(filled, Vector2(-0.035, 0.0))
	_press_around(filled, Vector2(0.035, 0.0), 0.1, 0.9)
	var sound := filled.stamp(Vector2(-0.035, 0.0))
	var open := filled.stamp(Vector2(0.035, 0.0))
	var rim := Vector2.RIGHT * DoughLayers.STAMP_RADIUS
	expect(FilledVisual.seam_open(sound, rim) == 0.0, "a sound edge lies flat")
	expect(FilledVisual.seam_open(open, rim) > 0.8, "the edge stands open where air is")
	expect(FilledVisual.seam_open(open, -rim) == 0.0, "and only there")
	var farthest := {}
	for piece_arrays: Array in [[sound, "sound"], [open, "open"]]:
		farthest[piece_arrays[1]] = 0.0
		for point: Vector3 in FilledVisual.piece_cover(piece_arrays[0])[Mesh.ARRAY_VERTEX]:
			farthest[piece_arrays[1]] = maxf(farthest[piece_arrays[1]], point.x)
	expect(farthest["sound"] - farthest["open"] > 0.001, "the cover draws back from an open edge")
	var cut := _covered(30, 30, [Vector2.ZERO])
	_press_around(cut, Vector2.ZERO)
	var piece := cut.stamp(Vector2(0.025, 0.0))
	expect(FilledVisual.seam_open(piece, -rim) > 0.8, "and where the filling was cut")
	expect(FilledVisual.seam_open(piece, rim) == 0.0, "not across from it")


func _path(label: String) -> String:
	return "user://test_filled_%s.json" % label


func _scene(tree: SceneTree, label: String, forms: Array = PastaBook.FORMS) -> Play:
	var path := _path(label)
	var book := PastaBook.new()
	expect(book.restore(forms), "fixture records the forms")
	expect(ShopSave.new(path).write(true, book, SaleModel.FreeSale.new()), "fixture save")
	var scene := Play.new()
	scene.save_path = path
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	scene._set_view(false, true)
	return scene


func _close(scene: Play, tree: SceneTree) -> void:
	var path := scene.save_path
	scene.queue_free()
	await tree.process_frame
	DirAccess.remove_absolute(path)


func _lay(scene: Play, sheet: SheetModel, at: Vector2) -> SheetMesh:
	var piece: SheetMesh = scene._cutting._add_piece(sheet, Vector3(at.x, 0.0, at.y))
	scene._place_sheet()
	return piece


func _button(scene: Play, at: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = scene._camera.unproject_position(Vector3(at.x, 0.0, at.y))
	return event


func _down(scene: Play, at: Vector2) -> void:
	scene._unhandled_input(_button(scene, at, true))


func _move(scene: Play, at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = scene._camera.unproject_position(Vector3(at.x, 0.0, at.y))
	scene._input(event)
	scene._unhandled_input(event)


func _up(scene: Play, at: Vector2) -> void:
	var event := _button(scene, at, false)
	scene._input(event)
	scene._unhandled_input(event)


func _click(scene: Play, at: Vector2) -> void:
	_down(scene, at)
	_up(scene, at)


func _drag(scene: Play, from: Vector2, to: Vector2) -> void:
	_down(scene, from)
	_move(scene, from.lerp(to, 0.5))
	_move(scene, to)
	_up(scene, to)


func _take(scene: Play, tool: CuttingPlace.Tool) -> void:
	if tool == NO_TOOL:
		scene._put_down_tools()
	else:
		scene._tool_buttons[tool].button_pressed = true


## Press around the dollop at `center` on the bench with the real pointer.
func _ring(scene: Play, center: Vector2, share := 1.0) -> void:
	_take(scene, PRESSING)
	_down(scene, center + Vector2(0.015, 0.0))
	for step in 25:
		_move(scene, center + Vector2.from_angle(TAU * share * step / 24.0) * 0.015)
	_up(scene, center + Vector2.from_angle(TAU * share) * 0.015)


func _says(scene: Play, event: String) -> bool:
	return scene._result.text == FilledCopy.LINES[event]


## A sheet of 8 × `rows` cells with a dollop at each of `points` on the bench, covered.
func _covered_on_bench(scene: Play, rows: int, points: Array[Vector2]) -> SheetMesh:
	var lower := _lay(scene, _sheet(16, rows), LOWER_AT)
	var cover := _lay(scene, _sheet(16, rows), COVER_AT)
	_take(scene, FILLING)
	for point in points:
		_click(scene, point)
	_take(scene, NO_TOOL)
	_drag(scene, COVER_AT, LOWER_AT)
	expect(lower.filled != null and lower.filled.cover == cover.sheet, "fixture covers the sheet")
	return lower


func _opens_with_chapter_two(tree: SceneTree) -> void:
	var book := PastaBook.new()
	expect(not book.ravioli_stamp_open(), "a new book has no stamp")
	book.restore(PastaBook.CHAPTER_ONE + ["farfalle", "lasagne_ricce"])
	expect(not book.ravioli_stamp_open(), "nor has one with a form of chapter 2 missing")
	book.restore(PastaBook.FORMS)
	expect(book.ravioli_stamp_open(), "all of chapter 2 opens it")
	var experiment := Experiment.new()
	tree.root.add_child(experiment)
	expect(not experiment._tool_buttons.has(STAMP), "experiment 1 has no stamp")
	experiment.queue_free()
	await tree.process_frame
	var first := Play.new()
	tree.root.add_child(first)
	first.set_physics_process(false)
	first._book.restore(PastaBook.FORMS)
	first._refresh_sale()
	expect(not first._bench_panel.filling_bar.visible, "the first-play orders have no stamp")
	first.queue_free()
	await tree.process_frame
	var missing := PastaBook.CHAPTER_ONE + ["lasagne_ricce", "reginette"]
	var scene := _scene(tree, "opens", missing)
	var bar: Control = scene._bench_panel.filling_bar
	expect(not bar.visible, "before the last form nothing shows")
	scene._record_form("lasagne_ricce")
	expect(not bar.visible and not scene._result.text.contains("스탬프"), "nor with a known form")
	scene._result.text = "면 한 봉투를 팔았어요."
	scene._record_form("farfalle")
	scene._save_shop()
	scene._refresh_sale()
	expect(bar.visible, "the last form shows the controls")
	expect(
		scene._result.text.ends_with(
			SaleCopy.discovery_line("farfalle") + "\n" + SaleCopy.STAMP_OPEN_LINE
		),
		"and the delivery says so"
	)
	scene._set_view(false, false)
	expect(bar.visible, "the roller view has them too")
	scene._free_sale.extruder_owned = true
	scene._set_view(true, false)
	expect(not bar.visible, "the extruder view does not")
	var loaded := Play.new()
	loaded.save_path = scene.save_path
	tree.root.add_child(loaded)
	loaded.set_physics_process(false)
	expect(loaded._bench_panel.filling_bar.visible, "a loaded save has the controls")
	expect(not loaded._result.text.contains(SaleCopy.STAMP_OPEN_LINE), "without the line")
	loaded.queue_free()
	await _close(scene, tree)


func _one_thing_in_hand(tree: SceneTree) -> void:
	var scene := _scene(tree, "hand")
	var place: CuttingPlace = scene._cutting
	scene._free_sale.extruder_owned = true
	_lay(scene, _sheet(16, 20), LOWER_AT)
	var tools: FillingTools = place.filling._tools
	var models := {FILLING: tools.spoon, PRESSING: tools.finger, STAMP: tools.stamp}
	for tool: CuttingPlace.Tool in models:
		scene._knife_button.button_pressed = true
		_take(scene, tool)
		_move(scene, LOWER_AT)
		expect(scene._tool_in_hand() == tool, "the tool is in hand")
		expect(not scene._knife_button.button_pressed and not place._knife.visible, "not the knife")
		for other: CuttingPlace.Tool in models:
			expect(models[other].visible == (other == tool), "only its own model shows")
		var at: Vector3 = models[tool].global_position
		expect(Vector2(at.x, at.z).distance_to(LOWER_AT) < 1e-4, "at the pointer")
		_move(scene, Vector2(0.5, 0.3))
		expect(not models[tool].visible, "and hides beside the bench")
		var actions := {
			"the roller view": scene._set_view.bind(false, false),
			"the extruder view": scene._set_view.bind(true, false),
			"the next customer": _next_customer.bind(scene),
			"a reset": scene._reset,
		}
		for label: String in actions:
			scene._set_view(false, true)
			if not place.has_pieces():
				_lay(scene, _sheet(16, 20), LOWER_AT)
			_take(scene, tool)
			_move(scene, LOWER_AT)
			expect(scene._tool_in_hand() == tool, "the tool is taken again")
			actions[label].call()
			expect(scene._tool_in_hand() == NO_TOOL, "%s puts it down" % label)
			expect(not models[tool].visible, "and hides it")
		scene._set_view(false, true)
		_lay(scene, _sheet(16, 20), LOWER_AT)
	await _close(scene, tree)


func _next_customer(scene: Play) -> void:
	while scene._free_sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not scene._free_sale.pack(_sheet(5, 42)):
			break
	expect(scene._deliver(), "fixture sells a bag")
	scene._start_next_order()


func _work_by_input(tree: SceneTree) -> void:
	var scene := _scene(tree, "work")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 30), LOWER_AT)
	var cover := _lay(scene, _sheet(16, 30), COVER_AT)
	var first := LOWER_AT + Vector2(0.0, -0.035)
	var second := LOWER_AT + Vector2(0.0, 0.035)
	_take(scene, FILLING)
	_click(scene, first)
	expect(lower.filled != null and _says(scene, "filled"), "a click puts a dollop down")
	_click(scene, second)
	var extra := LOWER_AT
	_click(scene, extra)
	expect(lower.filled.dollops.size() == 3, "each click puts one down")
	_click(scene, extra)
	expect(lower.filled.dollops.size() == 2 and _says(scene, "filling_taken"), "or takes it away")
	_take(scene, NO_TOOL)
	_drag(scene, COVER_AT + Vector2(0.01, 0.03), LOWER_AT + Vector2(-0.01, 0.0))
	expect(lower.filled.cover == cover.sheet and _says(scene, "covered"), "a dropped sheet covers")
	expect(place.pieces.size() == 1 and place.pieces[0] == lower, "the two are one piece")
	expect(lower.filled.cover_at.length() < 1e-6, "with the cover straight over the sheet")
	var visual: FilledVisual = lower._filled_visual
	var full: Mesh = visual._bulges[0].mesh
	_take(scene, PRESSING)
	_down(scene, first + Vector2(0.015, 0.0))
	_move(scene, first + Vector2(0.0, 0.015))
	var sealed: int = lower.filled.dollops[0].sealed.count(1)
	expect(sealed > 0 and visual._drawn[0] == sealed, "the dough goes flat while the finger moves")
	expect(visual._bulges[0].mesh != full, "and is drawn again")
	_up(scene, first + Vector2(0.0, 0.015))
	_ring(scene, first)
	expect(lower.filled.dollops.any(_is_sealed), "a drag around a dollop seals it")
	expect(not place.busy(), "and ends with the release")
	_take(scene, STAMP)
	_click(scene, first)
	expect(place.pieces.size() == 2 and _says(scene, "stamped"), "a click stamps a piece out")
	var ravioli := place.selected
	expect(ravioli.filled is StampedPiece and ravioli.filled.is_sound(), "a sound one")
	var lies := Vector2(ravioli.global_position.x, ravioli.global_position.z)
	expect(lies.distance_to(first) < 2e-4, "where it was stamped")
	expect(scene._selection.text.contains("4.5 g"), "its weight is shown")
	expect(scene._selection.text.contains(FilledCopy.SEAMS[""]), "and that it is sound")
	_click(scene, second)
	expect(_says(scene, "stamped_air"), "an unpressed one names the air")
	expect(not ravioli.filled.seam_reason == "air", "the first one stays sound")
	var open := place.selected
	expect(scene._selection.text.contains(FilledCopy.SEAMS["air"]), "the panel does too")
	expect(open.find_child("OpenSeam", true, false) != null, "and the seam is drawn open")
	expect(ravioli.find_child("OpenSeam", true, false) == null, "not on the sound one")
	_ring(scene, second)
	expect(open.filled.seam_reason == "air", "pressing it afterwards repairs nothing")
	_take(scene, STAMP)
	_click(scene, first + Vector2(0.0, 0.01))
	expect(_says(scene, "stamp_hole") and place.pieces.size() == 3, "no stamp over a hole")
	_take(scene, NO_TOOL)
	_click(scene, first)
	expect(place.selected == ravioli, "a click takes the piece in the hole")
	expect(scene._outline.visible, "and it is outlined")
	expect(is_equal_approx(scene._outline.scale.x, 0.064), "at the size of the stamp")
	_click(scene, LOWER_AT)
	expect(place.selected == lower, "and beside the holes the sheet")
	await _close(scene, tree)


func _is_sealed(dollop: DoughLayers.Dollop) -> bool:
	return dollop.sealed.count(1) == DoughLayers.RING_PLACES


func _refusals_say_why(tree: SceneTree) -> void:
	var scene := _scene(tree, "refusals")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 30), LOWER_AT)
	_take(scene, FILLING)
	_click(scene, LOWER_AT + Vector2(0.034, 0.0))
	expect(_says(scene, "filling_edge") and lower.filled == null, "over the edge")
	_click(scene, LOWER_AT + Vector2(0.0, 0.2))
	expect(_says(scene, "filling_miss"), "beside the dough")
	_click(scene, LOWER_AT)
	_click(scene, LOWER_AT + Vector2(0.015, 0.0))
	expect(_says(scene, "filling_overlap") and lower.filled.dollops.size() == 1, "overlapping")
	_take(scene, PRESSING)
	_click(scene, LOWER_AT + Vector2(0.015, 0.0))
	expect(_says(scene, "press_uncovered"), "pressing without a cover")
	_take(scene, STAMP)
	_click(scene, LOWER_AT)
	expect(_says(scene, "stamp_uncovered") and place.pieces.size() == 1, "stamping without one")
	_take(scene, NO_TOOL)
	for pair: Array in [
		[_sheet(16, 22), "cover_small"],
		[_sheet(16, 30, 0.0006), "cover_thickness"],
	]:
		var cover := _lay(scene, pair[0], COVER_AT)
		_drag(scene, COVER_AT, LOWER_AT)
		expect(_says(scene, pair[1]), "a refused cover says why")
		expect(place.pieces.has(cover) and lower.filled.cover == null, "and is not laid")
		expect(cover.position.is_equal_approx(Vector3(COVER_AT.x, 0.0, COVER_AT.y)), "it goes back")
		expect(lower.filled.dollops.size() == 1, "the filling stays")
		_drag(scene, COVER_AT, Vector2(-0.6, 0.3))
	var dry := _lay(scene, _sheet(16, 30), COVER_AT)
	_drag(scene, COVER_AT, LOWER_AT)
	dry = lower
	dry.filled.cover.moisture.fill(0.6)
	_ring(scene, LOWER_AT)
	expect(_says(scene, "press_dry"), "dry dough says so")
	expect(lower.filled.dollops[0].sealed.count(1) == 0, "and does not seal")
	_take(scene, STAMP)
	_click(scene, LOWER_AT + Vector2(0.02, 0.0))
	expect(_says(scene, "stamp_off") and place.pieces.size() == 1, "a stamp over the edge")
	_click(scene, LOWER_AT + Vector2(0.0, 0.044))
	expect(_says(scene, "stamp_empty") and place.pieces.size() == 1, "a stamp without filling")
	_click(scene, LOWER_AT + Vector2(0.0, 0.025))
	expect(_says(scene, "stamped_cut") and place.pieces.size() == 2, "a stamp through the filling")
	await _close(scene, tree)


## What must not change when something is refused.
func _state(place: CuttingPlace) -> Array:
	var state := []
	for piece in place.pieces:
		var layers := piece.filled
		state.append([piece, piece.position, piece.sheet.thickness, piece.sheet.pinched, layers])
		if layers != null:
			state.append([layers.dollops.size(), layers.cover])
	return state


func _filled_things_are_refused(tree: SceneTree) -> void:
	var scene := _scene(tree, "refused")
	var place: CuttingPlace = scene._cutting
	var sale: SaleModel.FreeSale = scene._free_sale
	var sides := Vector2(0.06, 0.0)
	for stage: String in ["filling on it", "a cover", "a stamped piece"]:
		scene._reset()
		scene._set_view(false, true)
		var target: SheetMesh
		if stage == "filling on it":
			target = _lay(scene, _sheet(16, 20), LOWER_AT)
			_take(scene, FILLING)
			_click(scene, LOWER_AT)
		else:
			target = _covered_on_bench(scene, 20, [LOWER_AT])
		if stage == "a stamped piece":
			_take(scene, STAMP)
			_click(scene, LOWER_AT)
			target = place.selected
			# Throw the sheet away, so that only the piece is there to be tried.
			_take(scene, NO_TOOL)
			_drag(scene, LOWER_AT + Vector2(0.036, 0.036), Vector2(0.6, 0.3))
			expect(place.pieces.size() == 1, "fixture leaves the piece alone")
		scene._put_down_tools()
		var before := _state(place)
		var tools: Array[Button] = [
			scene._knife_button, scene._wheel_button, scene._cutter_bar.tool_button
		]
		for button in tools:
			for line: Array in [[sides, -sides], [Vector2(0.0, 0.07), Vector2(0.0, -0.07)]]:
				if button == tools[2] and line[0] == sides:
					continue
				scene._result.text = ""
				button.button_pressed = true
				_drag(scene, LOWER_AT + line[0], LOWER_AT + line[1])
				expect(_state(place) == before, "%s: no cut with %s" % [stage, button.text])
				expect(_says(scene, "no_cut"), "and a reason")
		scene._put_down_tools()
		_down(scene, LOWER_AT)
		for frame in 45:
			scene._frame()
		_up(scene, LOWER_AT)
		expect(_state(place) == before and _says(scene, "no_pinch"), "%s: no pinch" % stage)
		place.selected = target
		scene._refresh_sale()
		expect(not scene._pack_button.disabled, "the pack button answers")
		expect(not scene._pack_selected() and _says(scene, "no_pack"), "%s: no packing" % stage)
		expect(scene._pack_matching() == 0, "nor in a batch")
		place.selected = null
		expect(scene._batch_pack_candidates().is_empty(), "also with nothing selected")
		var rig: ExtruderRig = scene._extruder_rig
		var named := BatchPack.candidates(SaleModel.FreeSale.new(), place, rig, "속면")
		expect(named.is_empty(), "%s: nor in a named bag" % stage)
		if stage != "a stamped piece":
			var reorder := _reorder_of(target.sheet)
			expect(BatchPack.candidates(reorder, place, rig, "").is_empty(), "nor for a reorder")
		expect(
			not BatchPack.pack_item(
				scene, scene._pack_flights, sale, place, scene._extruder_rig, target, "", 0
			),
			"nor one by one"
		)
		expect(_state(place) == before and sale.packed_grams == 0.0, "nothing changed")
	await _close(scene, tree)


## A sale that waits for the reorder of a product made of pieces as `sheet`.
func _reorder_of(sheet: SheetModel) -> SaleModel.FreeSale:
	var sale := SaleModel.FreeSale.new()
	var ok := true
	while ok and sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		ok = sale.pack(sheet, "속면")
	ok = ok and sale.deliver("속면") and sale.next_customer()
	while ok and sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		ok = sale.pack(_sheet(5, 42))
	ok = ok and sale.deliver() and sale.next_customer()
	expect(ok and sale.is_reorder() and sale.pack_reason(sheet) == "", "fixture reorders the sheet")
	return sale


func _whole_sheet_stays_out_of_the_rollers(tree: SceneTree) -> void:
	var scene := _scene(tree, "rollers")
	var sheet := _sheet(16, 20)
	scene._roller = RollerModel.new(sheet)
	scene._roller.loaded = false
	scene._sheet_mesh.set_sheet(sheet)
	scene._lay_flat(scene._sheet_mesh)
	expect(scene._lay_out(), "fixture lays the sheet out")
	Actions.settle(scene)
	var piece: SheetMesh = scene._cutting.pieces[0]
	expect(not scene._feed_again_button.disabled, "a plain sheet can go back")
	var at := Vector2(piece.position.x, piece.position.z)
	_take(scene, FILLING)
	_click(scene, at)
	scene._frame()
	expect(piece.filled != null, "fixture puts filling on it")
	expect(not scene._feed_again_button.disabled, "the button answers")
	scene._result.text = ""
	scene._feed_again()
	expect(_says(scene, "no_roll"), "with the reason")
	expect(scene._cutting.pieces.has(piece) and scene._is_laid_out(), "and the sheet stays")
	_click(scene, at)
	expect(piece.filled == null, "without its filling it is a plain sheet")
	scene._feed_again()
	expect(not scene._is_laid_out(), "which goes back")
	await _close(scene, tree)


func _work_stays_and_clears(tree: SceneTree) -> void:
	var scene := _scene(tree, "stays")
	var place: CuttingPlace = scene._cutting
	var points: Array[Vector2] = [LOWER_AT + Vector2(0.0, -0.035), LOWER_AT + Vector2(0.0, 0.035)]
	var lower := _covered_on_bench(scene, 30, points)
	_ring(scene, points[0])
	_take(scene, STAMP)
	_click(scene, points[0])
	_ring(scene, points[1], 0.5)
	var ring: PackedByteArray = lower.filled.dollops[0].sealed.duplicate()
	var before := _state(place)
	_next_customer(scene)
	expect(_state(place) == before, "the next customer leaves the work alone")
	expect(lower.filled.dollops[0].sealed == ring and ring.has(1), "with its pressed ring")
	var moist: float = lower.filled.cover.mean_moisture()
	var piece_moist: float = place.pieces[1].filled.cover.mean_moisture()
	scene._advance_free_drying(60.0)
	expect(lower.filled.cover.mean_moisture() < moist, "the cover dries in free sale")
	expect(place.pieces[1].filled.cover.mean_moisture() < piece_moist, "and the piece too")
	var file := FileAccess.get_file_as_string(scene.save_path)
	expect(not file.contains("filled") and not file.contains("ravioli"), "nothing new is saved")
	expect(ShopSave.SCHEMA_VERSION == 5, "in the same version")
	scene._reset()
	expect(not place.has_pieces() and not place.busy(), "a reset clears it")
	await _close(scene, tree)


func _no_stuck_press(tree: SceneTree) -> void:
	var scene := _scene(tree, "stuck")
	var place: CuttingPlace = scene._cutting
	var lower := _covered_on_bench(scene, 20, [LOWER_AT])
	var dollop: DoughLayers.Dollop = lower.filled.dollops[0]
	_take(scene, PRESSING)
	_down(scene, LOWER_AT + Vector2(0.015, 0.0))
	expect(place.busy(), "the finger is down")
	scene._set_view(false, false)
	expect(scene._wants_cutting_view() and place.busy(), "the view waits for the finger")
	place.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	expect(not place.busy(), "a lost focus lifts it")
	var sealed := dollop.sealed.count(1)
	_move(scene, LOWER_AT + Vector2(-0.015, 0.0))
	expect(dollop.sealed.count(1) == sealed, "and a later move seals nothing")
	_down(scene, LOWER_AT + Vector2(-0.015, 0.0))
	expect(dollop.sealed.count(1) > sealed, "the next press works")
	scene._open_book()
	expect(not place.busy(), "the book lifts the finger too")
	scene._book_panel.hide()
	scene._set_view(false, false)
	expect(not scene._wants_cutting_view(), "then the view changes")
	scene._set_view(false, true)
	_take(scene, PRESSING)
	_down(scene, LOWER_AT + Vector2(0.0, 0.015))
	scene._reset()
	expect(not place.busy() and scene._tool_in_hand() == NO_TOOL, "a reset during a press")
	await _close(scene, tree)


func _thrown_away(tree: SceneTree) -> void:
	var scene := _scene(tree, "thrown")
	var place: CuttingPlace = scene._cutting
	var lower := _covered_on_bench(scene, 20, [LOWER_AT])
	_take(scene, STAMP)
	_click(scene, LOWER_AT)
	var ravioli := place.selected
	_take(scene, NO_TOOL)
	_drag(scene, LOWER_AT, LOWER_AT + Vector2(0.03, 0.03))
	expect(place.pieces.has(ravioli), "let go of on the bench, the piece goes back")
	expect(_says(scene, "stamped_air"), "without a word about covering")
	_drag(scene, LOWER_AT + Vector2(0.036, 0.036), Vector2(0.6, 0.3))
	expect(not place.pieces.has(lower) and place.pieces.has(ravioli), "the leftover goes")
	_drag(scene, LOWER_AT, Vector2(0.6, 0.3))
	expect(not place.has_pieces(), "and the piece")
	for frame in 30:
		scene._frame()
	await tree.process_frame
	expect(not is_instance_valid(lower) and not is_instance_valid(ravioli), "for good")
	await _close(scene, tree)
