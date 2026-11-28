extends Node3D

## Step 3 preview: one sheet on a bench, a fixed oblique camera, and a debug panel.
##
## Capture mode renders one frame to a PNG and quits. User arguments:
##   --capture=<path>    write the PNG and quit
##   --moisture=<value>  set every cell to this moisture
##   --dry-seconds=<s>   dry the sheet on the open bench (edges dry faster)
##   --fold             fold the sheet in half
##   --closeup           move the camera to the sheet edge

const COLUMNS := 16
const ROWS := 24
const CELL := 0.005
const START_THICKNESS := 0.003
const ROLL_STEP := 0.0005
const CAPTURE_FRAMES := 8
const DRY_STEP_SECONDS := 120

var _sheet_mesh := SheetMesh.new()
var _camera := Camera3D.new()
var _moisture_slider := HSlider.new()
var _moisture_label := Label.new()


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
	if options.has("closeup"):
		# The sheet edge is a few centimeters away, closer than the default near plane.
		_camera.near = 0.001
		_camera.position = Vector3(0.0, 0.012, 0.06)
		_camera.look_at(Vector3(0.0, 0.003, 0.03))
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
	_sheet_mesh.rebuild()


func _fold() -> void:
	_sheet_mesh.sheet.fold(_sheet_mesh.sheet.length_cells / 2)
	_sheet_mesh.rebuild()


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
