extends "res://scenes/sheet_preview.gd"

## Controlled A/B experiment: one roller and two independent sheets.
## No dough state names or numerical hints reveal which sheet is drying.
const SAMPLE_AGE := 840.0
const PARKED_X := -0.18

var _samples: Array[SheetMesh] = []
var _remaining_frames: Array[int] = [0, 0]
var _selected := 0
var _selection_buttons: Array[Button] = []
var _fold_button := Button.new()
var _clock_button := CheckButton.new()
var _clock_running := false
var _clock_elapsed := 0.0


func _build_world() -> void:
	super._build_world()
	_samples.append(_sheet_mesh)
	var second := SheetMesh.new()
	add_child(second)
	_samples.append(second)
	_camera.position = Vector3(0.12, 0.37, 0.43)
	_camera.look_at(Vector3(-0.045, 0.0, -0.035))


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# The preview owns these controls; keep their lifetime tied to this scene.
	var debug := Control.new()
	debug.hide()
	layer.add_child(debug)
	for control in [_moisture_label, _moisture_slider]:
		debug.add_child(control)
	var panel := VBoxContainer.new()
	panel.position = Vector2(20, 20)
	layer.add_child(panel)
	var title := Label.new()
	title.text = "반죽 두 장 비교"
	panel.add_child(title)
	var hint := Label.new()
	hint.text = "가장자리를 위로 끌어 들어 보세요.\n손잡이는 시계 방향으로, 다이얼은 양방향으로 돌립니다."
	panel.add_child(hint)
	panel.add_child(_roller_label)
	var row := HBoxContainer.new()
	panel.add_child(row)
	for i in 2:
		var button := Button.new()
		button.text = "반죽 %s" % ["A", "B"][i]
		button.toggle_mode = true
		button.pressed.connect(_select_sample.bind(i))
		_selection_buttons.append(button)
		row.add_child(button)
	_fold_button.text = "반으로 접기"
	_fold_button.pressed.connect(_fold)
	row.add_child(_fold_button)
	var reset := Button.new()
	reset.text = "두 장 처음부터"
	reset.pressed.connect(_reset)
	row.add_child(reset)
	_clock_button.text = "작업대에서 시간 흐르기"
	_clock_button.toggled.connect(_set_clock)
	panel.add_child(_clock_button)


func _reset() -> void:
	_release()
	_settle_frames_left = 0
	_remaining_frames = [0, 0]
	_clock_running = false
	_clock_elapsed = 0.0
	_clock_button.set_pressed_no_signal(false)
	for i in 2:
		var sheet := SheetModel.create(COLUMNS, ROWS, CELL, START_THICKNESS, 1.0)
		if i == 1:
			sheet.dry(SAMPLE_AGE, false)
		_samples[i].set_sheet(sheet)
	_selected = 0
	_sheet_mesh = _samples[0]
	_roller = RollerModel.new(_sheet_mesh.sheet)
	_place_sheet()


func _set_clock(enabled: bool) -> void:
	_clock_running = enabled


func _select_sample(which: int) -> void:
	if _roller.in_pass() or _holding or _cranking or _dialing:
		return
	# Let the parked sheet settle over subsequent frames, without blocking input.
	_remaining_frames[_selected] = maxi(0, _settle_frames_left)
	_settle_frames_left = _remaining_frames[which]
	_remaining_frames[which] = 0
	_selected = which
	_sheet_mesh = _samples[which]
	# The machine keeps its dial setting when another sheet is placed in it.
	_roller.sheet = _sheet_mesh.sheet
	_place_sheet()


func _place_sheet() -> void:
	super._place_sheet()
	for i in 2:
		if i == _selected:
			_samples[i].position.x = 0.0
		else:
			_samples[i].position = Vector3(PARKED_X, 0.0, 0.0)
		_selection_buttons[i].set_pressed_no_signal(i == _selected)
		_selection_buttons[i].disabled = _roller.in_pass() or _holding
	_fold_button.disabled = _roller.in_pass() or _holding or _sheet_mesh.sheet.length_cells < 2


func _physics_process(delta: float) -> void:
	var parked := 1 - _selected
	if _remaining_frames[parked] > 0:
		_remaining_frames[parked] -= 1
		var sample := _samples[parked]
		if sample.grid.step(GRID_STEP):
			sample.refresh_state()
		sample.redraw()
	# Dry only on the bench; a pass must remain finishable with the clock enabled.
	if _clock_running and not _roller.in_pass():
		_clock_elapsed += delta
		if _clock_elapsed >= 1.0:
			for sample in _samples:
				sample.sheet.dry(_clock_elapsed, false)
				sample.refresh_state()
			_clock_elapsed = 0.0
	super._physics_process(delta)


func _update_roller_label() -> void:
	# Report the machine setting without revealing either sheet's moisture or load.
	_roller_label.text = "롤러 간격: %.1f mm (임시값)" % (_roller.gap() * 1000.0)
