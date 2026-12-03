extends "res://scenes/workbench.gd"

const Counter := preload("res://presentation/sale_counter.gd")
const Guide := preload("res://presentation/first_sale_guide.gd")
const REASONS := {
	"broken": "부서진 부분이 있어요. 온전한 면을 골라 주세요.",
	"empty": "포장할 면을 골라 주세요.",
	"layers": "반죽의 층이 붙지 않았어요.",
	"mixing": "반죽이 아직 고르게 섞이지 않았어요.",
	"rectangle": "모서리를 정리해 직사각형으로 만들어 주세요.",
	"size": "24~25 × 5.5~8 cm 정도의 면이 필요해요.",
	"thickness": "두께가 1 mm보다 얇아야 해요.",
}

var _sale := SaleModel.new()
var _pack_button := Button.new()
var _deliver_button := Button.new()
var _next_order_button := Button.new()
var _fold_button := Button.new()
var _result := Label.new()
var _order := Label.new()
var _selection := Label.new()
var _counter := Counter.new()
var _measure := MeasuringRuler.new()
var _outline := MeshInstance3D.new()
var _guide := Label.new()
var _guide_button := Button.new()
var _second_order := false


func _build_world() -> void:
	super._build_world()
	_measure.set_length(0.30)
	_measure.hide()
	add_child(_measure)
	_outline.name = "SelectionOutline"
	var border := ImmediateMesh.new()
	border.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for corner in [
		Vector2(-0.5, -0.5),
		Vector2(0.5, -0.5),
		Vector2(0.5, 0.5),
		Vector2(-0.5, 0.5),
		Vector2(-0.5, -0.5)
	]:
		border.surface_add_vertex(Vector3(corner.x, 0.0, corner.y))
	border.surface_end()
	_outline.mesh = border
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.12, 0.3, 0.28)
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
	_result.custom_minimum_size.x = 280
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(_result)
	var reset := Button.new()
	reset.text = "처음부터"
	reset.pressed.connect(_reset)
	controls.add_child(reset)
	var customer := VBoxContainer.new()
	customer.position = Vector2(970, 420)
	customer.custom_minimum_size.x = 290
	layer.add_child(customer)
	customer.add_child(_counter)
	_order.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_order.custom_minimum_size.x = 290
	customer.add_child(_order)
	_deliver_button.text = "손님에게 건네기"
	_deliver_button.pressed.connect(_deliver)
	customer.add_child(_deliver_button)
	_next_order_button.name = "NextOrder"
	_next_order_button.text = "다음 주문"
	_next_order_button.pressed.connect(_start_next_order)
	customer.add_child(_next_order_button)


func _reset() -> void:
	_second_order = false
	_prepare_order()


func _start_next_order() -> void:
	if _second_order or _sale.sales == 0 or _cutting.busy() or _cutting.moving():
		return
	_second_order = true
	_prepare_order()


func _prepare_order() -> void:
	_sale.reset()
	_result.text = ""
	_guide_button.set_pressed_no_signal(false)
	_release()
	_dialing = false
	_settle_frames_left = 0
	super._reset()
	_refresh_sale()


func _place_sheet() -> void:
	super._place_sheet()
	_fold_button.disabled = (
		_roller.in_pass() or _holding or _feed_frames_left > 0 or _is_laid_out()
	)
	_refresh_sale()


func _pack_selected() -> bool:
	var piece := _cutting.selected
	if (
		_sale.bag != null
		or _sale.sales != 0
		or _cutting.busy()
		or _cutting.moving()
		or not is_instance_valid(piece)
		or _knife_button.button_pressed
	):
		return false
	var assessment := SaleModel.assess(piece.sheet)
	if not assessment.accepted:
		var reason: String = assessment.quality if assessment.quality != "" else assessment.order
		_result.text = REASONS[reason]
		return false
	if not _cutting.take_piece(piece):
		return false
	if not _sale.pack(piece.sheet):
		_cutting.add_child(piece)
		_cutting.pieces.append(piece)
		_cutting.selected = piece
		return false
	piece.queue_free()
	_result.text = "면 한 장을 봉투에 담았어요."
	_refresh_sale()
	return true


func _deliver() -> bool:
	if not _sale.deliver():
		return false
	_result.text = "판매를 마쳤어요.\n"
	_result.text += ("남은 반죽은 자유롭게 잘라 보세요." if _second_order else "다음 주문을 시작하면 남은 반죽을 치워요.")
	_refresh_sale()
	return true


func _refresh_sale() -> void:
	_refresh_guide()
	var piece := _cutting.selected
	var selected := is_instance_valid(piece) and _cutting.pieces.has(piece)
	_pack_button.disabled = (
		not selected
		or _cutting.busy()
		or _cutting.moving()
		or _knife_button.button_pressed
		or _sale.bag != null
		or _sale.sales != 0
	)
	_deliver_button.disabled = _sale.bag == null or _sale.sales != 0
	_next_order_button.visible = _sale.sales != 0 and not _second_order
	_next_order_button.disabled = _cutting.busy() or _cutting.moving()
	_deliver_button.visible = not _next_order_button.visible
	_selection.text = "선택한 면" if selected else "선택한 면 없음"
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

	_counter.packed = _sale.bag != null
	_counter.sold = _sale.sales != 0
	_counter.queue_redraw()
	_order.text = (
		"고마워요! 집에서 맛있게 구워 먹을게요."
		if _sale.sales != 0
		else "라자냐 한 봉투 주세요.\n24~25 × 5.5~8 cm, 1 mm보다 얇게요."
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
		_guide.text = Guide.cutting(_cutting, _knife_button.button_pressed)
	else:
		_guide.text = Guide.rolling(_roller)
		if not _turn_button.disabled:
			_guide.text += "\n너비를 바꾸고 싶으면 90° 돌리기를 써 보세요."
