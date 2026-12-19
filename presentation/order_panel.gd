extends HBoxContainer

## Customer order panel: the order on the left and the counter with the customer on the right.
## It owns its widgets and reports actions; scenes/play.gd keeps the order flow and sale rules.

signal deliver_pressed
signal next_order_pressed
signal product_name_changed(new_name: String)

const Counter := preload("res://presentation/sale_counter.gd")

var counter := Counter.new()
var deliver_button := Button.new()
var next_order_button := Button.new()
var order := Label.new()
var product_name := LineEdit.new()
var reorder_dialogue := RichTextLabel.new()


func _init() -> void:
	position = Vector2(744, 520)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 14)
	# The order sits below the lowest part of the crank sweep.
	var order_margin := MarginContainer.new()
	order_margin.add_theme_constant_override("margin_top", 26)
	order_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(order_margin)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 274
	column.add_theme_constant_override("separation", 2)
	order_margin.add_child(column)
	reorder_dialogue.custom_minimum_size.y = 46
	column.add_child(reorder_dialogue)
	order.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	order.add_theme_constant_override("line_spacing", 0)
	order.add_theme_font_size_override("font_size", 14)
	column.add_child(order)
	product_name.name = "ProductName"
	product_name.placeholder_text = "상품 이름 (선택)"
	product_name.text_changed.connect(
		func(new_name: String) -> void: product_name_changed.emit(new_name)
	)
	column.add_child(product_name)
	deliver_button.text = "손님에게 건네기"
	deliver_button.pressed.connect(func() -> void: deliver_pressed.emit())
	column.add_child(deliver_button)
	next_order_button.name = "NextOrder"
	next_order_button.pressed.connect(func() -> void: next_order_pressed.emit())
	column.add_child(next_order_button)
	add_child(counter)
