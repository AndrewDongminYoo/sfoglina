extends Node3D

## Preview: one sheet on a bench, a fixed oblique camera, and a debug panel.
## Press on the sheet and drag up to lift it; release to put it down.
##
## Capture mode renders one frame to a PNG and quits. User arguments:
##   --capture=<path>    write the PNG and quit
##   --moisture=<value>  set every cell to this moisture
##   --dry-seconds=<s>   dry the sheet on the open bench (edges dry faster)
##   --fold              fold the sheet in half
##   --lift=<meters>     hold the far edge at this height and let the sheet settle
##   --closeup           move the camera to the sheet edge
##   --side              look at the sheet from the side

const COLUMNS := 16
const ROWS := 24
const CELL := 0.005
const START_THICKNESS := 0.003
const ROLL_STEP := 0.0005
const CAPTURE_FRAMES := 8
const DRY_STEP_SECONDS := 120
## Grid steps to let the sheet settle after it is put down.
const SETTLE_FRAMES := 90
const LIFT_SETTLE_STEPS := 360
const GRID_STEP := 1.0 / 60.0
## A press farther than this from every outline node misses the sheet.
const GRAB_REACH := 0.015
const LIFT_PER_PIXEL := 0.0003

var _sheet_mesh := SheetMesh.new()
var _camera := Camera3D.new()
var _moisture_slider := HSlider.new()
var _moisture_label := Label.new()
var _holding := false
var _grab_mouse_y := 0.0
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
	if options.has("lift"):
		_sheet_mesh.grid.lift_edge(float(options["lift"]), LIFT_SETTLE_STEPS)
		_sheet_mesh.redraw()
	if options.has("closeup"):
		# The sheet edge is a few centimeters away, closer than the default near plane.
		_camera.near = 0.001
		_camera.position = Vector3(0.0, 0.012, 0.06)
		_camera.look_at(Vector3(0.0, 0.003, 0.03))
	if options.has("side"):
		_camera.position = Vector3(0.24, 0.04, -0.01)
		_camera.look_at(Vector3(0.0, 0.012, -0.01))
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

	var bench_mesh := BoxMesh.new()
	bench_mesh.size = Vector3(0.4, 0.02, 0.3)
	var bench_material := StandardMaterial3D.new()
	bench_material.albedo_color = Color(0.45, 0.31, 0.2)
	bench_material.roughness = 0.8
	var bench := MeshInstance3D.new()
	bench.mesh = bench_mesh
	bench.material_override = bench_material
	bench.position.y = -0.01
	add_child(bench)

	add_child(_sheet_mesh)

	_camera.position = Vector3(0.0, 0.16, 0.15)
	_camera.fov = 40.0
	add_child(_camera)
	_camera.look_at(Vector3.ZERO)


func _build_panel() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 16)
	box.custom_minimum_size = Vector2(240, 0)
	_moisture_slider.min_value = 0.0
	_moisture_slider.max_value = 1.0
	_moisture_slider.step = 0.01
	_moisture_slider.value_changed.connect(_set_moisture)
	box.add_child(_moisture_label)
	box.add_child(_moisture_slider)
	var dry_step := func() -> void: _dry(DRY_STEP_SECONDS)
	var entries := [
		["Roll", _roll],
		["Fold", _fold],
		["Dry %ds" % DRY_STEP_SECONDS, dry_step],
		["Reset", _reset]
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
	_sheet_mesh.set_sheet(SheetModel.create(COLUMNS, ROWS, CELL, START_THICKNESS, 1.0))
	_moisture_slider.set_value_no_signal(1.0)
	_update_label()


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


func _roll() -> void:
	var thickest := 0.0
	for value in _sheet_mesh.sheet.thickness:
		thickest = maxf(thickest, value)
	_sheet_mesh.sheet.roll(maxf(ROLL_STEP, thickest - ROLL_STEP))
	# A rebuilt grid has new node indices, so any held nodes are let go.
	_holding = false
	_sheet_mesh.rebuild()


func _fold() -> void:
	_sheet_mesh.sheet.fold(_sheet_mesh.sheet.length_cells / 2)
	_holding = false
	_sheet_mesh.rebuild()


## The grid runs only while the sheet is held or settling, which keeps an idle
## frame free. One step and one redraw cost about 10 ms on the longest sheet.
## The step length is fixed, so a slow frame does not change the stiffness.
func _physics_process(_delta: float) -> void:
	if not _holding and _settle_frames_left <= 0:
		return
	_settle_frames_left -= 1
	_sheet_mesh.grid.step(GRID_STEP)
	_sheet_mesh.redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_grab(event.position)
		else:
			_release()
	elif event is InputEventMouseMotion and _holding:
		var lift: float = (_grab_mouse_y - event.position.y) * LIFT_PER_PIXEL
		_sheet_mesh.grid.set_lift(lift)


## Hold the sheet edge nearest the pointer on the bench plane. SagGrid bends the
## sheet across that edge only and caps the lift height.
func _grab(screen_position: Vector2) -> void:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if absf(direction.y) < 1e-6:
		return
	var hit := origin + direction * (-origin.y / direction.y)
	var edge := _sheet_mesh.grid.nearest_edge(Vector2(hit.x, hit.z), GRAB_REACH)
	if edge < 0:
		return
	_sheet_mesh.grid.hold_edge(edge)
	_holding = true
	_grab_mouse_y = screen_position.y


func _release() -> void:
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
