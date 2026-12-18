extends "res://tests/harness.gd"

const Play := preload("res://scenes/play.gd")
const SaleCopy := preload("res://presentation/sale_copy.gd")
const SAVE := "user://test_farfalle_shop.json"


func run(tree: SceneTree) -> void:
	_recognition()
	var book := PastaBook.new()
	book.restore(PastaBook.CHAPTER_ONE)
	var shop := ShopSave.new(SAVE)
	expect(shop.write(true, book, SaleModel.FreeSale.new()), "free-sale fixture saves")
	var scene := Play.new()
	scene.save_path = SAVE
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	scene._set_view(false, true)
	var place: CuttingPlace = scene._cutting
	var origin := place.center
	var piece := _add_piece(place, origin)
	var neighbor := _add_piece(place, origin + Vector2(0.06, 0))
	scene._place_sheet()
	var flat := _vertices(piece)
	expect(SaleModel.recognize_pasta(piece.sheet) == "", "a flat rectangle is not farfalle")

	_press(scene, piece)
	for frame in 16:
		scene._frame()
	expect(_vertices(piece) != flat, "the piece pleats during the hold")
	_release(scene, piece)
	expect(_vertices(piece) == flat, "releasing early restores the flat mesh")
	expect(SaleModel.recognize_pasta(piece.sheet) == "", "early release does not make farfalle")
	_press(scene, piece)
	for frame in 12:
		scene._frame()
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(piece.global_position + Vector3(0.01, 0, 0))
	scene._input(motion)
	scene._unhandled_input(motion)
	for frame in 45:
		scene._frame()
	expect(_vertices(piece) == flat, "moving the hand cancels the pleat before a long drag")
	_release(scene, piece)

	_hold(scene, piece)
	var finished := _vertices(piece)
	expect(finished != flat, "the finished shape stays visible after release")
	expect(SaleModel.recognize_pasta(piece.sheet) == "farfalle", "a complete hold makes farfalle")
	expect(SaleModel.recognize_pasta(neighbor.sheet) == "", "only the held piece changes")
	expect(place._piece_at(origin) == piece, "the pinched waist can still be selected")
	expect(
		place._piece_at(origin + Vector2(0.008, 0)) == null,
		"the space beside the narrower waist no longer selects the piece"
	)
	_hold(scene, piece)
	expect(_vertices(piece) == finished, "holding again leaves the finished piece alone")
	expect(piece.sheet.cut_along(2).is_empty(), "the knife cannot cut the finished piece along")
	expect(piece.sheet.cut_across(0.025, true).is_empty(), "the pinking wheel cannot cut it across")

	var sale: SaleModel.FreeSale = scene._free_sale
	for i in 7:
		expect(sale.pack(piece.sheet, "나비면"), "packs a matching piece")
	expect(not sale.can_deliver("나비면"), "below 10 g the bag stays open")
	scene._product_name.text = "나비면"
	expect(scene._pack_selected(), "the workbench packs the piece that reaches 10 g")
	expect(SaleCopy.free_order(sale).contains("/ 10 g"), "the counter shows the farfalle minimum")
	expect(sale.pack_reason(neighbor.sheet, "나비면") == "needs_pinch", "the name compares the pinch")
	var mixed := SaleModel.FreeSale.new()
	for i in 8:
		mixed.pack(piece.sheet)
	mixed.pack(neighbor.sheet)
	expect(not mixed.can_deliver(), "a mixed bag still needs 20 g")
	expect(scene._deliver(), "delivers the farfalle bag at 10 g")
	expect(sale.last_sale_price == 275, "11 g sells for 275")
	expect(scene._book.is_recorded("farfalle"), "delivery records farfalle")
	var loaded := SaleModel.FreeSale.new()
	expect(shop.read_into(PastaBook.new(), loaded).status == "ok", "the delivery save loads")
	for i in 15:
		loaded.pack(piece.sheet)
	expect(loaded.deliver() and loaded.next_customer(), "the anonymous visit leads to a reorder")
	expect(
		loaded.pack_reason(neighbor.sheet) == "needs_pinch",
		"the restored reorder refuses a flat copy"
	)
	expect(loaded.pack_reason(piece.sheet) == "", "the restored reorder accepts a pinched copy")
	expect(
		not SaleModel.FreeSale.matches_profile(neighbor.sheet, loaded.product.reference),
		"batch packing also skips the flat copy"
	)
	var malformed := loaded.to_save()
	malformed.products[0].piece.pinched = 1
	expect(not SaleModel.FreeSale.new().restore(malformed), "a non-boolean pinch cannot load")
	_older_product(shop, loaded.to_save())
	var whole := place._add_piece(scene._sheet_mesh.sheet, Vector3(0.0, 0.0, 0.25))
	expect(scene._laid_sheet_to_feed() == whole, "the intact laid sheet can go back to the rollers")
	whole.sheet.pinched = true
	expect(scene._laid_sheet_to_feed() == null, "a pinched sheet cannot go back to the rollers")
	scene.queue_free()
	await tree.process_frame
	DirAccess.remove_absolute(SAVE)


func _older_product(shop: ShopSave, saved_shop: Dictionary) -> void:
	saved_shop.products[0].piece.erase("pinched")
	var old := {"book": [], "first_play_done": true, "schema_version": 4, "shop": saved_shop}
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var loaded := SaleModel.FreeSale.new()
	expect(shop.read_into(PastaBook.new(), loaded).status == "ok", "a version 4 shop still loads")
	if loaded.product != null:
		var reference := loaded.product.reference
		expect(
			not reference.pinched and reference.wavy_short == 2,
			"an older name keeps its wavy sides and asks for flat pieces"
		)


func _recognition() -> void:
	for pair: Vector2i in [Vector2i(4, 8), Vector2i(5, 10), Vector2i(8, 4), Vector2i(10, 5)]:
		var sheet := SheetModel.create(pair.x, pair.y, 0.005, 0.001, 1.0, 1.0)
		sheet.wavy = PackedByteArray([1, 1, 0, 0] if pair.y > pair.x else [0, 0, 1, 1])
		var flat_volume := sheet.volume()
		expect(sheet.can_pinch, "the flat piece can be pinched")
		sheet.pinched = true
		sheet.pinched = false
		expect(sheet.pinched and not sheet.can_pinch, "a completed pinch stays")
		expect(SaleModel.recognize_pasta(sheet) == "farfalle", "each orientation and limit counts")
		expect(sheet.volume() == flat_volume, "pinching keeps all the dough")
		sheet.wavy.fill(1)
		expect(SaleModel.recognize_pasta(sheet) == "", "wavy long sides rule out farfalle")
	var dry := SheetModel.create(4, 8, 0.005, 0.001, 0.5, 1.0)
	dry.pinched = true
	expect(not dry.pinched, "brittle dough cannot be pinched")
	var rounded := SheetModel.create(5, 12, 0.005, 0.001, 1.0, 1.0)
	rounded.clear_cell(rounded.index(0, 0))
	rounded.clear_cell(rounded.index(11, 4))
	var partly_wavy := rounded.cut_across(0.005, true)[1].cut_across(0.050, true)[0]
	partly_wavy.pinched = true
	expect(
		SaleModel.recognize_pasta(partly_wavy) == "",
		"short edges with straight sections do not qualify"
	)
	for length: int in [7, 11, 40]:
		var wrong_size := SheetModel.create(5, length, 0.005, 0.001, 1.0, 1.0)
		wrong_size.wavy = PackedByteArray([1, 1, 0, 0])
		wrong_size.pinched = true
		expect(
			SaleModel.recognize_pasta(wrong_size) == "",
			"a pinched piece of this length has no form"
		)
	var thick := SheetModel.create(4, 8, 0.005, 0.0013, 1.0, 1.0)
	thick.wavy = PackedByteArray([1, 1, 0, 0])
	thick.pinched = true
	expect(SaleModel.recognize_pasta(thick) == "", "a piece thicker than a ribbon does not qualify")
	var exact := SheetModel.create(5, 10, 0.005, 0.001, 1.0, 1.0)
	exact.wavy = PackedByteArray([1, 1, 0, 0])
	exact.pinched = true
	var sale := SaleModel.FreeSale.new()
	for i in 8:
		sale.pack(exact)
	expect(sale.deliver() and sale.last_sale_price == 250, "a 10 g bag sells for 250")


func _add_piece(place: CuttingPlace, point: Vector2) -> SheetMesh:
	var strip := SheetModel.create(5, 16, 0.005, 0.0011, 1.0, 1.0)
	var sheet := strip.cut_across(0.015, true)[1].cut_across(0.050, true)[0]
	return place._add_piece(sheet, Vector3(point.x, 0.0, point.y))


func _vertices(piece: SheetMesh) -> PackedVector3Array:
	return piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _event(scene: Play, piece: SheetMesh, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = scene._camera.unproject_position(piece.global_position)
	event.pressed = pressed
	return event


func _press(scene: Play, piece: SheetMesh) -> void:
	scene._unhandled_input(_event(scene, piece, true))


func _release(scene: Play, piece: SheetMesh) -> void:
	scene._input(_event(scene, piece, false))


func _hold(scene: Play, piece: SheetMesh) -> void:
	_press(scene, piece)
	for frame in 45:
		scene._frame()
	_release(scene, piece)
