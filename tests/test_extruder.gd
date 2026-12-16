extends "res://tests/harness.gd"

const Play := preload("res://scenes/play.gd")


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_extruder_model()
	_bundle_sale_and_reorder()
	await _play_extruder_flow(tree)


func _extruder_model() -> void:
	var extruder := ExtruderModel.new()
	expect(extruder.can_load() and extruder.load_dough(), "empty extruder loads one lump")
	expect(extruder.load_dough(), "extruder accepts up to two lumps in hopper")
	expect(not extruder.load_dough(), "full 60 g hopper refuses a third lump")
	extruder.reset()
	expect(extruder.load_dough() and is_equal_approx(extruder.hopper_grams, 30.0), "starts at 30 g")
	expect(extruder.set_die(ExtruderModel.Die.LINGUINE), "die switches before extruding")
	expect(extruder.set_die(ExtruderModel.Die.SPAGHETTI), "die switches back to spaghetti")

	extruder.set_motor(true)
	expect(extruder.motor_on, "motor runs with dough in hopper")
	var total_cut_grams := 0.0
	var cuts := 0
	for _step in 5:
		extruder.set_motor(true)
		extruder.advance(3.5)
		expect(not extruder.set_die(ExtruderModel.Die.LINGUINE), "die locks while strands hang")
		var bundle := extruder.cut()
		expect(bundle != null and not bundle.tangled, "24.5 cm cut produces untangled bundle")
		if bundle != null:
			total_cut_grams += bundle.grams
			cuts += 1
	expect(cuts == 5, "30 g lump produces at least five 24.5 cm spaghetti bundles")
	expect(
		is_equal_approx(total_cut_grams + extruder.hopper_grams, 30.0),
		"hopper mass is conserved across cuts"
	)

	# Refill mid-strand so a short tail can continue extruding to full length.
	extruder.reset()
	extruder.load_dough()
	extruder.hopper_grams = 2.04
	extruder.set_motor(true)
	extruder.advance(5.0)
	expect(is_equal_approx(extruder.hanging_length, 0.10), "hopper runs out at 10 cm")
	expect(extruder.load_dough(), "can top up hopper while strands hang")
	extruder.set_motor(true)
	extruder.advance(2.0)
	expect(extruder.hanging_length > 0.23, "top-up continues extruding the same bundle")

	# Drain remaining hopper cleanly; a sub-3 cm stub clears without deadlocking.
	extruder.reset()
	extruder.load_dough()
	extruder.hopper_grams = 0.4
	extruder.set_motor(true)
	extruder.advance(2.0)
	expect(
		not extruder.motor_on and extruder.hopper_grams <= 1e-6, "motor stops when hopper empties"
	)
	expect(extruder.hanging_length < ExtruderModel.MIN_CUT_LENGTH, "fixture leaves a sub-3 cm stub")
	expect(extruder.can_cut(), "exhausted hopper allows clearing sub-3 cm stub")
	var stub := extruder.cut()
	expect(stub == null and extruder.hanging_length == 0.0, "sub-3 cm stub discards cleanly")
	expect(extruder.can_load(), "clearing stub unlocks reloading")

	# Tangling past 34 cm and auto-stop at 38 cm.
	extruder.load_dough()
	extruder.set_motor(true)
	extruder.advance(10.0)
	expect(extruder.hanging_tangled, "strands past 34 cm tangle")
	expect(not extruder.motor_on, "motor auto-stops at tangle cap")
	expect(
		is_equal_approx(extruder.hanging_length, ExtruderModel.TANGLE_STOP_LENGTH),
		"hanging length stops at 38 cm cap"
	)
	expect(extruder.hopper_grams > 20.0, "auto-stop preserves remaining hopper dough")
	var tangled := extruder.cut()
	expect(tangled != null and tangled.tangled, "tangled cut carries tangled flag")

	# Bench drying makes resting bundle brittle below BRITTLE_MOISTURE.
	var drying := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.25, 5.1, false)
	drying.dry(1800.0)
	expect(drying.moisture < SheetModel.BRITTLE_MOISTURE and drying.broken, "dry bundle breaks")


func _bundle_sale_and_reorder() -> void:
	var spag := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.25, 5.1, false)
	var ling := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.LINGUINE, 0.25, 5.8, false)
	var short_b := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.08, 1.6, false)
	var long_b := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.34, 6.9, false)
	var tangled := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.36, 7.3, true)
	expect(SaleModel.recognize_bundle(spag) == "spaghetti", "recognizes spaghetti bundle")
	expect(SaleModel.recognize_bundle(ling) == "linguine", "recognizes linguine bundle")
	expect(SaleModel.recognize_bundle(short_b) == "", "short bundle is not recognized")
	expect(SaleModel.recognize_bundle(long_b) == "", "long bundle is not recognized")
	expect(SaleModel.recognize_bundle(tangled) == "", "tangled bundle is not recognized")

	var sale := SaleModel.FreeSale.new()
	expect(not sale.buy_extruder(), "cannot buy extruder before earning 1500")
	sale.revenue = 1500
	sale.delivered = true
	expect(sale.buy_extruder(), "can buy extruder at revenue 1500 even when delivered")
	expect(
		sale.extruder_owned and sale.extruder_cost == 1500 and sale.expenses == 0,
		"extruder purchase tracks cost separately from dough expenses"
	)
	expect(sale.has_next_customer() and sale.next_customer(), "owned extruder keeps customer loop")
	expect(sale.is_first_bag(), "post-purchase loop opens a nameable bag")

	expect(
		sale.pack_bundle_reason(tangled, "우리 스파게티") == "tangled",
		"tangled bundle is refused with tangled reason"
	)
	expect(
		sale.pack_bundle_reason(short_b, "우리 스파게티") == "too_short_bundle",
		"sub-10 cm bundle is refused for named bag"
	)
	expect(sale.pack_bundle(spag, "우리 스파게티"), "first spaghetti bundle sets reference")
	expect(
		sale.pack_bundle_reason(ling, "우리 스파게티") == "different_die",
		"linguine refused in spaghetti named bag"
	)
	var short_spag := ExtruderModel.ExtrudedBundle.new(
		ExtruderModel.Die.SPAGHETTI, 0.15, 3.0, false
	)
	expect(
		sale.pack_bundle_reason(short_spag, "우리 스파게티") == "too_short",
		"shorter spaghetti reports too_short"
	)
	var sheet := SheetModel.create(10, 40, 0.005, 0.001, 1.0, 1.0)
	expect(
		sale.pack_reason(sheet, "우리 스파게티") == "different_kind",
		"sheet refused in extruded named bag with different_kind"
	)
	for _i in 3:
		expect(sale.pack_bundle(spag, "우리 스파게티"), "more spaghetti bundles fill the bag")
	expect(sale.deliver("우리 스파게티"), "named extruded bag delivers")
	expect(sale.product != null and sale.product.is_extruded(), "named product records bundle ref")

	# Intervening anonymous bag allows mixing sheets and bundles.
	expect(sale.next_customer(), "advance to intervening anonymous customer")
	expect(
		sale.pack(sheet) and sale.pack_bundle(ling) and sale.pack_bundle(ling), "anonymous mixes"
	)
	expect(sale.deliver(), "anonymous mixed bag delivers")

	# Returning customer reorders the named extruded product.
	expect(sale.next_customer() and sale.is_reorder(), "returning customer arrives for reorder")
	expect(
		sale.pack_reason(sheet) == "different_kind",
		"sheet refused on extruded reorder with different_kind"
	)
	expect(
		sale.pack_bundle_reason(ling) == "different_die", "wrong die refused on extruded reorder"
	)
	for _i in 4:
		expect(sale.pack_bundle(spag), "matching spaghetti fills reorder bag")
	expect(sale.deliver(), "extruded reorder delivers")
	expect(
		sale.has_next_customer() and sale.next_customer() and sale.is_first_bag(), "loop continues"
	)


func _play_extruder_flow(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame

	scene._second_order = true
	scene._sale.sales = 1
	scene._free_sale.revenue = 500
	scene._refresh_sale()
	expect(
		(
			scene._buy_extruder_button.disabled
			and scene._buy_extruder_button.text.contains("500 / 1500")
		),
		"buy button shows progress toward unlock price"
	)
	expect(scene._order.text.contains("보유 500"), "counter displays current balance")
	scene._free_sale.revenue = 1500
	scene._free_sale.delivered = true
	scene._refresh_sale()
	expect(
		(
			scene._buy_extruder_button.visible
			and not scene._buy_extruder_button.disabled
			and scene._buy_extruder_button.text.contains("구매 가능")
		),
		"buy extruder button enables at revenue 1500"
	)
	expect(scene._buy_extruder(), "scene purchases extruder")
	expect(scene._extruder_rig.visible, "extruder 3D rig appears on bench")
	expect(scene._free_sale.next_customer(), "advance to fresh customer after purchase")
	scene._refresh_sale()

	# The machine stands between the bench camera and the sheet, so only that view hides it.
	var machine := scene._extruder_rig.machine
	expect(machine.is_visible_in_tree(), "the machine shows in the roller view")
	scene._set_view(false, true)
	expect(
		scene._wants_cutting_view() and not machine.is_visible_in_tree(),
		"the bench view hides the machine"
	)
	expect(scene._extruder_rig.is_visible_in_tree(), "the rest of the rig stays for the bundles")

	# Switch to extruder view and verify input isolation.
	scene._toggle_extruder_view()
	expect(scene._extruder_view, "scene enters extruder view")
	expect(machine.is_visible_in_tree(), "the extruder view shows the machine again")
	var dial_before := scene._roller.dial
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	scene._unhandled_input(wheel)
	expect(scene._roller.dial == dial_before, "wheel does not change roller dial in extruder view")

	# Load dough, select linguine, extrude four bundles, and cut with Space.
	expect(scene._extruder_load(), "extruder loads fresh dough")
	scene._extruder_set_die(ExtruderModel.Die.LINGUINE)
	expect(scene._extruder.die == ExtruderModel.Die.LINGUINE, "die switches to linguine")
	for _i in 4:
		scene._extruder_toggle_motor(true)
		for _f in 210:
			scene._frame()
		var space := InputEventKey.new()
		space.pressed = true
		space.keycode = KEY_SPACE
		scene._unhandled_input(space)
	expect(scene._extruder_rig.bundles.size() == 4, "four linguine bundles rest on bench")

	# Leaving extruder view stops motor automatically.
	scene._extruder_toggle_motor(true)
	scene._set_view(false, true)
	expect(not scene._extruder_view and not scene._extruder.motor_on, "view switch stops motor")

	# Batch-pack all four linguine bundles and deliver anonymously for recognition dialogue.
	scene._refresh_sale()
	expect(scene._pack_matching() == 4, "batch pack collects all four linguine bundles")
	expect(scene._deliver(), "linguine anonymous bag delivers")
	expect(scene._order.text.contains("링귀니"), "anonymous buyer recognizes linguine in dialogue")
	expect(
		scene._product_name.text.is_empty(),
		"anonymous delivery does not backfill a previous product name"
	)

	# Extruding a bundle while the previous customer is gone automatically brings a new customer.
	expect(scene._free_sale.delivered, "setup: previous sale is finished")
	scene._extruder_load()
	scene._extruder.set_motor(true)
	for _i in 220:
		scene._extruder.advance(1.0 / 60.0)
	scene._extruder.set_motor(false)
	expect(scene._extruder_cut(), "extruding cuts a new bundle")
	expect(
		not scene._free_sale.delivered and scene._counter.customer_present,
		"extruding pasta brings a waiting customer automatically"
	)
	expect(not scene._pack_button.disabled, "newly extruded bundle can be packed immediately")

	# Long and short adjacent bundles do not overlap and remain independently selectable.
	var rig: ExtruderRig = scene._extruder_rig
	var long_b := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.32, 6.5)
	var short_b := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.20, 4.1)
	rig.clear_bundles()
	var b0 := rig.add_bench_bundle(long_b, scene)
	var b1 := rig.add_bench_bundle(short_b, scene)
	for _f in 15:
		rig.advance_drops()
	var p0 := b0.position
	var p1 := b1.position
	expect(
		absf(p1.x - p0.x) > ExtruderRig.BUNDLE_HIT_WIDTH,
		"adjacent bundle slots are spaced wider than their hit footprint"
	)
	expect(
		rig.press_bench(Vector2(p1.x, p1.z)) and rig.selected_bundle == b1,
		"shorter second bundle can be selected independently of a longer first bundle"
	)
	rig.release_bench(scene._cutting.bench)
	expect(rig.take_bundle(b0), "first bundle can be removed")
	b0.queue_free()
	var b2 := rig.add_bench_bundle(short_b, scene, scene._cutting.bench, scene._cutting.pieces)
	for _f in 15:
		rig.advance_drops()
	expect(
		b2.position.is_equal_approx(p0) and not b2.position.is_equal_approx(p1),
		"new bundle reuses the freed slot instead of overlapping an occupied slot"
	)

	# Bundles avoid laid-out sheet footprints and never allocate outside the bench.
	var bench: Rect2 = scene._cutting.bench
	var big_sheet := SheetModel.create(20, 100, 0.005, 0.0008, 1.0, 1.0)
	var sheet_node := scene._cutting._add_piece(big_sheet, Vector3(-0.06, 0.0, 0.22))
	var sheet_rect := Rect2(
		sheet_node.global_position.x - big_sheet.width() * 0.5,
		sheet_node.global_position.z - big_sheet.length() * 0.5,
		big_sheet.width(),
		big_sheet.length()
	)
	rig.clear_bundles()
	var placed := 0
	var all_inside := true
	var avoids_sheet := true
	for _i in 60:
		var added := rig.add_bench_bundle(short_b, scene, bench, scene._cutting.pieces)
		if added == null:
			break
		placed += 1
		var target: Vector3 = added.get_meta("target_pos")
		var half_l := short_b.length * 0.5
		var box := Rect2(
			target.x - ExtruderRig.BUNDLE_HIT_WIDTH * 0.5,
			target.z - half_l,
			ExtruderRig.BUNDLE_HIT_WIDTH,
			short_b.length
		)
		all_inside = all_inside and bench.encloses(box)
		avoids_sheet = avoids_sheet and not box.intersects(sheet_rect)
	expect(placed > 0 and placed < 60, "bench fills cleanly and stops when no free spot remains")
	expect(all_inside, "every allocated bundle hitbox stays strictly inside the bench")
	expect(avoids_sheet, "allocated bundles do not overlap laid-out sheet footprints")
	scene._cutting.clear()
	rig.clear_bundles()

	# Check movable bench rulers toggled on and off (horizontal 30 cm and vertical 60 cm).
	var rulers: BenchRulers = scene._bench_rulers
	expect(not rulers.visible, "bench rulers start stowed away")
	scene._ruler_button.button_pressed = true
	expect(rulers.visible, "ruler toggle brings out both pastry rulers")
	var start_h := rulers.horizontal.position
	expect(rulers.press(Vector2(start_h.x, start_h.z)), "horizontal 30 cm ruler can be grabbed")
	rulers.motion(Vector2(start_h.x + 0.05, start_h.z - 0.08), scene._cutting.bench)
	rulers.release()
	expect(rulers.horizontal.position.z < start_h.z - 0.05, "horizontal ruler moves across bench")

	# Check 900x600 viewport fit in extruder view.
	tree.root.size = Vector2i(900, 600)
	scene._toggle_extruder_view()
	await tree.process_frame
	expect(
		tree.root.get_visible_rect().encloses(scene._extruder_cut_button.get_global_rect()),
		"extruder controls fit in 900x600 viewport"
	)

	scene.queue_free()
	await tree.process_frame
	tree.root.size = Vector2i(1280, 720)
