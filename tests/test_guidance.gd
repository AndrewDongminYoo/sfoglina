extends "res://tests/harness.gd"

const Actions := preload("res://tests/workbench_actions.gd")
const Play := preload("res://scenes/play.gd")


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	await _machine_states(tree)
	await _cutting_states(tree)
	await _recovery_states(tree)
	await _guidance_layout(tree)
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
	expect(_message(scene).contains("시계 방향"), "initial guidance teaches crank gesture")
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
	expect(_message(scene).contains("칼"), "layout introduces cutting")
	scene._cutting.clear()
	expect(_message(scene).contains("처음부터"), "no remaining dough offers a real recovery")
	var sheet := SheetModel.create(15, 50, 0.005, 0.0008, 1.0, 1.0)
	var piece: SheetMesh = scene._cutting._add_piece(sheet, Vector3.ZERO)
	scene._cutting.press(Vector2.ZERO, false)
	scene._cutting.release()
	expect(_message(scene).contains("선택한 면 봉투에 담기"), "valid whole sheet can skip unnecessary cuts")
	scene._knife_button.set_pressed_no_signal(true)
	expect(
		_message(scene).contains("내려"), "selected valid piece must put knife down before packaging"
	)
	scene._knife_button.set_pressed_no_signal(false)
	piece.sheet.kneading[0] = 0.9
	expect(
		_message(scene).contains("처음부터"),
		"irreversible early layout does not suggest machine controls"
	)
	piece.sheet.kneading[0] = 1.0
	expect(scene._pack_selected(), "valid piece packages")
	expect(_message(scene).contains("손님에게 건네기"), "packed bag moves guidance to delivery")
	expect(scene._deliver(), "guided delivery succeeds")
	expect(_message(scene).contains("자유롭게"), "completed sale releases player to free play")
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
	Actions.settle(scene)
	expect(
		_message(scene).contains("처음부터"), "premature layout recovers before selecting or cutting"
	)
	scene._cutting.clear()
	var narrow := SheetModel.create(8, 60, 0.005, 0.0008, 1.0, 1.0)
	var small: SheetMesh = scene._cutting._add_piece(narrow, Vector3.ZERO)
	scene._cutting._add_piece(narrow, Vector3(0.06, 0, 0))
	expect(_message(scene).contains("처음부터"), "two 4 cm strips cannot be repaired by more cutting")
	var valid := SheetModel.create(15, 50, 0.005, 0.0008, 1.0, 1.0)
	scene._cutting._add_piece(valid, Vector3(0.14, 0, 0))
	scene._cutting.selected = small
	expect(
		_message(scene).contains("다른 면"), "small selected scrap points to usable remaining piece"
	)
	small.sheet.kneading[0] = 0.5
	var recovery := _message(scene)
	expect(
		recovery.contains("다른 면") and not recovery.contains("처음부터"),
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
		Actions.across(scene, piece, 0.25)
	scene._knife_button.set_pressed_no_signal(false)
	var candidate: SheetMesh = null
	for cut_piece in scene._cutting.pieces:
		if SaleModel.assess(cut_piece.sheet).accepted:
			candidate = cut_piece
	expect(candidate != null, "guided route produces saleable lasagna")
	if candidate != null:
		var point := Vector2(candidate.position.x, candidate.position.z)
		scene._cutting.press(point, false)
		scene._cutting.release()
		expect(scene._pack_selected() and scene._deliver(), "guided route completes first sale")
		expect(scene._cutting.has_pieces(), "sale preserves scraps for play")
		var scrap := Actions.longest(scene)
		expect(scrap != null, "first delivery leaves a strip for free cutting")
		if scrap != null:
			var count: int = scene._cutting.pieces.size()
			scene._knife_button.set_pressed_no_signal(true)
			Actions.across(scene, scrap, scrap.sheet.length() * 0.5)
			expect(scene._cutting.pieces.size() == count + 1, "knife still cuts after delivery")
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
	_click(tree, next_order.get_global_rect().get_center())
	expect(scene._roller.sheet != previous and scene._roller.loaded, "next order loads fresh dough")
	expect(not scene._cutting.has_pieces(), "next order clears the previous order's scraps")
	expect(
		scene._sale.bag == null and scene._sale.sales == 0 and not next_order.visible,
		"new order resets the bag and cannot skip ahead again"
	)
	var guide := scene.find_child("FirstSaleGuide", true, false) as Label
	expect(toggle.visible and not guide.visible, "second order hides instructions by default")
	expect(scene._order.text.contains("24~25"), "order specifications stay visible")
	var moisture: PackedFloat32Array = scene._roller.sheet.moisture.duplicate()
	for frame in 120:
		scene._physics_process(1.0)
	expect(scene._roller.sheet.moisture == moisture, "second order does not dry the dough")
	await tree.process_frame
	_click(tree, toggle.get_global_rect().get_center())
	expect(guide.visible and guide.text.contains("시계 방향"), "help reopens on the current action")
	var valid := SheetModel.create(15, 50, 0.005, 0.0008, 1.0, 1.0)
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
	scene._reset()
	expect(guide.visible and not toggle.visible, "full reset restores automatic first-order help")
	expect(_message(scene).contains("시계 방향"), "full reset returns to the initial action")


func _click(tree: SceneTree, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = true
	tree.root.push_input(event, true)
	event.pressed = false
	tree.root.push_input(event, true)
