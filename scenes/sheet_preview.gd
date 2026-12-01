extends Node3D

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
##   --ruler=<line>      hold the knife on one more line, as --cuts, without
##                       letting go

const COLUMNS := 16
const ROWS := 12
const CELL := 0.005
const START_THICKNESS := 0.008
const CAPTURE_FRAMES := 8
const DRY_STEP_SECONDS := 120
## Grid steps to let the sheet settle after it is put down.
const SETTLE_FRAMES := 90
const LIFT_SETTLE_STEPS := 360
const GRID_STEP := 1.0 / 60.0
const LIFT_PER_PIXEL := 0.0003
## The bench: its top is y = 0 and its right edge is BENCH_EDGE_X.
const BENCH_SIZE := Vector3(0.5, 0.02, 1.4)
const BENCH_EDGE_X := 0.25
## The machine stands on the bench with its crank-side rail at the bench edge, so
## the clamp grips under the edge and the crank turns in the air beside it.
## MACHINE_X is the middle of the rollers: the rail's outer face is 0.099 m out.
const MACHINE_X := BENCH_EDGE_X - 0.099
const NIP_Z := -0.05
## The sheet's path into the machine, in sheet-local Z (+Z is the back of the
## machine) and Y: the roller gap, up through the slot on top, over the back of the
## machine, and down to the bench. Matches tools/blender/pasta_machine.py.
const ENTRY_PATH: Array[Vector2] = [
	Vector2(0.0, 0.105), Vector2(0.0, 0.142), Vector2(0.04, 0.147), Vector2(0.2, 0.0)
]
## A sheet out of the machine lies flat this far in front of the gap.
const FRONT_GAP := 0.03
## Sheet-local Z of the front edge of the bench.
const BENCH_FRONT_Z := NIP_Z - BENCH_SIZE.z * 0.5
## A drag of the hanging part at least this far against the lay direction, in
## meters along the bench, folds the sheet.
const FOLD_DRAG := 0.02
## A stack carried over the machine lands this far behind the end of the entry path.
const STACK_GAP := 0.01
const FEED_AGAIN_FRAMES := 45
## How high the sheet is carried over the machine while it is fed again.
const FEED_AGAIN_LIFT := 0.12
## Screen distance, in pixels, within which a press hits the dial.
const HANDLE_REACH := 28.0
const DIAL_DEAD_RADIUS := 6.0
## Center (X, Z) of the cutting place: beside the machine on the dial side, clear
## of the parked sample in experiment 1, in front of the camera.
const CUT_PLACE := Vector2(-0.04, 0.2)
## The camera over the machine, and over the cutting place while the selected
## sheet lies there: (position, target). The cutting view is high over the front of
## the bench, so a 1 m sheet laid there and the bench left of it are in view.
const MACHINE_VIEW: Array[Vector3] = [Vector3(0.52, 0.4, 0.5), Vector3(0.06, 0.05, 0.05)]
const CUTTING_VIEW: Array[Vector3] = [Vector3(0.05, 1.0, 0.75), Vector3(-0.25, 0.0, 0.5)]

var _sheet_mesh := SheetMesh.new()
var _rig := RollerRig.new()
var _roller: RollerModel
var _camera := Camera3D.new()
var _moisture_slider := HSlider.new()
var _moisture_label := Label.new()
var _roller_label := Label.new()
var _feed_again_button := Button.new()
var _letter_fold_button := Button.new()
var _turn_button := Button.new()
var _lay_out_button := Button.new()
var _knife_button := Button.new()
var _cutting := CuttingPlace.new()
## Sample meshes whose sheet went to the cutting place; they stay hidden.
var _laid_out: Array[SheetMesh] = []
var _viewing_cutting := false
var _holding := false
var _cranking := false
var _grab_mouse_y := 0.0
var _dialing := false
## Pointer position at the last crank or dial gesture event.
var _gesture_mouse := Vector2.ZERO
var _settle_frames_left := 0
## Fold gesture: the hand holds the part that hangs from the rollers. Where it was
## pressed, in sheet-local Z and Y.
var _folding := false
var _fold_press := Vector2.ZERO
## True once the current drag of the hanging part has folded the sheet.
var _folded := false
## "Feed again" animation: frames left, and the grid positions it moves between.
var _feed_frames_left := 0
var _feed_from := PackedVector3Array()
var _feed_to := PackedVector3Array()
## A laid stack is first turned over the machine as it is: these are its positions
## behind the machine, and the point it turns about (local Z, Y). Empty for a
## straight sheet.
var _feed_turned := PackedVector3Array()
var _feed_axis := Vector2.ZERO


func _ready() -> void:
	_build_world()
	_build_panel()
	_reset()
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
	for step in String(options.get("cuts", "")).split(",", false):
		var line := _capture_line(step)
		if line.is_empty() or not _cutting.cut(line[0], line[1]):
			printerr("FAIL: the cut %s did not cut" % step)
	if options.has("ruler"):
		var line := _capture_line(String(options["ruler"]))
		if line.is_empty() or not _cutting.press(line[0], true):
			printerr("FAIL: the ruler %s was not laid" % options["ruler"])
		else:
			_cutting.motion(line[1])
	if options.has("closeup"):
		_camera.near = 0.001
		_camera.position = Vector3(MACHINE_X + 0.06, 0.09, NIP_Z + 0.2)
		_camera.look_at(Vector3(MACHINE_X, 0.05, NIP_Z))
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


func _build_world() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.16, 0.15, 0.14)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.52, 0.48)
	# The machine is chrome, which shows only what it reflects: give it a sky to
	# reflect while the background stays a plain color.
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	light.shadow_enabled = true
	add_child(light)

	# Room for a sheet rolled long, in front of the machine and behind it.
	var bench_mesh := BoxMesh.new()
	bench_mesh.size = BENCH_SIZE
	var bench_material := StandardMaterial3D.new()
	bench_material.albedo_color = Color(0.45, 0.31, 0.2)
	bench_material.roughness = 0.8
	var bench := MeshInstance3D.new()
	bench.mesh = bench_mesh
	bench.material_override = bench_material
	bench.position = Vector3(BENCH_EDGE_X - BENCH_SIZE.x * 0.5, -BENCH_SIZE.y * 0.5, 0.0)
	add_child(bench)

	_sheet_mesh.bench_front_z = BENCH_FRONT_Z
	add_child(_sheet_mesh)
	_place_sheet_mesh(_sheet_mesh, MACHINE_X)
	_rig.position = Vector3(MACHINE_X, 0.0, NIP_Z)
	add_child(_rig)
	_cutting.center = CUT_PLACE
	_cutting.bench = Rect2(
		BENCH_EDGE_X - BENCH_SIZE.x, -BENCH_SIZE.z * 0.5, BENCH_SIZE.x, BENCH_SIZE.z
	)
	add_child(_cutting)

	# In front of the machine on the crank side, looking down: the crank orbit
	# shows as a wide ellipse and the sheet that comes out faces the camera.
	_camera.fov = 45.0
	add_child(_camera)
	_aim(MACHINE_VIEW)


func _aim(view: Array[Vector3]) -> void:
	_camera.position = view[0]
	_camera.look_at(view[1])


## Sheet-local +Z points to the back of the machine, so a sheet comes out of the
## gap toward world +Z, in front of the machine.
func _place_sheet_mesh(mesh: SheetMesh, x: float) -> void:
	mesh.position = Vector3(x, 0.0, NIP_Z)
	mesh.rotation = Vector3(0.0, PI, 0.0)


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


func _reset() -> void:
	_holding = false
	_folding = false
	_cranking = false
	_feed_frames_left = 0
	_clear_cutting()
	var sheet := SheetModel.create_hand_made(COLUMNS, ROWS, CELL, START_THICKNESS, 1.0)
	_roller = RollerModel.new(sheet)
	_sheet_mesh.set_sheet(sheet)
	_insert(_sheet_mesh)
	_moisture_slider.set_value_no_signal(1.0)
	_update_label()
	_place_sheet()


func _connect_cutting_controls() -> void:
	_lay_out_button.pressed.connect(_lay_out)
	_knife_button.toggle_mode = true


## Take every piece off the cutting place and show the samples again.
func _clear_cutting() -> void:
	_cutting.clear()
	for mesh in _laid_out:
		mesh.show()
	_laid_out.clear()
	_knife_button.set_pressed_no_signal(false)


func _is_laid_out() -> bool:
	return _laid_out.has(_sheet_mesh)


## True when the sheet is out of the machine and free for "Lay out": not in a pass,
## not held, not moving, and not folded since the rollers last pressed it.
func _can_lay_out() -> bool:
	return not (
		_roller.loaded
		or _roller.in_pass()
		or _holding
		or _folding
		or _cranking
		or _dialing
		or _feed_frames_left > 0
		or _cutting.moving()
		or _is_laid_out()
		or _sheet_mesh.sheet.folded
	)


## Move the sheet that is out on the bench to the cutting place and lay it
## straight. Its mesh by the machine is hidden; the sheet does not go back into the
## machine. Returns false when the sheet cannot be laid out.
func _lay_out() -> bool:
	if not _can_lay_out() or not _cutting.lay_out(_sheet_mesh):
		return false
	_settle_frames_left = 0
	_laid_out.append(_sheet_mesh)
	_sheet_mesh.hide()
	_place_sheet()
	return true


## The ends of a --cuts or --ruler line on the laid-out sheet, or none.
func _capture_line(step: String) -> PackedVector2Array:
	var pair := step.split(":")
	if pair.size() != 2 or not pair[0] in ["across", "along"] or not pair[1].is_valid_float():
		return PackedVector2Array()
	return _cutting.laid_line(pair[0] == "across", float(pair[1]))


## Put a sheet in the top of the machine at once, row 0 at the gap.
func _insert(mesh: SheetMesh) -> void:
	mesh.grid.feed(PackedVector2Array(ENTRY_PATH), 0.0)
	mesh.redraw()


## Lay a sheet that is out of the machine flat on the bench in front of the gap.
func _lay_flat(mesh: SheetMesh) -> void:
	mesh.grid.laid = null
	mesh.grid.release()
	mesh.grid.lay_offset = -mesh.sheet.length() * 0.5 - FRONT_GAP
	mesh.rebuild()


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


## Fold the sheet in half on the bench. The fold leaves the crease in the last row;
## the folded edge goes into the machine first, so the sheet is turned around.
## Returns false when the sheet does not fold.
func _fold() -> bool:
	if (
		_roller.in_pass()
		or _cranking
		or _dialing
		or _folding
		or _feed_frames_left > 0
		or _is_laid_out()
		or _sheet_mesh.sheet.length_cells < 2
	):
		return false
	_roller.take_out()
	_sheet_mesh.sheet.fold(_sheet_mesh.sheet.length_cells / 2)
	_sheet_mesh.sheet.reverse_rows()
	# A rebuilt grid has new node indices, so a held edge is let go.
	_holding = false
	_lay_flat(_sheet_mesh)
	_place_sheet()
	return true


## Fold both ends of the sheet to the middle on the bench, in three layers. Both
## new ends are creases, so either end goes into the machine first.
## Returns false when the sheet does not fold.
func _letter_fold() -> bool:
	if (
		_roller.in_pass()
		or _cranking
		or _dialing
		or _feed_frames_left > 0
		or _is_laid_out()
		or _sheet_mesh.sheet.length_cells < 3
	):
		return false
	_roller.take_out()
	_sheet_mesh.sheet.letter_fold()
	_holding = false
	_lay_flat(_sheet_mesh)
	_place_sheet()
	return true


## Turn the sheet 90 degrees on the bench. Only a sheet out of the machine turns,
## and only when its new width fits between the rollers.
## Returns false when the sheet does not turn.
func _turn() -> bool:
	if _roller.loaded or _roller.in_pass() or _cranking or _dialing or _feed_frames_left > 0:
		return false
	if _is_laid_out() or not _sheet_mesh.sheet.turn():
		return false
	_holding = false
	_lay_flat(_sheet_mesh)
	_place_sheet()
	return true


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


## Carry the sheet from the bench back into the top of the machine. The sheet goes
## in with row 0 first and keeps its state; the pass count does not change.
##
## A laid stack is carried as it is: it turns over the machine onto the bench
## behind it, so row 0, at the bottom near the machine, comes on top near the
## machine. Then row 0 goes in, and the layers under the top one stay in the stack
## behind the machine until the crank pulls them in (see SagGrid.feed()).
func _feed_again() -> void:
	if (
		_roller.loaded
		or _roller.in_pass()
		or _holding
		or _folding
		or _cranking
		or _dialing
		or _feed_frames_left > 0
		or _sheet_mesh.grid.resting
		or _is_laid_out()
	):
		return
	var grid := _sheet_mesh.grid
	_feed_from = grid.position.duplicate()
	_feed_turned = PackedVector3Array()
	# A sheet over the front edge of the bench is not a tidy stack; turned over, the
	# loop over the edge would rise into the air behind the machine. It goes in
	# straight.
	if grid.laid != null and not grid.laid.overhangs():
		var top := 0.0
		for p in _feed_from:
			top = maxf(top, p.y)
		var row0_z := ENTRY_PATH[-1].x + STACK_GAP
		_feed_axis = Vector2((row0_z + grid.laid.start_z) * 0.5, top * 0.5)
		for p in _feed_from:
			_feed_turned.append(_turned(p, PI))
	grid.feed(PackedVector2Array(ENTRY_PATH), 0.0, _feed_turned)
	_feed_to = grid.position.duplicate()
	grid.position = _feed_from.duplicate()
	_feed_frames_left = FEED_AGAIN_FRAMES
	_place_sheet()


## Point `p` of the stack turned by `angle` about _feed_axis, over toward the back
## of the machine (+Z).
func _turned(p: Vector3, angle: float) -> Vector3:
	var dz := p.z - _feed_axis.x
	var dy := p.y - _feed_axis.y
	return Vector3(
		p.x,
		_feed_axis.y - dz * sin(angle) + dy * cos(angle),
		_feed_axis.x + dz * cos(angle) + dy * sin(angle)
	)


func _animate_feed_again() -> void:
	_feed_frames_left -= 1
	var t := smoothstep(0.0, 1.0, 1.0 - float(_feed_frames_left) / FEED_AGAIN_FRAMES)
	var grid := _sheet_mesh.grid
	var lift := Vector3(0.0, sin(PI * t) * FEED_AGAIN_LIFT, 0.0)
	# A stack turns over in the first two thirds, then its top layer goes in; the
	# rest of it is already where _feed_to has it.
	var turn := 2.0 / 3.0
	for i in grid.position.size():
		if _feed_turned.is_empty():
			grid.position[i] = _feed_from[i].lerp(_feed_to[i], t) + lift
		elif t < turn:
			grid.position[i] = _turned(_feed_from[i], PI * t / turn) + lift
		else:
			grid.position[i] = _feed_turned[i].lerp(_feed_to[i], (t - turn) / (1.0 - turn)) + lift
	if _feed_frames_left == 0:
		grid.position = _feed_to.duplicate()
		# Turn queued while the sheet was moving must not feed it once it is in.
		_roller.stop_crank()
		_roller.feed_again()
	_sheet_mesh.redraw()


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


## The grid steps while the sheet is in a pass, held, or settling, and sleeps
## otherwise, which keeps an idle frame free. The step length is fixed, so a slow
## frame does not change the stiffness. The roller applies the crank once per
## frame, so the mesh is rebuilt at most once a frame however many mouse events
## arrive.
func _physics_process(_delta: float) -> void:
	_frame()


func _frame() -> void:
	_cutting.frame()
	if _feed_frames_left > 0:
		_animate_feed_again()
		_place_sheet()
		return
	if not _holding and not _folding and _roller.advance(GRID_STEP):
		_sheet_mesh.rebuild()
	var grid := _sheet_mesh.grid
	if _roller.loaded:
		grid.feed(PackedVector2Array(ENTRY_PATH), _roller.fed)
		if _roller.in_pass():
			_settle_frames_left = SETTLE_FRAMES
	elif grid.feeding:
		# The pass ended: the sheet is out and falls onto the bench.
		grid.release()
		_settle_frames_left = SETTLE_FRAMES
	if _holding or _folding or _settle_frames_left > 0 or grid.resting:
		_settle_frames_left -= 1
		if grid.step(GRID_STEP):
			_sheet_mesh.refresh_state()
		_sheet_mesh.redraw()
	_place_sheet()


func _place_sheet() -> void:
	_rig.set_crank_angle(_roller.turned, _camera)
	_rig.set_dial_angle(_roller.dial * RollerModel.DIAL_STEP_ANGLE)
	var laid_out := _is_laid_out()
	_feed_again_button.disabled = (
		_roller.loaded
		or _roller.in_pass()
		or _holding
		or _folding
		or _feed_frames_left > 0
		or _sheet_mesh.grid.resting
		or laid_out
	)
	var sheet := _sheet_mesh.sheet
	_letter_fold_button.disabled = (
		_roller.in_pass() or _holding or _feed_frames_left > 0 or sheet.length_cells < 3 or laid_out
	)
	_turn_button.disabled = (
		_roller.loaded
		or _roller.in_pass()
		or _holding
		or _feed_frames_left > 0
		or sheet.length() > RollerModel.ROLLER_WIDTH * (1.0 + 1e-6)
		or laid_out
	)
	if laid_out != _viewing_cutting:
		_viewing_cutting = laid_out
		_aim(CUTTING_VIEW if laid_out else MACHINE_VIEW)
	_lay_out_button.disabled = not _can_lay_out()
	_knife_button.disabled = not (laid_out and _cutting.has_pieces())
	if _knife_button.disabled:
		_knife_button.set_pressed_no_signal(false)
	_update_roller_label()


## Release must also arrive when a drag ends over a UI control. Motion over a
## control does not reach _unhandled_input, so the cutting place takes the point
## of the release here.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			if _cutting.busy():
				_cutting.motion(_bench_point(button.position))
			_release()
	elif event is InputEventMouseMotion:  # Before the panel takes it.
		_cutting.hover(_bench_point(event.position), _knife_button.button_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_press(button.position)
			else:
				_release()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _cutting.busy():
			_cutting.motion(_bench_point(motion.position))
		elif _holding:
			_sheet_mesh.grid.set_lift((_grab_mouse_y - motion.position.y) * LIFT_PER_PIXEL)
		elif _folding:
			var point := _hand_point(motion.position)
			if point.is_finite():
				_sheet_mesh.grid.drag_point = point
				_fold_if_dragged()
		elif _cranking:
			_roller.crank(_rig.crank_gesture(_camera, _gesture_mouse, motion.position))
			_gesture_mouse = motion.position
		elif _dialing:
			var dial_hub := _camera.unproject_position(_rig.dial_position())
			_roller.dial_gesture(
				RollerModel.angle_delta(dial_hub, _gesture_mouse, motion.position, DIAL_DEAD_RADIUS)
			)
			_gesture_mouse = motion.position
			_place_sheet()


## The crank and the dial are hit-tested before the sheet. The sheet is lifted only
## when it is out of the machine, between passes.
func _press(screen_position: Vector2) -> void:
	if _feed_frames_left > 0:
		return
	if _on_crank(screen_position):
		_cranking = true
		_gesture_mouse = screen_position
	elif _near(_rig.dial_position(), screen_position):
		# The dial turns by a drag around it, like the crank, not by taps: a tap
		# could jump several settings at once without the hand noticing.
		_dialing = true
		_gesture_mouse = screen_position
	elif (
		_is_laid_out()
		and _cutting.press(_bench_point(screen_position), _knife_button.button_pressed)
	):
		_place_sheet()
	elif _roller.in_pass():
		_press_hanging(screen_position)
	elif not _roller.loaded and not _is_laid_out():
		_grab(screen_position)


## The pointer on the bench plane, as (X, Z), or Vector2.INF when the ray does not
## come down onto it.
func _bench_point(screen_position: Vector2) -> Vector2:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if direction.y > -1e-6:
		return Vector2.INF
	var hit := origin + direction * (-origin.y / direction.y)
	return Vector2(hit.x, hit.z)


## While the crank is stopped in a pass, a press on the part that hangs from the
## rollers takes it in the hand, to fold the sheet. Every node across the hanging
## part counts, so a press on its side takes it too.
func _press_hanging(screen_position: Vector2) -> void:
	var grid := _sheet_mesh.grid
	for i in grid.hanging_nodes(true):
		if grid.thickness_at(i) <= 0.0:
			continue
		if _near(_sheet_mesh.to_global(grid.position[i]), screen_position):
			var point := _hand_point(screen_position)
			if not point.is_finite():
				return
			_folding = true
			_folded = false
			_fold_press = point
			grid.drag_point = point
			return


## The pointer on the upright plane through the middle of the sheet, in
## sheet-local (Z, Y), or Vector2.INF when the ray runs along that plane.
func _hand_point(screen_position: Vector2) -> Vector2:
	var origin := _sheet_mesh.to_local(_camera.project_ray_origin(screen_position))
	var direction := (
		_sheet_mesh.global_basis.inverse() * _camera.project_ray_normal(screen_position)
	)
	if absf(direction.x) < 1e-6:
		return Vector2.INF
	var hit := origin + direction * (-origin.x / direction.x)
	return Vector2(hit.z, hit.y)


## A press anywhere on the circle the crank sweeps grabs it, so the knob does not
## have to be hit exactly while it moves.
func _on_crank(screen_position: Vector2) -> bool:
	var point := _rig.crank_point(_camera, screen_position)
	return point.is_finite() and point.length() <= RollerRig.CRANK_ARM + 0.01


func _near(world_position: Vector3, screen_position: Vector2) -> bool:
	return _camera.unproject_position(world_position).distance_to(screen_position) <= HANDLE_REACH


## Hold the sheet edge nearest the pointer on the bench plane. SagGrid bends the
## sheet across that edge only and caps the lift height. The hit point is taken
## into the sheet's local space first.
func _grab(screen_position: Vector2) -> void:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if absf(direction.y) < 1e-6:
		return
	var hit := _sheet_mesh.to_local(origin + direction * (-origin.y / direction.y))
	# A sheet laid in a stack is handled by the fold, not lifted by an edge.
	if not _sheet_mesh.grid.can_hold_edge:
		return
	var edge := _sheet_mesh.grid.nearest_edge(Vector2(hit.x, hit.z), SagGrid.GRAB_REACH)
	if edge < 0:
		return
	_sheet_mesh.grid.hold_edge(edge)
	_holding = true
	_grab_mouse_y = screen_position.y


func _release() -> void:
	if _cutting.busy():
		_cutting.release()
		_place_sheet()
	if _cranking:
		_roller.stop_crank()
	_cranking = false
	_dialing = false
	if _folding:
		_end_fold()
	if not _holding:
		return
	_holding = false
	_sheet_mesh.grid.release()
	_settle_frames_left = SETTLE_FRAMES


## Dragged far enough against the lay direction, the hanging part folds the sheet
## where it meets the bench at once, and the lay direction reverses. One drag
## makes one fold.
func _fold_if_dragged() -> void:
	var grid := _sheet_mesh.grid
	if _folded or grid.laid == null:
		return
	if (grid.drag_point.x - _fold_press.x) * grid.laid.direction() <= -FOLD_DRAG:
		_folded = grid.laid.fold_at_tip()


## The hand lets go of the hanging part, which then hangs from the gap again.
func _end_fold() -> void:
	_folding = false
	_sheet_mesh.grid.drag_point = Vector2.INF
	_settle_frames_left = SETTLE_FRAMES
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
