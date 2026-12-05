extends "res://scenes/sheet_preview.gd"

## Controlled A/B experiment: one pasta machine and two independent sheets. The
## selected sheet goes into the top of the machine; the other lies on the bench to
## the left. No dough state names or numerical hints reveal which sheet is drying.
const SAMPLE_AGE := 840.0
const PARKED_X := -0.18

var _samples: Array[SheetMesh] = []
var _remaining_frames: Array[int] = [0, 0]
## Per sample, true while the sheet is out of the machine on the bench.
var _out: Array[bool] = [false, false]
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
	second.bench_front_z = BENCH_FRONT_Z
	add_child(second)
	_samples.append(second)
	_place_sheet_mesh(second, PARKED_X)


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
	hint.text = (
		"손잡이를 시계 방향으로 돌려 반죽을 롤러에 통과시키세요."
		+ "\n길게 나오는 반죽은 손잡이를 멈추고, 늘어진 부분을 놓이는 방향의 반대쪽으로 끌어 접습니다."
		+ "\n곧게 놓인 반죽은 가장자리를 위로 끌어 들어 볼 수 있습니다."
		+ "\n다이얼은 양방향으로 돌립니다."
		+ "\n다 민 반죽은 펼치기로 옆자리에 곧게 펼치고, 칼을 들고 끌었다 놓아 자를 대고 자릅니다."
		+ "\n자른 조각은 작업대 밖으로 끌어 버립니다."
	)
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
	_letter_fold_button.text = "세 겹 접기"
	_letter_fold_button.pressed.connect(_letter_fold)
	row.add_child(_letter_fold_button)
	_turn_button.text = "90° 돌리기"
	_turn_button.pressed.connect(_turn)
	row.add_child(_turn_button)
	_feed_again_button.text = "다시 넣기"
	_feed_again_button.pressed.connect(_feed_again)
	row.add_child(_feed_again_button)
	_connect_cutting_controls()
	_lay_out_button.text = "펼치기"
	row.add_child(_lay_out_button)
	_knife_button.text = "파스타 커터"
	row.add_child(_knife_button)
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
	_feed_frames_left = 0
	_remaining_frames = [0, 0]
	_out = [false, false]
	_clock_running = false
	_clock_elapsed = 0.0
	_clock_button.set_pressed_no_signal(false)
	_clear_cutting()
	for i in 2:
		var sheet := SheetModel.create_hand_made(COLUMNS, ROWS, CELL, START_THICKNESS, 1.0)
		if i == 1:
			sheet.dry(SAMPLE_AGE, false)
		_samples[i].set_sheet(sheet)
	_selected = 0
	_sheet_mesh = _samples[0]
	_roller = RollerModel.new(_sheet_mesh.sheet)
	_insert(_samples[0])
	_lay_flat(_samples[1])
	_place_sheet()


func _set_clock(enabled: bool) -> void:
	_clock_running = enabled


## The selected sheet goes into the top of the machine; a sheet that was out on the
## bench when it was parked (laid by a pass, straight or in a stack, lifted, or
## shaped) waits as it is in front of the machine for "feed again". The other one is
## parked on the bench: a sheet that waited in the machine is laid flat, and a
## sheet that came out keeps its shape and settles over the next frames, without
## blocking input.
func _select_sample(which: int) -> void:
	if which == _selected or _laid_out.has(_samples[which]):
		return
	if _roller.in_pass() or _holding or _cranking or _dialing or _feed_frames_left > 0:
		return
	if _cutting.busy() or _stack_waits():
		return
	var parked := _samples[_selected]
	_out[_selected] = not _roller.loaded
	if parked.grid.feeding:
		_lay_flat(parked)
		_remaining_frames[_selected] = 0
	else:
		_remaining_frames[_selected] = maxi(0, _settle_frames_left)
	_settle_frames_left = 0
	var settling := _remaining_frames[which]
	_remaining_frames[which] = 0
	_selected = which
	_sheet_mesh = _samples[which]
	# The machine keeps its dial setting when another sheet is placed in it.
	_roller.sheet = _sheet_mesh.sheet
	# A sheet that was out stays on the bench in front of the machine as it is, and
	# goes on settling; "feed again" carries it in. Inserting it at once would
	# forget the stack. An edge lift forgets `laid`, so the grid cannot tell.
	if _out[which]:
		_roller.take_out()
		_settle_frames_left = settling
	else:
		_roller.feed_again()
		_insert(_sheet_mesh)
	_place_sheet()


## A stack fed again waits in the machine until the crank pulls it in; parking it
## would lay it flat. One that the rollers cannot press even at the thinnest setting,
## or that dried too much for them to grip, does not hold the samples.
func _stack_waits() -> bool:
	return (
		_sheet_mesh.grid.fed_from_stack
		and _roller.fits()
		and _sheet_mesh.sheet.thicker_than(RollerModel.GAPS[-1])
		and _roller.mean_moisture() >= RollerModel.GRIP_MOISTURE
	)


func _place_sheet() -> void:
	super._place_sheet()
	var busy := (
		_roller.in_pass() or _holding or _feed_frames_left > 0 or _cutting.busy() or _stack_waits()
	)
	for i in 2:
		_place_sheet_mesh(_samples[i], MACHINE_X if i == _selected else PARKED_X)
		_selection_buttons[i].set_pressed_no_signal(i == _selected)
		# A sample laid out at the cutting place does not come back to the machine.
		_selection_buttons[i].disabled = busy or (i != _selected and _laid_out.has(_samples[i]))
	_fold_button.disabled = busy or _sheet_mesh.sheet.length_cells < 2 or _is_laid_out()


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
				if not _laid_out.has(sample):
					sample.sheet.dry(_clock_elapsed, false)
					sample.refresh_state()
			_cutting.dry(_clock_elapsed)
			_clock_elapsed = 0.0
	super._physics_process(delta)


func _update_roller_label() -> void:
	# Report the machine setting without revealing either sheet's moisture or load.
	_roller_label.text = "다이얼 %d · 롤러 간격 %.1f mm" % [_roller.dial, _roller.gap() * 1000.0]
	# The way to drag the hanging part to fold it changes with each fold.
	if _is_laid_out():
		_roller_label.text += "\n칼을 들고 반죽 위를 눌러 끌었다 놓으면 자를 대고 자릅니다."
	var laid := _sheet_mesh.grid.laid
	if _roller.in_pass() and laid != null:
		var way := "기계 쪽" if laid.direction() < 0.0 else "앞쪽"
		_roller_label.text += "\n접으려면 손잡이를 멈추고 늘어진 부분을 %s으로 끌어 보세요." % way
