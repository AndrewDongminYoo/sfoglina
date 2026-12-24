extends "res://tests/test_filled.gd"

## Filled pasta from the filling to the sale: cutting covered sheets, the three ways to make a
## piece from a rolled lump through real input, the bag, and the guidance. It uses the fixtures
## of the filled suite.

const FilledGuide := preload("res://presentation/filled_guide.gd")

## A sheet from the rollers, which takes long to make.
var _rolled_sheet: SheetModel = null


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_grid_cut_joins_the_edges()
	_cut_with_the_cover_off_the_grid()
	_cut_through_the_filling()
	_dry_cut()
	_cut_beside_a_hole()
	_cut_before_the_cover()
	_forms_go_by_shape()
	_bag_rules()
	_patch_keeps_the_cells()
	await _cover_then_cut(tree)
	await _cut_then_cover(tree)
	await _stamp_without_pressing(tree)
	await _wheels_cut_both_layers(tree)
	await _guide_follows_the_work(tree)
	await _cut_uncovered_keeps_copy(tree)
	_filled_quality_and_hole_wall_guards()
	await _guide_fits(tree)


## Cut `filled` and return the part on the side of the line that holds the origin of `keep`.
func _cut(filled: FilledSheet, across: bool, line: float, last: bool) -> FilledSheet:
	var parts := filled.cut(across, line)
	expect(parts.size() == 2, "the line cuts both layers")
	return parts[int(last)].filled


## A 5 cm square around the middle of a covered sheet.
func _square(filled: FilledSheet) -> FilledSheet:
	filled = _cut(filled, true, -0.025, true)
	# The part starts at the line, so its middle has moved.
	filled = _cut(filled, true, filled.dollops[0].at.y + 0.025, false)
	filled = _cut(filled, false, filled.dollops[0].at.x - 0.025, true)
	return _cut(filled, false, filled.dollops[0].at.x + 0.025, false)


func _grid_cut_joins_the_edges() -> void:
	var piece := _square(_covered(16, 20, [Vector2.ZERO]))
	expect(piece.open_seam() == "", "four cuts join all four edges: %s" % piece.open_seam())
	expect(piece.has_air() and piece.pack_reason() == "", "with air inside it can be packed")
	expect(absf(piece.grams() - 4.0) < 0.05, "5 × 5 cm weighs about 4 g: %.2f" % piece.grams())
	expect(piece.form() == "ravioli_quadrati", "and is a square one")
	var strip := _cut(_covered(16, 20, [Vector2.ZERO]), true, -0.025, true)
	strip = _cut(strip, true, strip.dollops[0].at.y + 0.025, false)
	expect(strip.pack_reason() == "pack_open", "the sides that no tool cut are open")
	_press_around(strip, strip.dollops[0].at)
	expect(strip.pack_reason() == "", "until the finger joins them")


## The columns of a cover need not lie over those of the sheet.
func _cut_with_the_cover_off_the_grid() -> void:
	var filled := FilledSheet.new(_sheet(16, 20))
	filled.add_dollop(Vector2.ZERO)
	expect(filled.lay_cover(_sheet(17, 22)), "fixture lays a wider cover")
	var before := _volume(filled)
	var parts := filled.cut(false, 0.025)
	var after := 0.0
	for part in parts:
		after += _volume(part.filled)
		var low := part.middle.x - part.sheet.width() * 0.5
		var high := part.middle.x + part.sheet.width() * 0.5
		var cover_at := part.middle.x + part.filled.cover_at.x
		var cover_low := cover_at - part.filled.cover.width() * 0.5
		var cover_high := cover_at + part.filled.cover.width() * 0.5
		var on_line := absf(high - 0.025) if part == parts[0] else absf(low - 0.025)
		var cover_line := absf(cover_high - 0.025) if part == parts[0] else absf(cover_low - 0.025)
		expect(on_line < 1e-6 and cover_line < 1e-6, "both layers end at the line")
	expect(absf(after - before) < before * 1e-4, "and no dough is lost")
	expect(filled.dollops[0].edges.count(1) == 0, "the sheet itself did not change")
	expect(filled.cut(false, 0.2).is_empty(), "a line beside the dough cuts nothing")
	var beside := filled.cut(false, -0.0399)
	for part in beside:
		expect(part.filled == null or part.filled.cover != null, "no part holds filling uncovered")


func _cut_through_the_filling() -> void:
	var parts := _covered(16, 20, [Vector2.ZERO]).cut(true, 0.004)
	for part in parts:
		expect(part.filled.pack_reason() == "pack_cut", "both sides of a cut dollop are spoiled")
		_press_around(part.filled, part.filled.dollops[0].at)
		expect(part.filled.open_seam() == "cut", "and pressing repairs neither")
	var touching := _covered(16, 20, [Vector2.ZERO]).cut(true, 0.01)
	expect(touching[0].filled.dollops.size() == 1, "a line beside the dollop")
	expect(touching[1].filled.pack_reason() == "pack_empty", "leaves two layers without filling")


func _dry_cut() -> void:
	var piece := _square(_covered(16, 20, [Vector2.ZERO], 0.0008, 0.6))
	expect(piece.pack_reason() == "pack_dry", "dry dough does not join when it is cut")
	expect(_press_around(piece, piece.dollops[0].at) == TOO_DRY, "nor when it is pressed")
	var pressed := _covered(16, 20, [Vector2.ZERO])
	_press_around(pressed, Vector2.ZERO)
	for layer: SheetModel in [pressed.lower, pressed.cover]:
		layer.moisture.fill(0.5)
	expect(_square(pressed).pack_reason() == "", "what was pressed before stays joined")


func _cut_beside_a_hole() -> void:
	var filled := _covered(16, 30, [Vector2(0.0, -0.035), Vector2(0.0, 0.035)])
	filled.stamp(Vector2(0.0, -0.035))
	var clear := filled.cut(true, 0.0)
	expect(clear[0].filled.holes.size() == 1, "the hole stays on its side")
	expect(clear[1].filled.holes.is_empty(), "and not on the other")
	expect(clear[0].filled.pack_reason() != "", "the part with the hole is no piece")
	var near := filled.cut(true, -0.01)
	expect(near[1].filled.pack_reason() == "pack_hole", "a line through it leaves a notch")


## Filling on an uncovered sheet can be cut into pieces too, and each is covered later.
func _cut_before_the_cover() -> void:
	var sheet := FilledSheet.new(_sheet(16, 20))
	sheet.add_dollop(Vector2(0.0, -0.025))
	var parts := sheet.cut(true, 0.0)
	expect(parts[0].filled.dollops.size() == 1, "the filling stays on its side")
	expect(parts[1].filled == null, "and the other side is a plain sheet")
	expect(parts[0].filled.pack_reason() == "pack_uncovered", "it still needs a cover")
	expect(parts[0].filled.lay_cover(parts[1].sheet), "for which the other half fits")
	expect(parts[0].filled.pack_reason() == "pack_open", "no tool cut its edge")
	_press_around(parts[0].filled, parts[0].filled.dollops[0].at)
	expect(parts[0].filled.pack_reason() == "", "so the finger joins it")


func _forms_go_by_shape() -> void:
	for pair: Array in [
		[6, 6, "ravioli_quadrati"],
		[12, 8, "ravioli_quadrati"],
		[5, 8, ""],
		[13, 12, ""],
	]:
		var piece := _covered(pair[0], pair[1], [Vector2.ZERO])
		expect(piece.form() == pair[2], "%d × %d cells is '%s'" % pair)
	expect(
		_covered(16, 16, [Vector2.ZERO]).stamp(Vector2.ZERO).form() == "ravioli_tondi",
		"a stamped one is round"
	)
	expect(_covered(20, 20, [Vector2.ZERO]).pack_reason() == "pack_open", "10 cm is a piece")
	expect(_covered(20, 21, [Vector2.ZERO]).pack_reason() == "pack_uncut", "more is a sheet")
	var wide := FilledSheet.new(_sheet(10, 10))
	wide.add_dollop(Vector2.ZERO)
	expect(wide.lay_cover(_sheet(16, 30)), "fixture lays a large cover on a small piece")
	_press_around(wide, Vector2.ZERO)
	expect(wide.pack_reason() == "pack_uncut", "a large cover has to be cut too")
	expect(wide.form() == "", "and has no form before that")


func _bag_rules() -> void:
	var piece := _covered(16, 16, [Vector2.ZERO]).stamp(Vector2.ZERO)
	var square := _square(_covered(16, 20, [Vector2.ZERO]))
	var plain := _sheet(5, 42)
	var bundle := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.2, 4.1)
	var sale := SaleModel.FreeSale.new()
	expect(sale.pack_filled_reason(piece, "속면") == "pack_named", "it takes no name yet")
	expect(not sale.pack_filled(piece, "속면") and sale.packed_grams == 0.0, "so none is packed")
	expect(sale.pack_filled(piece) and sale.pack_filled(square), "both forms share a bag")
	expect(absf(sale.packed_grams - piece.grams() - square.grams()) < 1e-6, "by dough weight")
	expect(sale.pack_reason(plain) == "filled_bag" and not sale.pack(plain), "no other pasta")
	expect(sale.pack_bundle_reason(bundle) == "filled_bag", "and no bundle")
	expect(not sale.pack_bundle(bundle) and not sale.can_name_bag(), "joins them")
	for count in 3:
		expect(sale.pack_filled(piece), "fixture fills the bag")
	expect(not sale.can_deliver("속면") and sale.can_deliver(), "sold only without a name")
	expect(sale.deliver() and sale.recognized_shape == "", "with no form recognized yet")
	expect(sale.last_sale_price == roundi(sale.packed_grams * 25.0), "at the usual price")
	expect(sale.next_customer() and not sale.packed_filled, "the next bag is empty")
	for thing: Variant in [plain, bundle]:
		var other := SaleModel.FreeSale.new()
		var packed := other.pack(thing) if thing is SheetModel else other.pack_bundle(thing)
		expect(packed, "fixture packs other pasta")
		expect(other.pack_filled_reason(piece) == "pack_mixed", "it does not go beside that")
		expect(not other.pack_filled(piece), "and is not packed")
	expect(_reorder_of(_sheet(16, 20)).pack_filled_reason(piece) == "pack_reorder", "no reorder")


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


## A hand-made lump, kneaded and rolled to setting 7 and laid out: a sheet with round ends.
func _rolled(tree: SceneTree, label: String) -> Play:
	var scene := _scene(tree, label)
	if _rolled_sheet == null:
		_roll_out(scene)
		_rolled_sheet = _copy(scene._cutting.pieces[0].sheet)
	else:
		_lay(scene, _copy(_rolled_sheet), LOWER_AT)
	return scene


func _copy(sheet: SheetModel) -> SheetModel:
	return sheet.patch(Vector2i(0, sheet.width_cells), Vector2i(0, sheet.length_cells))


func _roll_out(scene: Play) -> void:
	scene._set_view(false, false)
	expect(Actions.finish_pass(scene) and scene._letter_fold(), "fixture kneads the lump")
	expect(
		Actions.feed_again(scene) and Actions.finish_pass(scene) and scene._letter_fold(),
		"fixture kneads it smooth"
	)
	for dial in 8:
		expect(Actions.feed_again(scene), "fixture feeds the sheet")
		scene._roller.turn_dial(dial - scene._roller.dial)
		expect(Actions.finish_pass(scene), "fixture rolls it")
	expect(scene._lay_out(), "fixture lays it out")
	Actions.settle(scene)


func _at(piece: SheetMesh) -> Vector2:
	return Vector2(piece.global_position.x, piece.global_position.z)


## Draw the cutter over the piece at `at` across the sheet, or along it.
func _stroke(scene: Play, button: Button, at: Vector2, across: bool, reach: float) -> void:
	scene._put_down_tools()
	button.button_pressed = true
	var way := Vector2(reach, 0.0) if across else Vector2(0.0, reach)
	Actions.cut_line(scene, at - way, at + way)
	scene._put_down_tools()


func _sell(scene: Play, count: int, label: String) -> void:
	var sale: SaleModel.FreeSale = scene._free_sale
	expect(scene._pack_matching() >= count, "%s: the pieces go into the bag" % label)
	expect(sale.packed_filled and sale.packed_grams >= 4.0 * count - 0.6, "as filled pasta")
	# One rolled lump gives less than a bag, so the test adds pieces of the model.
	while sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not sale.pack_filled(_covered(16, 16, [Vector2.ZERO]).stamp(Vector2.ZERO)):
			break
	scene._refresh_sale()
	var revenue := sale.revenue
	expect(scene._deliver() and sale.revenue > revenue, "%s: and are sold" % label)
	expect(
		scene._book.recorded_forms().size() == PastaBook.FORMS.size(),
		"the book records nothing new"
	)


func _cover_then_cut(tree: SceneTree) -> void:
	var scene := _rolled(tree, "cover_cut")
	var place: CuttingPlace = scene._cutting
	var whole := _at(place.pieces[0])
	_stroke(scene, scene._knife_button, whole, true, 0.07)
	expect(place.pieces.size() == 2, "fixture cuts the sheet in two")
	var lower := place.pieces[0]
	var middle := _at(lower)
	_take(scene, FILLING)
	for step: float in [-0.028, 0.028]:
		_click(scene, middle + Vector2(0.0, step))
	_take(scene, NO_TOOL)
	_drag(scene, _at(place.pieces[1]), middle)
	expect(_says(scene, "covered"), "one half covers the other: %s" % scene._result.text)
	for z: float in [-0.056, 0.0, 0.056]:
		_stroke(scene, scene._knife_button, middle + Vector2(0.0, z), true, 0.07)
		expect(_says(scene, "cut"), "the knife cuts both layers: %s" % scene._result.text)
	for x: float in [-0.025, 0.025]:
		_stroke(scene, scene._wheel_button, middle + Vector2(x, 0.0), false, 0.12)
	var good := place.pieces.filter(
		func(piece: SheetMesh) -> bool: return piece.filled != null and piece.filled.form() != ""
	)
	expect(good.size() == 2, "two square pieces: %d" % good.size())
	for piece: SheetMesh in good:
		expect(piece.filled.pack_reason() == "", "finished with no press")
		expect(piece.filled.lower.wavy.count(1) == 2, "with the wavy sides of the wheel")
		expect(piece.filled.cover.wavy == piece.filled.lower.wavy, "in both layers")
	place.selected = good[0]
	scene._refresh_sale()
	expect(scene._selection.text.contains("네모난 라비올리"), "the panel names it")
	_sell(scene, 2, "cover, then cut")
	await _close(scene, tree)


func _cut_then_cover(tree: SceneTree) -> void:
	var scene := _rolled(tree, "cut_cover")
	var place: CuttingPlace = scene._cutting
	var middle := _at(place.pieces[0])
	for z: float in [-0.052, 0.001, 0.053]:
		_stroke(scene, scene._knife_button, middle + Vector2(0.0, z), true, 0.07)
	for x: float in [-0.025, 0.025]:
		_stroke(scene, scene._knife_button, middle + Vector2(x, 0.0), false, 0.25)
	var squares: Array[SheetMesh] = []
	for piece in place.pieces:
		var size := Vector2(piece.sheet.width(), piece.sheet.length())
		if size.x > 0.045 and size.x < 0.055 and size.y > 0.045 and size.y < 0.06:
			squares.append(piece)
	expect(squares.size() == 2, "fixture cuts squares edge to edge: %d" % squares.size())
	var lower := squares[0]
	var at := _at(lower)
	_take(scene, FILLING)
	_click(scene, at)
	_take(scene, NO_TOOL)
	_drag(scene, _at(squares[1]), at)
	expect(_says(scene, "covered"), "its neighbor covers it: %s" % scene._result.text)
	expect(lower.filled.pack_reason() == "pack_open", "the edge is not joined yet")
	expect(scene._guide.text == FilledGuide.PRESS, "and the guide says to press")
	expect(not scene._pack_selected() and _says(scene, "pack_open"), "it is not packed")
	_ring(scene, at)
	scene._put_down_tools()
	expect(lower.filled.pack_reason() == "", "pressing around the filling joins it")
	expect(lower.filled.form() == "ravioli_quadrati", "a square one")
	place.selected = lower
	scene._refresh_sale()
	_sell(scene, 1, "cut, then cover")
	await _close(scene, tree)


func _stamp_without_pressing(tree: SceneTree) -> void:
	var scene := _rolled(tree, "stamp")
	var place: CuttingPlace = scene._cutting
	_stroke(scene, scene._knife_button, _at(place.pieces[0]), true, 0.07)
	var at := _at(place.pieces[0])
	_take(scene, FILLING)
	_click(scene, at)
	_take(scene, NO_TOOL)
	_drag(scene, _at(place.pieces[1]), at)
	_take(scene, STAMP)
	_click(scene, at)
	expect(_says(scene, "stamped"), "a sound piece with no press: %s" % scene._result.text)
	expect(scene._selection.text.contains("통통함"), "the panel says that air is left")
	scene._put_down_tools()
	expect(
		scene._pack_selected() and _says(scene, "packed"),
		"the pack button takes it: %s" % scene._result.text
	)
	expect(scene._free_sale.packed_filled, "into a bag of filled pasta")
	_lay(scene, _sheet(16, 16), COVER_AT)
	_take(scene, FILLING)
	_click(scene, COVER_AT)
	scene._put_down_tools()
	place.selected = place.pieces[-1]
	expect(not scene._pack_selected() and _says(scene, "pack_uncovered"), "not an open one")
	var plain := _lay(scene, _sheet(5, 42), Vector2(0.12, 0.3))
	place.selected = plain
	expect(not scene._pack_selected(), "nor another kind of pasta")
	expect(scene._result.text == SaleCopy.REASONS["filled_bag"], "and the reason is given")
	scene._product_name.text = "속면"
	scene._product_name_changed("속면")
	expect(scene._result.text == SaleCopy.REASONS["filled_name"], "a name is refused with a reason")
	scene._product_name.text = ""
	scene._product_name_changed("")
	expect(scene._result.text == "", "which goes with the name")
	await _close(scene, tree)


func _wheels_cut_both_layers(tree: SceneTree) -> void:
	var scene := _scene(tree, "wheels")
	var place: CuttingPlace = scene._cutting
	place.wheel_spacing = 8
	_covered_on_bench(scene, 12, [LOWER_AT])
	scene._cutter_bar.tool_button.button_pressed = true
	Actions.cut_line(scene, LOWER_AT + Vector2(0.02, -0.05), LOWER_AT + Vector2(0.02, 0.05))
	expect(place.pieces.size() > 2, "the wheels cut: %d" % place.pieces.size())
	var held := place.pieces.filter(
		func(piece: SheetMesh) -> bool: return not piece.filled.dollops.is_empty()
	)
	expect(held.size() == 1, "one part holds the filling")
	expect(held[0].filled.open_seam() == "open", "its ends were not cut")
	expect(absf(held[0].sheet.width() - 0.04) < 1e-4, "as wide as the spacing")
	expect(held[0].filled.cover != null, "and has both layers")
	# With filling on one side only, the wheels beside it still cut the plain dough.
	var counts: Array[int] = []
	for x: float in [0.0, 0.035, -0.035]:
		scene._reset()
		scene._set_view(false, true)
		place.wheel_spacing = 4
		_lay(scene, _sheet(20, 12), LOWER_AT)
		if x != 0.0:
			_take(scene, FILLING)
			_click(scene, LOWER_AT + Vector2(x, 0.0))
			expect(place.pieces[0].filled != null, "fixture puts filling on one side")
		scene._put_down_tools()
		scene._cutter_bar.tool_button.button_pressed = true
		Actions.cut_line(scene, LOWER_AT - Vector2(0.0, 0.05), LOWER_AT + Vector2(0.0, 0.05))
		counts.append(place.pieces.size())
	expect(
		counts.min() == counts.max() and counts[0] > 3, "as many cuts as without it: %s" % [counts]
	)
	await _close(scene, tree)


func _guide_follows_the_work(tree: SceneTree) -> void:
	var scene := _scene(tree, "guide")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 30), LOWER_AT)
	expect(not scene._guide.visible, "with no work on filling there is no line")
	_take(scene, FILLING)
	scene._place_sheet()
	expect(scene._guide.visible and scene._guide.text == FilledGuide.START, "a tool starts it")
	_click(scene, LOWER_AT + Vector2(0.0, -0.035))
	_click(scene, LOWER_AT + Vector2(0.0, 0.035))
	scene._place_sheet()
	expect(scene._guide.text == FilledGuide.NO_COVER, "filling with no other sheet")
	var strip := _lay(scene, _sheet(2, 30), COVER_AT)
	expect(scene._guide.text == FilledGuide.NO_COVER, "too narrow strip does not count as cover")
	place.pieces.erase(strip)
	strip.queue_free()
	_lay(scene, _sheet(16, 30), COVER_AT)
	expect(scene._guide.text == FilledGuide.COVER, "filling with one")
	_take(scene, NO_TOOL)
	_drag(scene, COVER_AT, LOWER_AT)
	scene._place_sheet()
	expect(scene._guide.text == FilledGuide.DIVIDE, "a covered sheet: cut or stamp")
	_take(scene, STAMP)
	_click(scene, LOWER_AT + Vector2(0.0, -0.035))
	scene._place_sheet()
	expect(scene._guide.text == FilledGuide.PACK, "a finished piece: pack it")
	expect(place.pieces.has(lower), "with the rest still there")
	scene._put_down_tools()
	expect(scene._pack_selected(), "fixture packs it")
	expect(scene._guide.text == FilledGuide.DIVIDE, "then on with the rest")
	while scene._free_sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not scene._free_sale.pack_filled(_covered(16, 16, [Vector2.ZERO]).stamp(Vector2.ZERO)):
			break
	scene._refresh_sale()
	expect(scene._guide.text == FilledGuide.DELIVER, "a full bag: hand it over")
	scene._product_name.text = "속면"
	scene._refresh_sale()
	expect(scene._guide.text == FilledCopy.LINES["pack_named"], "named full bag warns")
	scene._product_name.text = ""
	scene._refresh_sale()
	expect(scene._deliver() and not scene._guide.visible, "and nothing after the sale")
	await _close(scene, tree)


func _filled_quality_and_hole_wall_guards() -> void:
	var sale := SaleModel.FreeSale.new()
	var unmixed := _covered(16, 16, [Vector2.ZERO])
	unmixed.cover.kneading.fill(0.5)
	var piece := unmixed.stamp(Vector2.ZERO)
	expect(sale.pack_filled_reason(piece) == "pack_mixing", "unmixed cover is refused")
	expect(not sale.pack_filled(piece), "unmixed cover cannot pack")
	var half := _sheet(16, 12)
	var wall := DoughCutout.empty_arrays()
	DoughCutout.add_hole_wall(wall, half, Vector2(0.0, half.length() * 0.5))
	var vertices: PackedVector3Array = wall[Mesh.ARRAY_VERTEX]
	expect(not vertices.is_empty(), "clipped hole wall keeps vertices inside the sheet")
	var limit := half.length() * 0.5 + DoughCutout.DEPTH + 1e-4
	for v in vertices:
		expect(v.z <= limit, "no hole wall floats past the cut edge: %.4f" % v.z)
	# Nonuniform off-grid cover keeps total volume across an along-cut.
	var base_sheet := _sheet(16, 20)
	var cover_sheet := _sheet(17, 20)
	for row in cover_sheet.length_cells:
		for col in cover_sheet.width_cells:
			var idx := cover_sheet.index(row, col)
			cover_sheet.thickness[idx] = 0.0007 if col < 8 else 0.0009
	var off_grid := FilledSheet.new(base_sheet)
	expect(off_grid.add_dollop(Vector2(-0.015, 0.0)), "fixture puts dollop left of cut")
	expect(off_grid.lay_cover(cover_sheet), "fixture covers with 17-column sheet")
	var cover_vol_before := cover_sheet.volume()
	var split := off_grid.cut(false, 0.025)
	expect(split.size() == 2, "off-grid along cut splits both layers")
	var cover_vol_after := split[0].filled.cover.volume() + split[1].filled.cover.volume()
	expect(
		absf(cover_vol_after - cover_vol_before) < 1e-10,
		"off-grid along cut preserves nonuniform cover volume"
	)
	# Pinking-wheel filled square sets packed_wavy; round stamp does not.
	var wavy_sale := SaleModel.FreeSale.new()
	var round_piece := _covered(16, 16, [Vector2.ZERO]).stamp(Vector2.ZERO)
	expect(wavy_sale.pack_filled(round_piece) and not wavy_sale.packed_wavy, "stamp teeth not wavy")
	var wavy_square := _square(_covered(16, 20, [Vector2.ZERO]))
	wavy_square.lower.wavy[0] = 1
	wavy_square.cover.wavy[0] = 1
	expect(wavy_sale.pack_filled(wavy_square) and wavy_sale.packed_wavy, "pinked square sets wavy")


func _cut_uncovered_keeps_copy(tree: SceneTree) -> void:
	var scene := _scene(tree, "cut_uncovered")
	_lay(scene, _sheet(16, 30), LOWER_AT)
	_take(scene, FILLING)
	_click(scene, LOWER_AT + Vector2(0.0, -0.035))
	expect(_says(scene, "filled"), "dollop on one layer reports filled")
	_stroke(scene, scene._knife_button, LOWER_AT, true, 0.07)
	expect(scene._cutting.pieces.size() == 2, "uncovered sheet still cuts in two")
	expect(not _says(scene, "cut"), "cutting one layer does not report two layers")
	await _close(scene, tree)


## The longest guidance with each refusal stays on screen.
func _guide_fits(tree: SceneTree) -> void:
	var scene := _scene(tree, "guide_fits")
	scene._free_sale.extruder_owned = true
	_covered_on_bench(scene, 30, [LOWER_AT])
	scene._cutting.selected = scene._cutting.pieces[0]
	scene._refresh_sale()
	var column := scene._result.get_parent() as Control
	var last := column.get_child(-1) as Control
	var guides: Array[String] = [
		FilledGuide.START,
		FilledGuide.COVER,
		FilledGuide.NO_COVER,
		FilledGuide.DIVIDE,
		FilledGuide.PRESS,
		FilledGuide.PACK,
	]
	for guide in guides:
		scene._guide.text = guide
		var lowest := 0.0
		var longest := ""
		for line: String in FilledCopy.LINES.values():
			scene._result.text = line
			await tree.process_frame
			var end := last.get_global_rect().end.y
			if end > lowest:
				lowest = end
				longest = line
		expect(lowest <= 720.0, "ends at %.0f with '%s' and '%s'" % [lowest, guide, longest])
	await _close(scene, tree)
