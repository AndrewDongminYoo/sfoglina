class_name MultiWheelBar
extends HBoxContainer

## The control of the multi-wheel cutter: a toggle that takes the tool, and the spacing of
## its wheels, which the player sets before the cut.

var tool_button := Button.new()
var narrower := Button.new()
var wider := Button.new()
var _label := Label.new()
var _place: CuttingPlace


func _init() -> void:
	name = "MultiWheelBar"
	tool_button.name = "MultiWheelCutter"
	tool_button.text = "다중 휠 커터"
	tool_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	narrower.text = "−"
	narrower.tooltip_text = "휠 간격을 좁혀요."
	wider.text = "+"
	wider.tooltip_text = "휠 간격을 넓혀요."
	_label.custom_minimum_size.x = 56
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.tooltip_text = "휠 간격"
	_label.mouse_filter = Control.MOUSE_FILTER_STOP
	narrower.pressed.connect(_step.bind(-1))
	wider.pressed.connect(_step.bind(1))
	for control: Control in [tool_button, narrower, _label, wider]:
		add_child(control)


## Go at the end of `column`, set the spacing of `place`, and register the tool in `tools`.
func attach(column: Container, place: CuttingPlace, tools: Dictionary) -> void:
	_place = place
	tools[CuttingPlace.Tool.MULTI_WHEEL] = tool_button
	column.add_child(self)
	_refresh()


func _step(cells: int) -> void:
	_place.wheel_spacing += cells
	_refresh()


func _refresh() -> void:
	_label.text = "%d mm" % roundi(_place.wheel_spacing * CuttingPlace.SPACING_STEP * 1000.0)
	narrower.disabled = _place.wheel_spacing <= 1
	wider.disabled = _place.wheel_spacing >= CuttingPlace.MAX_SPACING
