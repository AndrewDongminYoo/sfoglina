extends "res://scenes/workbench.gd"

const Counter := preload("res://presentation/sale_counter.gd")
const Guide := preload("res://presentation/first_sale_guide.gd")
const PLAY_CUTTING_VIEW: Array[Vector3] = [Vector3(0.26, 0.82, 0.79), Vector3(-0.06, 0.0, 0.30)]
const PACK_FLIGHT_FRAMES := 14
const PACK_FLIGHT_TARGET := Vector3(0.32, 0.16, 0.55)
const REASONS := {
	"broken": "부서진 부분이 있어요. 온전한 면을 골라 주세요.",
	"different_outline": "먼저 담은 면과 모양이 달라요.",
	"different_shape": "먼저 담은 면과 크기, 두께, 모양이 비슷한 조각을 골라 주세요.",
	"empty": "포장할 면을 골라 주세요.",
	"layers": "반죽의 층이 붙지 않았어요.",
	"mixed_bag": "상품 기준에 맞지 않는 조각이 있어요. 이름을 비워 자유 판매를 계속해 주세요.",
	"mixing": "반죽이 아직 고르게 섞이지 않았어요.",
	"piece_area": "5 cm² 이상인 조각을 담아 주세요.",
	"rectangle": "모서리를 정리해 직사각형으로 만들어 주세요.",
	"size": "19~24 × 5.5~8 cm 정도의 면이 필요해요.",
	"thickness": "두께가 1 mm보다 얇아야 해요.",
	"too_long": "먼저 담은 면보다 길이가 길어요.",
	"too_narrow": "먼저 담은 면보다 폭이 좁아요.",
	"too_short": "먼저 담은 면보다 길이가 짧아요.",
	"too_thick": "먼저 담은 면보다 두꺼워요.",
	"too_thin": "먼저 담은 면보다 얇아요.",
	"too_wide": "먼저 담은 면보다 폭이 넓어요.",
}
const REORDER_REASONS := {
	"different_outline": "지난번 면과 모양이 달라요.",
	"different_shape": "지난번에 판 면과 크기, 두께, 모양이 비슷한 조각을 골라 주세요.",
	"too_long": "지난번 면보다 길이가 길어요.",
	"too_narrow": "지난번 면보다 폭이 좁아요.",
	"too_short": "지난번 면보다 길이가 짧아요.",
	"too_thick": "지난번 면보다 두꺼워요.",
	"too_thin": "지난번 면보다 얇아요.",
	"too_wide": "지난번 면보다 폭이 넓어요.",
}

const SHAPE_REACTIONS := {
	"lasagna": "이건 라자냐 시트군요? 딱 좋네요!",
	"pappardelle": "이건 파파르델레군요? 딱 좋네요!",
	"tagliatelle": "이건 탈리아텔레군요? 딱 좋네요!",
}

var _sale := SaleModel.new()
var _free_sale := SaleModel.FreeSale.new()
var _dough_button := Button.new()
var _view_button := Button.new()
var _pack_button := Button.new()
var _pack_all_button := Button.new()
var _deliver_button := Button.new()
var _next_order_button := Button.new()
var _retry_order_button := Button.new()
var _fold_button := Button.new()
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
var _free_dry_elapsed := 0.0
var _pack_flights: Array[Dictionary] = []


func _build_world() -> void:
	_cutting_camera_view = PLAY_CUTTING_VIEW
	super._build_world()
	_measure.set_length(0.30)
	_measure.hide()
	add_child(_measure)
	_outline.name = "SelectionOutline"
	var border := ImmediateMesh.new()
	border.surface_begin(Mesh.PRIMITIVE_LINES)
	for half in [0.5, 0.485]:
		var corners := [
			Vector2(-half, -half),
			Vector2(half, -half),
			Vector2(half, half),
			Vector2(-half, half),
		]
		for i in corners.size():
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % corners.size()]
			border.surface_add_vertex(Vector3(a.x, 0.0, a.y))
			border.surface_add_vertex(Vector3(b.x, 0.0, b.y))
	border.surface_end()
	_outline.mesh = border
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.98, 0.72, 0.22)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline.material_override = ink
	_outline.hide()
	add_child(_outline)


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
	_knife_button.text = "칼"
	controls.add_child(_knife_button)
	_dough_button.name = "FreeDough"
	_dough_button.text = "새 반죽 꺼내기 · %d" % SaleModel.FreeSale.DOUGH_COST
	_dough_button.pressed.connect(_buy_dough)
	controls.add_child(_dough_button)
	_view_button.name = "FreeBenchView"
	_view_button.pressed.connect(_toggle_free_view)
	controls.add_child(_view_button)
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
	_pack_button.text = "선택한 면 봉투에 담기"
	_pack_button.pressed.connect(_pack_selected)
	controls.add_child(_pack_button)
	_pack_all_button.name = "PackMatching"
	_pack_all_button.text = "비슷한 면 모두 담기"
	_pack_all_button.pressed.connect(_pack_matching)
	controls.add_child(_pack_all_button)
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
	_customer.position = Vector2(790, 520)
	_customer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_customer.add_theme_constant_override("separation", 14)
	layer.add_child(_customer)
	# The order sits below the lowest part of the crank sweep.
	var order_margin := MarginContainer.new()
	order_margin.add_theme_constant_override("margin_top", 26)
	order_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_customer.add_child(order_margin)
	var order_panel := VBoxContainer.new()
	order_panel.custom_minimum_size.x = 226
	order_panel.add_theme_constant_override("separation", 2)
	order_margin.add_child(order_panel)
	_reorder_dialogue.custom_minimum_size.y = 46
	order_panel.add_child(_reorder_dialogue)
	_order.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_order.add_theme_constant_override("line_spacing", 0)
	_order.add_theme_font_size_override("font_size", 15)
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


func _reset() -> void:
	_clear_pack_flights()
	_second_order = false
	_free_cutting_view = false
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


func _frame() -> void:
	super._frame()
	_advance_pack_flights()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if (
			button.button_index == MOUSE_BUTTON_LEFT
			and button.pressed
			and button.double_click
			and not _knife_button.button_pressed
			and _can_use_cutting_place()
		):
			if _cutting.press(_bench_point(button.position), false):
				_cutting.release()
				_pack_selected()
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


func _is_free_sale() -> bool:
	return _second_order and _sale.sales != 0


func _can_use_cutting_place() -> bool:
	return _is_free_sale() or super._can_use_cutting_place()


func _wants_cutting_view() -> bool:
	return _free_cutting_view or super._wants_cutting_view()


func _can_switch_view() -> bool:
	return not (_cutting.busy() or _cutting.moving() or _feed_frames_left > 0)


func _toggle_free_view() -> void:
	if not _view_button.visible or not _can_switch_view():
		return
	_free_cutting_view = not _free_cutting_view
	if not _free_cutting_view:
		_put_down_knife()
	_place_sheet()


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


func _start_next_order() -> void:
	if _cutting.busy() or _cutting.moving():
		return
	if _is_free_sale():
		if not _free_sale.next_customer():
			return
		_product_name.clear()
		_result.text = ""
		if _free_sale.is_reorder():
			_reorder_dialogue.text = ("지난번에 맛있게 먹었어요.\n‘%s’ 한 봉투 더 주세요." % _free_sale.product.name)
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
	_clear_pack_flights()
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
	_fold_button.disabled = (
		_roller.in_pass() or _holding or _feed_frames_left > 0 or _is_laid_out()
	)
	_refresh_sale()


func _lay_out() -> bool:
	if super._lay_out():
		if _is_free_sale():
			_free_cutting_view = false
			_result.text = ""
		return true
	if _is_free_sale() and _can_lay_out():
		_free_cutting_view = true
		_put_down_knife()
		_result.text = "펼칠 자리가 부족해요. "
		if not _free_sale.delivered:
			_result.text += "남은 면을 봉투에 담거나 작업대 밖으로 끌어 치워 주세요."
		else:
			_result.text += "남은 면을 작업대 밖으로 끌어 치워 주세요."
		_place_sheet()
	return false


func _can_pack_selected() -> bool:
	var piece := _cutting.selected
	var closed := _free_sale.delivered if _is_free_sale() else _sale.bag != null or _sale.sales != 0
	return (
		not closed
		and not _cutting.busy()
		and not _cutting.moving()
		and is_instance_valid(piece)
		and _cutting.pieces.has(piece)
		and not _knife_button.button_pressed
	)


func _pack_selected() -> bool:
	if not _can_pack_selected():
		return false
	var piece := _cutting.selected
	var free := _is_free_sale()
	var reason: String
	if free:
		reason = _free_sale.pack_reason(piece.sheet, _product_name.text)
	else:
		var assessment := SaleModel.assess(piece.sheet)
		reason = assessment.quality if assessment.quality != "" else assessment.order
	if reason != "":
		if free and _free_sale.is_reorder() and REORDER_REASONS.has(reason):
			_result.text = REORDER_REASONS[reason]
		else:
			_result.text = REASONS[reason]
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
	_start_pack_flight(piece)
	_audio.play_pack()
	_result.text = "면 한 장을 봉투에 담았어요."
	_refresh_sale()
	return true


func _batch_pack_candidates() -> Array[SheetMesh]:
	var result: Array[SheetMesh] = []
	if (
		not _is_free_sale()
		or _free_sale.delivered
		or _cutting.busy()
		or _cutting.moving()
		or _knife_button.button_pressed
		or not _cutting.has_pieces()
	):
		return result
	var name := _product_name.text
	if _free_sale.is_reorder():
		for piece in _cutting.pieces:
			if _free_sale.pack_reason(piece.sheet, name) == "":
				result.append(piece)
		return result
	var selected := _cutting.selected
	var has_selected := is_instance_valid(selected) and _cutting.pieces.has(selected)
	if has_selected:
		if _free_sale.pack_reason(selected.sheet, name) != "":
			return result
		result.append(selected)
		var ref := SaleModel.PieceProfile.new(selected.sheet)
		for piece in _cutting.pieces:
			if piece == selected:
				continue
			if (
				_free_sale.pack_reason(piece.sheet, name) == ""
				and SaleModel.FreeSale.matches_profile(piece.sheet, ref)
			):
				result.append(piece)
		return result
	var named := not SaleModel.FreeSale.normalized_name(name).is_empty()
	var seed_ref: SaleModel.PieceProfile = null
	for piece in _cutting.pieces:
		if _free_sale.pack_reason(piece.sheet, name) != "":
			continue
		if named:
			if seed_ref == null:
				seed_ref = SaleModel.PieceProfile.new(piece.sheet)
				result.append(piece)
			elif SaleModel.FreeSale.matches_profile(piece.sheet, seed_ref):
				result.append(piece)
		else:
			result.append(piece)
	return result


func _pack_matching() -> int:
	var candidates := _batch_pack_candidates()
	if candidates.is_empty():
		return 0
	var packed_count := 0
	var name := _product_name.text
	for piece in candidates:
		if _free_sale.pack_reason(piece.sheet, name) != "":
			continue
		if not _cutting.take_piece(piece):
			continue
		if not _free_sale.pack(piece.sheet, name):
			_cutting.add_child(piece)
			_cutting.pieces.append(piece)
			continue
		_start_pack_flight(piece, mini(packed_count * 2, 16))
		packed_count += 1
	if packed_count == 0:
		return 0
	_audio.play_pack()
	_result.text = (
		"면 한 장을 봉투에 담았어요." if packed_count == 1 else "면 %d장을 한꺼번에 봉투에 담았어요." % packed_count
	)
	_refresh_sale()
	return packed_count


func _start_pack_flight(piece: SheetMesh, delay: int = 0) -> void:
	add_child(piece)
	(
		_pack_flights
		. append(
			{
				"delay": delay,
				"from_pos": piece.position,
				"from_scale": piece.scale,
				"frames_left": PACK_FLIGHT_FRAMES,
				"piece": piece,
			}
		)
	)


func _advance_pack_flights() -> void:
	var kept: Array[Dictionary] = []
	for flight in _pack_flights:
		var piece: SheetMesh = flight["piece"]
		if not is_instance_valid(piece):
			continue
		var wait: int = flight["delay"]
		if wait > 0:
			flight["delay"] = wait - 1
			kept.append(flight)
			continue
		var left: int = flight["frames_left"] - 1
		flight["frames_left"] = left
		if left <= 0:
			piece.queue_free()
			continue
		var t := smoothstep(0.0, 1.0, 1.0 - float(left) / PACK_FLIGHT_FRAMES)
		var from_pos: Vector3 = flight["from_pos"]
		var from_scale: Vector3 = flight["from_scale"]
		var arc := Vector3(0.0, sin(PI * t) * 0.08, 0.0)
		piece.position = from_pos.lerp(PACK_FLIGHT_TARGET, t) + arc
		piece.scale = from_scale.lerp(from_scale * 0.25, t)
		kept.append(flight)
	_pack_flights = kept


func _clear_pack_flights() -> void:
	for flight in _pack_flights:
		var piece: SheetMesh = flight["piece"]
		if is_instance_valid(piece):
			piece.queue_free()
	_pack_flights.clear()


func _deliver() -> bool:
	if _is_free_sale():
		if not _free_sale.deliver(_product_name.text):
			return false
		_audio.play_deliver()
		_counter.trigger_celebration()
		_result.text = "면 한 봉투를 팔았어요."
		if _free_sale.is_first_bag() and _free_sale.product != null:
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
		_result.text = REASONS["mixed_bag"]
	elif _result.text == REASONS["mixed_bag"]:
		_result.text = ""
	_refresh_sale()


func _refresh_sale() -> void:
	_refresh_guide()
	var piece := _cutting.selected
	var selected := is_instance_valid(piece) and _cutting.pieces.has(piece)
	var free := _is_free_sale()
	_pack_button.disabled = not _can_pack_selected()
	var batch_candidates: Array[SheetMesh] = []
	if free:
		batch_candidates = _batch_pack_candidates()
	_pack_all_button.visible = free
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
	_deliver_button.text = ("손님에게 건네기 · %d" % SaleModel.FreeSale.BAG_PRICE if free else "손님에게 건네기")
	_deliver_button.disabled = (
		not _free_sale.can_deliver(_product_name.text)
		if free
		else _sale.bag == null or _sale.sales != 0
	)
	_product_name.visible = (
		free
		and _free_sale.is_first_bag()
		and (not _free_sale.delivered or _free_sale.product != null)
	)
	_product_name.editable = not _free_sale.delivered
	_reorder_dialogue.visible = free and _free_sale.is_reorder() and not _free_sale.delivered
	_dough_button.visible = free
	_dough_button.disabled = not _can_buy_dough()
	_view_button.visible = (
		free and not _is_laid_out() and (_free_cutting_view or _cutting.has_pieces())
	)
	_view_button.disabled = not _can_switch_view()
	_view_button.text = "롤러 보기" if _free_cutting_view else "작업대 보기"
	_next_order_button.visible = (
		_free_sale.has_next_customer() if free else _sale.sales != 0 and not _second_order
	)
	_next_order_button.text = "다음 손님" if free else "다음 주문"
	_next_order_button.disabled = _cutting.busy() or _cutting.moving()
	_retry_order_button.visible = _order_can_be_retried()
	_retry_order_button.disabled = _cutting.busy() or _cutting.moving()
	_deliver_button.visible = not _next_order_button.visible
	_selection.text = "선택한 면" if selected else "선택한 면 없음"
	if free and selected:
		_selection.text = "선택한 면 · 약 %.1f g" % SaleModel.FreeSale.grams(piece.sheet)
	_measure.visible = selected and not _cutting.busy() and not _cutting.moving()
	_outline.visible = _measure.visible
	if _measure.visible:
		var frame := piece.global_transform.orthonormalized()
		var bounds := SaleModel.footprint(piece.sheet)
		var size := Vector2(bounds.size) * Vector2(piece.sheet.cell_width, piece.sheet.cell_length)
		var center := (
			(Vector2(bounds.position) + Vector2(bounds.size) * 0.5)
			* Vector2(piece.sheet.cell_width, piece.sheet.cell_length)
		)
		center -= Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
		_outline.transform = frame
		_outline.scale = Vector3(size.x + 0.004, 1.0, size.y + 0.004)
		_outline.position = frame * Vector3(center.x, piece.sheet.thickest() + 0.001, center.y)
		var start := -piece.sheet.length() * 0.5 + bounds.position.y * piece.sheet.cell_length
		_measure.transform = frame
		_measure.position = frame * Vector3(0.0, 0.003, start + 0.15)
		# Keep the ruler outside the whole group, so it cannot hide an adjacent strip.
		var left := INF
		for other in _cutting.pieces:
			left = minf(left, other.global_position.x - other.sheet.width() * 0.5)
		_measure.position.x = left - 0.02

	if free:
		_refresh_free_counter()
	else:
		_counter.customer_kind = Counter.CustomerKind.FIRST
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
	_counter.packed = not sold and grams > 0.0
	_counter.sold = sold
	var request := "자유 판매"
	if _free_sale.is_reorder():
		var profile := _free_sale.product.reference
		request = (
			"역시 이 맛이에요! 다음에도 또 올게요."
			if sold
			else (
				"폭 %.2f × 길이 %.2f cm\n두께 %.2f mm · %s"
				% [
					profile.width * 100.0,
					profile.length * 100.0,
					profile.mean_thickness * 1000.0,
					_outline_label(profile.coverage)
				]
			)
		)
	elif sold:
		if _free_sale.is_first_bag() and _free_sale.product != null:
			request = "‘%s’? 처음 듣는 이름인데, 맛있겠네요." % _free_sale.product.name
		elif SHAPE_REACTIONS.has(_free_sale.recognized_shape):
			request = SHAPE_REACTIONS[_free_sale.recognized_shape]
		else:
			request = "고마워요! 집에서 맛있게 먹어 볼게요."
	_order.text = (
		"%s\n봉투 %.1f / %.0f g\n재료비 %d · 판매 수입 %d"
		% [request, grams, minimum, _free_sale.expenses, _free_sale.revenue]
	)


static func _outline_label(coverage: float) -> String:
	if coverage >= 0.95:
		return "반듯한 모양"
	if coverage >= 0.80:
		return "모서리가 둥근 모양"
	return "굴곡진 모양"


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
