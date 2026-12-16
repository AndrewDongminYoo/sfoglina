extends "res://tests/harness.gd"

const Actions := preload("res://tests/workbench_actions.gd")
const Play := preload("res://scenes/play.gd")


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_dimensions()
	_quality()
	_independent_assessment()
	_sale_once()
	_free_bag_boundary()
	_named_bag()
	_loop_without_extruder()
	_returning_customers()
	_least_recent_choice()
	_customer_rotation()
	_same_name_returns_once()
	_reserved_name_bag()
	await _piece_transfer(tree)
	_ruler_scale()
	await _play_sale(tree)
	await _named_play_sale(tree)
	await _selection_outline(tree)
	await _rolled_sheet_sale(tree)
	await _review_cases(tree)
	await _feedback_and_shortcuts(tree)


func _sheet(width: float = 0.075, length: float = 0.22) -> SheetModel:
	var sheet := SheetModel.create(15, 44, 0.005, 0.0006, 1.0, 1.0)
	sheet.cell_width = width / 15
	sheet.cell_length = length / 44
	return sheet


func _dimensions() -> void:
	for pair in [Vector2(0.055, 0.19), Vector2(0.08, 0.24), Vector2(0.22, 0.075)]:
		expect(SaleModel.assess(_sheet(pair.x, pair.y)).accepted, "accepted size %s" % pair)
	for pair in [
		Vector2(0.05, 0.22), Vector2(0.085, 0.22), Vector2(0.075, 0.185), Vector2(0.075, 0.245)
	]:
		var result := SaleModel.assess(_sheet(pair.x, pair.y))
		expect(
			not result.accepted and result.quality == "" and result.order != "",
			"sound dough can miss the order size %s" % pair
		)
	expect(SaleModel.assess(_sheet(0.075, 0.2408)).accepted, "submillimeter cut tolerance")
	expect(not SaleModel.assess(_sheet(0.075, 0.2412)).accepted, "outside cut tolerance")


func _quality() -> void:
	for thickness in [0.000999, 0.001, 0.001001]:
		var sheet := _sheet()
		sheet.thickness[0] = thickness
		var result := SaleModel.assess(sheet)
		expect(result.accepted == (thickness < 0.001), "strict thickness %.7f" % thickness)
		expect(result.quality == "", "lasagna thickness is an order criterion")
		expect(
			result.order == ("" if thickness < 0.001 else "thickness"),
			"order fits only below the strict thickness boundary"
		)
		expect(result.get("shape") == "lasagna", "thickness does not change the known outline")
	var unmixed := _sheet()
	unmixed.kneading[0] = 0.99
	expect(not SaleModel.assess(unmixed).accepted, "one unmixed pocket prevents sale")
	var layered := _sheet()
	layered.laminated[0] = 1
	expect(not SaleModel.assess(layered).accepted, "unbonded layer prevents sale")
	var broken := _sheet()
	broken.broken[0] = 1
	expect(not SaleModel.assess(broken).accepted, "broken dough prevents sale")
	var corner := _sheet()
	corner.clear_cell(0)
	expect(not SaleModel.assess(corner).accepted, "missing corner is not a rectangle")
	var hole := _sheet()
	hole.clear_cell(hole.index(25, 7))
	expect(not SaleModel.assess(hole).accepted, "hole is not a filled rectangle")
	var folded := _sheet()
	folded.folded = true
	expect(not SaleModel.assess(folded).accepted, "unpressed fold cannot be packaged")
	expect(not SaleModel.assess(null).accepted, "empty bag candidate rejected")


func _independent_assessment() -> void:
	var ribbon := _sheet(0.025, 0.25)
	ribbon.clear_cell(ribbon.index(25, 0))
	expect(ribbon.width_spread() > 0.0, "fixture has an uneven edge")
	var result := SaleModel.assess(ribbon)
	expect(result.quality == "", "uneven width is acceptable quality")
	expect(result.order == "size" and not result.accepted, "good ribbon misses the lasagna order")
	expect(result.get("shape") == "", "an unclassified ribbon can pass quality")

	var damaged := _sheet()
	damaged.broken[0] = 1
	result = SaleModel.assess(damaged)
	expect(result.quality == "broken" and not result.accepted, "damaged dough fails quality")
	expect(result.order == "", "damage does not change the order measurements")
	expect(result.get("shape") == "lasagna", "damage does not change the recognized form")
	damaged.thickness[0] = 0.0012
	result = SaleModel.assess(damaged)
	expect(
		result.quality == "broken" and result.order == "thickness",
		"one sheet can fail quality and order fit independently"
	)

	var empty := _sheet()
	for i in empty.present.size():
		empty.clear_cell(i)
	result = SaleModel.assess(empty)
	expect(result.quality == "empty" and result.order == "empty", "empty dough cannot fit an order")
	expect(result.get("shape") == "", "empty dough has no known form")


func _sale_once() -> void:
	var sale := SaleModel.new()
	expect(not sale.deliver() and sale.sales == 0, "no delivery before packaging")
	expect(not sale.pack(_sheet(0.01)) and sale.bag == null, "invalid piece not consumed")
	var sheet := _sheet()
	expect(sale.pack(sheet) and sale.bag == sheet, "valid sheet enters bag")
	expect(not sale.pack(sheet), "same bag cannot be packed twice")
	expect(not sale.pack(_sheet()), "another piece cannot replace packed sheet")
	expect(sale.deliver() and sale.sales == 1 and sale.bag == null, "one delivery records sale")
	expect(not sale.deliver() and sale.sales == 1, "repeated delivery cannot add sale")
	expect(not sale.pack(sheet), "completed order cannot sell again")
	sale.reset()
	expect(sale.sales == 0 and sale.bag == null, "new session clears bag and sale")
	expect(sale.pack(_sheet()), "new session accepts a fresh bag")


func _free_bag_boundary() -> void:
	var bag := SaleModel.FreeSale.new()
	var sheet := SheetModel.create(10, 20, 0.005, 0.004, 1.0, 1.0)
	var weight := SaleModel.FreeSale.grams(sheet)
	expect(is_equal_approx(weight, 20.0), "50 by 100 by 4 mm weighs approximately 20 g")
	sheet.dry(840.0, false)
	expect(sheet.mean_moisture() < 1.0, "fixture loses moisture")
	expect(SaleModel.FreeSale.grams(sheet) == weight, "moisture loss does not change the estimate")
	expect(bag.pack(sheet) and bag.can_deliver(), "20 g qualifies at the boundary")
	expect(bag.deliver() and bag.revenue == 500, "a qualifying 20 g bag credits the base price")
	expect(not bag.pack(sheet) and not bag.buy_dough(), "the completed sale cannot take more dough")


func _named_bag() -> void:
	var bag := SaleModel.FreeSale.new()
	var boundary := SheetModel.create(1, 20, 0.005, 0.0006, 1.0, 1.0)
	var short := SheetModel.create(1, 19, 0.005, 0.0012, 1.0, 1.0)
	expect(bag.pack_reason(boundary, "리본") == "", "5 cm² is included")
	expect(bag.pack_reason(short, "리본") == "piece_area", "thickness cannot offset small area")
	var rounded := SheetModel.create(4, 6, 0.005, 0.001, 1.0, 1.0)
	for index in [0, 3, 4, 20, 23]:
		rounded.clear_cell(index)
	expect(bag.pack_reason(rounded, "리본") == "piece_area", "empty corners contribute no area")
	var reference := SheetModel.create(10, 40, 0.005, 0.001, 1.0, 1.0)
	expect(bag.pack(reference), "first piece defines the reference before the player types a name")
	expect(bag.product == null and not bag.deliver("리본"), "underweight bag creates no product")
	var thin := SheetModel.create(10, 40, 0.005, 0.0007, 1.0, 1.0)
	expect(
		bag.pack_reason(thin, "리본") == "too_thin" and not bag.pack(thin, "리본"),
		"named bag refuses a thinner piece with direction"
	)
	var thick := SheetModel.create(10, 40, 0.005, 0.0013, 1.0, 1.0)
	expect(bag.pack_reason(thick, "리본") == "too_thick", "named bag reports a thicker piece")
	var stub := SheetModel.create(10, 18, 0.005, 0.001, 1.0, 1.0)
	expect(
		bag.pack_reason(stub, "리본") == "too_short" and not bag.pack(stub, "리본"),
		"named bag refuses a much shorter piece above the area minimum"
	)
	var wide := SheetModel.create(14, 40, 0.005, 0.001, 1.0, 1.0)
	expect(bag.pack_reason(wide, "리본") == "too_wide", "named bag reports a wider piece")
	var narrow := SheetModel.create(7, 40, 0.005, 0.001, 1.0, 1.0)
	expect(bag.pack_reason(narrow, "리본") == "too_narrow", "named bag reports a narrower piece")
	var long_piece := SheetModel.create(10, 50, 0.005, 0.001, 1.0, 1.0)
	expect(bag.pack_reason(long_piece, "리본") == "too_long", "named bag reports a longer piece")
	var near := SheetModel.create(40, 12, 0.005, 0.0012, 1.0, 1.0)
	for row in 12:
		for column in range(16, 20):
			near.clear_cell(near.index(row, column))
	expect(bag.pack_reason(near, "리본") == "", "rotation and inclusive width, thickness and outline")
	for row in 12:
		near.clear_cell(near.index(row, 20))
	expect(
		bag.pack_reason(near, "리본") == "different_outline" and not bag.pack(near, "리본"),
		"different outline is refused despite equal bounds"
	)
	expect(is_equal_approx(bag.packed_grams, 10.0), "refusal leaves packed weight unchanged")
	var similar_shape := SheetModel.create(40, 12, 0.005, 0.0012, 1.0, 1.0)
	expect(bag.pack(similar_shape), "a different but compatible piece fills the unnamed bag")
	var full_width_space := String.chr(0x3000)
	var nonbreaking_space := String.chr(0x00A0)
	var entered_name := full_width_space + " 일요일 리본 " + nonbreaking_space
	expect(bag.product == null and bag.deliver(entered_name), "delivery registers a late name")
	expect(bag.product != null, "completed named sale creates a product")
	if bag.product != null:
		expect(bag.product.name == "일요일 리본", "name retains internal whitespace")
		expect(is_equal_approx(bag.product.reference.width, 0.05), "record keeps width")
		expect(is_equal_approx(bag.product.reference.length, 0.20), "record keeps length")
		expect(
			is_equal_approx(bag.product.reference.mean_thickness, 0.001), "record keeps thickness"
		)
		expect(is_equal_approx(bag.product.reference.coverage, 1.0), "record keeps outline")
	expect(not bag.deliver("다른 면"), "product delivery remains one-time")

	var mixed := SaleModel.FreeSale.new()
	expect(
		mixed.pack(short) and mixed.pack(reference) and mixed.pack(reference),
		"anonymous may mix cuts"
	)
	expect(not mixed.can_deliver("리본"), "a mixed bag cannot be named after packing")
	expect(
		mixed.deliver(full_width_space + nonbreaking_space) and mixed.product == null,
		"Unicode whitespace sells the same bag anonymously"
	)


func _fill(sale: SaleModel.FreeSale, product_name: String = "") -> bool:
	var piece := SheetModel.create(20, 40, 0.005, 0.001, 1.0, 1.0)
	return sale.pack(piece, product_name) and sale.deliver(product_name)


func _loop_without_extruder() -> void:
	var sale := SaleModel.FreeSale.new()
	expect(_fill(sale, "A") and sale.has_next_customer(), "named first bag sells")
	expect(sale.next_customer() and not sale.is_first_bag(), "anonymous customer follows")
	expect(_fill(sale) and sale.next_customer() and sale.is_reorder(), "original buyer reorders")
	expect(
		_fill(sale) and sale.has_next_customer() and not sale.extruder_owned,
		"a reorder without the extruder still brings a next customer"
	)
	expect(sale.next_customer() and sale.is_first_bag(), "the cycle starts again")
	expect(_fill(sale, "A") and sale.next_customer(), "the same name registers again")
	expect(not sale.is_first_bag() and not sale.is_reorder(), "then an anonymous customer comes")
	expect(sale.products.size() == 2, "every registered product is kept")
	if sale.products.size() == 2:
		expect(
			sale.products[0].name == "A" and sale.products[1].name == "A",
			"products keep their order and names"
		)
		expect(sale.product == sale.products[1], "the latest product is the one reordered")
	var unnamed := SaleModel.FreeSale.new()
	expect(
		_fill(unnamed) and unnamed.next_customer() and unnamed.is_first_bag(),
		"an unnamed first bag is followed by another nameable bag"
	)


## A sale whose returning visits always come when a nameable bag would.
func _returning_sale() -> SaleModel.FreeSale:
	var sale := SaleModel.FreeSale.new()
	sale.rng = RandomNumberGenerator.new()
	sale.rng.seed = 7
	sale.return_chance = 1.0
	return sale


func _returning_customers() -> void:
	var sale := _returning_sale()
	expect(
		_fill(sale) and sale.next_customer() and sale.is_first_bag(),
		"without a product no one comes back"
	)
	expect(_fill(sale, "A"), "A is named")
	var a := sale.product
	expect(a != null and a.buyer == sale.customer, "a product records its buyer")
	expect(
		sale.next_customer() and not sale.is_first_bag() and not sale.is_reorder(),
		"the anonymous customer still comes between a named sale and its reorder"
	)
	expect(sale.customer != a.buyer, "the anonymous customer is not the buyer")
	expect(_fill(sale) and sale.next_customer(), "the anonymous bag sells")
	expect(
		sale.is_reorder() and not sale.returning and sale.requested == a,
		"the reorder of the product just named comes first"
	)
	expect(sale.customer == a.buyer, "the buyer comes back for the reorder")
	expect(
		_fill(sale) and sale.next_customer() and sale.is_first_bag(),
		"the buyer just served is not asked back at once"
	)
	expect(_fill(sale, "B"), "B is named")
	var b := sale.product
	expect(
		sale.next_customer() and _fill(sale) and sale.next_customer() and sale.requested == b,
		"B is reordered"
	)
	expect(_fill(sale) and sale.next_customer(), "B's reorder sells")
	expect(
		sale.returning and sale.is_reorder() and sale.requested == a,
		"a customer comes back for the earlier product"
	)
	expect(sale.customer == a.buyer, "the earlier product's buyer comes back")
	expect(
		Play.SaleCopy.reorder_line(sale).begins_with("오랜만이에요. 예전에 샀던 ‘A’"),
		"the returning customer says it has been a while and names the product"
	)
	var other := SheetModel.create(15, 37, 0.005, 0.001, 1.0, 1.0)
	expect(not sale.pack(other), "a returning bag uses the reorder piece rules")
	var a_sold := a.last_sold
	expect(_fill(sale) and a.last_sold > a_sold, "a returning sale updates the last sale")
	expect(
		sale.next_customer() and sale.returning and sale.requested == b,
		"the product sold longest ago comes back next"
	)
	sale.return_chance = 0.0
	expect(
		_fill(sale) and sale.next_customer() and sale.is_first_bag(),
		"without the roll a nameable bag comes"
	)


func _least_recent_choice() -> void:
	var sale := SaleModel.FreeSale.new()
	expect(_fill(sale, "A") and sale.next_customer(), "A is named")
	expect(_fill(sale) and sale.next_customer() and _fill(sale), "A is reordered")
	expect(sale.next_customer() and _fill(sale, "B") and sale.next_customer(), "B is named")
	expect(_fill(sale) and sale.next_customer() and _fill(sale), "B is reordered")
	# Neither buyer is at the counter, so only the last sale decides.
	var away := (sale.customer + 1) % SaleModel.FreeSale.CUSTOMER_COUNT
	for item in sale.products:
		item.buyer = away
	sale.rng = RandomNumberGenerator.new()
	sale.return_chance = 1.0
	expect(
		(
			sale.products[0].last_sold < sale.products[1].last_sold
			and sale.next_customer()
			and sale.requested == sale.products[0]
		),
		"the product sold longest ago is asked for"
	)


func _customer_rotation() -> void:
	var sale := SaleModel.FreeSale.new()
	var seen := {}
	var ok := true
	for index in 12:
		var previous := sale.customer
		seen[previous] = true
		var product_name := "N%d" % index if index % 3 == 0 else ""
		ok = ok and _fill(sale, product_name) and sale.next_customer()
		if not sale.is_reorder():
			ok = ok and sale.customer != previous
	expect(ok, "a new customer is never the customer just served")
	expect(seen.size() == SaleModel.FreeSale.CUSTOMER_COUNT, "customers rotate through every face")


func _same_name_returns_once() -> void:
	var sale := SaleModel.FreeSale.new()
	var wide := SheetModel.create(24, 40, 0.005, 0.001, 1.0, 1.0)
	expect(_fill(sale, "A"), "A is named")
	expect(
		sale.next_customer() and _fill(sale) and sale.next_customer() and _fill(sale),
		"A is reordered"
	)
	expect(sale.next_customer() and _fill(sale, "B"), "B is named")
	expect(
		sale.next_customer() and _fill(sale) and sale.next_customer() and _fill(sale),
		"B is reordered"
	)
	expect(
		sale.next_customer() and sale.pack(wide, "A") and sale.deliver("A"),
		"A is named again with other measurements"
	)
	var latest := sale._latest_products()
	expect(
		latest.size() == 2 and latest[0] == sale.products[2] and latest[1] == sale.products[1],
		"a name registered again counts once, with its latest measurements"
	)


func _reserved_name_bag() -> void:
	var sale := SaleModel.FreeSale.new()
	var sheet := SheetModel.create(20, 40, 0.005, 0.001, 1.0, 1.0)
	expect(sale.pack_reason(sheet, "파파르델레") == "reserved_name", "a book name is refused")
	expect(not sale.pack(sheet, "파파르델레"), "a book name packs nothing")
	expect(sale.packed_grams == 0.0, "the refused bag stays empty")
	expect(sale.pack(sheet, ""), "an unnamed piece packs")
	expect(not sale.can_deliver("Pappardelle"), "a book name cannot be delivered")
	expect(not sale.deliver("Pappardelle") and sale.product == null, "no product takes it")
	expect(sale.can_deliver(""), "the bag still sells without a name")
	var bundle := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.22, 4.5)
	expect(
		SaleModel.FreeSale.new().pack_bundle_reason(bundle, "spaghetti") == "reserved_name",
		"a book name is refused for a bundle too"
	)


func _piece_transfer(tree: SceneTree) -> void:
	var place := CuttingPlace.new()
	place.bench = Rect2(-0.5, -0.5, 1.0, 1.0)
	tree.root.add_child(place)
	var piece := place._add_piece(_sheet(), Vector3.ZERO)
	var other := place._add_piece(_sheet(), Vector3(0.2, 0.0, 0.0))
	expect(place.press(Vector2.ZERO, CuttingPlace.Tool.NONE), "select sheet by pointer")
	expect(place.selected == piece, "pressed sheet is selected")
	expect(not place.take_piece(piece), "dragged sheet cannot be packaged")
	place.release()
	expect(place.selected == piece, "selection remains after release")
	expect(place.take_piece(piece), "resting sheet transfers")
	expect(
		not place.pieces.has(piece) and piece.get_parent() == null,
		"transferred sheet no longer belongs to cutting place"
	)
	expect(place.selected == null and place.pieces.has(other), "other pieces remain")
	expect(not place.take_piece(piece), "transfer happens once")
	if piece.get_parent() == null:
		piece.free()
	place.press(Vector2(0.2, 0.0), CuttingPlace.Tool.NONE)
	place.motion(Vector2(2.0, 2.0))
	place.release()
	expect(place.selected == null and place.pieces.is_empty(), "discard clears selection")
	place.queue_free()
	await tree.process_frame


func _ruler_scale() -> void:
	var ruler := MeasuringRuler.new()
	ruler.set_length(0.25)
	var zero := ruler.get_node_or_null("Marks/Cm0") as Node3D
	var ten := ruler.get_node_or_null("Marks/Cm10") as Node3D
	var end := ruler.get_node_or_null("Marks/Cm25") as Node3D
	expect(zero != null and ten != null and end != null, "ruler shows centimeter marks")
	if zero != null and ten != null and end != null:
		expect(
			is_equal_approx(zero.position.distance_to(ten.position), 0.10),
			"ten centimeters on ruler equal 0.10 world meters"
		)
		expect(
			is_equal_approx(zero.position.distance_to(end.position), 0.25),
			"25 centimeter mark equals the cut length"
		)
		ruler.set_length(0.08)
		expect(not ten.visible and not end.visible, "shorter ruler hides old marks")
	ruler.free()


func _play_sale(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var place: CuttingPlace = scene._cutting
	var bad := place._add_piece(_sheet(0.01), Vector3.ZERO)
	place.press(Vector2.ZERO, CuttingPlace.Tool.NONE)
	place.release()
	expect(not scene._pack_selected() and place.pieces.has(bad), "bad package keeps piece")
	place.clear()
	await tree.process_frame
	var piece := place._add_piece(_sheet(), Vector3.ZERO)
	var scrap := place._add_piece(_sheet(0.01), Vector3(0.1, 0.0, 0.0))
	place.press(Vector2.ZERO, CuttingPlace.Tool.NONE)
	expect(not scene._pack_selected(), "play refuses packaging during drag")
	place.release()
	expect(scene._pack_selected(), "play packages a qualifying uncut sheet")
	expect(scene._sale.bag != null and not place.pieces.has(piece), "bag owns packaged sheet")
	expect(place.pieces.has(scrap), "packaging leaves scraps")
	expect(not scene._pack_selected(), "play cannot repackage stale selection")
	expect(scene._deliver(), "play delivers bag")
	expect(not scene._deliver() and scene._sale.sales == 1, "play delivery is one-time")
	expect(place.pieces.has(scrap), "delivery leaves scraps for free cutting")
	scene._reset()
	expect(
		scene._sale.sales == 0 and scene._sale.bag == null and place.pieces.is_empty(),
		"new session resets sale and workbench together"
	)
	scene.queue_free()
	await tree.process_frame


func _named_play_sale(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var name_field := scene.find_child("ProductName", true, false) as LineEdit
	expect(
		name_field != null and not name_field.visible, "name field is hidden during lasagna orders"
	)
	if name_field == null:
		scene.queue_free()
		await tree.process_frame
		return
	scene._second_order = true
	scene._sale.sales = 1
	scene._refresh_sale()
	expect(name_field.visible and name_field.editable, "name field opens in free sale")
	await tree.process_frame
	_click(tree, name_field)
	var typed_name := "  Sunday ribbon  "
	for index in typed_name.length():
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = typed_name.unicode_at(index)
		tree.root.push_input(key, true)
	expect(name_field.text == typed_name, "the game's input enters the name in the field")
	var place: CuttingPlace = scene._cutting
	var bad := place._add_piece(SheetModel.create(1, 10, 0.005, 0.001, 1.0, 1.0), Vector3.ZERO)
	place.selected = bad
	expect(
		not scene._pack_selected() and place.pieces.has(bad), "named refusal retains selected cut"
	)
	expect(scene._result.text.contains("5 cm²"), "named refusal tells the player the minimum")
	var good := place._add_piece(SheetModel.create(20, 40, 0.005, 0.001, 1.0, 1.0), Vector3.ZERO)
	place.selected = good
	expect(scene._pack_selected(), "named bag takes a qualifying cut")
	await tree.process_frame
	expect(tree.root.get_visible_rect().encloses(name_field.get_global_rect()), "name field fits")
	var button: Button = scene._deliver_button
	expect(tree.root.get_visible_rect().encloses(button.get_global_rect()), "named delivery fits")
	_click(tree, button)
	var bag := scene._free_sale
	expect(
		bag.product != null and bag.product.name == "Sunday ribbon", "scene records the typed name"
	)
	expect(
		not name_field.editable and scene._result.text.contains("이름"), "scene confirms registration"
	)
	expect(
		scene._order.text.contains("처음 듣는 이름인데"),
		"first named delivery shows a warm customer reaction"
	)
	await _returning_customer(scene, tree)
	scene._reset()
	bag = scene._free_sale
	expect(bag.product == null and name_field.text.is_empty(), "restart clears product and name")

	scene._second_order = true
	scene._sale.sales = 1
	var small_piece := SheetModel.create(1, 10, 0.005, 0.001, 1.0, 1.0)
	var large_piece := SheetModel.create(20, 40, 0.005, 0.004, 1.0, 1.0)
	expect(bag.pack(small_piece) and bag.pack(large_piece), "fixture fills a mixed anonymous bag")
	scene._refresh_sale()
	await tree.process_frame
	_click(tree, name_field)
	var key := InputEventKey.new()
	key.pressed = true
	key.unicode = "x".unicode_at(0)
	tree.root.push_input(key, true)
	await tree.process_frame
	expect(button.disabled and scene._result.text.contains("이름을 비워"), "mixed bag explains recovery")
	expect(not scene._counter.sealed, "a name that blocks delivery hides the sticker")
	var viewport := tree.root.get_visible_rect()
	expect(viewport.encloses(name_field.get_global_rect()), "mixed bag recovery field fits")
	expect(viewport.encloses(button.get_global_rect()), "mixed bag delivery button fits")
	key = InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_BACKSPACE
	tree.root.push_input(key, true)
	expect(
		name_field.text.is_empty() and not button.disabled, "clearing the name restores delivery"
	)
	expect(scene._counter.sealed, "restoring delivery restores the sticker")
	_click(tree, button)
	expect(bag.revenue >= 500 and bag.product == null, "recovered bag sells anonymously")
	expect(scene._counter.sealed, "the delivered bag keeps its sticker")
	expect(scene._next_order_button.visible, "an anonymous sale still brings a next customer")
	_click(tree, scene._next_order_button)
	expect(
		bag.is_first_bag() and not bag.is_reorder() and bag.product == null,
		"anonymous sale opens a fresh customer without scheduling a reorder"
	)
	scene.queue_free()
	await tree.process_frame


func _returning_customer(scene: Play, tree: SceneTree) -> void:
	var next := scene._next_order_button
	var bag := scene._free_sale
	var place: CuttingPlace = scene._cutting
	var product := bag.product
	var ready := next.visible and not next.disabled
	expect(ready, "named delivery lets the player serve another customer")
	if not ready:
		return
	var view := tree.root.get_visible_rect()
	var dialogue := scene._reorder_dialogue
	var counter_position := scene._customer.position
	expect(not dialogue.visible, "registration does not announce a reorder")
	var retained := place._add_piece(
		SheetModel.create(18, 37, 0.005, 0.0009, 1.0, 1.0), Vector3.ZERO
	)
	var rolling := scene._roller.sheet
	await tree.process_frame
	_click(tree, next)
	expect(
		bag.packed_grams == 0.0 and bag.revenue == 500,
		"next bag starts empty with retained revenue"
	)
	expect(not scene._product_name.visible, "the intervening bag is anonymous")
	expect(not dialogue.visible, "the anonymous customer does not ask for it")
	expect(
		scene._counter.customer_kind == Play.Counter.CustomerKind.ANONYMOUS,
		"intervening buyer is visually distinguished as a new customer"
	)
	expect(
		scene._counter.portrait_index != product.buyer,
		"intervening buyer uses a different customer portrait"
	)
	expect(not scene._counter.sealed, "the next customer starts without a sticker")
	expect(
		place.pieces.has(retained) and scene._roller.sheet == rolling, "next customer keeps dough"
	)
	expect(not next.visible and not scene._deliver(), "cannot skip the intervening sale")
	# The retained small cut and a differently shaped cut can share the anonymous bag.
	place.selected = place.pieces[0]
	expect(scene._pack_selected(), "anonymous bag admits the offcut")
	var filler := place._add_piece(
		SheetModel.create(20, 40, 0.005, 0.001, 1.0, 1.0), Vector3(0.15, 0.0, 0.0)
	)
	place.selected = filler
	expect(scene._pack_selected() and scene._deliver(), "deliver the intervening anonymous bag")
	expect(
		bag.product == product and bag.revenue >= 1000, "anonymous sale keeps the original record"
	)
	await tree.process_frame
	_click(tree, next)
	expect(not next.visible and not scene._product_name.visible, "reorder uses the saved name")
	expect(scene._customer.position == counter_position, "counter stays in place for the reorder")
	expect(
		dialogue.visible and dialogue.text.contains("‘Sunday ribbon’"),
		"the returning customer says the exact saved product name"
	)
	expect(
		(
			scene._order.text.contains("10.00")
			and scene._order.text.contains("20.00")
			and scene._order.text.contains("1.00")
			and scene._order.text.contains("반듯한 모양")
			and not scene._order.text.contains("윤곽 채움")
		),
		"counter shows readable original measurements without raw coverage percent"
	)
	expect(
		scene._counter.customer_kind == Play.Counter.CustomerKind.RETURNING,
		"returning buyer is visually distinguished as a regular"
	)
	expect(
		scene._counter.portrait_index == product.buyer,
		"returning buyer brings back the original named-bag customer portrait"
	)
	expect(
		place.pieces.has(retained) and scene._roller.sheet == rolling, "return keeps the same dough"
	)
	var mismatch := place._add_piece(
		SheetModel.create(15, 37, 0.005, 0.001, 1.0, 1.0), Vector3(0.15, 0.0, 0.0)
	)
	place.selected = mismatch
	expect(not scene._pack_selected() and bag.packed_grams == 0.0, "first reorder cut must match")
	expect(
		scene._result.text.contains("폭이 좁아요"),
		"reorder refusal names the mismatched dimension and direction"
	)
	place.selected = retained
	expect(scene._pack_selected(), "matching cuts made before the reorder can be packed")
	expect(not scene._deliver(), "a matching cut below 20 g cannot fulfill the reorder")
	place.selected = mismatch
	expect(
		not scene._pack_selected() and place.pieces.has(mismatch),
		"later cuts still compare with the original, and refusals stay on the bench"
	)
	place.selected = place._add_piece(
		SheetModel.create(18, 37, 0.005, 0.0009, 1.0, 1.0), Vector3.ZERO
	)
	expect(scene._pack_selected(), "a second matching cut can fill the bag")
	await tree.process_frame
	expect(view.encloses(dialogue.get_global_rect()), "returning customer dialogue fits")
	expect(view.encloses(scene._order.get_global_rect()), "reorder measurements fit")
	expect(view.encloses(scene._deliver_button.get_global_rect()), "reorder delivery fits")
	_click(tree, scene._deliver_button)
	expect(
		bag.revenue >= 1500 and bag.product == product,
		"reorder credits proportional sale without rewriting"
	)
	expect(not scene._counter.customer_present, "returning regular leaves after reorder delivery")
	expect(not scene._deliver() and next.visible, "customers keep coming after the reorder")
	await tree.process_frame
	_click(tree, next)
	expect(
		bag.is_first_bag() and bag.product == product,
		"after the reorder a new nameable bag opens and the product stays"
	)


func _click(tree: SceneTree, control: Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = control.get_global_rect().get_center()
	event.pressed = true
	tree.root.push_input(event, true)
	event.pressed = false
	tree.root.push_input(event, true)


func _selection_outline(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var place: CuttingPlace = scene._cutting
	place._add_piece(_sheet(), Vector3.ZERO)
	expect(place.cut(Vector2(0.0175, -0.2), Vector2(0.0175, 0.2)), "split 55 and 20 mm strips")
	var marker := scene.get_node_or_null("SelectionOutline") as MeshInstance3D
	expect(marker != null, "selected strip has a visible outline")
	if marker != null:
		var previous := Vector3.INF
		for piece in place.pieces:
			var point := Vector2(piece.position.x, piece.position.z)
			place.press(point, CuttingPlace.Tool.NONE)
			scene._refresh_sale()
			expect(not marker.visible, "outline hides while dragging")
			place.release()
			scene._refresh_sale()
			var bounds := marker.global_transform * marker.get_aabb()
			expect(marker.visible and marker.position != previous, "outline follows selected strip")
			expect(
				(
					is_equal_approx(bounds.get_center().x, piece.global_position.x)
					and bounds.size.x > piece.sheet.width()
					and bounds.size.x < piece.sheet.width() + 0.01
				),
				"outline encloses only the selected footprint"
			)
			previous = marker.position
		scene._reset()
		expect(not marker.visible, "reset clears selected outline")
	scene.queue_free()
	await tree.process_frame


func _rolled_sheet_sale(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var piece := Actions.make_lasagna(scene)
	expect(piece != null, "rolling and pointer cuts produce 75 by 250 mm lasagna")
	if piece != null:
		var point := Vector2(piece.global_position.x, piece.global_position.z)
		scene._cutting.press(point, CuttingPlace.Tool.NONE)
		scene._cutting.release()
		expect(scene._pack_selected(), "real rolled sheet satisfies sale criteria")
		expect(scene._deliver() and scene._sale.sales == 1, "real sheet completes order")
	scene.queue_free()
	await tree.process_frame


func _review_cases(tree: SceneTree) -> void:
	var padded := SheetModel.create(12, 44, 0.005, 0.0006, 1.0, 1.0)
	for row in padded.length_cells:
		padded.clear_cell(padded.index(row, 0))
	expect(SaleModel.assess(padded).accepted, "empty outer column leaves a 55 mm rectangle")
	var boundary := SheetModel.create(15, 61, 0.005, 0.0006, 1.0, 1.0)
	boundary.cell_length = 0.189 / 61.0
	expect(SaleModel.assess(boundary).accepted, "dimension boundary ignores arithmetic roundoff")
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var place: CuttingPlace = scene._cutting
	var piece := place._add_piece(_sheet(0.055), Vector3.ZERO)
	var adjacent := place._add_piece(_sheet(0.025), Vector3(-0.04, 0, 0))
	place.press(Vector2.ZERO, CuttingPlace.Tool.NONE)
	place.release()
	scene._refresh_sale()
	var ruler_left: float = scene._measure.position.x - 0.015
	var ruler_right: float = scene._measure.position.x + 0.015
	for candidate in [piece, adjacent]:
		var left: float = candidate.position.x - candidate.sheet.width() * 0.5
		var right: float = candidate.position.x + candidate.sheet.width() * 0.5
		expect(ruler_right <= left or ruler_left >= right, "ruler does not cover a bench piece")
	tree.root.size = Vector2i(900, 600)
	await tree.process_frame
	expect(scene._pack_selected(), "small window bag setup")
	await tree.process_frame
	var button: Button = scene._deliver_button
	expect(
		tree.root.get_visible_rect().encloses(button.get_global_rect()),
		"delivery control stays inside a small viewport"
	)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_global_rect().get_center()
	click.pressed = true
	tree.root.push_input(click, true)
	click.pressed = false
	tree.root.push_input(click, true)
	expect(scene._sale.sales == 1, "small-window delivery works through pointer input")
	scene.queue_free()
	await tree.process_frame
	tree.root.size = Vector2i(1280, 720)


func _feedback_and_shortcuts(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame

	var initial_dial := scene._roller.dial
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	scene._unhandled_input(wheel_up)
	expect(scene._roller.dial == initial_dial + 1, "mouse wheel up narrows the dial")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	scene._unhandled_input(wheel_down)
	expect(scene._roller.dial == initial_dial, "mouse wheel down widens the dial")

	var place: CuttingPlace = scene._cutting
	var piece := place._add_piece(_sheet(), Vector3.ZERO)
	place.selected = piece
	scene._refresh_sale()
	var space := InputEventKey.new()
	space.pressed = true
	space.keycode = KEY_SPACE
	scene._unhandled_input(space)
	expect(scene._sale.bag != null and not place.pieces.has(piece), "space key packs selected cut")
	expect(scene._pack_flights.size() == 1, "packed cut starts short flight animation")
	for _i in Play.PACK_FLIGHT_FRAMES:
		scene._frame()
	expect(scene._pack_flights.is_empty(), "flight animation clears packed piece when finished")

	var tagliatelle := SheetModel.create(2, 40, 0.005, 0.0008, 1.0, 1.0)
	var pappardelle := SheetModel.create(5, 40, 0.005, 0.0008, 1.0, 1.0)
	var thick_ribbon := SheetModel.create(5, 40, 0.005, 0.0015, 1.0, 1.0)
	expect(SaleModel.recognize_pasta(tagliatelle) == "tagliatelle", "recognizes tagliatelle")
	expect(SaleModel.recognize_pasta(pappardelle) == "pappardelle", "recognizes pappardelle")
	expect(SaleModel.recognize_pasta(_sheet()) == "lasagna", "recognizes lasagna")
	expect(SaleModel.recognize_pasta(thick_ribbon) == "", "thick ribbon is not recognized")

	scene._reset()
	scene._second_order = true
	scene._sale.sales = 1
	scene._refresh_sale()
	var roller_moisture := scene._roller.sheet.mean_moisture()
	var bench_piece := place._add_piece(
		SheetModel.create(5, 40, 0.005, 0.0008, 1.0, 1.0), Vector3.ZERO
	)
	var bench_moisture := bench_piece.sheet.mean_moisture()
	scene._physics_process(10.0)
	expect(
		scene._roller.sheet.mean_moisture() < roller_moisture,
		"free making dries dough at the roller"
	)
	expect(
		bench_piece.sheet.mean_moisture() < bench_moisture, "free making dries pieces on the bench"
	)

	place.clear()
	var scrap := place._add_piece(
		SheetModel.create(1, 8, 0.005, 0.0008, 1.0, 1.0), Vector3(-0.08, 0.0, 0.0)
	)
	var first_ribbon: SheetMesh = null
	for idx in 3:
		var ribbon := place._add_piece(
			SheetModel.create(5, 80, 0.005, 0.0008, 1.0, 1.0), Vector3(0.02 * idx, 0.0, 0.0)
		)
		if first_ribbon == null:
			first_ribbon = ribbon
	place.selected = first_ribbon
	scene._refresh_sale()
	expect(
		scene._pack_all_button.visible and not scene._pack_all_button.disabled,
		"batch pack button activates for matching ribbons"
	)
	expect(scene._pack_all_button.text.contains("(3)"), "batch pack button shows matching count")
	expect(scene._pack_matching() == 3, "batch pack packs all three matching ribbons at once")
	expect(place.pieces.has(scrap), "batch pack leaves unlike offcuts on the bench")
	expect(scene._deliver(), "pappardelle anonymous bag delivers")
	expect(
		scene._order.text.contains("파파르델레"), "anonymous customer recognizes pappardelle in dialogue"
	)

	scene.queue_free()
	await tree.process_frame
