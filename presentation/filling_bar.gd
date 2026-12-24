class_name FillingBar
extends HBoxContainer

## The controls for filled pasta: one toggle for each thing that the hand takes.

var filling_button := Button.new()
var press_button := Button.new()
var stamp_button := Button.new()


func _init() -> void:
	name = "FillingBar"
	for entry: Array in [
		[filling_button, "Filling", "속 올리기", "펼친 면을 눌러 리코타와 시금치 속을 올려요."],
		[press_button, "Pressing", "누르기", "속 둘레를 따라 끌어 공기를 빼요. 자르지 않은 가장자리도 붙어요."],
		[stamp_button, "RoundStamp", "둥근 스탬프", "덮은 면을 눌러 라비올리를 한 개씩 찍어요."],
	]:
		var button: Button = entry[0]
		button.name = entry[1]
		button.text = entry[2]
		button.tooltip_text = entry[3]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(button)


## Go at the end of `column` and register the tools in `tools`.
func attach(column: Container, tools: Dictionary) -> void:
	tools[CuttingPlace.Tool.FILLING] = filling_button
	tools[CuttingPlace.Tool.PRESSING] = press_button
	tools[CuttingPlace.Tool.ROUND_STAMP] = stamp_button
	column.add_child(self)
