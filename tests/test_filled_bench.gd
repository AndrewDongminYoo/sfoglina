extends "res://tests/test_filled.gd"

## Filled pasta on the bench of the play scene, part 2: the left column, a sheet from the
## rollers, and the room that a cover takes. It uses the fixtures of the filled suite.


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	await _column_fits(tree)
	await _half_of_a_rolled_sheet_by_input(tree)
	await _cover_over_a_neighbor(tree)
	await _wide_cover_keeps_its_room(tree)
	await _idle_column_stays(tree)
	await _bench_view_puts_tools_down(tree)
	await _stamp_deselects_a_bundle(tree)
	await _cover_beside_a_bundle(tree)
	await _cover_off_the_bench(tree)
	_bulge_beside_a_hole()
	_cover_turns_to_the_filling()
	_stamped_piece_is_round()


## A cover one cell short at one end fits both ways. The hand lays it the way that covers a
## dollop near that end.
func _cover_turns_to_the_filling() -> void:
	var filled := FilledSheet.new(_sheet(16, 40))
	expect(filled.add_dollop(Vector2(0.0, 0.087)), "fixture puts a dollop near the end")
	var cover := _sheet(16, 40)
	for column in range(1, 16):
		cover.clear_cell(cover.index(39, column))
	var reason := filled.cover_reason(cover)
	expect(reason == "", "a cover with a short end covers it turned: %s" % reason)
	expect(filled.lay_cover(cover), "it is laid")
	expect(filled.two_layers_at(Vector2(0.0, 0.097)), "with the short end away from the dollop")


## A stamped piece is round: the corner of the cells under it is free.
func _stamped_piece_is_round() -> void:
	var sheet := _covered(30, 30, [Vector2.ZERO])
	var piece := sheet.stamp(Vector2.ZERO)
	var corner := Rect2(Vector2(0.026, 0.026), Vector2(0.003, 0.003))
	expect(
		DoughLayers.dough_in(piece.lower, piece.lower_at, corner),
		"fixture: the cells under the piece reach the corner"
	)
	expect(not piece.dough_in_rect(corner), "the corner beside the round piece is free")
	expect(
		piece.dough_in_rect(Rect2(Vector2(0.025, -0.002), Vector2(0.004, 0.004))),
		"and its edge is not"
	)


## A bundle in an empty corner of a cover is not under it.
func _cover_beside_a_bundle(tree: SceneTree) -> void:
	var scene := _scene(tree, "corner")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 20), LOWER_AT)
	var sheet := _sheet(28, 60)
	for row in 20:
		for column in 8:
			sheet.clear_cell(sheet.index(row, column))
	var cover := _lay(scene, sheet, COVER_AT)
	place.filling.press(LOWER_AT, FILLING)
	var rig: ExtruderRig = scene._extruder_rig
	var bundle := Node3D.new()
	bundle.set_meta(
		"bundle", ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.08, 4.1)
	)
	# The middle of the empty corner, 4 × 10 cm, beside the lower sheet.
	var corner := lower.global_transform.orthonormalized() * Vector3(-0.05, 0.0, -0.1)
	bundle.position = Vector3(corner.x, 0.004, corner.z)
	scene.add_child(bundle)
	rig.bundles.append(bundle)
	expect(
		place.filling.cover_with(cover, LOWER_AT, LOWER_AT),
		"a cover with the bundle in its empty corner is laid: %s" % scene._result.text
	)
	expect(lower.filled.cover == sheet, "over the lower sheet")
	rig.clear_bundles()
	await _close(scene, tree)


## Only one thing is selected: the stamped piece, and not a bundle selected before it.
func _stamp_deselects_a_bundle(tree: SceneTree) -> void:
	var scene := _scene(tree, "stamp_bundle")
	_covered_on_bench(scene, 20, [LOWER_AT])
	_take(scene, STAMP)
	var rig: ExtruderRig = scene._extruder_rig
	var bundle := Node3D.new()
	bundle.set_meta(
		"bundle", ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.1, 4.1)
	)
	bundle.position = Vector3(-0.4, 0.004, 0.2)
	scene.add_child(bundle)
	rig.bundles.append(bundle)
	rig.selected_bundle = bundle
	_click(scene, LOWER_AT)
	expect(scene._cutting.selected.filled is StampedPiece, "the stamped piece is selected")
	expect(rig.selected_bundle == null, "and the bundle is not")
	rig.clear_bundles()
	await _close(scene, tree)


## A filling tool taken at the rollers is put down when the bench view opens.
func _bench_view_puts_tools_down(tree: SceneTree) -> void:
	var scene := _scene(tree, "bench_view")
	var tools: FillingTools = scene._cutting.filling._tools
	var models := {FILLING: tools.spoon, PRESSING: tools.finger, STAMP: tools.stamp}
	_lay(scene, _sheet(16, 20), LOWER_AT)
	for tool: CuttingPlace.Tool in models:
		scene._set_view(false, false)
		_take(scene, tool)
		expect(scene._tool_in_hand() == tool, "the tool is taken at the rollers")
		scene._set_view(false, true)
		expect(scene._tool_in_hand() == NO_TOOL, "the bench view puts it down")
		expect(not models[tool].visible, "and hides it there")
	await _close(scene, tree)


## A stamp that cuts a dollop leaves the part of it beside the hole under a bulge.
func _bulge_beside_a_hole() -> void:
	var cut := _covered(30, 30, [Vector2.ZERO])
	_press_around(cut, Vector2.ZERO)
	var hole := Vector2(0.025, 0.0)
	cut.stamp(hole)
	expect(cut.dollops.size() == 1, "fixture: the cut dollop stays on the sheet")
	var highest := 0.0
	var in_hole := 0
	for point: Vector3 in FilledVisual.bulge_arrays(cut, cut.dollops[0])[Mesh.ARRAY_VERTEX]:
		var at := Vector2(point.x, point.z)
		in_hole += int(at.distance_to(hole) < DoughLayers.STAMP_RADIUS - 0.005)
		if at.x < -0.006:
			highest = maxf(highest, point.y)
	expect(highest > 0.004, "a bulge covers the filling left beside a hole: %.4f" % highest)
	expect(in_hole == 0, "and none of it lies over the hole: %d points" % in_hole)


## The left column with every tool and the longest lines stays on screen.
func _column_fits(tree: SceneTree) -> void:
	for root_size: Vector2i in [Vector2i(1280, 720), Vector2i(900, 600)]:
		tree.root.size = root_size
		var scene := _scene(tree, "fits")
		scene._free_sale.extruder_owned = true
		_covered_on_bench(scene, 20, [LOWER_AT])
		_take(scene, STAMP)
		_click(scene, LOWER_AT)
		var column := scene._result.get_parent() as Control
		var last := column.get_child(-1) as Control
		var view := tree.root.get_visible_rect()
		var lines: Array = FilledCopy.LINES.values()
		lines.append(
			(
				"면 한 봉투를 팔았어요.\n상품 이름을 기록했어요.\n%s\n%s"
				% [SaleCopy.discovery_line("lasagne_ricce"), SaleCopy.STAMP_OPEN_LINE]
			)
		)
		var lowest := 0.0
		for line: String in lines:
			scene._result.text = line
			# The last line comes with a sale, after which there is no guidance.
			scene._free_sale.delivered = line == lines[-1]
			scene._refresh_sale()
			await tree.process_frame
			await tree.process_frame
			lowest = maxf(lowest, last.get_global_rect().end.y)
		scene._put_down_tools()
		scene._cutting.selected = _lay(scene, _sheet(5, 20), COVER_AT)
		scene._refresh_sale()
		await tree.process_frame
		await tree.process_frame
		expect(scene._selection.text.contains("길게 눌러"), "the hint for a plain piece shows")
		lowest = maxf(lowest, last.get_global_rect().end.y)
		expect(lowest <= view.size.y, "the column ends at %.0f of %.0f" % [lowest, view.size.y])
		expect(column.size.x <= 300.0, "the bar does not widen it: %.0f" % column.size.x)
		await _close(scene, tree)
	tree.root.size = Vector2i(1280, 720)


## From a hand-made lump through the rollers and one cut in the middle to a sound piece.
func _half_of_a_rolled_sheet_by_input(tree: SceneTree) -> void:
	var scene := _scene(tree, "rolled")
	var place: CuttingPlace = scene._cutting
	scene._set_view(false, false)
	expect(Actions.finish_pass(scene) and scene._letter_fold(), "fixture kneads the lump")
	for dial in 8:
		expect(Actions.feed_again(scene), "fixture feeds the sheet")
		scene._roller.turn_dial(dial - scene._roller.dial)
		expect(Actions.finish_pass(scene), "fixture rolls it")
	expect(scene._lay_out(), "fixture lays it out")
	Actions.settle(scene)
	var whole: SheetMesh = place.pieces[0]
	scene._knife_button.button_pressed = true
	Actions.across(scene, whole, whole.sheet.length() * 0.5)
	expect(place.pieces.size() == 2, "one cut in the middle")
	scene._put_down_tools()
	var lower := place.pieces[0]
	var cover := place.pieces[1]
	var at := Vector2(lower.position.x, lower.position.z)
	_take(scene, FILLING)
	_click(scene, at)
	_take(scene, NO_TOOL)
	_drag(scene, Vector2(cover.position.x, cover.position.z), at)
	expect(_says(scene, "covered"), "one half covers the other: %s" % scene._result.text)
	_ring(scene, at)
	_take(scene, STAMP)
	_click(scene, at)
	expect(_says(scene, "stamped"), "and gives a sound piece: %s" % scene._result.text)
	var grams: float = place.selected.filled.grams()
	expect(grams > 4.3 and grams < 4.9, "of about 4.5 g: %.2f" % grams)
	await _close(scene, tree)


## A cover that would lie over another piece would hide it, so it is refused.
func _cover_over_a_neighbor(tree: SceneTree) -> void:
	var scene := _scene(tree, "neighbor")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 20), LOWER_AT)
	var beside := LOWER_AT + Vector2(0.0, 0.11)
	var neighbor := _lay(scene, _sheet(16, 20), beside)
	_take(scene, FILLING)
	_click(scene, LOWER_AT)
	_take(scene, NO_TOOL)
	var long := _lay(scene, _sheet(16, 80), COVER_AT)
	_drag(scene, COVER_AT, LOWER_AT)
	expect(_says(scene, "cover_over"), "a cover over a neighbor says why")
	expect(lower.filled.cover == null and place.pieces.has(long), "and is not laid")
	_click(scene, beside)
	expect(place.selected == neighbor, "the neighbor can still be taken")
	_drag(scene, COVER_AT, Vector2(-0.6, 0.3))
	_lay(scene, _sheet(16, 20), COVER_AT)
	_drag(scene, COVER_AT, LOWER_AT)
	expect(_says(scene, "covered"), "a cover that fits beside it is laid")
	_click(scene, beside)
	expect(place.selected == neighbor, "and leaves the neighbor free")
	await _close(scene, tree)
	await _cover_over_a_bundle(tree)
	await _cover_just_over_a_neighbor(tree)


## A neighbor that meets the lower sheet: a cover may lie over it by one cell, as the pieces of
## a cut grid are not all of one size, but not by two.
func _cover_just_over_a_neighbor(tree: SceneTree) -> void:
	var scene := _scene(tree, "meets")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 20), LOWER_AT)
	var beside := LOWER_AT + Vector2(0.0, 0.1)
	var neighbor := _lay(scene, _sheet(16, 20), beside)
	_take(scene, FILLING)
	_click(scene, LOWER_AT)
	_take(scene, NO_TOOL)
	var longer := _lay(scene, _sheet(16, 24), COVER_AT)
	_drag(scene, COVER_AT, LOWER_AT)
	expect(_says(scene, "cover_over"), "a cover 1 cm over a neighbor says why")
	expect(lower.filled.cover == null and place.pieces.has(longer), "and is not laid")
	_drag(scene, COVER_AT, Vector2(-0.6, 0.3))
	_lay(scene, _sheet(16, 22), COVER_AT)
	_drag(scene, COVER_AT, LOWER_AT)
	expect(_says(scene, "covered"), "a cover 5 mm over it is laid: %s" % scene._result.text)
	_click(scene, beside)
	expect(place.selected == neighbor, "and leaves the neighbor free")
	await _close(scene, tree)


## A bundle under a cover could not be taken, so a cover over one is refused.
func _cover_over_a_bundle(tree: SceneTree) -> void:
	var scene := _scene(tree, "bundle")
	var place: CuttingPlace = scene._cutting
	var lower := _lay(scene, _sheet(16, 20), LOWER_AT)
	_take(scene, FILLING)
	_click(scene, LOWER_AT)
	_take(scene, NO_TOOL)
	var rig: ExtruderRig = scene._extruder_rig
	var bundle := Node3D.new()
	bundle.set_meta(
		"bundle", ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.1, 4.1)
	)
	bundle.position = Vector3(LOWER_AT.x, 0.004, LOWER_AT.y + 0.11)
	scene.add_child(bundle)
	rig.bundles.append(bundle)
	var long := _lay(scene, _sheet(16, 80), COVER_AT)
	_drag(scene, COVER_AT, LOWER_AT)
	expect(_says(scene, "cover_over"), "a cover over a bundle says why")
	expect(lower.filled.cover == null and place.pieces.has(long), "and is not laid")
	rig.clear_bundles()
	_drag(scene, COVER_AT, LOWER_AT)
	expect(_says(scene, "covered"), "with the bundle gone it is laid")
	await _close(scene, tree)


## A cover wider and longer than its lower sheet keeps a new sheet, the extruded bundles, and
## the ruler off it.
func _wide_cover_keeps_its_room(tree: SceneTree) -> void:
	var scene := _scene(tree, "wide")
	var place: CuttingPlace = scene._cutting
	var at := Vector2(-0.04, 0.2)
	var lower := _lay(scene, _sheet(16, 20), at)
	var cover := _lay(scene, _sheet(28, 60), Vector2(-0.4, 0.2))
	place.filling.press(at, FILLING)
	expect(place.filling.cover_with(cover, at, at), "fixture covers the sheet")
	var half := lower.reach()
	expect(half.is_equal_approx(Vector2(0.07, 0.15)), "the dough reaches as far as the cover")
	var dough := Rect2(lower.position.x - half.x, lower.position.z - half.y, half.x * 2, half.y * 2)
	var rig: ExtruderRig = scene._extruder_rig
	var bundle := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.2, 4.1)
	var clear := true
	for i in 8:
		var node := rig.add_bench_bundle(bundle, scene, place.bench, place.pieces)
		if node == null:
			break
		var target: Vector3 = node.get_meta("target_pos")
		var width := ExtruderRig.BUNDLE_HIT_WIDTH
		clear = (
			clear
			and not Rect2(target.x - width * 0.5, target.z - 0.1, width, 0.2).intersects(dough)
		)
	expect(clear, "no bundle lies on the cover")
	rig.clear_bundles()
	place.selected = lower
	scene._refresh_sale()
	expect(scene._measure.position.x < dough.position.x, "the ruler lies beside the cover")
	var source := SheetMesh.new()
	scene.add_child(source)
	source.set_sheet(_sheet(16, 30))
	expect(place.lay_out(source), "fixture lays a sheet out")
	var laid := place.pieces[-1]
	var gap := dough.position.x - (laid.position.x + laid.sheet.width() * 0.5)
	expect(gap > CuttingPlace.LAY_OUT_GAP - 1e-6, "a new sheet lies beside the cover: %.3f" % gap)
	await _close(scene, tree)


## Refreshing the panel with nothing new does not lay out the left column again.
func _idle_column_stays(tree: SceneTree) -> void:
	var scene := _scene(tree, "idle")
	await tree.process_frame
	var sorts := [0]
	scene._bench_panel.sort_children.connect(func() -> void: sorts[0] += 1)
	for frame in 5:
		scene._refresh_sale()
		await tree.process_frame
	expect(scene._bench_panel.filling_bar.visible, "the stamp is open")
	expect(sorts[0] == 0, "an idle frame does not sort the column: %d" % sorts[0])
	await _close(scene, tree)


## A cover that would reach past the bench is refused: a click on that part would carry the
## two layers off the bench and throw them away.
func _cover_off_the_bench(tree: SceneTree) -> void:
	var scene := _scene(tree, "off_bench")
	var place: CuttingPlace = scene._cutting
	var near_edge := Vector2(place.bench.position.x + 0.05, LOWER_AT.y)
	var lower := _lay(scene, _sheet(16, 20), near_edge)
	_take(scene, FILLING)
	_click(scene, near_edge)
	_take(scene, NO_TOOL)
	var wide_at := Vector2(0.1, LOWER_AT.y)
	var wide := _lay(scene, _sheet(40, 20), wide_at)
	_drag(scene, wide_at, near_edge)
	expect(
		_says(scene, "cover_off_bench"), "a cover past the bench says why: %s" % scene._result.text
	)
	expect(lower.filled.cover == null and place.pieces.has(wide), "and is not laid")
	_drag(scene, wide_at, Vector2(0.6, 0.3))
	var fits_at := Vector2(0.1, LOWER_AT.y)
	_lay(scene, _sheet(16, 20), fits_at)
	_drag(scene, fits_at, near_edge)
	expect(_says(scene, "covered"), "a cover inside the bench is laid: %s" % scene._result.text)
	await _close(scene, tree)
