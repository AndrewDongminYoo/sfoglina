extends Node3D

## Preview: one sheet on a bench, the hand-cranked roller at its far end, a fixed
## oblique camera, and a debug panel.
## - Press near a sheet edge and drag up to lift it; release to put it down.
## - Press the crank and drag around it to feed the sheet through.
## - Press the dial and drag around it: clockwise makes the gap thinner.
##
## Capture mode renders one frame to a PNG and quits. User arguments:
##   --capture=<path>    write the PNG and quit
##   --moisture=<value>  set every cell to this moisture
##   --dry-seconds=<s>   dry the sheet on the open bench (edges dry faster)
##   --fold              fold the sheet in half
##   --lift=<meters>     hold the far edge at this height and let the sheet settle
##   --near              with --lift, hold the near edge instead; the far edge is
##                       next to the rollers, which hide it from the side camera
##   --dial=<steps>      turn the dial this many settings thinner first
##   --crank=<radians>   turn the crank this far at the current dial setting
##   --closeup           move the camera to the sheet edge
##   --side              look at the sheet from the side

const COLUMNS := 16
const ROWS := 24
const CELL := 0.005
const START_THICKNESS := 0.003
const CAPTURE_FRAMES := 8
const DRY_STEP_SECONDS := 120
## Grid steps to let the sheet settle after it is put down.
const SETTLE_FRAMES := 90
const LIFT_SETTLE_STEPS := 360
const GRID_STEP := 1.0 / 60.0
## A press farther than this from every outline node misses the sheet.
const GRAB_REACH := 0.015
const LIFT_PER_PIXEL := 0.0003
## The roller line: row 0 of a fresh sheet rests here.
const ROLLER_Z := -0.06
## Screen distance, in pixels, within which a press hits the crank knob or the dial.
const HANDLE_REACH := 28.0
const DIAL_DEAD_RADIUS := 6.0

var _sheet_mesh := SheetMesh.new()
var _rig := RollerRig.new()
var _roller: RollerModel
var _camera := Camera3D.new()
var _moisture_slider := HSlider.new()
var _moisture_label := Label.new()
var _roller_label := Label.new()
var _holding := false
var _cranking := false
var _grab_mouse_y := 0.0
var _dialing := false
## Pointer position at the last crank or dial gesture event.
var _gesture_mouse := Vector2.ZERO
var _settle_frames_left := 0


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
	if options.has("lift"):
		var edge := SagGrid.Edge.LAST_ROW if options.has("near") else SagGrid.Edge.FIRST_ROW
		_sheet_mesh.grid.lift_edge(float(options["lift"]), LIFT_SETTLE_STEPS, GRID_STEP, edge)
		_sheet_mesh.refresh_state()
		_sheet_mesh.redraw()
	if options.has("closeup"):
		# The sheet edge is a few centimeters away, closer than the default near plane.
		_camera.near = 0.001
		_camera.position = Vector3(0.0, 0.012, 0.06)
		_camera.look_at(Vector3(0.0, 0.003, 0.03))
	if options.has("side"):
		_camera.position = Vector3(0.24, 0.04, 0.02)
		_camera.look_at(Vector3(0.0, 0.012, 0.02))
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
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	light.shadow_enabled = true
	add_child(light)

	# Long enough for a sheet rolled to three times its length on either side of
	# the rollers.
	var bench_mesh := BoxMesh.new()
	bench_mesh.size = Vector3(0.5, 0.02, 0.9)
	var bench_material := StandardMaterial3D.new()
	bench_material.albedo_color = Color(0.45, 0.31, 0.2)
	bench_material.roughness = 0.8
	var bench := MeshInstance3D.new()
	bench.mesh = bench_mesh
	bench.material_override = bench_material
	bench.position.y = -0.01
	add_child(bench)

	add_child(_sheet_mesh)
	_rig.position.z = ROLLER_Z
	add_child(_rig)

	_camera.position = Vector3(0.0, 0.2, 0.2)
	_camera.fov = 45.0
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 0.0, -0.03))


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
	_cranking = false
	var sheet := SheetModel.create(COLUMNS, ROWS, CELL, START_THICKNESS, 1.0)
	_roller = RollerModel.new(sheet)
	_sheet_mesh.set_sheet(sheet)
	_moisture_slider.set_value_no_signal(1.0)
	_update_label()
	_place_sheet()


func _set_moisture(value: float) -> void:
	_sheet_mesh.sheet.moisture.fill(value)
	_sheet_mesh.refresh_state()
	_moisture_slider.set_value_no_signal(value)
	_update_label()


func _dry(seconds: float) -> void:
	var sheet := _sheet_mesh.sheet
	sheet.dry(seconds, false)
	_sheet_mesh.refresh_state()
	# The panel shows the center cell; edges are drier.
	var center := sheet.index(sheet.length_cells / 2, sheet.width_cells / 2)
	_moisture_slider.set_value_no_signal(sheet.moisture[center])
	_update_label()


func _fold() -> void:
	if _roller.in_pass() or _sheet_mesh.sheet.length_cells < 2:
		return
	_sheet_mesh.sheet.fold(_sheet_mesh.sheet.length_cells / 2)
	# A rebuilt grid has new node indices, so a held edge is let go.
	_holding = false
	_sheet_mesh.rebuild()
	_place_sheet()


## Turn the crank right away, frame by frame, for capture mode.
func _crank_now(angle: float) -> void:
	var per_frame := RollerModel.MAX_CRANK_SPEED * GRID_STEP
	var left := angle
	while left > 0.0:
		_roller.crank(minf(left, per_frame))
		if _roller.advance(GRID_STEP):
			_sheet_mesh.rebuild()
		left -= per_frame
	_place_sheet()


## The sheet grid runs only while the sheet is held or settling, which keeps an
## idle frame free. The step length is fixed, so a slow frame does not change the
## stiffness. The roller applies the crank once per frame, so the mesh is rebuilt
## at most once a frame however many mouse events arrive.
func _physics_process(_delta: float) -> void:
	if not _holding and _roller.advance(GRID_STEP):
		_sheet_mesh.rebuild()
	_place_sheet()
	if not _holding and _settle_frames_left <= 0:
		return
	_settle_frames_left -= 1
	if _sheet_mesh.grid.step(GRID_STEP):
		_sheet_mesh.refresh_state()
	_sheet_mesh.redraw()


func _place_sheet() -> void:
	_sheet_mesh.position.z = _roller.sheet_center_z(ROLLER_Z)
	_rig.set_crank_angle(_roller.turned, _camera)
	_rig.set_dial_angle(_roller.dial * RollerModel.DIAL_STEP_ANGLE)
	_update_roller_label()


## Release must also arrive when a drag ends over a UI control.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			_release()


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
		if _holding:
			_sheet_mesh.grid.set_lift((_grab_mouse_y - motion.position.y) * LIFT_PER_PIXEL)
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


## The crank and the dial sit next to the far sheet edge, so they are hit-tested
## before the edge grab.
func _press(screen_position: Vector2) -> void:
	if _on_crank(screen_position):
		_cranking = true
		_gesture_mouse = screen_position
	elif _near(_rig.dial_position(), screen_position):
		# The dial turns by a drag around it, like the crank, not by taps: a tap
		# could jump several settings at once without the hand noticing.
		_dialing = true
		_gesture_mouse = screen_position
	elif not _roller.in_pass():
		_grab(screen_position)


## A press anywhere on the circle the crank sweeps grabs it. Pressing the knob
## alone was not enough: at some angles the knob swings behind the side plate and
## into the bench, and with a sheet in the rollers nothing else could be pressed.
func _on_crank(screen_position: Vector2) -> bool:
	var point := _rig.crank_point(_camera, screen_position)
	return point.is_finite() and point.length() <= RollerRig.CRANK_ARM + 0.01


func _near(world_position: Vector3, screen_position: Vector2) -> bool:
	return _camera.unproject_position(world_position).distance_to(screen_position) <= HANDLE_REACH


## Hold the sheet edge nearest the pointer on the bench plane. SagGrid bends the
## sheet across that edge only and caps the lift height. The sheet node moves with
## the roller, so the hit point is taken into its local space first.
func _grab(screen_position: Vector2) -> void:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if absf(direction.y) < 1e-6:
		return
	var hit := _sheet_mesh.to_local(origin + direction * (-origin.y / direction.y))
	var edge := _sheet_mesh.grid.nearest_edge(Vector2(hit.x, hit.z), GRAB_REACH)
	if edge < 0:
		return
	_sheet_mesh.grid.hold_edge(edge)
	_holding = true
	_grab_mouse_y = screen_position.y


func _release() -> void:
	_cranking = false
	_dialing = false
	if not _holding:
		return
	_holding = false
	_sheet_mesh.grid.release()
	_settle_frames_left = SETTLE_FRAMES


func _update_label() -> void:
	_moisture_label.text = (
		"Moisture %.2f (white pattern below %.2f)"
		% [_moisture_slider.value, SheetModel.WHITE_PATTERN_MOISTURE]
	)


func _update_roller_label() -> void:
	_roller_label.text = (
		"Dial %d: gap %.1f mm (unmeasured) / passes %d"
		% [_roller.dial + 1, _roller.gap() * 1000.0, _roller.passes]
	)
	# The dial and the edge grab wait while the sheet is in the rollers; say so.
	if _roller.in_pass():
		_roller_label.text += "\nIn the rollers: turn the crank to finish the pass"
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
