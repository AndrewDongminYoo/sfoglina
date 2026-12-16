extends "res://tests/harness.gd"

const Actions := preload("res://tests/workbench_actions.gd")
const Play := preload("res://scenes/play.gd")


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	await _machine_states(tree)
	await _cutting_states(tree)
	await _recovery_states(tree)
	await _guidance_layout(tree)
	await _reuse_first_sheet(tree)
	await _guided_sale(tree)


func _message(scene: Node3D) -> String:
	scene._place_sheet()
	var label := scene.find_child("FirstSaleGuide", true, false) as Label
	return "" if label == null else label.text


func _sheet(thickness: float = 0.0048) -> SheetModel:
	return SheetModel.create(15, 20, 0.005, thickness, 1.0, 1.0)


func _replace(scene: Node3D, sheet: SheetModel, loaded: bool = false) -> void:
	scene._roller = RollerModel.new(sheet)
	scene._roller.loaded = loaded
	scene._sheet_mesh.set_sheet(sheet)
	if loaded:
		scene._insert(scene._sheet_mesh)
	else:
		scene._lay_flat(scene._sheet_mesh)


func _machine_states(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	_crank_clears_counter(scene)
	expect(_message(scene).contains("시계 방향"), "initial guidance teaches crank gesture")
	expect(
		scene._counter.get_global_rect().position.x >= scene._order.get_global_rect().end.x,
		"customer art sits to the right of the order"
	)
	var moisture: PackedFloat32Array = scene._roller.sheet.moisture.duplicate()
	for frame in 120:
		scene._physics_process(1.0)
	expect(scene._roller.sheet.moisture == moisture, "reading guidance does not dry first dough")
	var unmixed := _sheet()
	unmixed.kneading[0] = 0.9
	_replace(scene, unmixed)
	expect(_message(scene).contains("세 겹 접기"), "rectangle with flour still needs kneading")
	var rounded := _sheet()
	rounded.clear_cell(0)
	_replace(scene, rounded)
	expect(
		_message(scene).contains("세 겹 접기"), "mixed dough with a round corner still needs shaping"
	)
	_replace(scene, _sheet())
	var ready := _message(scene)
	expect(ready.contains("두 단계"), "mixed rectangle moves to thinning without a pass quota")
	expect(ready.contains("90° 돌리기"), "available turn explains width adjustment")
	scene._roller.turn_dial(2)
	expect(
		_message(scene).contains("다시 넣기"), "adjusted gap asks for feeding, not another reduction"
	)
	_replace(scene, _sheet(), true)
	expect(_message(scene).contains("좁혀"), "unchanged gap asks for a smaller gap")
	scene._roller.turn_dial(9)
	var before: float = scene._roller.fed
	scene._roller.crank(0.2)
	scene._frame()
	expect(scene._roller.fed == before, "excessive reduction really slips")
	expect(_message(scene).contains("넓혀"), "slipping asks to widen without removing dough")
	scene._roller.turn_dial(-7)
	expect(scene._roller.dial == 2, "slipping dial can recover with dough loaded")
	scene._roller.crank(0.2)
	scene._frame()
	expect(scene._roller.in_pass(), "recovered gap starts a real pass")
	var active := _message(scene)
	expect(active.contains("끝까지") and not active.contains("다이얼을"), "active pass asks to finish")
	var locked: int = scene._roller.dial
	scene._roller.turn_dial(1)
	expect(scene._roller.dial == locked, "guidance preserves existing in-pass dial lock")
	_replace(scene, _sheet(0.0008))
	expect(_message(scene).contains("펼치기"), "thin mixed rectangle proceeds to cutting")
	for gesture in ["_cranking", "_dialing"]:
		scene.set(gesture, true)
		expect(_message(scene).contains("마우스를 놓"), "release %s before layout" % gesture)
		scene.set(gesture, false)
	var folded := _sheet(0.0008)
	folded.letter_fold()
	_replace(scene, folded)
	expect(not _message(scene).contains("펼치기"), "folded dough must be pressed before layout")
	scene._reset()
	expect(_message(scene).contains("시계 방향"), "reset returns guidance to initial crank")
	scene.queue_free()
	await tree.process_frame


func _cutting_states(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var large := _sheet(0.0008)
	large.cell_length = 0.35 / large.length_cells
	_replace(scene, large)
	expect(scene._lay_out(), "ready sheet lays out")
	Actions.settle(scene)
	expect(_message(scene).contains("파스타 커터"), "layout introduces cutting")
	scene._cutting.clear()
	expect(_message(scene).contains("이번 주문 다시 만들기"), "no remaining dough offers a real recovery")
	var sheet := SheetModel.create(15, 44, 0.005, 0.0008, 1.0, 1.0)
	var piece: SheetMesh = scene._cutting._add_piece(sheet, Vector3.ZERO)
	scene._cutting.press(Vector2.ZERO, CuttingPlace.Tool.NONE)
	scene._cutting.release()
	expect(_message(scene).contains("선택한 면 봉투에 담기"), "valid whole sheet can skip unnecessary cuts")
	scene._knife_button.set_pressed_no_signal(true)
	expect(
		_message(scene).contains("내려"), "selected valid piece must put knife down before packaging"
	)
	scene._knife_button.set_pressed_no_signal(false)
	scene._wheel_button.set_pressed_no_signal(true)
	expect(_message(scene).contains("내려"), "the wheel in hand counts as a tool in hand too")
	scene._wheel_button.set_pressed_no_signal(false)
	piece.sheet.kneading[0] = 0.9
	expect(
		_message(scene).contains("이번 주문 다시 만들기"),
		"irreversible early layout does not suggest machine controls"
	)
	piece.sheet.kneading[0] = 1.0
	expect(scene._pack_selected(), "valid piece packages")
	expect(not scene._retry_order_button.visible, "a packed order cannot be restarted")
	expect(_message(scene).contains("손님에게 건네기"), "packed bag moves guidance to delivery")
	expect(scene._deliver(), "guided delivery succeeds")
	expect(_message(scene).contains("자유롭게"), "completed sale releases player to free play")
	expect(not scene._cutting.has_pieces(), "packing the whole sheet leaves the bench empty")
	var previous: SheetModel = scene._roller.sheet
	await tree.process_frame
	_click(tree, scene._next_order_button.get_global_rect().get_center())
	expect(
		scene._second_order and scene._roller.loaded, "empty bench starts the next order with dough"
	)
	expect(scene._roller.sheet != previous, "the fallback loads a new sheet")
	scene.queue_free()
	await tree.process_frame


func _recovery_states(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var thick := _sheet()
	thick.cell_length = 0.35 / thick.length_cells
	_replace(scene, thick)
	scene._lay_out()
	expect(scene._feed_again_button.disabled, "return waits for the sheet to finish moving")
	Actions.settle(scene)
	expect(_message(scene).contains("다시 넣기"), "premature layout offers return to the rollers")
	expect(not scene._feed_again_button.disabled, "a whole resting sheet can return to the rollers")
	if not scene._feed_again_button.disabled:
		var volume := thick.volume()
		await tree.process_frame
		_click(tree, scene._feed_again_button.get_global_rect().get_center())
		Actions.settle(scene)
		expect(scene._roller.loaded and scene._roller.sheet == thick, "the same sheet feeds again")
		expect(is_equal_approx(thick.volume(), volume), "returning the sheet keeps its volume")
		expect(not scene._cutting.has_pieces(), "return removes the cutting-place copy")
		_replace(scene, thick)
		scene._lay_out()
		Actions.settle(scene)
	if await _click_order_retry(scene, tree):
		expect(scene._roller.loaded and scene._roller.sheet != thick, "retry loads fresh dough")
		expect(not scene._cutting.has_pieces(), "retry clears the unusable sheet")
		_replace(scene, thick)
		scene._lay_out()
		Actions.settle(scene)
	scene._cutting.clear()
	var narrow := SheetModel.create(8, 60, 0.005, 0.0008, 1.0, 1.0)
	var small: SheetMesh = scene._cutting._add_piece(narrow, Vector3.ZERO)
	scene._cutting._add_piece(narrow, Vector3(0.06, 0, 0))
	expect(_message(scene).contains("이번 주문 다시 만들기"), "two 4 cm strips offer a same-order retry")
	var valid := SheetModel.create(15, 44, 0.005, 0.0008, 1.0, 1.0)
	scene._cutting._add_piece(valid, Vector3(0.14, 0, 0))
	scene._cutting.selected = small
	expect(
		_message(scene).contains("다른 면"), "small selected scrap points to usable remaining piece"
	)
	small.sheet.kneading[0] = 0.5
	var recovery := _message(scene)
	expect(
		recovery.contains("다른 면") and not recovery.contains("이번 주문 다시 만들기"),
		"bad scrap does not discard valid work"
	)
	scene.queue_free()
	await tree.process_frame


func _guidance_layout(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	tree.root.size = Vector2i(900, 600)
	await tree.process_frame
	for state in ["initial", "shaping", "thinning", "minimum_gap"]:
		if state == "shaping":
			var rounded := _sheet()
			rounded.clear_cell(0)
			_replace(scene, rounded)
		elif state == "thinning":
			_replace(scene, _sheet())
		elif state == "minimum_gap":
			_replace(scene, _sheet(0.0005), true)
			scene._roller.turn_dial(9)
		_message(scene)
		await tree.process_frame
		await tree.process_frame
		var guide := scene.find_child("FirstSaleGuide", true, false) as Label
		if guide != null:
			for control: Control in guide.get_parent().get_children():
				expect(
					tree.root.get_visible_rect().encloses(control.get_global_rect()),
					"%s guidance keeps %s inside viewport" % [state, control.get_class()]
				)
	scene.queue_free()
	await tree.process_frame
	tree.root.size = Vector2i(1280, 720)


func _guided_sale(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var next_order := scene.find_child("NextOrder", true, false) as Button
	expect(next_order == null or not next_order.visible, "next order waits for first delivery")
	expect(Actions.finish_pass(scene), "first guided pass completes")
	for attempt in 8:
		if not _message(scene).contains("세 겹 접기"):
			break
		expect(scene._letter_fold(), "guide's letter fold is available")
		expect(Actions.feed_again(scene), "folded dough feeds")
		expect(Actions.finish_pass(scene), "folding pass completes")
	expect(_message(scene).contains("두 단계"), "bounded shaping reaches thinning guidance")
	for attempt in 5:
		if scene._roller.sheet.thickest() < 0.001:
			break
		scene._roller.turn_dial(2)
		expect(Actions.feed_again(scene), "thinning dough feeds")
		expect(Actions.finish_pass(scene), "recommended two-setting reduction completes")
	expect(_message(scene).contains("펼치기"), "guided route reaches cutting readiness")
	expect(scene._lay_out(), "guided sheet lays out")
	Actions.settle(scene)
	scene._knife_button.set_pressed_no_signal(true)
	var line: PackedVector2Array = scene._cutting.laid_line(false, 0.075)
	Actions.cut_line(scene, line[0], line[1])
	var piece := Actions.longest(scene)
	expect(piece != null, "guided dough supplies 75 mm strip")
	if piece != null:
		Actions.across(scene, piece, 0.22)
	scene._knife_button.set_pressed_no_signal(false)
	var candidate: SheetMesh = null
	for cut_piece in scene._cutting.pieces:
		if SaleModel.assess(cut_piece.sheet).accepted:
			candidate = cut_piece
	expect(candidate != null, "guided route produces saleable lasagna")
	if candidate != null:
		var point := Vector2(candidate.position.x, candidate.position.z)
		scene._cutting.press(point, CuttingPlace.Tool.NONE)
		scene._cutting.release()
		expect(scene._pack_selected() and scene._deliver(), "guided route completes first sale")
		expect(scene._cutting.has_pieces(), "sale preserves scraps for play")
		var scrap := Actions.longest(scene)
		expect(scrap != null, "first delivery leaves a strip for free cutting")
		if scrap != null:
			var count: int = scene._cutting.pieces.size()
			scene._knife_button.set_pressed_no_signal(true)
			Actions.across(scene, scrap, scrap.sheet.length() * 0.5)
			expect(scene._cutting.pieces.size() > count, "knife still cuts after delivery")
			scene._knife_button.set_pressed_no_signal(false)
	var label := scene.find_child("FirstSaleGuide", true, false) as Label
	if label != null:
		tree.root.size = Vector2i(900, 600)
		await tree.process_frame
		expect(
			tree.root.get_visible_rect().encloses(label.get_global_rect()),
			"guidance stays in viewport"
		)
	await _second_order(scene, tree)
	scene.queue_free()
	await tree.process_frame
	tree.root.size = Vector2i(1280, 720)


func _second_order(scene: Play, tree: SceneTree) -> void:
	var next_order := scene.find_child("NextOrder", true, false) as Button
	var toggle := scene.find_child("OrderGuideToggle", true, false) as Button
	expect(next_order != null and next_order.visible, "first delivery offers the next order")
	expect(toggle != null and not toggle.visible, "first order does not need a guide toggle")
	if next_order == null or toggle == null:
		return
	await tree.process_frame
	expect(
		tree.root.get_visible_rect().encloses(next_order.get_global_rect()),
		"next order button fits the small viewport"
	)
	var previous: SheetModel = scene._roller.sheet
	var scraps: Array[SheetMesh] = scene._cutting.pieces.duplicate()
	_click(tree, next_order.get_global_rect().get_center())
	expect(scene._roller.sheet == previous and scene._is_laid_out(), "next order keeps the sheet")
	expect(scene._cutting.pieces == scraps, "next order keeps the previous cuts")
	expect(
		scene._sale.bag == null and scene._sale.sales == 0 and not next_order.visible,
		"new order resets the bag and cannot skip ahead again"
	)
	var guide := scene.find_child("FirstSaleGuide", true, false) as Label
	expect(toggle.visible and not guide.visible, "second order hides instructions by default")
	expect(scene._order.text.contains("19~24"), "order specifications stay visible")
	var moisture: PackedFloat32Array = scene._roller.sheet.moisture.duplicate()
	for frame in 120:
		scene._physics_process(1.0)
	expect(scene._roller.sheet.moisture == moisture, "second order does not dry the dough")
	await _retry_after_small_cut(scene, tree)
	await tree.process_frame
	_click(tree, toggle.get_global_rect().get_center())
	expect(guide.visible and guide.text.contains("시계 방향"), "help reopens on the current action")
	var valid := SheetModel.create(15, 44, 0.005, 0.0008, 1.0, 1.0)
	_replace(scene, valid)
	expect(scene._lay_out(), "second order uses the regular lay-out control")
	Actions.settle(scene)
	var piece: SheetMesh = scene._cutting.pieces[0]
	_click(tree, scene._camera.unproject_position(piece.global_position))
	expect(guide.text.contains("봉투에 담기"), "open help follows the new cutting state")
	await tree.process_frame
	_click(tree, toggle.get_global_rect().get_center())
	expect(not guide.visible, "help can be folded again during the second order")
	await tree.process_frame
	_click(tree, scene._pack_button.get_global_rect().get_center())
	expect(scene._sale.bag != null, "second bag can be packed through the control")
	await tree.process_frame
	_click(tree, scene._deliver_button.get_global_rect().get_center())
	expect(scene._sale.sales == 1, "second bag can be delivered through the control")
	expect(not scene._deliver() and not next_order.visible, "second sale completes once")
	await _free_sale(scene, tree)
	var revenue := scene._free_sale.revenue
	var expenses := scene._free_sale.expenses
	scene._reset()
	expect(
		(
			scene._is_free_sale()
			and scene._free_sale.revenue == revenue
			and scene._free_sale.expenses == expenses + SaleModel.FreeSale.DOUGH_COST
			and scene._free_sale.packed_grams == 0.0
		),
		"after the first-play orders a full reset keeps the shop and buys fresh dough"
	)
	expect(not guide.visible and not toggle.visible, "the first-order help does not come back")
	expect(scene._roller.loaded and scene._cutting.pieces.is_empty(), "the reset clears the bench")


func _retry_after_small_cut(scene: Play, tree: SceneTree) -> void:
	scene._prepare_order()
	var sheet := SheetModel.create(15, 44, 0.005, 0.0008, 1.0, 1.0)
	_replace(scene, sheet)
	expect(scene._lay_out(), "second attempt sheet lays out before the cut")
	Actions.settle(scene)
	scene._knife_button.set_pressed_no_signal(true)
	var line: PackedVector2Array = scene._cutting.laid_line(false, 0.035)
	Actions.cut_line(scene, line[0], line[1])
	scene._knife_button.set_pressed_no_signal(false)
	expect(scene._cutting.pieces.size() == 2, "a real cut makes two under-width strips")
	expect(scene._feed_again_button.disabled, "a cut sheet cannot return to the rollers")
	if not await _click_order_retry(scene, tree):
		scene._prepare_order()
		return
	expect(scene._second_order and scene._sale.sales == 0, "retry stays on the second order")
	expect(scene._roller.loaded and not scene._cutting.has_pieces(), "retry clears the cut pieces")
	expect(not scene._guide.visible, "retry works with second-order guidance hidden")


func _reuse_first_sheet(tree: SceneTree) -> void:
	var scene := Play.new()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	var sheet := SheetModel.create(15, 88, 0.005, 0.0007, 1.0, 1.0)
	_replace(scene, sheet)
	expect(scene._lay_out(), "one sheet lays out for both orders")
	Actions.settle(scene)
	scene._knife_button.set_pressed_no_signal(true)
	Actions.across(scene, scene._cutting.pieces[0], 0.22)
	scene._knife_button.set_pressed_no_signal(false)
	var cuts: Array[SheetMesh] = scene._cutting.pieces.duplicate()
	expect(cuts.size() == 2, "one sheet makes two lasagna pieces")
	if cuts.size() == 2:
		_click(tree, scene._camera.unproject_position(cuts[0].global_position))
		expect(scene._pack_selected() and scene._deliver(), "first order uses the first piece")
		await tree.process_frame
		_click(tree, scene._next_order_button.get_global_rect().get_center())
		expect(scene._cutting.pieces.has(cuts[1]), "second piece survives the order transition")
		if scene._cutting.pieces.has(cuts[1]):
			_click(tree, scene._camera.unproject_position(cuts[1].global_position))
			expect(scene._pack_selected() and scene._deliver(), "second order uses the same sheet")
	scene.queue_free()
	await tree.process_frame


func _click_order_retry(scene: Play, tree: SceneTree) -> bool:
	var retry := scene.find_child("RetryOrder", true, false) as Button
	var available := retry != null and retry.visible and not retry.disabled
	expect(available, "a resting unbagged order offers a retry")
	if not available:
		return false
	await tree.process_frame
	_click(tree, retry.get_global_rect().get_center())
	return true


func _free_sale(scene: Play, tree: SceneTree) -> void:
	var supply := scene.find_child("FreeDough", true, false) as Button
	expect(supply != null and supply.visible, "second delivery opens anonymous sale")
	if supply == null:
		return
	var place: CuttingPlace = scene._cutting
	var spot := Vector3(-0.04, 0.0, 0.20)
	var scrap := place._add_piece(_weighted_sheet(0.08), spot)
	var prior: SheetModel = scene._roller.sheet
	await tree.process_frame
	_click(tree, supply.get_global_rect().get_center())
	expect(
		scene._roller.loaded and scene._roller.sheet != prior, "fresh dough goes into the roller"
	)
	expect(place.pieces.has(scrap), "fresh dough keeps the previous cuts")
	expect(supply.disabled and scene._order.text.contains("재료비 100"), "dough is charged once")
	expect(
		tree.root.get_visible_rect().encloses(supply.get_global_rect()), "supply fits the viewport"
	)
	await _front_cut_access(scene, tree)

	_click(tree, scene._camera.unproject_position(scrap.global_position))
	expect(place.selected == scrap, "old cuts can still be selected with fresh dough in the roller")
	expect(scene._selection.text.contains("8.0 g"), "selection shows estimated piece weight")
	await tree.process_frame
	_click(tree, scene._pack_button.get_global_rect().get_center())
	expect(not place.pieces.has(scrap), "free packing transfers the selected piece")
	expect(scene._order.text.contains("8.0"), "packed weight appears in the order panel")
	expect(scene._deliver_button.disabled and not scene._deliver(), "light bag cannot be delivered")

	var bad := _weighted_sheet(0.12)
	bad.broken[0] = 1
	var rejected := place._add_piece(bad, spot)
	_click(tree, scene._camera.unproject_position(rejected.global_position))
	expect(not scene._pack_selected(), "free sale rejects damaged dough")
	expect(place.pieces.has(rejected), "damaged dough stays on the bench")
	expect(scene._order.text.contains("8.0"), "refusal leaves the bag unchanged")
	place.take_piece(rejected)
	rejected.queue_free()

	var second := place._add_piece(_weighted_sheet(0.119), spot)
	_click(tree, scene._camera.unproject_position(second.global_position))
	expect(scene._pack_selected(), "a second sound piece joins the same bag")
	expect(scene._deliver_button.disabled, "19.9 g remains below the threshold")
	expect(not scene._counter.sealed, "an underweight bag has no sticker")
	var third := place._add_piece(_weighted_sheet(0.003), spot)
	_click(tree, scene._camera.unproject_position(third.global_position))
	expect(scene._pack_selected(), "one more piece reaches the minimum")
	expect(not scene._deliver_button.disabled, "a bag over 20 g can be delivered")
	expect(scene._counter.sealed, "a deliverable bag gets its sticker")
	await tree.process_frame
	_click(tree, scene._deliver_button.get_global_rect().get_center())
	expect(scene._order.text.contains("판매 수입 505"), "anonymous delivery credits proportional price")
	expect(not scene._deliver(), "anonymous delivery can only be recorded once")


func _crank_clears_counter(scene: Play) -> void:
	var knob := scene._rig._crank_knob as MeshInstance3D
	var bounds := knob.get_aabb()
	var portrait := scene._counter.get_global_rect()
	var order := (scene._order.get_parent() as Control).get_global_rect()
	var clear := true
	for step in 24:
		scene._rig.set_crank_angle(TAU * step / 24.0)
		var point := scene._camera.unproject_position(knob.to_global(bounds.position))
		var screen_bounds := Rect2(point, Vector2.ZERO)
		for corner in 8:
			point = scene._camera.unproject_position(knob.to_global(bounds.get_endpoint(corner)))
			screen_bounds = screen_bounds.expand(point)
		clear = (
			clear and not portrait.intersects(screen_bounds) and not order.intersects(screen_bounds)
		)
	scene._rig.set_crank_angle(scene._roller.turned)
	expect(clear, "the counter clears the full crank orbit")


func _front_cut_access(scene: Play, tree: SceneTree) -> void:
	var place: CuttingPlace = scene._cutting
	var front := place._add_piece(_weighted_sheet(0.025), Vector3(-0.15, 0.0, 0.55))
	scene._frame()
	var view := scene.find_child("FreeBenchView", true, false) as Button
	expect(view != null and view.visible, "bench view is available while another sheet is active")
	if view == null:
		place.take_piece(front)
		front.queue_free()
		return
	await tree.process_frame
	_click(tree, view.get_global_rect().get_center())
	var frame := tree.root.get_visible_rect().grow(-20.0)
	var knob := scene._camera.unproject_position(scene._rig.knob_position_at(scene._roller.turned))
	var dial := scene._camera.unproject_position(scene._rig.dial_position())
	expect(frame.has_point(knob) and frame.has_point(dial), "bench view keeps the roller in frame")
	var edge := place._add_piece(
		SheetModel.create(4, 5, 0.005, 0.001, 1.0, 1.0), Vector3(-0.22, 0.0, 0.65)
	)
	_click(tree, scene._camera.unproject_position(edge.global_position))
	expect(
		place.selected == edge and scene._is_free_sale(), "the front-left cut avoids the controls"
	)
	if not place.take_piece(edge):
		return
	edge.queue_free()
	_click(tree, scene._camera.unproject_position(front.global_position))
	expect(place.selected == front, "bench view reaches the front cut outside the roller view")
	_click(tree, view.get_global_rect().get_center())
	expect(not scene._viewing_cutting, "the same control returns to the roller")

	_replace(scene, _weighted_sheet(0.25))
	scene._frame()
	await tree.process_frame
	_click(tree, scene._lay_out_button.get_global_rect().get_center())
	expect(scene._result.text.contains("자리가 부족"), "a full cutting place explains how to recover")
	expect(
		scene._viewing_cutting and not scene._is_laid_out(), "blocked layout shows retained cuts"
	)
	expect(place.take_piece(front), "the obstructing cut remains available")
	front.queue_free()
	_click(tree, scene._lay_out_button.get_global_rect().get_center())
	Actions.settle(scene)
	expect(scene._is_laid_out(), "clearing the obstruction lets the same sheet lay out")
	expect(not scene._result.text.contains("자리가 부족"), "successful layout clears the warning")


func _weighted_sheet(length: float) -> SheetModel:
	var sheet := SheetModel.create(20, 25, 0.005, 0.001, 1.0, 1.0)
	sheet.cell_length = length / sheet.length_cells
	return sheet


func _click(tree: SceneTree, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = true
	tree.root.push_input(event, true)
	event.pressed = false
	tree.root.push_input(event, true)
