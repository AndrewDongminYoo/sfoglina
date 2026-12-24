extends VBoxContainer

## Left control panel of the play scene: views, dough and cutting tools, purchases, guidance,
## and packing. It owns its widgets and reports actions; scenes/play.gd decides what they do.

signal book_pressed
signal buy_extruder_pressed
signal dough_pressed
signal fold_pressed
signal free_view_pressed
signal guide_toggled
signal pack_matching_pressed
signal pack_pressed
signal reset_pressed
signal retry_order_pressed
signal rulers_toggled(on: bool)
signal view_selected(extruder: bool, cutting: bool)

const ExtruderPanel := preload("res://presentation/extruder_panel.gd")
const Guide := preload("res://presentation/first_sale_guide.gd")

var bench_nav_button := Button.new()
var book_button := Button.new()
var buy_extruder_button := Button.new()
var cutter_bar := MultiWheelBar.new()
var dough_button := Button.new()
var extruder_controls := ExtruderPanel.new()
var extruder_view_button := Button.new()
var filling_bar := FillingBar.new()
var fold_button := Button.new()
var guide := Label.new()
var guide_button := Button.new()
var pack_all_button := Button.new()
var pack_button := Button.new()
var result := Label.new()
var retry_order_button := Button.new()
## The controls that the extruder view hides.
var roller_controls: Array[Control] = []
var roller_view_button := Button.new()
var ruler_button := Button.new()
var selection := Label.new()
var view_bar := HBoxContainer.new()
var view_button := Button.new()
var wheel_button := Button.new()


func _init() -> void:
	position = Vector2(20, 20)
	custom_minimum_size.x = 280


## Lay out the column. The label and the buttons in the arguments belong to the workbench, which
## connects them; `place` and `tools` go to the bars, which register their tools.
func build(
	roller_label: Label,
	letter_fold_button: Button,
	turn_button: Button,
	feed_again_button: Button,
	lay_out_button: Button,
	place: CuttingPlace,
	tools: Dictionary
) -> void:
	var title := Label.new()
	title.text = "생면 공방"
	title.add_theme_font_size_override("font_size", 24)
	add_child(title)
	_build_view_bar()
	add_child(roller_label)
	fold_button.pressed.connect(func() -> void: fold_pressed.emit())
	for entry in [
		[fold_button, "반으로 접기"],
		[letter_fold_button, "세 겹 접기"],
		[turn_button, "90° 돌리기"],
		[feed_again_button, "다시 넣기"],
		[lay_out_button, "펼치기"],
	]:
		entry[0].text = entry[1]
		add_child(entry[0])
	var tool_row := HBoxContainer.new()
	add_child(tool_row)
	ruler_button.name = "BenchRulersToggle"
	ruler_button.toggle_mode = true
	ruler_button.toggled.connect(func(on: bool) -> void: rulers_toggled.emit(on))
	for entry in [
		[tools[CuttingPlace.Tool.KNIFE], "파스타 커터"],
		[wheel_button, "핑킹 휠"],
		[ruler_button, "재단자"],
	]:
		entry[0].text = entry[1]
		entry[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tool_row.add_child(entry[0])
	cutter_bar.attach(self, place, tools)
	filling_bar.attach(self, tools)
	filling_bar.hide()
	roller_controls = [
		roller_label,
		fold_button,
		letter_fold_button,
		turn_button,
		feed_again_button,
		lay_out_button,
		tool_row,
	]
	var dough_text := "새 반죽 꺼내기 · %d" % SaleModel.FreeSale.DOUGH_COST
	var extruder_text := "압출기 구매 · %d" % SaleModel.FreeSale.EXTRUDER_PRICE
	_add_button(dough_button, "FreeDough", dough_text, dough_pressed)
	_add_button(buy_extruder_button, "BuyExtruder", extruder_text, buy_extruder_pressed)
	_add_button(view_button, "FreeBenchView", "", free_view_pressed)
	_add_button(book_button, "PastaBook", "레시피북", book_pressed)
	add_child(extruder_controls)
	_build_guide()
	add_child(selection)
	_add_button(pack_button, "PackSelected", "선택한 면 봉투에 담기", pack_pressed)
	_add_button(pack_all_button, "PackMatching", "비슷한 면 모두 담기", pack_matching_pressed)
	result.custom_minimum_size.x = 280
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(result)
	retry_order_button.tooltip_text = "작업대의 면을 치우고 이번 주문을 새 반죽으로 시작해요."
	_add_button(retry_order_button, "RetryOrder", Guide.RETRY_ORDER_LABEL, retry_order_pressed)
	var reset := Button.new()
	reset.text = "처음부터"
	reset.pressed.connect(func() -> void: reset_pressed.emit())
	add_child(reset)


## With its row the column is a little too long for the longest delivery result, so the rows
## move closer together.
func show_filling_bar(on: bool) -> void:
	# Each frame refreshes the panel, and a theme override sorts the column again.
	if filling_bar.visible == on:
		return
	filling_bar.visible = on
	if on:
		add_theme_constant_override("separation", 3)
	else:
		remove_theme_constant_override("separation")


func _add_button(button: Button, node_name: String, label: String, action: Signal) -> void:
	button.name = node_name
	button.text = label
	button.pressed.connect(func() -> void: action.emit())
	add_child(button)


func _build_guide() -> void:
	guide_button.name = "OrderGuideToggle"
	guide_button.toggle_mode = true
	guide_button.toggled.connect(func(_on: bool) -> void: guide_toggled.emit())
	add_child(guide_button)
	guide.name = "FirstSaleGuide"
	guide.custom_minimum_size.x = 280
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.add_theme_font_size_override("font_size", 16)
	add_child(guide)


func _build_view_bar() -> void:
	view_bar.name = "ViewBar"
	view_bar.hide()
	add_child(view_bar)
	for entry in [
		[roller_view_button, "RollerNav", "롤러", false, false],
		[bench_nav_button, "BenchNav", "작업대", false, true],
		[extruder_view_button, "ExtruderView", "압출기", true, false],
	]:
		var button: Button = entry[0]
		button.name = entry[1]
		button.text = entry[2]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: view_selected.emit(entry[3], entry[4]))
		view_bar.add_child(button)
