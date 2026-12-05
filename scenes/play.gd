extends "res://scenes/workbench.gd"

const BatchPack := preload("res://presentation/batch_pack.gd")
const Counter := preload("res://presentation/sale_counter.gd")
const ExtruderPanel := preload("res://presentation/extruder_panel.gd")
const Guide := preload("res://presentation/first_sale_guide.gd")
const PackFlight := preload("res://presentation/pack_flight.gd")
const SaleCopy := preload("res://presentation/sale_copy.gd")
const PLAY_CUTTING_VIEW: Array[Vector3] = [Vector3(0.26, 0.82, 0.79), Vector3(-0.06, 0.0, 0.30)]
const EXTRUDER_VIEW: Array[Vector3] = [Vector3(0.24, 0.22, 0.96), Vector3(-0.12, 0.04, 0.72)]
const EXTRUDER_POS := Vector3(-0.14, 0.0, 0.54)
const PACK_FLIGHT_FRAMES := PackFlight.FRAMES

var _sale := SaleModel.new()
var _free_sale := SaleModel.FreeSale.new()
var _extruder := ExtruderModel.new()
var _extruder_rig := ExtruderRig.new()
var _bench_rulers := BenchRulers.new()
var _dough_button := Button.new()
var _ruler_button := Button.new()
var _buy_extruder_button := Button.new()
var _view_bar := HBoxContainer.new()
var _roller_view_button := Button.new()
var _bench_nav_button := Button.new()
var _extruder_view_button := Button.new()
var _view_button := Button.new()
var _pack_button := Button.new()
var _pack_all_button := Button.new()
var _deliver_button := Button.new()
var _next_order_button := Button.new()
var _retry_order_button := Button.new()
var _fold_button := Button.new()
var _roller_controls: Array[Control] = []
var _extruder_controls := ExtruderPanel.new()
var _extruder_motor_button: Button
var _extruder_cut_button: Button
var _result := Label.new()
var _order := Label.new()
var _product_name := LineEdit.new()
var _reorder_dialogue := RichTextLabel.new()
var _selection := Label.new()
var _counter := Counter.new()
var _customer := HBoxContainer.new()
var _measure := MeasuringRuler.new()
var _outline := MeshInstance3D.new()
var _guide := Label.new()
var _guide_button := Button.new()
var _second_order := false
var _free_cutting_view := false
var _extruder_view := false
var _free_roller_view := false
var _free_dry_elapsed := 0.0
var _pack_flights := PackFlight.new()


func _build_world() -> void:
	_cutting_camera_view = PLAY_CUTTING_VIEW
	super._build_world()
	_measure.set_length(0.30)
	_measure.hide()
	add_child(_measure)
	PackFlight.configure_outline(_outline)
	add_child(_outline)
	_extruder_rig.position = EXTRUDER_POS
	_extruder_rig.hide()
	_extruder_rig.bundle_discarded.connect(_on_discard)
	add_child(_extruder_rig)
	add_child(_bench_rulers)
	_cutting.piece_discarded.connect(_on_discard)


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var controls := VBoxContainer.new()
	controls.position = Vector2(20, 20)
	controls.custom_minimum_size.x = 280
	layer.add_child(controls)
	var title := Label.new()
	title.text = "생면 공방"
	title.add_theme_font_size_override("font_size", 24)
	controls.add_child(title)
	_build_view_bar(controls)
	controls.add_child(_roller_label)
	for entry in [
		[_fold_button, "반으로 접기", _fold],
		[_letter_fold_button, "세 겹 접기", _letter_fold],
		[_turn_button, "90° 돌리기", _turn],
		[_feed_again_button, "다시 넣기", _feed_again],
	]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		controls.add_child(button)
	_connect_cutting_controls()
	_lay_out_button.text = "펼치기"
	controls.add_child(_lay_out_button)
	var tool_row := HBoxContainer.new()
	controls.add_child(tool_row)
	_knife_button.text = "파스타 커터"
	_knife_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_row.add_child(_knife_button)
	_ruler_button.name = "BenchRulersToggle"
	_ruler_button.text = "재단자"
	_ruler_button.toggle_mode = true
	_ruler_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ruler_button.toggled.connect(func(on: bool) -> void: _bench_rulers.visible = on)
	tool_row.add_child(_ruler_button)
	_roller_controls = [
		_roller_label,
		_fold_button,
		_letter_fold_button,
		_turn_button,
		_feed_again_button,
		_lay_out_button,
		tool_row,
	]
	for entry in [
		[_dough_button, "FreeDough", "새 반죽 꺼내기 · %d" % SaleModel.FreeSale.DOUGH_COST, _buy_dough],
		[
			_buy_extruder_button,
			"BuyExtruder",
			"압출기 구매 · %d" % SaleModel.FreeSale.EXTRUDER_PRICE,
			_buy_extruder,
		],
		[_view_button, "FreeBenchView", "", _toggle_free_view],
	]:
		var btn: Button = entry[0]
		btn.name = entry[1]
		btn.text = entry[2]
		btn.pressed.connect(entry[3])
		controls.add_child(btn)
	_build_extruder_panel(controls)
	_guide_button.name = "OrderGuideToggle"
	_guide_button.toggle_mode = true
	_guide_button.toggled.connect(_refresh_guide.unbind(1))
	controls.add_child(_guide_button)
	_guide.name = "FirstSaleGuide"
	_guide.custom_minimum_size.x = 280
	_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide.add_theme_font_size_override("font_size", 16)
	controls.add_child(_guide)
	controls.add_child(_selection)
	for entry in [
		[_pack_button, "PackSelected", "선택한 면 봉투에 담기", _pack_selected],
		[_pack_all_button, "PackMatching", "비슷한 면 모두 담기", _pack_matching],
	]:
		var btn: Button = entry[0]
		btn.name = entry[1]
		btn.text = entry[2]
		btn.pressed.connect(entry[3])
		controls.add_child(btn)
	_result.custom_minimum_size.x = 280
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(_result)
	_retry_order_button.name = "RetryOrder"
	_retry_order_button.text = Guide.RETRY_ORDER_LABEL
	_retry_order_button.tooltip_text = "작업대의 면을 치우고 이번 주문을 새 반죽으로 시작해요."
	_retry_order_button.pressed.connect(_retry_order)
	controls.add_child(_retry_order_button)
	var reset := Button.new()
	reset.text = "처음부터"
	reset.pressed.connect(_reset)
	controls.add_child(reset)
	_customer.position = Vector2(744, 520)
	_customer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_customer.add_theme_constant_override("separation", 14)
	layer.add_child(_customer)
	# The order sits below the lowest part of the crank sweep.
	var order_margin := MarginContainer.new()
	order_margin.add_theme_constant_override("margin_top", 26)
	order_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_customer.add_child(order_margin)
	var order_panel := VBoxContainer.new()
	order_panel.custom_minimum_size.x = 274
	order_panel.add_theme_constant_override("separation", 2)
	order_margin.add_child(order_panel)
	_reorder_dialogue.custom_minimum_size.y = 46
	order_panel.add_child(_reorder_dialogue)
	_order.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_order.add_theme_constant_override("line_spacing", 0)
	_order.add_theme_font_size_override("font_size", 14)
	order_panel.add_child(_order)
	_product_name.name = "ProductName"
	_product_name.placeholder_text = "상품 이름 (선택)"
	_product_name.text_changed.connect(_product_name_changed)
	order_panel.add_child(_product_name)
	_deliver_button.text = "손님에게 건네기"
	_deliver_button.pressed.connect(_deliver)
	order_panel.add_child(_deliver_button)
	_next_order_button.name = "NextOrder"
	_next_order_button.pressed.connect(_start_next_order)
	order_panel.add_child(_next_order_button)
	_customer.add_child(_counter)


func _build_view_bar(parent: VBoxContainer) -> void:
	_view_bar.name = "ViewBar"
	_view_bar.hide()
	parent.add_child(_view_bar)
	for entry in [
		[_roller_view_button, "RollerNav", "롤러", _set_view.bind(false, false)],
		[_bench_nav_button, "BenchNav", "작업대", _set_view.bind(false, true)],
		[_extruder_view_button, "ExtruderView", "압출기", _set_view.bind(true, false)],
	]:
		var btn: Button = entry[0]
		btn.name = entry[1]
		btn.text = entry[2]
		btn.toggle_mode = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(entry[3])
		_view_bar.add_child(btn)


func _on_discard(node: Node3D) -> void:
	_pack_flights.start_discard(self, node)
	_audio.play_discard()
	_refresh_sale()


func _build_extruder_panel(parent: VBoxContainer) -> void:
	_extruder_motor_button = _extruder_controls.motor_button
	_extruder_cut_button = _extruder_controls.cut_button
	_extruder_controls.die_selected.connect(_extruder_set_die)
	_extruder_controls.load_pressed.connect(_extruder_load)
	_extruder_controls.motor_toggled.connect(_extruder_toggle_motor)
	_extruder_controls.cut_pressed.connect(_extruder_cut)
	parent.add_child(_extruder_controls)


func _reset() -> void:
	_pack_flights.clear()
	_extruder_rig.clear_bundles()
	_extruder_rig.hide()
	_bench_rulers.reset()
	_bench_rulers.hide()
	_ruler_button.set_pressed_no_signal(false)
	_extruder.reset()
	_second_order = false
	_free_cutting_view = false
	_free_roller_view = false
	_extruder_view = false
	_free_dry_elapsed = 0.0
	_free_sale = SaleModel.FreeSale.new()
	_product_name.clear()
	_reorder_dialogue.clear()
	_prepare_order()


func _physics_process(delta: float) -> void:
	if _is_free_sale() and not _roller.in_pass():
		_advance_free_drying(delta)
	super._physics_process(delta)


func _advance_free_drying(seconds: float) -> void:
	_free_dry_elapsed += seconds
	if _free_dry_elapsed < 1.0:
		return
	var elapsed := _free_dry_elapsed
	_free_dry_elapsed = 0.0
	if not _is_laid_out():
		_sheet_mesh.sheet.dry(elapsed, false)
		_sheet_mesh.refresh_state()
	_cutting.dry(elapsed)
	_extruder_rig.dry_bundles(elapsed)


func _frame() -> void:
	super._frame()
	if _extruder.motor_on:
		var delta_len := _extruder.advance(GRID_STEP)
		if delta_len > 0.0:
			_audio.on_extruder_tick(delta_len)
		_extruder_rig.sync(_extruder)
		_extruder_controls.refresh(_extruder)
	_extruder_rig.advance_drops()
	_pack_flights.advance()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			if _bench_rulers.busy():
				_bench_rulers.release()
			if _extruder_rig.busy():
				_extruder_rig.motion_bench(_bench_point(button.position))
				_extruder_rig.release_bench(_cutting.bench)
				_refresh_sale()
	super._input(event)


func _unhandled_input(event: InputEvent) -> void:
	if _extruder_view:
		_handle_extruder_input(event)
		return
	if event is InputEventMouseMotion:
		var mpos := (event as InputEventMouseMotion).position
		if _bench_rulers.busy():
			_bench_rulers.motion(_bench_point(mpos), _cutting.bench)
			return
		if _extruder_rig.busy():
			_extruder_rig.motion_bench(_bench_point(mpos))
			return
	if event is InputEventMouseButton:
		if _handle_bench_mouse_button(event as InputEventMouseButton):
			return
	elif event is InputEventKey:
		var key := event as InputEventKey
		if (
			key.pressed
			and not key.echo
			and not _product_name.has_focus()
			and (
				key.keycode == KEY_SPACE or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER
			)
			and _can_pack_selected()
		):
			_pack_selected()
			return
	super._unhandled_input(event)


func _handle_extruder_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if (
			key.pressed
			and not key.echo
			and not _product_name.has_focus()
			and key.keycode == KEY_SPACE
		):
			_extruder_cut()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed and _extruder.can_cut():
			var nozzle := _camera.unproject_position(_extruder_rig.nozzle_world_position())
			if nozzle.distance_to(button.position) <= 90.0:
				_extruder_cut()


func _handle_bench_mouse_button(button: InputEventMouseButton) -> bool:
	if (
		button.button_index != MOUSE_BUTTON_LEFT
		or not button.pressed
		or _knife_button.button_pressed
		or not _can_use_cutting_place()
	):
		return false
	if (
		not _wants_cutting_view()
		and (_on_crank(button.position) or _near(_rig.dial_position(), button.position))
	):
		return false
	var point := _bench_point(button.position)
	var handled := false
	if _cutting.press(point, false):
		_extruder_rig.selected_bundle = null
		if button.double_click:
			_cutting.release()
			_pack_selected()
		else:
			_place_sheet()
		handled = true
	elif _extruder_rig.press_bench(point):
		_cutting.selected = null
		if button.double_click:
			_extruder_rig.release_bench(_cutting.bench)
			_pack_selected()
		else:
			_refresh_sale()
		handled = true
	elif not button.double_click and _bench_rulers.press(point):
		handled = true
	return handled


func _roller_input_enabled() -> bool:
	return not _extruder_view


func _is_free_sale() -> bool:
	return _second_order and _sale.sales != 0


func _can_use_cutting_place() -> bool:
	return not _extruder_view and (_is_free_sale() or super._can_use_cutting_place())


func _wants_cutting_view() -> bool:
	return (
		not _extruder_view
		and (_free_cutting_view or (super._wants_cutting_view() and not _free_roller_view))
	)


func _can_switch_view() -> bool:
	return not (
		_cutting.busy() or _cutting.moving() or _extruder_rig.busy() or _feed_frames_left > 0
	)


func _toggle_free_view() -> void:
	if _view_button.visible and _can_switch_view():
		_set_view(false, true if _extruder_view else not _free_cutting_view)


func _set_view(extruder: bool, cutting: bool) -> void:
	if not _can_switch_view() or (extruder and not _free_sale.extruder_owned):
		return
	_set_extruder_view(extruder)
	_free_cutting_view = cutting
	_free_roller_view = not extruder and not cutting
	if not cutting:
		_put_down_knife()
	_place_sheet()


func _toggle_extruder_view() -> void:
	_set_view(not _extruder_view, false)


func _set_extruder_view(active: bool) -> void:
	if _extruder_view == active:
		return
	_extruder_view = active
	if _extruder_view:
		_free_cutting_view = false
		_put_down_knife()
	else:
		_extruder.set_motor(false)
		_extruder_motor_button.set_pressed_no_signal(false)


func _buy_extruder() -> bool:
	if not _is_free_sale() or not _free_sale.buy_extruder():
		return false
	_extruder_rig.show()
	_extruder_rig.sync(_extruder)
	_audio.play_deliver()
	_result.text = "압출기를 들여놓았어요. 압출기 보기를 눌러 면을 뽑아 보세요."
	_refresh_sale()
	return true


func _extruder_set_die(new_die: int) -> void:
	if not _extruder.set_die(new_die):
		_extruder_controls.refresh(_extruder)
		return
	_audio.play_dial()
	_extruder_rig.sync(_extruder)
	_extruder_controls.refresh(_extruder)


func _extruder_load() -> bool:
	if not _free_sale.extruder_owned or not _extruder.can_load():
		return false
	if not _free_sale.buy_extruder_dough() or not _extruder.load_dough():
		return false
	_audio.play_pack()
	_extruder_rig.sync(_extruder)
	_result.text = "압출기에 새 반죽을 넣었어요."
	_refresh_sale()
	return true


func _extruder_toggle_motor(pressed: bool) -> void:
	_extruder.set_motor(pressed)
	_extruder_motor_button.set_pressed_no_signal(_extruder.motor_on)
	_extruder_controls.refresh(_extruder)


func _extruder_cut() -> bool:
	if not _extruder.can_cut():
		return false
	if _extruder.hanging_length >= ExtruderModel.MIN_CUT_LENGTH:
		var spot := _extruder_rig.find_free_spot(
			_extruder.hanging_length, _cutting.bench, _cutting.pieces
		)
		if not spot.is_finite():
			_result.text = "작업대에 다발을 놓을 자리가 부족해요. 남은 면을 봉투에 담거나 작업대 밖으로 끌어 치워 주세요."
			return false
	var bundle := _extruder.cut()
	_audio.play_snip()
	_extruder_rig.sync(_extruder)
	if bundle == null:
		_result.text = "끝부분 자투리를 정리했어요."
	else:
		var node := _extruder_rig.add_bench_bundle(bundle, self, _cutting.bench, _cutting.pieces)
		_cutting.selected = null
		_extruder_rig.selected_bundle = node
		if _free_sale.delivered and _free_sale.has_next_customer():
			_advance_free_customer()
		_result.text = (
			"바닥에 닿아 엉킨 다발을 끊었어요."
			if bundle.tangled
			else (
				"%s 다발(%.1f cm)을 작업대에 놓았어요."
				% [ExtruderModel.die_label(bundle.die), bundle.length * 100.0]
			)
		)
	_refresh_sale()
	return true


func _put_down_knife() -> void:
	_knife_button.set_pressed_no_signal(false)
	_cutting.hover(Vector2.INF, false)


func _can_buy_dough() -> bool:
	return (
		_is_free_sale()
		and not _free_sale.delivered
		and _is_laid_out()
		and not _cutting.busy()
		and not _cutting.moving()
	)


func _buy_dough() -> void:
	if not _can_buy_dough() or not _free_sale.buy_dough():
		return
	_laid_out.erase(_sheet_mesh)
	_sheet_mesh.show()
	_free_cutting_view = false
	_put_down_knife()
	_result.text = "새 반죽을 롤러에 넣었어요."
	_load_fresh_dough()


func _advance_free_customer() -> bool:
	if not _free_sale.next_customer():
		return false
	_product_name.clear()
	_reorder_dialogue.clear()
	if _free_sale.is_reorder() and _free_sale.product != null:
		_reorder_dialogue.text = "지난번에 맛있게 먹었어요.\n‘%s’ 한 봉투 더 주세요." % _free_sale.product.name
	return true


func _start_next_order() -> void:
	if _cutting.busy() or _cutting.moving():
		return
	if _is_free_sale():
		if _advance_free_customer():
			_result.text = ""
			_refresh_sale()
		return
	if _second_order or _sale.sales == 0:
		return
	_second_order = true
	if not _cutting.has_pieces():
		_prepare_order()
		return
	_clear_order_sale(false)
	_put_down_knife()
	_refresh_sale()


func _clear_order_sale(guide_open: bool) -> void:
	_sale.reset()
	_result.text = ""
	_guide_button.set_pressed_no_signal(guide_open)


func _prepare_order(guide_open := false) -> void:
	_pack_flights.clear()
	_free_dry_elapsed = 0.0
	_clear_order_sale(guide_open)
	_release()
	_dialing = false
	_settle_frames_left = 0
	super._reset()
	_refresh_sale()


func _order_can_be_retried() -> bool:
	return _is_laid_out() and _sale.sales == 0 and _sale.bag == null


func _retry_order() -> void:
	if _order_can_be_retried() and not _cutting.busy() and not _cutting.moving():
		_prepare_order(_guide_button.button_pressed)


func _laid_sheet_to_feed() -> SheetMesh:
	if _cutting.busy() or _cutting.moving():
		return null
	for piece in _cutting.pieces:
		if piece.sheet == _sheet_mesh.sheet:
			return piece
	return null


func _feed_again() -> void:
	var returning := _is_laid_out()
	super._feed_again()
	if returning and not _is_laid_out():
		_result.text = ""


func _place_sheet() -> void:
	super._place_sheet()
	if _extruder_view:
		_aim(EXTRUDER_VIEW)
	else:
		_aim(_cutting_camera_view if _wants_cutting_view() else MACHINE_VIEW)
	_fold_button.disabled = (
		_roller.in_pass() or _holding or _feed_frames_left > 0 or _is_laid_out()
	)
	_refresh_sale()


func _lay_out() -> bool:
	_free_roller_view = false
	if super._lay_out():
		if _is_free_sale():
			_free_cutting_view = false
			_result.text = ""
		return true
	if _is_free_sale() and _can_lay_out():
		_free_cutting_view = true
		_put_down_knife()
		var tail := (
			"남은 면을 봉투에 담거나 작업대 밖으로 끌어 치워 주세요."
			if not _free_sale.delivered
			else "남은 면을 작업대 밖으로 끌어 치워 주세요."
		)
		_result.text = "펼칠 자리가 부족해요. " + tail
		_place_sheet()
	return false


func _can_pack_selected() -> bool:
	if (
		_extruder_view
		or _cutting.busy()
		or _cutting.moving()
		or _extruder_rig.busy()
		or _knife_button.button_pressed
	):
		return false
	var free := _is_free_sale()
	if _free_sale.delivered if free else _sale.bag != null or _sale.sales != 0:
		return false
	var piece := _cutting.selected
	var bundle := _extruder_rig.selected_bundle
	return (
		(is_instance_valid(piece) and _cutting.pieces.has(piece))
		or (free and is_instance_valid(bundle) and _extruder_rig.bundles.has(bundle))
	)


func _pack_selected() -> bool:
	if not _can_pack_selected():
		return false
	var piece := _cutting.selected
	if is_instance_valid(piece) and _cutting.pieces.has(piece):
		return _pack_sheet_piece(piece)
	return _pack_bundle_node(_extruder_rig.selected_bundle)


func _pack_sheet_piece(piece: SheetMesh) -> bool:
	var free := _is_free_sale()
	var reason: String
	if free:
		reason = _free_sale.pack_reason(piece.sheet, _product_name.text)
	else:
		var assessment := SaleModel.assess(piece.sheet)
		reason = assessment.quality if assessment.quality != "" else assessment.order
	if reason != "":
		_show_pack_refusal(reason, free)
		return false
	if not _cutting.take_piece(piece):
		return false
	var packed := (
		_free_sale.pack(piece.sheet, _product_name.text) if free else _sale.pack(piece.sheet)
	)
	if not packed:
		_cutting.add_child(piece)
		_cutting.pieces.append(piece)
		_cutting.selected = piece
		return false
	_pack_flights.start(self, piece)
	_audio.play_pack()
	_result.text = "면 한 장을 봉투에 담았어요."
	_refresh_sale()
	return true


func _pack_bundle_node(node: Node3D) -> bool:
	var data := _extruder_rig.bundle_data(node)
	if data == null:
		return false
	var reason := _free_sale.pack_bundle_reason(data, _product_name.text)
	if reason != "":
		_show_pack_refusal(reason, true)
		return false
	if not _extruder_rig.take_bundle(node):
		return false
	if not _free_sale.pack_bundle(data, _product_name.text):
		add_child(node)
		_extruder_rig.bundles.append(node)
		_extruder_rig.selected_bundle = node
		return false
	_pack_flights.start(self, node)
	_audio.play_pack()
	_result.text = "면 한 다발을 봉투에 담았어요."
	_refresh_sale()
	return true


func _show_pack_refusal(reason: String, free: bool) -> void:
	_result.text = SaleCopy.refusal(reason, free and _free_sale.is_reorder())


func _batch_pack_candidates() -> Array[Node3D]:
	if (
		not _is_free_sale()
		or _extruder_view
		or _free_sale.delivered
		or _cutting.busy()
		or _cutting.moving()
		or _extruder_rig.busy()
		or _knife_button.button_pressed
		or (not _cutting.has_pieces() and not _extruder_rig.has_bundles())
	):
		return []
	return BatchPack.candidates(_free_sale, _cutting, _extruder_rig, _product_name.text)


func _pack_matching() -> int:
	var candidates := _batch_pack_candidates()
	if candidates.is_empty():
		return 0
	var packed_count := 0
	var name := _product_name.text
	for item in candidates:
		if _pack_batch_item(item, name, mini(packed_count * 2, 16)):
			packed_count += 1
	if packed_count == 0:
		return 0
	_audio.play_pack()
	_result.text = (
		"면 한 장을 봉투에 담았어요." if packed_count == 1 else "면 %d개를 한꺼번에 봉투에 담았어요." % packed_count
	)
	_refresh_sale()
	return packed_count


func _pack_batch_item(item: Node3D, name: String, delay: int) -> bool:
	if item is SheetMesh:
		var piece := item as SheetMesh
		if _free_sale.pack_reason(piece.sheet, name) != "" or not _cutting.take_piece(piece):
			return false
		if not _free_sale.pack(piece.sheet, name):
			_cutting.add_child(piece)
			_cutting.pieces.append(piece)
			return false
		_pack_flights.start(self, piece, delay)
		return true
	var data := _extruder_rig.bundle_data(item)
	if (
		data == null
		or _free_sale.pack_bundle_reason(data, name) != ""
		or not _extruder_rig.take_bundle(item)
	):
		return false
	if not _free_sale.pack_bundle(data, name):
		add_child(item)
		_extruder_rig.bundles.append(item)
		return false
	_pack_flights.start(self, item, delay)
	return true


func _deliver() -> bool:
	if _is_free_sale():
		if not _free_sale.deliver(_product_name.text):
			return false
		_audio.play_deliver()
		_counter.trigger_celebration()
		_result.text = "면 한 봉투를 팔았어요."
		if _free_sale.last_delivered_named and _free_sale.product != null:
			_product_name.text = _free_sale.product.name
			_result.text += "\n상품 이름을 기록했어요."
		_refresh_sale()
		return true
	if not _sale.deliver():
		return false
	_audio.play_deliver()
	_counter.trigger_celebration()
	_result.text = "판매를 마쳤어요.\n"
	_result.text += ("이제 자유롭게 만들고 팔 수 있어요." if _second_order else "남은 면은 다음 주문에도 쓸 수 있어요.")
	_refresh_sale()
	return true


func _product_name_changed(new_name: String) -> void:
	if (
		not SaleModel.FreeSale.normalized_name(new_name).is_empty()
		and not _free_sale.can_name_bag()
	):
		_result.text = SaleCopy.REASONS["mixed_bag"]
	elif _result.text == SaleCopy.REASONS["mixed_bag"]:
		_result.text = ""
	_refresh_sale()


func _refresh_sale() -> void:
	_refresh_guide()
	var piece := _cutting.selected
	var selected_sheet := is_instance_valid(piece) and _cutting.pieces.has(piece)
	var bundle_node := _extruder_rig.selected_bundle
	var selected_bundle := is_instance_valid(bundle_node) and _extruder_rig.bundles.has(bundle_node)
	var selected := selected_sheet or selected_bundle
	var free := _is_free_sale()
	for ctrl in _roller_controls:
		ctrl.visible = not _extruder_view
	_extruder_controls.visible = free and _extruder_view
	if _extruder_controls.visible:
		_extruder_controls.refresh(_extruder)
	_selection.visible = not _extruder_view
	_pack_button.visible = not _extruder_view
	_pack_button.disabled = not _can_pack_selected()
	var batch_candidates: Array[Node3D] = []
	if free and not _extruder_view:
		batch_candidates = _batch_pack_candidates()
	_pack_all_button.visible = free and not _extruder_view
	_pack_all_button.disabled = batch_candidates.is_empty()
	var batch_label := "모두 봉투에 담기"
	if _free_sale.is_reorder():
		batch_label = "맞는 면 모두 담기"
	elif selected:
		batch_label = "비슷한 면 모두 담기"
	_pack_all_button.text = (
		"%s (%d)" % [batch_label, batch_candidates.size()]
		if not batch_candidates.is_empty()
		else batch_label
	)
	var bag_price := maxi(SaleModel.FreeSale.BAG_PRICE, _free_sale.current_bag_price())
	_deliver_button.text = ("손님에게 건네기 · %d" % bag_price if free else "손님에게 건네기")
	_deliver_button.disabled = (
		not _free_sale.can_deliver(_product_name.text)
		if free
		else _sale.bag == null or _sale.sales != 0
	)
	_product_name.visible = (
		free
		and _free_sale.is_first_bag()
		and (not _free_sale.delivered or _free_sale.last_delivered_named)
	)
	_product_name.editable = not _free_sale.delivered
	_reorder_dialogue.visible = free and _free_sale.is_reorder() and not _free_sale.delivered
	_dough_button.visible = free and not _extruder_view
	_dough_button.disabled = not _can_buy_dough()
	_buy_extruder_button.visible = free and not _free_sale.extruder_owned
	_buy_extruder_button.disabled = not _free_sale.can_buy_extruder()
	_buy_extruder_button.text = SaleCopy.extruder_buy_label(_free_sale)
	SaleCopy.style_buy_button(_buy_extruder_button, _free_sale.can_buy_extruder())
	var owned := free and _free_sale.extruder_owned
	_view_bar.visible = owned
	var can_nav := _can_switch_view()
	for button in [_roller_view_button, _bench_nav_button, _extruder_view_button]:
		button.disabled = not can_nav
	_roller_view_button.set_pressed_no_signal(not _extruder_view and not _wants_cutting_view())
	_bench_nav_button.set_pressed_no_signal(not _extruder_view and _wants_cutting_view())
	_extruder_view_button.set_pressed_no_signal(_extruder_view)
	_view_button.visible = (
		free and not owned and not _is_laid_out() and (_free_cutting_view or _cutting.has_pieces())
	)
	_view_button.disabled = not can_nav
	_view_button.text = "롤러 보기" if _free_cutting_view else "작업대 보기"
	_next_order_button.visible = (
		_free_sale.has_next_customer() if free else _sale.sales != 0 and not _second_order
	)
	_next_order_button.text = "다음 손님" if free else "다음 주문"
	_next_order_button.disabled = _cutting.busy() or _cutting.moving() or _extruder_rig.busy()
	_retry_order_button.visible = _order_can_be_retried()
	_retry_order_button.disabled = _cutting.busy() or _cutting.moving()
	_deliver_button.visible = not _next_order_button.visible
	_refresh_selection_visual(piece, selected_sheet, bundle_node, selected_bundle, free)

	if free:
		_refresh_free_counter()
	else:
		_counter.customer_kind = Counter.CustomerKind.FIRST
		_counter.customer_present = true
		_counter.portrait_index = 1 if _second_order else 0
		_counter.packed = _sale.bag != null
		_counter.sold = _sale.sales != 0
		_order.text = (
			"고마워요! 집에서 맛있게 구워 먹을게요."
			if _sale.sales != 0
			else "라자냐 한 봉투 주세요.\n19~24 × 5.5~8 cm, 1 mm보다 얇게요."
		)
	_counter.sealed = _counter.sold or not _deliver_button.disabled
	_counter.queue_redraw()


func _refresh_selection_visual(
	piece: SheetMesh, selected_sheet: bool, bundle_node: Node3D, selected_bundle: bool, free: bool
) -> void:
	var selected := selected_sheet or selected_bundle
	_selection.text = "선택한 면" if selected else "선택한 면 없음"
	if free and selected_sheet:
		_selection.text = "선택한 면 · 약 %.1f g" % SaleModel.FreeSale.grams(piece.sheet)
	elif free and selected_bundle:
		var data := _extruder_rig.bundle_data(bundle_node)
		if data != null:
			_selection.text = (
				"%s · %.1f cm (약 %.1f g)"
				% [ExtruderModel.die_label(data.die), data.length * 100.0, data.grams]
			)
	var idle := not _extruder_view and not _cutting.busy() and not _cutting.moving()
	_measure.visible = idle and selected_sheet
	_outline.visible = idle and not _extruder_rig.busy() and selected
	if _measure.visible:
		var frame := piece.global_transform.orthonormalized()
		var bounds := SaleModel.footprint(piece.sheet)
		var cell := Vector2(piece.sheet.cell_width, piece.sheet.cell_length)
		var size := Vector2(bounds.size) * cell
		var center := (
			(Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * cell
			- Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
		)
		_outline.transform = frame
		_outline.scale = Vector3(size.x + 0.004, 1.0, size.y + 0.004)
		_outline.position = frame * Vector3(center.x, piece.sheet.thickest() + 0.001, center.y)
		var start := -piece.sheet.length() * 0.5 + bounds.position.y * piece.sheet.cell_length
		_measure.transform = frame
		_measure.position = frame * Vector3(0.0, 0.003, start + 0.15)
		var left := INF
		for other in _cutting.pieces:
			left = minf(left, other.global_position.x - other.sheet.width() * 0.5)
		_measure.position.x = left - 0.02
	elif _outline.visible and selected_bundle:
		var data := _extruder_rig.bundle_data(bundle_node)
		if data != null:
			_outline.transform = bundle_node.global_transform.orthonormalized()
			_outline.scale = Vector3(ExtruderRig.BUNDLE_HIT_WIDTH + 0.004, 1.0, data.length + 0.004)
			_outline.position = bundle_node.global_position + Vector3(0.0, 0.004, 0.0)


func _refresh_free_counter() -> void:
	var sold := _free_sale.delivered
	var minimum := SaleModel.FreeSale.MINIMUM_GRAMS
	var grams := _free_sale.packed_grams
	if not sold and not _free_sale.can_deliver():
		grams = minf(grams, minimum - 0.1)
	if _free_sale.is_reorder():
		_counter.customer_kind = Counter.CustomerKind.RETURNING
		_counter.portrait_index = 2
	elif _free_sale.is_first_bag():
		_counter.customer_kind = Counter.CustomerKind.FIRST
		_counter.portrait_index = 2
	else:
		_counter.customer_kind = Counter.CustomerKind.ANONYMOUS
		_counter.portrait_index = 1
	_counter.customer_present = not (_free_sale.is_reorder() and sold)
	_counter.packed = not sold and grams > 0.0
	_counter.sold = sold
	var request := SaleCopy.free_request(_free_sale)
	_order.text = (
		"%s\n봉투 %.1f / %.0f g\n보유 %d (판매 수입 %d · 재료비 %d)"
		% [request, grams, minimum, _free_sale.balance(), _free_sale.revenue, _free_sale.expenses]
	)


func _refresh_guide() -> void:
	_guide_button.visible = _second_order and _sale.sales == 0
	_guide_button.text = "동작 안내 접기" if _guide_button.button_pressed else "동작 안내 보기"
	_guide.visible = not _second_order or (_guide_button.visible and _guide_button.button_pressed)
	if not _guide.visible:
		return
	if _sale.sales != 0:
		_guide.text = "첫 봉투를 완성했어요!\n남은 반죽은 자유롭게 잘라 보세요. 작업대 밖으로 끌면 버릴 수 있어요."
	elif _sale.bag != null:
		_guide.text = "면이 봉투에 담겼어요.\n손님에게 건네기를 눌러 판매를 마쳐 보세요."
	elif _feed_frames_left > 0 or _cutting.moving() or _sheet_mesh.grid.resting:
		_guide.text = "반죽을 내려놓고 있어요. 잠깐 기다려 주세요."
	elif (
		_holding
		or _folding
		or _cutting.busy()
		or ((_cranking or _dialing) and not _roller.loaded and not _is_laid_out())
	):
		_guide.text = "마우스를 놓으면 다음 동작을 할 수 있어요."
	elif _is_laid_out():
		_guide.text = Guide.cutting(
			_cutting, _knife_button.button_pressed, not _feed_again_button.disabled
		)
	else:
		_guide.text = Guide.rolling(_roller)
		if not _turn_button.disabled:
			_guide.text += "\n너비를 바꾸고 싶으면 90° 돌리기를 써 보세요."
