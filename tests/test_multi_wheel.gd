extends "res://tests/harness.gd"

## The multi-wheel cutter: several parallel cuts along the sheet in one stroke, its
## spacing, and the tool in free sale.

const Experiment := preload("res://scenes/experiment_1.gd")
const Play := preload("res://scenes/play.gd")
const SaleCopy := preload("res://presentation/sale_copy.gd")
const CUTTER := CuttingPlace.Tool.MULTI_WHEEL
const NO_TOOL := CuttingPlace.Tool.NONE
const WHEEL := CuttingPlace.Tool.PINKING_WHEEL
const STRAIGHT := [0, 0, 0, 0]


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_drag_snaps_along()
	_model_stands_on_the_lines()
	await _ribbons_at_each_spacing(tree)
	await _a_stroke_is_five_knife_cuts(tree)
	await _wheels_beside_the_dough(tree)
	await _each_piece_on_its_own_cells(tree)
	await _wavy_sides_stay(tree)
	await _short_and_partial_strokes(tree)
	await _tracks_show_the_cut(tree)
	await _tracks_on_two_sheets(tree)
	await _tracks_lie_on_thick_dough(tree)
	await _cutter_opens_with_the_cut_forms(tree)
	await _cuts_by_input(tree)
	await _one_tool_in_hand(tree)
	await _column_fits(tree)


func _sheet(columns: int, rows: int) -> SheetModel:
	return SheetModel.create(columns, rows, 0.005, 0.0009, 1.0, 1.0)


func _place(tree: SceneTree) -> CuttingPlace:
	var place := CuttingPlace.new()
	tree.root.add_child(place)
	place.bench = Rect2(-0.5, -0.5, 1.0, 1.0)
	return place


func _free(node: Node, tree: SceneTree, path := "") -> void:
	node.queue_free()
	await tree.process_frame
	if path != "":
		_remove(path)


## The widths of the pieces in cells, from low to high X on the bench.
func _widths(place: CuttingPlace) -> Array:
	var sorted := place.pieces.duplicate()
	sorted.sort_custom(func(p: SheetMesh, q: SheetMesh) -> bool: return p.position.x < q.position.x)
	return sorted.map(func(p: SheetMesh) -> int: return p.sheet.width_cells)


func _drag_snaps_along() -> void:
	var press := Vector2(0.1, 0.2)
	expect(CutLine.along_end(press, Vector2(0.5, 0.25)) == Vector2(0.1, 0.25), "only along")
	var sheet := _sheet(5, 10)
	expect(is_equal_approx(CutLine.boundary_at(sheet, 0.001), 0.0025), "a boundary on the sheet")
	expect(is_equal_approx(CutLine.boundary_at(sheet, -0.031), -0.0325), "and one past its side")


func _model_stands_on_the_lines() -> void:
	var cutter := MultiWheelCutter.new()
	cutter.set_gap(0.015)
	cutter.set_track(-0.1)
	for wheel in MultiWheelCutter.WHEELS:
		var x := (wheel - 2) * 0.015
		expect(is_equal_approx(cutter._discs[wheel].position.x, x), "disc %d" % wheel)
		expect(is_equal_approx(cutter._tracks[wheel].position.x, x), "track %d" % wheel)
		expect(cutter._tracks[wheel].visible, "a track shows during a cut")
	cutter.set_track(0.0)
	expect(not cutter._tracks[0].visible, "and hides after it")
	cutter.free()


## Four ribbons as wide as the spacing, with the form that their width has from the knife.
func _ribbons_at_each_spacing(tree: SceneTree) -> void:
	var forms := ["tagliatelle", "tagliatelle"]
	for spacing in 5:
		forms.append("pappardelle")
	forms.append("")
	for spacing in range(1, CuttingPlace.MAX_SPACING + 1):
		var place := _place(tree)
		place._add_piece(_sheet(40, 42), Vector3.ZERO)
		place.wheel_spacing = spacing
		expect(place.cut_wheels(Vector2(0.0, -0.2), Vector2(0.0, 0.2)), "spacing %d cuts" % spacing)
		var rest := 20 - 2 * spacing
		var expected := [rest, spacing, spacing, spacing, spacing, rest]
		expect(_widths(place) == expected, "spacing %d gives %s" % [spacing, _widths(place)])
		var ribbons := place.pieces.filter(
			func(p: SheetMesh) -> bool: return absf(p.position.x) < 2 * spacing * 0.005
		)
		for ribbon: SheetMesh in ribbons:
			expect(
				SaleModel.recognize_pasta(ribbon.sheet) == forms[spacing - 1],
				"spacing %d is %s" % [spacing, forms[spacing - 1]]
			)
		expect(ribbons.size() == 4, "four ribbons at spacing %d" % spacing)
		await _free(place, tree)
	var limits := _place(tree)
	limits.wheel_spacing = 0
	expect(limits.wheel_spacing == 1, "the spacing has a lower limit")
	limits.wheel_spacing = 9
	expect(limits.wheel_spacing == 8, "and an upper one")
	await _free(limits, tree)


func _hand_made() -> SheetModel:
	var sheet := SheetModel.create_hand_made(30, 40, 0.005, 0.0009, 1.0)
	sheet.thickness[sheet.index(20, 13)] = 0.0011
	return sheet


## One stroke leaves the pieces that five knife cuts leave, also on a round sheet, and
## reports one cut.
func _a_stroke_is_five_knife_cuts(tree: SceneTree) -> void:
	var stroke := _place(tree)
	var knife := _place(tree)
	var reports := [0]
	stroke.piece_cut.connect(func() -> void: reports[0] += 1)
	for place: CuttingPlace in [stroke, knife]:
		place._add_piece(_hand_made(), Vector3.ZERO)
	stroke.wheel_spacing = 3
	expect(stroke.cut_wheels(Vector2(0.001, -0.2), Vector2(0.001, 0.2)), "the stroke cuts")
	expect(reports[0] == 1, "one stroke is one cut to hear")
	for wheel in 5:
		var x := (wheel - 2) * 0.015
		expect(knife.cut(Vector2(x, -0.2), Vector2(x, 0.2)), "fixture cuts line %d" % wheel)
	expect(stroke.pieces.size() == 6 and knife.pieces.size() == 6, "six pieces each")
	for piece in stroke.pieces:
		var same := knife.pieces.filter(
			func(q: SheetMesh) -> bool:
				return (
					q.position.is_equal_approx(piece.position)
					and q.sheet.present == piece.sheet.present
					and q.sheet.thickness == piece.sheet.thickness
					and q.sheet.wavy == piece.sheet.wavy
					and q.sheet.cell_length == piece.sheet.cell_length
				)
		)
		expect(same.size() == 1, "a piece at %s is the same from the knife" % piece.position)
		expect(Array(piece.sheet.wavy) == STRAIGHT, "with straight sides")
	await _free(stroke, tree)
	await _free(knife, tree)


func _wheels_beside_the_dough(tree: SceneTree) -> void:
	var place := _place(tree)
	place._add_piece(_sheet(10, 40), Vector3.ZERO)
	place.wheel_spacing = 2
	# The middle wheel runs 5 mm beside the dough, and two wheels are on it.
	expect(place.cut_wheels(Vector2(0.03, -0.2), Vector2(0.03, 0.2)), "outer wheels cut")
	expect(_widths(place) == [7, 2, 1], "only their lines: %s" % [_widths(place)])
	expect(not place.cut_wheels(Vector2(0.2, -0.2), Vector2(0.2, 0.2)), "a miss cuts nothing")
	expect(place.pieces.size() == 3, "and leaves the pieces")
	await _free(place, tree)


## Pieces whose cells do not line up, or have another size, still give ribbons as wide as the
## spacing.
func _each_piece_on_its_own_cells(tree: SceneTree) -> void:
	var place := _place(tree)
	place._add_piece(_sheet(20, 12), Vector3(0.0, 0.0, -0.1))
	place._add_piece(_sheet(20, 12), Vector3(0.0024, 0.0, 0.0))
	var turned := _sheet(20, 12)
	turned.cell_width = 0.0052
	place._add_piece(turned, Vector3(0.0, 0.0, 0.1))
	place.wheel_spacing = 3
	expect(place.cut_wheels(Vector2(0.0001, -0.2), Vector2(0.0001, 0.2)), "one stroke")
	expect(place.pieces.size() == 18, "cuts all three sheets")
	for z: float in [-0.1, 0.0, 0.1]:
		var row := _place(tree)
		for piece in place.pieces:
			if is_equal_approx(piece.position.z, z):
				row._add_piece(piece.sheet, piece.position)
		expect(_widths(row) == [4, 3, 3, 3, 3, 4], "at %.1f: %s" % [z, _widths(row)])
		await _free(row, tree)
	await _free(place, tree)


func _wavy_sides_stay(tree: SceneTree) -> void:
	var place := _place(tree)
	var sheet := _sheet(12, 40)
	sheet.wavy = PackedByteArray([0, 0, 1, 1])
	place._add_piece(sheet, Vector3.ZERO)
	expect(place.cut_wheels(Vector2(0.0, -0.2), Vector2(0.0, 0.2)), "a wavy sheet is cut")
	var wavy := place.pieces.map(func(p: SheetMesh) -> int: return p.sheet.wavy.count(1))
	expect(wavy.count(1) == 2 and wavy.count(0) == 4, "only the outer sides are wavy: %s" % [wavy])
	await _free(place, tree)


## Each line follows the knife: a drag under 3 cm, or over less than 70% of the dough, does
## not cut.
func _short_and_partial_strokes(tree: SceneTree) -> void:
	var place := _place(tree)
	place._add_piece(_sheet(20, 40), Vector3.ZERO)
	for stroke: Array in [[-0.01, 0.015, "short"], [-0.11, 0.02, "partial"]]:
		var cut := place.cut_wheels(Vector2(0.0, stroke[0]), Vector2(0.0, stroke[1]))
		expect(not cut and place.pieces.size() == 1, "a %s stroke cuts nothing" % stroke[2])
	expect(place.press(Vector2(-0.1, 0.0), CUTTER), "a press takes the cutter to the bench")
	place.motion(Vector2(0.1, 0.01))
	place.release()
	expect(place.pieces.size() == 1, "a stroke across the sheet cuts nothing")
	await _free(place, tree)


## During the drag the wheels stand on the lines where the sheet then separates.
func _tracks_show_the_cut(tree: SceneTree) -> void:
	var place := _place(tree)
	var sheet := _sheet(20, 40)
	sheet.cell_width = 0.0052
	place._add_piece(sheet, Vector3(0.0011, 0.0, 0.0))
	var cutter := place._multi_wheel
	place.press(Vector2(0.002, -0.15), CUTTER)
	place.motion(Vector2(0.05, 0.15))
	expect(cutter.visible and not place._ruler.visible, "the cutter shows without the ruler")
	var drawn: Array[float] = []
	for wheel in 5:
		var track: MeshInstance3D = cutter._tracks[wheel]
		expect(track.visible, "track %d shows" % wheel)
		drawn.append(track.global_position.x)
		expect(is_equal_approx(track.global_position.z, 0.0), "from the press to the pointer")
		expect(is_equal_approx((track.mesh as BoxMesh).size.z, 0.3), "over the whole stroke")
	place.wheel_spacing = 3
	expect(
		is_equal_approx(cutter._tracks[3].global_position.x - drawn[2], 0.0156),
		"a new spacing shows at once"
	)
	place.wheel_spacing = 2
	place.release()
	expect(place.pieces.size() == 6, "the release cuts")
	for x in drawn:
		var left := place.pieces.filter(
			func(p: SheetMesh) -> bool: return absf(p.position.x + p.sheet.width() * 0.5 - x) < 1e-5
		)
		expect(left.size() == 1, "a piece ends on the line at %.4f" % x)
	expect(cutter.visible and not cutter._tracks[0].visible, "the cutter stays without its tracks")
	place.clear()
	expect(not cutter.visible, "clearing the bench hides it")
	await _free(place, tree)


## Over two sheets side by side whose cells do not line up, each wheel shows its own cut.
func _tracks_on_two_sheets(tree: SceneTree) -> void:
	var place := _place(tree)
	place._add_piece(_sheet(20, 40), Vector3(-0.065, 0.0, 0.0))
	var turned := _sheet(20, 40)
	turned.cell_width = 0.0052
	place._add_piece(turned, Vector3(0.0671, 0.0, 0.0))
	place.wheel_spacing = 8
	place.press(Vector2(0.0, -0.15), CUTTER)
	place.motion(Vector2(0.0, 0.15))
	var drawn: Array[float] = []
	for wheel in 5:
		drawn.append(place._multi_wheel._tracks[wheel].global_position.x)
		expect(
			is_equal_approx(place._multi_wheel._discs[wheel].global_position.x, drawn[wheel]),
			"disc %d stands on its track" % wheel
		)
	place.release()
	expect(place.pieces.size() == 6, "two wheels cut each sheet, and one runs between them")
	for wheel: int in [0, 1, 3, 4]:
		var left := place.pieces.filter(
			func(p: SheetMesh) -> bool:
				return absf(p.position.x + p.sheet.width() * 0.5 - drawn[wheel]) < 1e-5
		)
		expect(left.size() == 1, "wheel %d cuts on its track" % wheel)
	await _free(place, tree)


func _tracks_lie_on_thick_dough(tree: SceneTree) -> void:
	for thickness: float in [0.0009, 0.0048]:
		var place := _place(tree)
		place._add_piece(SheetModel.create(20, 40, 0.005, thickness, 1.0, 1.0), Vector3.ZERO)
		place.press(Vector2(0.0, -0.15), CUTTER)
		place.motion(Vector2(0.0, 0.15))
		var track: MeshInstance3D = place._multi_wheel._tracks[2]
		var under := track.global_position.y - MultiWheelCutter.TRACK_SIZE.y * 0.5
		var surface := 0.0
		for p in place.pieces[0].mesh.get_faces():
			surface = maxf(surface, p.y)
		expect(surface > 0.0, "fixture has a drawn surface")
		expect(
			under >= surface - 1e-6 and under < surface + 0.002,
			"the track at %.4f lies on the dough at %.4f" % [under, surface]
		)
		await _free(place, tree)


func _path(label: String) -> String:
	return "user://test_multi_wheel_%s.json" % label


func _remove(path: String) -> void:
	for file: String in [path, path + ".tmp", path + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


## A free-sale scene whose book holds `forms`. The save is under its own path.
func _scene(tree: SceneTree, forms: Array, path: String) -> Play:
	var book := PastaBook.new()
	expect(book.restore(forms), "fixture records the forms")
	expect(ShopSave.new(path).write(true, book, SaleModel.FreeSale.new()), "fixture save")
	return _load(tree, path)


func _load(tree: SceneTree, path: String) -> Play:
	var scene := Play.new()
	scene.save_path = path
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	return scene


func _sell(scene: Play, columns: int) -> bool:
	while scene._free_sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not scene._free_sale.pack(_sheet(columns, 42)):
			return false
	return scene._deliver()


func _cutter_opens_with_the_cut_forms(tree: SceneTree) -> void:
	var first := Play.new()
	tree.root.add_child(first)
	first.set_physics_process(false)
	first._book.restore(PastaBook.CUT_FORMS)
	first._refresh_sale()
	expect(not first._cutter_bar.visible, "the first-play orders have no cutter")
	await _free(first, tree)
	var experiment := Experiment.new()
	tree.root.add_child(experiment)
	expect(not experiment._tool_buttons.has(CUTTER), "experiment 1 has no cutter")
	await _free(experiment, tree)
	var path := _path("opens")
	var scene := _scene(tree, ["lasagna", "tagliatelle"], path)
	expect(not scene._cutter_bar.visible, "two cut forms do not open the cutter")
	expect(_sell(scene, 5), "the third one sells")
	expect(scene._cutter_bar.visible and not scene._wheel_button.visible, "and opens the cutter")
	expect(
		scene._result.text.ends_with(
			SaleCopy.discovery_line("pappardelle") + "\n" + SaleCopy.CUTTER_OPEN_LINE
		),
		"the delivery says so after the discovery line"
	)
	scene._start_next_order()
	expect(_sell(scene, 5), "another bag sells")
	expect(not scene._result.text.contains(SaleCopy.CUTTER_OPEN_LINE), "without the line")
	await _free(scene, tree)
	var loaded := _load(tree, path)
	expect(loaded._cutter_bar.visible, "a loaded save has the cutter")
	expect(not loaded._result.text.contains(SaleCopy.CUTTER_OPEN_LINE), "without the line")
	loaded._free_sale.extruder_owned = true
	loaded._set_view(true, false)
	expect(not loaded._cutter_bar.visible, "the extruder view has no cutter")
	await _free(loaded, tree, path)


func _drag(scene: Play, a: Vector2, b: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = scene._camera.unproject_position(Vector3(a.x, 0.0, a.y))
	scene._unhandled_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(Vector3(b.x, 0.0, b.y))
	scene._unhandled_input(motion)
	press.pressed = false
	press.position = motion.position
	scene._input(press)


func _click(tree: SceneTree, button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	tree.root.push_input(event, true)
	event.pressed = false
	tree.root.push_input(event, true)


func _cuts_by_input(tree: SceneTree) -> void:
	var path := _path("input")
	var scene := _scene(tree, PastaBook.CUT_FORMS, path)
	var place: CuttingPlace = scene._cutting
	var bar: MultiWheelBar = scene._cutter_bar
	scene._set_view(false, true)
	place._add_piece(_sheet(24, 42), Vector3(0.0, 0.0, 0.3))
	scene._place_sheet()
	await tree.process_frame
	expect(bar._label.text == "10 mm", "the spacing starts at 10 mm")
	_click(tree, bar.wider)
	expect(bar._label.text == "15 mm" and place.wheel_spacing == 3, "a click widens it")
	for step in 8:
		_click(tree, bar.wider)
	expect(bar._label.text == "40 mm" and bar.wider.disabled, "up to 40 mm")
	for step in 9:
		_click(tree, bar.narrower)
	expect(bar._label.text == "5 mm" and bar.narrower.disabled, "and down to 5 mm")
	_click(tree, bar.wider)
	_click(tree, bar.tool_button)
	expect(scene._tool_in_hand() == CUTTER, "a click takes the cutter")
	_drag(scene, Vector2(0.0, 0.18), Vector2(0.01, 0.42))
	expect(_widths(place) == [8, 2, 2, 2, 2, 8], "one drag cuts: %s" % [_widths(place)])
	_click(tree, bar.tool_button)
	expect(scene._tool_in_hand() == NO_TOOL, "a second click puts it down")
	_drag(scene, Vector2(0.005, 0.3), Vector2(0.005, 0.3))
	expect(scene._pack_selected(), "a ribbon goes into the bag")
	expect(scene._pack_matching(), "and the others with it")
	expect(scene._free_sale.packed_wavy == false, "with straight edges")
	await _free(scene, tree, path)


func _one_tool_in_hand(tree: SceneTree) -> void:
	var path := _path("hand")
	var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
	var place: CuttingPlace = scene._cutting
	var button: Button = scene._cutter_bar.tool_button
	scene._free_sale.extruder_owned = true
	scene._set_view(false, true)
	place._add_piece(_sheet(5, 40), Vector3(0.0, 0.0, 0.3))
	scene._place_sheet()
	await tree.process_frame
	var middle := place.bench.get_center()
	for other: Button in [scene._knife_button, scene._wheel_button]:
		_click(tree, other)
		_click(tree, button)
		expect(scene._tool_in_hand() == CUTTER and not other.button_pressed, "one tool in hand")
		place.hover(middle, scene._tool_in_hand())
		expect(place._multi_wheel.visible, "the cutter shows")
		expect(not place._knife.visible and not place._wheel.visible, "alone")
		_click(tree, other)
		place.hover(middle, scene._tool_in_hand())
		expect(not place._multi_wheel.visible, "and hides for %s" % other.text)
		_click(tree, other)
	var actions := {
		"the roller view": scene._set_view.bind(false, false),
		"the extruder view": scene._set_view.bind(true, false),
		"a reset": scene._reset,
	}
	for label: String in actions:
		scene._set_view(false, true)
		if not place.has_pieces():
			place._add_piece(_sheet(5, 40), Vector3(0.0, 0.0, 0.3))
		scene._place_sheet()
		button.button_pressed = true
		place.hover(middle, scene._tool_in_hand())
		expect(scene._batch_pack_candidates().is_empty(), "a tool in hand does not pack")
		actions[label].call()
		expect(scene._tool_in_hand() == NO_TOOL, "%s puts the cutter down" % label)
		expect(not place._multi_wheel.visible, "and hides it")
	await _free(scene, tree, path)


## The left column with every tool, a selected piece and the longest result stays on screen.
func _column_fits(tree: SceneTree) -> void:
	for root_size: Vector2i in [Vector2i(1280, 720), Vector2i(900, 600)]:
		tree.root.size = root_size
		var path := _path("fits")
		var forms := PastaBook.CHAPTER_ONE.duplicate()
		forms.erase("pappardelle")
		var scene := _scene(tree, forms, path)
		scene._free_sale.extruder_owned = true
		scene._product_name.text = "일요일 리본"
		expect(_sell(scene, 5), "the form that opens both tools sells")
		expect(scene._result.text.ends_with("\n" + SaleCopy.BOTH_OPEN_LINE), "in one line for both")
		expect(not scene._result.text.contains(SaleCopy.WHEEL_OPEN_LINE), "and no other")
		scene._set_view(false, true)
		scene._cutting.selected = scene._cutting._add_piece(_sheet(5, 40), Vector3(0.0, 0.0, 0.3))
		scene._refresh_sale()
		await tree.process_frame
		await tree.process_frame
		expect(
			scene._result.get_line_count() == scene._result.text.count("\n") + 1,
			"no line of the result wraps"
		)
		var column := scene._result.get_parent() as Control
		var last := column.get_child(-1) as Control
		var view := tree.root.get_visible_rect()
		expect(
			view.encloses(last.get_global_rect()),
			"the column ends at %s in %s" % [last.get_global_rect().end, view.size]
		)
		expect(column.size.x <= 300.0, "the bar does not widen the column: %.0f" % column.size.x)
		await _free(scene, tree, path)
	tree.root.size = Vector2i(1280, 720)
