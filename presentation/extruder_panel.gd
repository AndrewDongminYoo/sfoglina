extends VBoxContainer

## Left-panel control group for the motorized pasta extruder.

signal cut_pressed
signal die_selected(die: int)
signal load_pressed
signal motor_toggled(pressed: bool)

const SaleCopy := preload("res://presentation/sale_copy.gd")

var spaghetti_button := Button.new()
var linguine_button := Button.new()
var load_button := Button.new()
var motor_button := Button.new()
var cut_button := Button.new()
var status_label := Label.new()


func _init() -> void:
	name = "ExtruderControls"
	hide()
	var die_row := HBoxContainer.new()
	add_child(die_row)
	spaghetti_button.name = "DieSpaghetti"
	spaghetti_button.text = "스파게티"
	spaghetti_button.toggle_mode = true
	spaghetti_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spaghetti_button.pressed.connect(func() -> void: die_selected.emit(ExtruderModel.Die.SPAGHETTI))
	die_row.add_child(spaghetti_button)
	linguine_button.name = "DieLinguine"
	linguine_button.text = "링귀니"
	linguine_button.toggle_mode = true
	linguine_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linguine_button.pressed.connect(func() -> void: die_selected.emit(ExtruderModel.Die.LINGUINE))
	die_row.add_child(linguine_button)
	load_button.name = "ExtruderLoad"
	load_button.text = "반죽 넣기 · %d" % SaleModel.FreeSale.DOUGH_COST
	load_button.pressed.connect(func() -> void: load_pressed.emit())
	add_child(load_button)
	motor_button.name = "ExtruderMotor"
	motor_button.toggle_mode = true
	motor_button.toggled.connect(func(on: bool) -> void: motor_toggled.emit(on))
	add_child(motor_button)
	cut_button.name = "ExtruderCut"
	cut_button.text = "면 끊기 (Space)"
	cut_button.pressed.connect(func() -> void: cut_pressed.emit())
	add_child(cut_button)
	for btn in [spaghetti_button, linguine_button, load_button, motor_button, cut_button]:
		btn.focus_mode = Control.FOCUS_NONE
	status_label.custom_minimum_size.x = 280
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status_label)


func refresh(extruder: ExtruderModel) -> void:
	spaghetti_button.set_pressed_no_signal(extruder.die == ExtruderModel.Die.SPAGHETTI)
	linguine_button.set_pressed_no_signal(extruder.die == ExtruderModel.Die.LINGUINE)
	var can_die := extruder.can_switch_die()
	spaghetti_button.disabled = not can_die
	linguine_button.disabled = not can_die
	load_button.disabled = not extruder.can_load()
	motor_button.set_pressed_no_signal(extruder.motor_on)
	motor_button.disabled = not extruder.motor_on and not extruder.can_run_motor()
	motor_button.text = "압출 멈춤" if extruder.motor_on else "압출 시작"
	cut_button.disabled = not extruder.can_cut()
	status_label.text = SaleCopy.extruder_status(extruder)
