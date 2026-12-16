extends "res://tests/harness.gd"

## The pinking wheel: wavy sides in the model, the tool in free sale, and wavy sides in
## sales, named products, and the save. The zigzag outline is in test_wavy_edge.gd.

const BatchPack := preload("res://presentation/batch_pack.gd")
const Experiment := preload("res://scenes/experiment_1.gd")
const Play := preload("res://scenes/play.gd")
const SaleCopy := preload("res://presentation/sale_copy.gd")
const KNIFE := CuttingPlace.Tool.KNIFE
const WHEEL := CuttingPlace.Tool.PINKING_WHEEL
const NO_TOOL := CuttingPlace.Tool.NONE
## Wavy sides as [first row, last row, first column, last column].
const STRAIGHT := [0, 0, 0, 0]
const LONG_WAVY := [0, 0, 1, 1]
const ALL_WAVY := [1, 1, 1, 1]


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_cuts_mark_their_sides()
	_no_dough_no_wavy_side()
	_turning_moves_the_sides()
	_folds_and_rolls()
	_same_size_as_a_knife_cut()
	_wheel_faces_point_out()
	_wavy_long_sides_name_the_form()
	_reaction_line()
	_reorder_compares_edges()
	_turned_and_square_copies()
	_mixed_edges_take_no_name()
	_batch_follows_the_rule()
	_counter_shows_the_edges()
	_save_keeps_the_edges()
	_bad_edge_data()
	await _wheel_opens_with_chapter_one(tree)
	await _wavy_forms_are_recorded(tree)
	await _one_tool_in_hand(tree)
	await _bench_view_puts_tools_down(tree)
	await _wheel_cuts_by_input(tree)
	await _teeth_are_picked(tree)
	await _drawn_piece_is_picked(tree)
	await _wavy_piece_on_the_bench(tree)
	await _counter_fits(tree)


func _sheet(columns: int, rows: int, wavy: Array = STRAIGHT) -> SheetModel:
	var sheet := SheetModel.create(columns, rows, 0.005, 0.0009, 1.0, 1.0)
	sheet.wavy = PackedByteArray(wavy)
	return sheet


func _sides(sheet: SheetModel) -> Array:
	return Array(sheet.wavy)


func _cuts_mark_their_sides() -> void:
	var sheet := _sheet(10, 20)
	expect(_sides(sheet) == STRAIGHT, "a new sheet has four straight sides")
	var across := sheet.cut_across(0.042, true)
	expect(_sides(across[0]) == [0, 1, 0, 0], "a pinked cut across marks the first piece")
	expect(_sides(across[1]) == [1, 0, 0, 0], "a pinked cut across marks the piece past the line")
	var along := across[1].cut_along(4, true)
	expect(_sides(along[0]) == [1, 0, 0, 1], "a pinked cut along marks its side and keeps the rest")
	expect(_sides(along[1]) == [1, 0, 1, 0], "the piece past it too")
	var knife := along[1].cut_along(3)
	expect(_sides(knife[0]) == [1, 0, 1, 0], "a straight cut leaves the new side straight")
	expect(_sides(knife[1]) == [1, 0, 0, 0], "and the far piece keeps only its own wavy side")
	var ends := along[1].cut_across(0.03)
	expect(
		_sides(ends[0]) == [1, 0, 1, 0] and _sides(ends[1]) == [0, 0, 1, 0],
		"a straight cut across keeps the wavy side on both pieces"
	)
	expect(_sides(sheet) == STRAIGHT, "the sheet that was cut is not changed")


## A side where no dough touches the grid border shows no edge, so it is not wavy.
func _no_dough_no_wavy_side() -> void:
	var sheet := _sheet(4, 10, [0, 0, 1, 0])
	for row in 5:
		sheet.clear_cell(sheet.index(row, 0))
	var pieces := sheet.cut_across(0.025)
	expect(_sides(pieces[0]) == STRAIGHT, "a piece without dough on its wavy side loses it")
	expect(_sides(pieces[1]) == [0, 0, 1, 0], "the piece with that dough keeps it")


func _turning_moves_the_sides() -> void:
	# Mark the dough along one side with its own thickness, and follow it.
	for side in 4:
		for turned: bool in [true, false]:
			var sheet := _sheet(6, 8)
			sheet.wavy[side] = 1
			sheet.teeth_room[side] = 0.001
			for i in _border(sheet, side):
				sheet.thickness[i] = 0.002
			if turned:
				expect(sheet.turn(), "fixture turns")
			else:
				sheet.reverse_rows()
			var now := _sides(sheet).find(1)
			var follows := _sides(sheet).count(1) == 1 and sheet.teeth_room[now] == 0.001
			follows = follows and sheet.teeth_room.count(INF) == 3
			for i in _border(sheet, now):
				follows = follows and is_equal_approx(sheet.thickness[i], 0.002)
			expect(follows, "side %d moves with its dough, turned=%s" % [side, turned])


func _border(sheet: SheetModel, side: int) -> Array[int]:
	var cells: Array[int] = []
	for row in sheet.length_cells:
		for column in sheet.width_cells:
			var on := [
				row == 0,
				row == sheet.length_cells - 1,
				column == 0,
				column == sheet.width_cells - 1,
			]
			if on[side]:
				cells.append(sheet.index(row, column))
	return cells


func _folds_and_rolls() -> void:
	var long_base := _sheet(6, 10, [1, 0, 1, 0])
	long_base.fold(6)
	expect(_sides(long_base) == [1, 0, 1, 0], "the longer layer gives the far end")
	var long_flap := _sheet(6, 10, [1, 0, 0, 1])
	long_flap.fold(4)
	expect(_sides(long_flap) == [0, 0, 0, 1], "a straight longer flap gives a straight far end")
	var half := _sheet(6, 10, [0, 1, 0, 0])
	half.fold(5)
	expect(_sides(half) == [1, 0, 0, 0], "a half fold shows the wavy end; the crease is straight")
	var half_base := _sheet(6, 10, [1, 0, 0, 0])
	half_base.fold(5)
	expect(_sides(half_base) == [1, 0, 0, 0], "so does one whose other layer has the wavy end")
	var rolled := _sheet(6, 10, [1, 0, 0, 1])
	expect(rolled.roll(0.0005), "fixture rolls")
	expect(_sides(rolled) == [1, 0, 0, 1], "a pass keeps the side kinds")


func _same_size_as_a_knife_cut() -> void:
	var sheet := _sheet(10, 20)
	sheet.thickness[sheet.index(3, 2)] = 0.0006
	for cut: Array in [["cut_across", 0.0333], ["cut_along", 3]]:
		var straight: Array = sheet.call(cut[0], cut[1])
		var pinked: Array = sheet.call(cut[0], cut[1], true)
		for k in 2:
			var a: SheetModel = straight[k]
			var b: SheetModel = pinked[k]
			expect(
				(
					a.volume() == b.volume()
					and a.width() == b.width()
					and a.length() == b.length()
					and a.thickness == b.thickness
					and a.present == b.present
					and SaleModel.FreeSale.grams(a) == SaleModel.FreeSale.grams(b)
				),
				"%s piece %d is the same with the wheel" % [cut[0], k]
			)


## The disc shows its outer faces. An engine mesh gives the winding of a front face.
func _wheel_faces_point_out() -> void:
	var box := BoxMesh.new().get_mesh_arrays()
	var corners: PackedInt32Array = box[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = box[Mesh.ARRAY_VERTEX]
	var a := points[corners[0]]
	var turn := (points[corners[1]] - a).cross(points[corners[2]] - a)
	var front := 1.0 if turn.dot(box[Mesh.ARRAY_NORMAL][corners[0]]) > 0.0 else -1.0
	var disc := PinkingWheel._disc().surface_get_arrays(0)
	points = disc[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = disc[Mesh.ARRAY_NORMAL]
	expect(points.size() == PinkingWheel.TEETH * 2 * 4 * 3, "the disc has two faces and a rim")
	var inward := 0
	var hidden := 0
	for i in range(0, points.size(), 3):
		# The disc is around the origin, so out is away from it.
		if normals[i].dot(points[i] + points[i + 1] + points[i + 2]) <= 0.0:
			inward += 1
		turn = (points[i + 1] - points[i]).cross(points[i + 2] - points[i])
		if turn.dot(normals[i]) * front <= 0.0:
			hidden += 1
	expect(inward == 0, "%d triangles of the disc point inward" % inward)
	expect(hidden == 0, "%d triangles of the disc are culled from outside" % hidden)


## Columns, the basic form, and the form with both long sides wavy.
func _wavy_long_sides_name_the_form() -> void:
	for case: Array in [
		[2, "tagliatelle", "reginette"],
		[5, "pappardelle", "pappardelle"],
		[15, "lasagna", "lasagne_ricce"],
	]:
		for wavy: Array in [
			STRAIGHT, LONG_WAVY, ALL_WAVY, [1, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1], [1, 1, 1, 0]
		]:
			var expected: String = case[2] if wavy[2] + wavy[3] == 2 else case[1]
			var sheet := _sheet(case[0], 42, wavy)
			var shape := SaleModel.recognize_pasta(sheet)
			expect(shape == expected, "%s with sides %s is %s" % [case[1], wavy, shape])
			expect(sheet.turn(1.0), "fixture turns")
			expect(SaleModel.recognize_pasta(sheet) == expected, "and the same when turned")
	var order := SaleModel.assess(_sheet(15, 42, LONG_WAVY))
	expect(order.accepted and order.shape == "lasagne_ricce", "the lasagna order takes it too")
	var thick := _sheet(2, 42, LONG_WAVY)
	thick.thickness.fill(0.0013)
	var short := _sheet(15, 30, LONG_WAVY)
	for sheet: SheetModel in [thick, short]:
		expect(SaleModel.recognize_pasta(sheet) == "", "the limits of the basic form still hold")


## Cut each form with the wheel, sell it, and find it in the book and in the save.
func _wavy_forms_are_recorded(tree: SceneTree) -> void:
	var path := _path("forms")
	var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
	for case: Array in [["reginette", 2], ["lasagne_ricce", 15]]:
		var form: String = case[0]
		while scene._free_sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
			var cut: SheetModel = _sheet(19, 42).cut_along(2, true)[1].cut_along(case[1], true)[0]
			if not scene._free_sale.pack(cut):
				break
		expect(scene._deliver(), "%s sells" % form)
		expect(
			scene._result.text.contains(SaleCopy.discovery_line(form)),
			"the delivery records %s" % form
		)
		var said := SaleCopy.free_order(scene._free_sale)
		expect(said.begins_with(SaleCopy.SHAPE_REACTIONS[form]), "the customer names %s" % form)
		expect(said.count(SaleCopy.WAVY_REACTION) == 1, "and says the line about the edge")
		scene._start_next_order()
	await _close(scene, tree)
	var book := PastaBook.new()
	ShopSave.new(path).read_into(book, SaleModel.FreeSale.new())
	expect(
		book.recorded_forms() == PastaBook.CHAPTER_ONE + ["lasagne_ricce", "reginette"],
		"the save keeps both forms"
	)
	_remove(path)
	# A bag of one form only is recognized, as for the basic forms.
	var mixed := SaleModel.FreeSale.new()
	expect(mixed.pack(_sheet(2, 42, LONG_WAVY)) and mixed.pack(_sheet(2, 42)), "fixture mixes")
	expect(mixed.recognized_shape == "", "tagliatelle and reginette together have no name")


func _fill(sale: SaleModel.FreeSale, wavy: Array, product_name := "") -> bool:
	while sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not sale.pack(_sheet(5, 40, wavy), product_name):
			return false
	return true


func _reactions(sale: SaleModel.FreeSale) -> int:
	return SaleCopy.free_order(sale).count(SaleCopy.WAVY_REACTION)


func _reaction_line() -> void:
	for wavy: Array in [STRAIGHT, LONG_WAVY]:
		var sale := SaleModel.FreeSale.new()
		var expected := 1 if wavy == LONG_WAVY else 0
		# The named bag, the anonymous bag, and the reorder.
		for product_name in ["물결", "", ""]:
			expect(_fill(sale, wavy, product_name), "fixture fills the bag")
			expect(_reactions(sale) == 0, "no reaction before the delivery")
			expect(sale.deliver(product_name), "fixture delivers")
			expect(_reactions(sale) == expected, "reactions for %s: %d" % [wavy, expected])
			expect(sale.next_customer(), "next customer")
			expect(not sale.packed_wavy, "the next bag starts without a wavy piece")
	var one := SaleModel.FreeSale.new()
	expect(_fill(one, STRAIGHT) and one.pack(_sheet(5, 40, [0, 1, 0, 0])), "one wavy side")
	var price := one.current_bag_price()
	expect(one.deliver() and _reactions(one) == 1, "one wavy side in the bag is enough")
	expect(
		one.last_sale_price == price and price == roundi(one.packed_grams * 25.0),
		"a wavy side changes no price"
	)


func _reorder(reference: SheetModel) -> SaleModel.FreeSale:
	var sale := SaleModel.FreeSale.new()
	while sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not sale.pack(reference, "물결"):
			break
	var ok := sale.deliver("물결") and sale.next_customer()
	ok = ok and _fill(sale, STRAIGHT) and sale.deliver() and sale.next_customer()
	expect(ok and sale.is_reorder(), "fixture reaches the reorder")
	return sale


func _reorder_compares_edges() -> void:
	var sale := _reorder(_sheet(5, 40, LONG_WAVY))
	expect(sale.pack_reason(_sheet(5, 40, LONG_WAVY)) == "", "a true copy is accepted")
	expect(sale.pack_reason(_sheet(5, 40)) == "wavy_long_2", "straight long sides are refused")
	expect(not sale.pack(_sheet(5, 40)) and sale.packed_grams == 0.0, "and not packed")
	expect(sale.pack_reason(_sheet(5, 40, [0, 0, 1, 0])) == "wavy_long_2", "so is one wavy side")
	expect(sale.pack_reason(_sheet(5, 40, ALL_WAVY)) == "wavy_short_0", "and wavy short sides")
	expect(sale.pack_reason(_sheet(5, 20)) == "too_short", "a size reason comes first")
	expect(
		SaleCopy.refusal("wavy_long_2", true) == "지난번 면처럼 긴 두 변이 모두 물결 모양이어야 해요.",
		"the refusal names the sides"
	)
	expect(SaleCopy.refusal("wavy_short_0", false).begins_with("먼저 담은 면처럼"), "first bag copy")
	var plain := _reorder(_sheet(5, 40))
	expect(plain.pack_reason(_sheet(5, 40, LONG_WAVY)) == "wavy_long_0", "straight means straight")
	for sides in ["long", "short"]:
		for count in 3:
			expect(SaleCopy.refusal("wavy_%s_%d" % [sides, count], true) != "", "copy for each")


func _turned_and_square_copies() -> void:
	var sale := _reorder(_sheet(5, 28, LONG_WAVY))
	var turned := _sheet(5, 28, LONG_WAVY)
	expect(turned.turn(), "fixture turns")
	expect(_sides(turned) == [1, 1, 0, 0], "its long sides are the rows now")
	expect(sale.pack_reason(turned) == "", "a turned copy is accepted")
	expect(sale.pack_reason(_sheet(28, 5, LONG_WAVY)) == "wavy_long_2", "wavy short sides are not")
	# 50 x 60 mm with wavy 60 mm sides. A copy 55 mm across with wavy 50 mm sides is within
	# the tolerance on both sides, and its wavy sides are its short ones.
	var square := _reorder(_sheet(10, 12, LONG_WAVY))
	expect(
		square.pack_reason(_sheet(11, 10, LONG_WAVY)) == "", "a copy longer the other way passes"
	)
	expect(square.pack_reason(_sheet(10, 10, LONG_WAVY)) == "", "so does a square one")
	expect(
		square.pack_reason(_sheet(13, 10, LONG_WAVY)) == "wavy_long_2",
		"a piece too long to be a turned copy does not"
	)
	expect(
		square.pack_reason(_sheet(9, 11, [1, 1, 0, 0])) == "wavy_long_2",
		"nor does one whose width is too short for the long side of a turned copy"
	)
	expect(square.pack_reason(_sheet(10, 12)) == "wavy_long_2", "straight sides still do not")
	expect(
		square.pack_reason(_sheet(10, 12, [0, 1, 1, 0])) == "wavy_long_2",
		"nor do two wavy sides that meet at a corner"
	)
	var exact := _reorder(_sheet(10, 10, LONG_WAVY))
	var other := _sheet(10, 10, LONG_WAVY)
	expect(other.turn() and exact.pack_reason(other) == "", "an exact square turns")


func _mixed_edges_take_no_name() -> void:
	var sale := SaleModel.FreeSale.new()
	expect(sale.pack(_sheet(5, 40, LONG_WAVY), "물결"), "the first piece sets the reference")
	expect(sale.pack_reason(_sheet(5, 40), "물결") == "wavy_long_2", "a named bag refuses the other")
	expect(sale.pack(_sheet(5, 40)), "without a name the bag takes it")
	expect(not sale.can_name_bag(), "and can no longer be named")
	expect(_fill(sale, LONG_WAVY) and not sale.can_deliver("물결"), "no named delivery")
	expect(sale.can_deliver(), "it sells without a name")


func _batch_follows_the_rule() -> void:
	var place := CuttingPlace.new()
	var rig := ExtruderRig.new()
	var wavy: Array[SheetMesh] = []
	for x in 2:
		wavy.append(place._add_piece(_sheet(5, 40, LONG_WAVY), Vector3(x * 0.1, 0.0, 0.0)))
	var straight := place._add_piece(_sheet(5, 40), Vector3(0.2, 0.0, 0.0))
	var first := SaleModel.FreeSale.new()
	var named := BatchPack.candidates(first, place, rig, "물결")
	expect(named.size() == 2 and not named.has(straight), "a named bag takes one kind of edge")
	place.selected = straight
	expect(BatchPack.candidates(first, place, rig, "") == [straight], "as the selected piece has")
	var reorder := _reorder(_sheet(5, 40, LONG_WAVY))
	var asked := BatchPack.candidates(reorder, place, rig, "")
	expect(asked.size() == 2 and not asked.has(straight), "a reorder offers the matching edges")
	for item: SheetMesh in asked:
		expect(reorder.pack(item.sheet), "an offered piece is packed")
	place.free()
	rig.free()


func _counter_shows_the_edges() -> void:
	var text := SaleCopy.free_order(_reorder(_sheet(5, 40, LONG_WAVY)))
	expect(text.contains("2.50") and text.contains("긴 두 변 물결"), "the wavy sides are shown")
	var plain := SaleCopy.free_order(_reorder(_sheet(5, 40)))
	expect(not plain.contains("물결") and not plain.contains("변"), "a straight product adds no text")
	var one := SaleCopy.free_order(_reorder(_sheet(5, 40, [1, 0, 0, 1])))
	expect(one.contains("긴 한 변·짧은 한 변 물결"), "one side of each kind")


func _path(label: String) -> String:
	return "user://test_pinking_%d_%s.json" % [Time.get_ticks_usec(), label]


func _remove(path: String) -> void:
	for suffix in ["", ".bak", ".tmp", ".unreadable"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _save_keeps_the_edges() -> void:
	var path := _path("edges")
	var sale := _reorder(_sheet(5, 40, [1, 0, 1, 1]))
	expect(ShopSave.new(path).write(true, PastaBook.new(), sale), "the shop is written")
	var loaded := SaleModel.FreeSale.new()
	expect(ShopSave.new(path).read_into(PastaBook.new(), loaded).status == "ok", "it loads")
	var reference := loaded.requested.reference
	expect(reference.wavy_long == 2 and reference.wavy_short == 1, "the wavy sides survive")
	expect(loaded.pack_reason(_sheet(5, 40)) == "wavy_long_2", "and the reorder still compares")
	expect(loaded.pack_reason(_sheet(5, 40, [0, 1, 1, 1])) == "", "with the same rule")
	_remove(path)


func _bad_edge_data() -> void:
	var path := _path("bad")
	var sale := _reorder(_sheet(5, 40, LONG_WAVY))
	for key in ["wavy_long", "wavy_short"]:
		for bad: Variant in [null, -1, 3, 0.5, "2", true]:
			for version in [3, 4]:
				var shop := sale.to_save()
				var piece: Dictionary = shop["products"][0]["piece"]
				piece[key] = bad
				if bad == null:
					piece.erase(key)
				var file := FileAccess.open(path, FileAccess.WRITE)
				var data := {"schema_version": version, "first_play_done": true, "book": []}
				data["shop"] = shop
				file.store_string(JSON.stringify(data))
				file.close()
				var loaded := SaleModel.FreeSale.new()
				var status: String = ShopSave.new(path).read_into(PastaBook.new(), loaded).status
				if version == 4:
					expect(status == "unreadable", "version 4 refuses %s = %s" % [key, bad])
				else:
					var straight := status == "ok" and loaded.products[0].reference.wavy_long == 0
					expect(straight, "version 3 has only straight sides")
				_remove(path)


## A free-sale scene whose book holds `forms`. The save is under its own path.
func _scene(tree: SceneTree, forms: Array, path: String) -> Play:
	var book := PastaBook.new()
	expect(book.restore(forms), "fixture records the forms")
	expect(ShopSave.new(path).write(true, book, SaleModel.FreeSale.new()), "fixture save")
	var scene := Play.new()
	scene.save_path = path
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	return scene


func _close(scene: Node, tree: SceneTree, path := "") -> void:
	scene.queue_free()
	await tree.process_frame
	if path != "":
		_remove(path)


func _bag_of(scene: Play, columns: int) -> bool:
	while scene._free_sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not scene._free_sale.pack(_sheet(columns, 42)):
			return false
	return scene._deliver()


func _wheel_opens_with_chapter_one(tree: SceneTree) -> void:
	var first := Play.new()
	tree.root.add_child(first)
	first.set_physics_process(false)
	first._book.restore(PastaBook.CHAPTER_ONE)
	first._refresh_sale()
	expect(not first._wheel_button.visible, "the first-play orders have no wheel")
	await _close(first, tree)
	var experiment := Experiment.new()
	tree.root.add_child(experiment)
	expect(not experiment._tool_buttons.has(WHEEL), "experiment 1 has no wheel")
	await _close(experiment, tree)
	var path := _path("opens")
	var scene := _scene(tree, ["lasagna", "spaghetti", "linguine", "tagliatelle"], path)
	expect(not scene._wheel_button.visible, "four forms do not open the wheel")
	expect(_bag_of(scene, 2), "a repeated form sells")
	expect(not scene._result.text.contains("핑킹 휠"), "and opens nothing")
	scene._start_next_order()
	expect(_bag_of(scene, 5), "the fifth form sells")
	expect(scene._wheel_button.visible, "the fifth form opens the wheel")
	expect(
		scene._result.text.ends_with("레시피북에 파파르델레가 기록되었어요.\n" + SaleCopy.BOTH_OPEN_LINE),
		"the delivery says so after the discovery line"
	)
	scene._start_next_order()
	expect(_bag_of(scene, 5), "another bag sells")
	expect(not scene._result.text.contains("핑킹 휠"), "the line does not come again")
	var book := PastaBook.new()
	book.restore(PastaBook.CHAPTER_ONE)
	expect(
		SaleCopy.record_lines("linguine", [true, false], book).ends_with(
			"기록되었어요.\n" + SaleCopy.WHEEL_OPEN_LINE
		),
		"the wheel has its own line when the cutter was open before"
	)
	scene._result.text = ""
	scene._record_form("farfalle")
	expect(
		scene._result.text == "\n" + SaleCopy.discovery_line("farfalle"), "nor with a later form"
	)
	await _close(scene, tree)
	var loaded := Play.new()
	loaded.save_path = path
	tree.root.add_child(loaded)
	loaded.set_physics_process(false)
	expect(loaded._wheel_button.visible, "a loaded save has the wheel")
	expect(not loaded._result.text.contains(SaleCopy.WHEEL_OPEN_LINE), "without the line")
	await _close(loaded, tree, path)


func _click(tree: SceneTree, button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	tree.root.push_input(event, true)
	event.pressed = false
	tree.root.push_input(event, true)


func _one_tool_in_hand(tree: SceneTree) -> void:
	var path := _path("hand")
	var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
	var place: CuttingPlace = scene._cutting
	scene._free_sale.extruder_owned = true
	scene._set_view(false, true)
	var piece := place._add_piece(_sheet(5, 40), Vector3(0.0, 0.0, 0.3))
	scene._place_sheet()
	await tree.process_frame
	var middle := place.bench.get_center()
	for pair: Array in [
		[scene._knife_button, scene._wheel_button, WHEEL, place._wheel, place._knife],
		[scene._wheel_button, scene._knife_button, KNIFE, place._knife, place._wheel],
	]:
		_click(tree, pair[0])
		expect(pair[0].button_pressed, "the first tool is taken")
		place.hover(middle, scene._tool_in_hand())
		expect(pair[4].visible and not pair[3].visible, "only its model shows")
		_click(tree, pair[1])
		expect(scene._tool_in_hand() == pair[2], "the second tool is in hand")
		expect(not pair[0].button_pressed, "the first one is down")
		place.hover(middle, scene._tool_in_hand())
		expect(pair[3].visible and not pair[4].visible, "the other model shows")
		_click(tree, pair[1])
		expect(scene._tool_in_hand() == NO_TOOL, "a second click puts it down")
	place.selected = piece
	for button: Button in [scene._knife_button, scene._wheel_button]:
		var actions := {
			"the roller view": scene._set_view.bind(false, false),
			"the extruder view": scene._set_view.bind(true, false),
			"the next customer": _next_customer.bind(scene),
			"a reset": scene._reset,
		}
		for label: String in actions:
			scene._set_view(false, true)
			if not place.has_pieces():
				piece = place._add_piece(_sheet(5, 40), Vector3(0.0, 0.0, 0.3))
			place.selected = piece
			scene._place_sheet()
			expect(scene._can_pack_selected(), "the hand can pack")
			expect(not scene._batch_pack_candidates().is_empty(), "and batch pack")
			button.button_pressed = true
			place.hover(middle, scene._tool_in_hand())
			expect(not scene._can_pack_selected(), "a tool in hand does not pack")
			expect(scene._batch_pack_candidates().is_empty(), "nor batch pack")
			actions[label].call()
			expect(scene._tool_in_hand() == NO_TOOL, "%s puts %s down" % [label, button.text])
			expect(not place._knife.visible and not place._wheel.visible, "and hides it")
	await _close(scene, tree, path)


func _bench_view_puts_tools_down(tree: SceneTree) -> void:
	for tool: CuttingPlace.Tool in [KNIFE, WHEEL]:
		var path := _path("bench_view")
		var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
		var button: Button = scene._tool_buttons[tool]
		# The sheet is laid out to the left of this cut.
		scene._cutting._add_piece(_sheet(2, 4), Vector3(0.0, 0.0, 0.3))
		var sheet := _sheet(10, 20)
		scene._roller = RollerModel.new(sheet)
		scene._roller.loaded = false
		scene._sheet_mesh.set_sheet(sheet)
		scene._lay_flat(scene._sheet_mesh)
		var actions := {
			"the bench view": scene._set_view.bind(false, true),
			"the view button": scene._toggle_free_view,
			"laying out": scene._lay_out,
		}
		for label: String in actions:
			scene._set_view(false, false)
			button.button_pressed = true
			scene._place_sheet()
			expect(scene._tool_in_hand() == tool, "%s is taken at the rollers" % button.text)
			actions[label].call()
			expect(scene._viewing_cutting, "%s shows the bench" % label)
			expect(scene._tool_in_hand() == NO_TOOL, "%s puts %s down" % [label, button.text])
			button.button_pressed = true
			scene._place_sheet()
			expect(scene._tool_in_hand() == tool, "the same view keeps %s" % button.text)
		expect(scene._is_laid_out(), "the sheet is laid out")
		await _close(scene, tree, path)


func _next_customer(scene: Play) -> void:
	expect(_bag_of(scene, 5), "fixture sells a bag")
	scene._start_next_order()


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


func _wheel_cuts_by_input(tree: SceneTree) -> void:
	var path := _path("input")
	var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
	var place: CuttingPlace = scene._cutting
	scene._set_view(false, true)
	place._add_piece(_sheet(10, 20), Vector3(0.0, 0.0, 0.3))
	scene._place_sheet()
	scene._wheel_button.button_pressed = true
	_drag(scene, Vector2(-0.04, 0.3), Vector2(-0.02, 0.3))
	expect(place.pieces.size() == 1, "a short drag cuts nothing, as with the knife")
	# The press is on the dough, where an empty hand would take the piece.
	_drag(scene, Vector2(-0.015, 0.3), Vector2(0.04, 0.3))
	expect(place.pieces.size() == 2, "the wheel cuts across from a press on the piece")
	expect(place.pieces.all(func(p: SheetMesh) -> bool: return p.sheet.wavy.count(1) == 1), "wavy")
	expect(place._wheel.visible and not place._knife.visible, "the wheel stays at the pointer")
	scene._knife_button.button_pressed = true
	_drag(scene, Vector2(0.0, 0.24), Vector2(0.0, 0.36))
	expect(place.pieces.size() == 4, "the knife cuts both pieces along")
	expect(
		place.pieces.all(func(p: SheetMesh) -> bool: return p.sheet.wavy.count(1) == 1),
		"and adds no wavy side"
	)
	await _close(scene, tree, path)


## A press on a tooth takes the piece that the tooth belongs to, on both sides of the line.
func _teeth_are_picked(tree: SceneTree) -> void:
	for across: bool in [true, false]:
		var place := CuttingPlace.new()
		tree.root.add_child(place)
		place.bench = Rect2(-0.5, -0.5, 1.0, 1.0)
		place._add_piece(_sheet(10, 20), Vector3.ZERO)
		var a := Vector2(-0.1, 0.0) if across else Vector2(0.0, -0.1)
		expect(place.cut(a, -a, true), "fixture cuts the sheet")
		var wrong := 0
		for piece: SheetMesh in place.pieces.duplicate():
			var first := SheetModel.Border.FIRST_ROW if across else SheetModel.Border.FIRST_COLUMN
			var far := piece.sheet.wavy[first] == 0
			var half := Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
			var line := (half.y if across else half.x) * (1.0 if far else -1.0)
			# The middles of two teeth, one to each side of the line.
			for tooth: float in [0.5, 1.5]:
				var along := tooth * WavyEdge.TOOTH + (0.02 if across else 0.04)
				var out := WavyEdge.wave(along / WavyEdge.TOOTH) * WavyEdge.DEPTH * 0.5
				var at := Vector2(along - half.x, line + out)
				if not across:
					at = Vector2(line + out, along - half.y)
				# Without the drawn scale.
				var turned := Basis.from_euler(piece.rotation)
				var world := piece.position + turned * Vector3(at.x, 0.0, at.y)
				var own := (out > 0.0) == far
				place.press(Vector2(world.x, world.z), NO_TOOL)
				if (place.selected == piece) != own or place.selected == null:
					wrong += 1
				place.release()
		expect(wrong == 0, "across=%s: %d teeth pick the other piece" % [across, wrong])
		await _close(place, tree)


## A thin piece is drawn much smaller than it is (SEAM), and a press takes what is drawn.
func _drawn_piece_is_picked(tree: SceneTree) -> void:
	var place := CuttingPlace.new()
	tree.root.add_child(place)
	place.bench = Rect2(-0.5, -0.5, 1.0, 1.0)
	place._add_piece(_sheet(10, 20), Vector3.ZERO)
	expect(place.cut(Vector2(-0.1, 0.049), Vector2(0.1, 0.049), true), "fixture cuts a sliver")
	var wrong := 0
	var tried := 0
	for x in range(-24, 25):
		for z in range(-40, 41):
			var at := Vector2(x * 0.001, 0.049 + z * 0.00005)
			var drawn: Array[SheetMesh] = []
			for piece in place.pieces:
				var local := piece.to_local(Vector3(at.x, 0.0, at.y))
				if WavyEdge.has_point(piece.sheet, Vector2(local.x, local.z)):
					drawn.append(piece)
			if drawn.size() == 1:
				tried += 1
				wrong += int(place._piece_at(at) != drawn[0])
	expect(tried > 500 and wrong == 0, "%d of %d presses take another piece" % [wrong, tried])
	await _close(place, tree)


func _wavy_piece_on_the_bench(tree: SceneTree) -> void:
	var path := _path("bench")
	var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
	var place: CuttingPlace = scene._cutting
	scene._set_view(false, true)
	var piece := place._add_piece(_sheet(5, 40, ALL_WAVY), Vector3(0.0, 0.0, 0.3))
	scene._place_sheet()
	_drag(scene, Vector2(0.0, 0.3), Vector2(0.03, 0.3))
	expect(
		place.selected == piece and scene._outline.visible, "a wavy piece is picked and outlined"
	)
	var size: Vector3 = scene._outline.scale
	expect(is_equal_approx(size.x, 0.029) and is_equal_approx(size.z, 0.204), "at its own size")
	expect(scene._measure.visible, "and measured")
	expect(scene._pack_selected() and scene._free_sale.packed_wavy, "and packed")
	var other := place._add_piece(_sheet(5, 40, ALL_WAVY), Vector3(0.0, 0.0, 0.3))
	scene._place_sheet()
	_drag(scene, Vector2(0.0, 0.3), Vector2(0.4, 0.3))
	expect(not place.pieces.has(other), "and thrown away off the bench")
	await _close(scene, tree, path)


## The order panel with the longest wavy texts stays on screen, with its button.
func _counter_fits(tree: SceneTree) -> void:
	var path := _path("fits")
	var scene := _scene(tree, PastaBook.CHAPTER_ONE, path)
	var view := tree.root.get_visible_rect()
	var sale: SaleModel.FreeSale = scene._free_sale
	scene._product_name.text = "일요일 물결 리본"
	expect(_fill(sale, [1, 0, 0, 1], "일요일 물결 리본") and scene._deliver(), "a named wavy bag sells")
	await tree.process_frame
	await tree.process_frame
	expect(_reactions(sale) == 1 and scene._order.text.contains("파파르델레군요?"), "both reactions")
	scene._free_sale.extruder_owned = true
	scene._result.text += (
		"\n" + SaleCopy.discovery_line("lasagna") + "\n" + SaleCopy.WHEEL_OPEN_LINE
	)
	scene._refresh_sale()
	await tree.process_frame
	var last := scene._result.get_parent().get_child(-1) as Control
	expect(view.encloses(last.get_global_rect()), "the longest delivery result fits")
	var next: Control = scene._next_order_button
	expect(view.encloses(next.get_global_rect()), "the next customer button fits")
	scene._start_next_order()
	expect(_fill(sale, STRAIGHT) and scene._deliver(), "the anonymous bag sells")
	scene._start_next_order()
	# The outline label of a round piece is the longest one.
	sale.requested.reference.coverage = 0.9
	sale.requested.reference.width = 0.1
	scene._refresh_sale()
	await tree.process_frame
	await tree.process_frame
	expect(scene._order.text.contains("짧은 한 변 물결"), "the reorder shows its wavy sides")
	expect(scene._order.get_line_count() == 4, "in as many lines as a straight product")
	expect(view.encloses(scene._deliver_button.get_global_rect()), "the delivery button fits")
	await _close(scene, tree, path)
