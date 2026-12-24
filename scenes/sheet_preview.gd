extends "res://scenes/workbench.gd"

## Preview: one sheet and the hand-cranked pasta machine clamped at the right edge
## of the bench, a fixed camera in front of the machine on the crank side, and a
## debug panel.
## - The sheet starts with its end in the top of the machine. Press the crank and
##   drag around it to feed the sheet down through the rollers; it hangs and lies
##   down on the bench in front.
## - Press the dial and drag around it: clockwise makes the gap thinner.
## - A long sheet is laid on the bench as it comes out, first toward the front. To
##   fold it, stop the crank, press the part that hangs from the rollers, and drag
##   it the other way: as soon as the drag is 2 cm long, the sheet folds where it
##   meets the bench, and the next part is laid on top in the other direction. The
##   hanging part follows the hand but does not stretch.
## - Between passes, press near the edge of a sheet that lies straight on the
##   bench and drag up to lift it; release to put it down.
## - "Feed again" moves the sheet from the bench back into the top of the machine,
##   the end that came out first going in first. "Fold" folds it in half on the
##   bench and turns it so the folded edge goes in first.
## - "Letter fold" folds both ends to the middle, in three layers, to square the
##   round ends. "Turn 90°" turns a sheet that is out on the bench, so its length
##   becomes its width; a sheet longer than the rollers does not turn.
## - "Lay out" moves the sheet that is out on the bench to the cutting place beside
##   the machine and lays it straight at its full length; a stack unfolds. It does
##   not go back into the machine. With "Knife", press, drag and release to cut
##   against a ruler; without it, drag a piece off the bench to throw it away (see
##   CuttingPlace).
##
## Capture mode renders one frame to a PNG and quits. User arguments:
##   --capture=<path>    write the PNG and quit
##   --moisture=<value>  set every cell to this moisture
##   --dry-seconds=<s>   dry the sheet on the open bench (edges dry faster)
##   --fold              fold the sheet in half (it is then out on the bench)
##   --dial=<steps>      turn the dial this many settings thinner first
##   --crank=<radians>   turn the crank this far at the current dial setting
##   --feed-again=<frames>  start "Feed again" and run this many animation frames
##   --knead-passes=<n>  finish the first pass, then fold, feed again, and pass n times
##   --lift=<meters>     take the sheet out onto the bench, hold its front edge at
##                       this height and let it settle
##   --shape=<steps>     shape the sheet step by step, after --feed-again and
##                       before --lift. Steps are comma-separated: out (lay it
##                       flat on the bench in front of the machine), pass (feed
##                       it again if it is out, then finish a pass), fold,
##                       letter (letter fold), turn (turn 90 degrees)
##   --thin=<dial>       pass the sheet one setting at a time until it waits in
##                       the machine at this setting
##   --lay=<lengths>     crank, and fold each time this much more is laid since
##                       the last fold (meters, comma-separated); "end" finishes
##                       the pass
##   --closeup           move the camera to the hanging sheet
##   --side              look at the machine from the crank side
##   --top               look down on the bench in front of the machine
##   --table             look low along the bench at the laid sheet
##   --front             look at the front edge of the bench
##   --lay-out           lay the sheet out at the cutting place, after --lift
##   --cuts=<lines>      cut the laid-out sheet, after --lay-out. Lines are
##                       comma-separated: across:<m> runs across it <m> meters from
##                       its row 0 edge, along:<m> runs along it <m> meters from
##                       its column 0 edge, both measured as it was laid out
##   --pinked-cuts=<lines>  as --cuts, after it, with the pinking wheel
##   --cut-closeup       look at the front of the laid-out sheet from near above
##   --filled=<stage>    put two sheets of 8 × 16 cm for ravioli at the cutting place and look
##                       at them from near: dollops (filling on the lower sheet), pressed
##                       (covered, with one ring sealed and one half sealed), sound (one
##                       piece stamped out and moved beside the sheet), open (one piece
##                       whose edge was partly dry and one whose filling the stamp
##                       cut), or cut (the covered sheet cut into squares, the far one
##                       pressed and the near one with its air, and a wavy long side)
##   --ruler=<line>      hold the knife on one more line, as --cuts, without
##                       letting go

const CAPTURE_FRAMES := 8
const DRY_STEP_SECONDS := 120

var _moisture_slider := HSlider.new()
var _moisture_label := Label.new()


func _ready() -> void:
	super._ready()
	var options := _parse_args()
	if options.has("moisture"):
		_set_moisture(float(options["moisture"]))
	if options.has("dry-seconds"):
		_dry(float(options["dry-seconds"]))
	if options.has("fold"):
		_fold()
	if options.has("dial"):
		_roller.turn_dial(int(options["dial"]))
	if options.has("crank"):
		_crank_now(float(options["crank"]))
	if options.has("knead-passes"):
		_finish_pass_now()
		for fold_pass in int(options["knead-passes"]):
			_fold()
			_feed_again_now()
			_finish_pass_now()
	if options.has("thin"):
		_thin_to(int(options["thin"]))
	if options.has("lay"):
		_lay_steps(String(options["lay"]))
	if options.has("feed-again"):
		_feed_again()
		for frame in int(options["feed-again"]):
			_frame()
	if options.has("shape"):
		for step in String(options["shape"]).split(",", false):
			_shape_step(step)
	if options.has("lift"):
		if _roller.loaded and not _roller.in_pass():
			_roller.take_out()
			_lay_flat(_sheet_mesh)
		_sheet_mesh.grid.lift_edge(
			float(options["lift"]), LIFT_SETTLE_STEPS, GRID_STEP, SagGrid.Edge.FIRST_ROW
		)
		_sheet_mesh.refresh_state()
		_sheet_mesh.redraw()
	if options.has("lay-out"):
		if not _lay_out():
			printerr("FAIL: the sheet was not laid out (in the machine or held)")
		while _cutting.moving():
			_frame()
	_capture_cuts(String(options.get("cuts", "")), false)
	_capture_cuts(String(options.get("pinked-cuts", "")), true)
	if options.has("filled"):
		_capture_filled(String(options["filled"]))
	if options.has("ruler"):
		var line := _capture_line(String(options["ruler"]))
		if line.is_empty() or not _cutting.press(line[0], CuttingPlace.Tool.KNIFE):
			printerr("FAIL: the ruler %s was not laid" % options["ruler"])
		else:
			_cutting.motion(line[1])
	if options.has("closeup"):
		_camera.near = 0.001
		_camera.position = Vector3(MACHINE_X + 0.06, 0.09, NIP_Z + 0.2)
		_camera.look_at(Vector3(MACHINE_X, 0.05, NIP_Z))
	if options.has("cut-closeup"):
		var front := _cutting.laid_line(true, 0.06)
		var middle := (front[0] + front[1]) * 0.5
		_camera.near = 0.001
		_camera.position = Vector3(middle.x, 0.16, middle.y + 0.12)
		_camera.look_at(Vector3(middle.x, 0.0, middle.y))
	if options.has("side"):
		_camera.position = Vector3(0.7, 0.12, NIP_Z + 0.02)
		_camera.look_at(Vector3(MACHINE_X, 0.07, NIP_Z))
	if options.has("table"):
		_camera.near = 0.001
		_camera.position = Vector3(MACHINE_X + 0.22, 0.07, NIP_Z + 0.36)
		_camera.look_at(Vector3(MACHINE_X, 0.01, NIP_Z + 0.17))
	if options.has("front"):
		_camera.position = Vector3(MACHINE_X + 0.4, 0.2, BENCH_SIZE.z * 0.5 + 0.3)
		_camera.look_at(Vector3(MACHINE_X, -0.05, BENCH_SIZE.z * 0.5 - 0.15))
	if options.has("top"):
		_camera.position = Vector3(MACHINE_X, 0.4, NIP_Z + 0.24)
		_camera.look_at(Vector3(MACHINE_X, 0.0, NIP_Z + 0.16))
	if options.has("capture"):
		_capture(String(options["capture"]))


func _parse_args() -> Dictionary:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var pair := arg.substr(2).split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() == 2 else ""
	return options


func _build_panel() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 16)
	box.custom_minimum_size = Vector2(260, 0)
	_moisture_slider.min_value = 0.0
	_moisture_slider.max_value = 1.0
	_moisture_slider.step = 0.01
	_moisture_slider.value_changed.connect(_set_moisture)
	box.add_child(_moisture_label)
	box.add_child(_moisture_slider)
	box.add_child(_roller_label)
	var dry_step := func() -> void: _dry(DRY_STEP_SECONDS)
	_feed_again_button.text = "Feed again"
	_feed_again_button.pressed.connect(_feed_again)
	box.add_child(_feed_again_button)
	_letter_fold_button.text = "Letter fold"
	_letter_fold_button.pressed.connect(_letter_fold)
	box.add_child(_letter_fold_button)
	_turn_button.text = "Turn 90°"
	_turn_button.pressed.connect(_turn)
	box.add_child(_turn_button)
	_connect_cutting_controls()
	_lay_out_button.text = "Lay out"
	box.add_child(_lay_out_button)
	_knife_button.text = "Knife"
	box.add_child(_knife_button)
	var entries := [
		["Fold", _fold],
		["Dry %ds" % DRY_STEP_SECONDS, dry_step],
		["Reset", _reset],
	]
	for entry in entries:
		var button := Button.new()
		button.text = entry[0]
		button.pressed.connect(entry[1])
		box.add_child(button)
	var layer := CanvasLayer.new()
	layer.add_child(box)
	add_child(layer)


func _capture_cuts(lines: String, pinked: bool) -> void:
	for step in lines.split(",", false):
		var line := _capture_line(step)
		if line.is_empty() or not _cutting.cut(line[0], line[1], pinked):
			printerr("FAIL: the cut %s did not cut" % step)


## The --filled capture option. It works through FillingBench, as the hand does.
func _capture_filled(stage: String) -> void:
	if not stage in ["dollops", "pressed", "sound", "open", "cut"]:
		printerr("FAIL: unknown stage %s for --filled" % stage)
		return
	var at := _cutting.center
	# The stamp that cuts the second dollop needs room on the side of the first one.
	var second := 0.06 if stage == "open" else 0.04
	var dollops: Array[Vector2] = [at + Vector2(0.0, -0.04), at + Vector2(0.0, second)]
	var sheets: Array[SheetMesh] = []
	for x: float in [0.0, -0.1]:
		var sheet := SheetModel.create(16, 32, CELL, 0.0008, 1.0, 1.0)
		sheets.append(_cutting._add_piece(sheet, Vector3(at.x + x, 0.0, at.y)))
	var bench := _cutting.filling
	for dollop in dollops:
		bench.press(dollop, CuttingPlace.Tool.FILLING)
	if stage != "dollops":
		bench.cover_with(sheets[1], at, at)
		if stage == "open":
			var cover: SheetModel = sheets[0].filled.cover
			for i in cover.moisture.size():
				if i % 16 >= 11:
					cover.moisture[i] = SheetModel.BOND_MOISTURE - 0.05
		else:
			_capture_press(dollops[0], 1.0)
		if stage in ["pressed", "sound"]:
			_capture_press(dollops[1], 0.5)
	if stage == "sound":
		_capture_stamp(dollops[0])
	elif stage == "open":
		_capture_stamp(dollops[0])
		_capture_stamp(dollops[1] - Vector2(0.0, 0.025))
	elif stage == "cut":
		for z: float in [-0.068, -0.012, 0.012, 0.068]:
			_cutting.cut(at + Vector2(-0.06, z), at + Vector2(0.06, z))
		for x: float in [-0.028, 0.028]:
			_cutting.cut(at + Vector2(x, -0.1), at + Vector2(x, 0.1), x > 0.0)
	_camera.near = 0.001
	_camera.position = Vector3(at.x - 0.04, 0.2, at.y + 0.17)
	_camera.look_at(Vector3(at.x - 0.04, 0.0, at.y + 0.01))


func _capture_press(dollop: Vector2, share: float) -> void:
	_cutting.filling.press(dollop + Vector2(0.015, 0.0), CuttingPlace.Tool.PRESSING)
	for step in 41:
		var way := Vector2.from_angle(TAU * share * step / 40.0)
		_cutting.filling.motion(dollop + way * 0.015)
	_cutting.filling.release()
	_cutting.filling.clear()


func _capture_stamp(point: Vector2) -> void:
	var before := _cutting.pieces.size()
	_cutting.filling.press(point, CuttingPlace.Tool.ROUND_STAMP)
	if _cutting.pieces.size() == before:
		printerr("FAIL: the stamp at %s did nothing" % point)
		return
	_cutting.selected.position.x -= 0.09


## The ends of a --cuts or --ruler line on the laid-out sheet, or none.
func _capture_line(step: String) -> PackedVector2Array:
	var pair := step.split(":")
	if pair.size() != 2 or not pair[0] in ["across", "along"] or not pair[1].is_valid_float():
		return PackedVector2Array()
	return _cutting.laid_line(pair[0] == "across", float(pair[1]))


## Once the sheet is laid out, the pieces at the cutting place are what is shown.
func _set_moisture(value: float) -> void:
	if _is_laid_out():
		_cutting.set_moisture(value)
	else:
		_sheet_mesh.sheet.moisture.fill(value)
		_sheet_mesh.refresh_state()
	_moisture_slider.set_value_no_signal(value)
	_update_label()


func _dry(seconds: float) -> void:
	var at_cutting := _is_laid_out() and _cutting.has_pieces()
	var sheet := _cutting.pieces[0].sheet if at_cutting else _sheet_mesh.sheet
	if at_cutting:
		_cutting.dry(seconds)
	else:
		sheet.dry(seconds, false)
		_sheet_mesh.refresh_state()
	# The panel shows the center cell; edges are drier.
	var center := sheet.index(sheet.length_cells / 2, sheet.width_cells / 2)
	_moisture_slider.set_value_no_signal(sheet.moisture[center])
	_update_label()


## One step of the --shape capture option.
func _shape_step(step: String) -> void:
	match step:
		"out":
			if _roller.in_pass():
				printerr("FAIL: the sheet did not come out (a pass is not finished)")
			else:
				# A sheet still on its way back into the machine stays out.
				_feed_frames_left = 0
				_roller.take_out()
				_lay_flat(_sheet_mesh)
		"pass":
			if not _roller.loaded:
				_feed_again_now()
			_finish_pass_now()
		"fold":
			if not _fold():
				printerr("FAIL: the sheet did not fold (in a pass or too short)")
		"letter":
			if not _letter_fold():
				printerr("FAIL: the sheet did not letter-fold (in a pass or too short)")
		"turn":
			if not _turn():
				printerr("FAIL: the sheet did not turn (in the machine or too long)")
		_:
			printerr("FAIL: unknown shape step %s" % step)
	# Let a sheet that just came out or was laid down settle flat.
	for frame in SETTLE_FRAMES:
		_frame()


## Pass the sheet one setting at a time, for capture mode, until it waits in the
## machine at `dial`.
func _thin_to(dial: int) -> void:
	if dial < 0 or dial >= RollerModel.GAPS.size():
		printerr(
			"FAIL: --thin=%d is not a dial setting (0 to %d)" % [dial, RollerModel.GAPS.size() - 1]
		)
		return
	while _roller.dial < dial:
		if not _roller.loaded:
			_feed_again_now()
		_finish_pass_now()
		_feed_again_now()
		var before := _roller.dial
		_roller.turn_dial(1)
		if _roller.dial == before:
			printerr("FAIL: the dial did not move past setting %d" % before)
			return
	_place_sheet()


## Feed the sheet again once the hand has laid it down, and wait for the move.
func _feed_again_now() -> void:
	while _settle_frames_left > 0 or _sheet_mesh.grid.resting:
		_frame()
	_feed_again()
	while _feed_frames_left > 0:
		_frame()


## Crank the sheet through, for capture mode, and fold each time the given length
## is laid since the last fold, as the hand would. "end" finishes the pass.
func _lay_steps(steps: String) -> void:
	for step in steps.split(",", false):
		if step == "end":
			# The hand lays the rest down after the pass, before the capture.
			_finish_pass_now()
			while _settle_frames_left > 0 or _sheet_mesh.grid.resting:
				_frame()
			continue
		var length := float(step)
		var frames := 0
		while _roller.in_pass() or frames == 0:
			var laid := _sheet_mesh.grid.laid
			if laid != null:
				var last := laid.folds[-1] if not laid.folds.is_empty() else 0.0
				if laid.tip - last >= length:
					break
			_roller.crank(RollerModel.MAX_CRANK_SPEED * GRID_STEP * 0.5)
			_frame()
			frames += 1
			if frames > 20000:
				break
		var laid := _sheet_mesh.grid.laid
		if not _roller.in_pass() or laid == null or not laid.fold_at_tip():
			printerr("FAIL: the sheet did not fold at %s m in the pass" % step)
		_roller.stop_crank()
		for frame in SETTLE_FRAMES:
			_frame()
	_place_sheet()


## Turn the crank right away, frame by frame, for capture mode.
func _crank_now(angle: float) -> void:
	var per_frame := RollerModel.MAX_CRANK_SPEED * GRID_STEP
	var left := angle
	while left > 0.0:
		_roller.crank(minf(left, per_frame))
		_frame()
		left -= per_frame
	_place_sheet()


## Crank until the current pass is through, for capture mode.
func _finish_pass_now() -> void:
	var passes := _roller.passes
	var frames := 0
	while _roller.passes == passes and frames < 20000:
		_roller.crank(RollerModel.MAX_CRANK_SPEED * GRID_STEP)
		_frame()
		frames += 1
	if _roller.passes == passes:
		printerr("FAIL: the pass did not finish in %d frames" % frames)
	_place_sheet()


func _update_label() -> void:
	_moisture_label.text = (
		"Moisture %.2f (white pattern below %.2f)"
		% [_moisture_slider.value, SheetModel.WHITE_PATTERN_MOISTURE]
	)


func _update_roller_label() -> void:
	_roller_label.text = (
		"Dial %d: gap %.1f mm (manufacturer chart) / passes %d"
		% [_roller.dial, _roller.gap() * 1000.0, _roller.passes]
	)
	# The dial and the edge grab wait while the sheet is in the rollers; say so.
	if _roller.in_pass():
		_roller_label.text += "\nIn the rollers: turn the crank to finish the pass"
		var laid := _sheet_mesh.grid.laid
		if laid != null:
			var way := "the machine" if laid.direction() < 0.0 else "the front"
			_roller_label.text += "\nTo fold, stop and drag the hanging part toward %s" % way
	elif _is_laid_out():
		_roller_label.text += (
			"\nAt the cutting place: take the knife and drag a line to cut,"
			+ "\nor drag a piece off the bench to throw it away"
		)
	elif not _roller.loaded:
		_roller_label.text += "\nOut on the bench: lift, fold, or turn it, or feed it again"
	elif not _roller.can_feed():
		_roller_label.text += "\nNothing to roll at this setting: turn the dial thinner"
	if _roller.can_feed():
		if not _roller.in_pass() and _roller.slipping():
			_roller_label.text += "\nRollers cannot grip: try a wider gap or another sheet"
		elif _roller.crank_load() > 0.0:
			_roller_label.text += "\nHeavy crank (load %d%%)" % roundi(_roller.crank_load() * 100.0)


## Shaders compile when first drawn, so render several frames before reading back.
func _capture(path: String) -> void:
	for frame in CAPTURE_FRAMES:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error := image.save_png(path)
	if error != OK:
		printerr("FAIL: cannot save capture %s (error %d)" % [path, error])
		get_tree().quit(1)
		return
	print("CAPTURED: %s" % path)
	get_tree().quit(0)


func _reset() -> void:
	super._reset()
	_moisture_slider.set_value_no_signal(1.0)
	_update_label()
