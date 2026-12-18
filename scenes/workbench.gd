extends Node3D

## Shared workbench: machine, sheet gestures, and cutting-place integration.
## Preview, comparison, and play scenes supply their own controls and lifecycle.

const WORKBENCH_MODEL := preload("res://assets/workbench.glb")

const COLUMNS := 16
const ROWS := 12
const CELL := 0.005
const START_THICKNESS := 0.008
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
var _audio := WorkshopAudio.new()
var _roller: RollerModel
var _camera := Camera3D.new()
var _cutting_camera_view := CUTTING_VIEW
var _roller_label := Label.new()
var _feed_again_button := Button.new()
var _letter_fold_button := Button.new()
var _turn_button := Button.new()
var _lay_out_button := Button.new()
var _knife_button := Button.new()
## The button of each tool that the scene offers; at most one is pressed.
var _tool_buttons := {CuttingPlace.Tool.KNIFE: _knife_button}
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


func _build_panel() -> void:
	pass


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
	var bench := WORKBENCH_MODEL.instantiate() as Node3D
	bench.position.x = BENCH_EDGE_X - BENCH_SIZE.x * 0.5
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
	_cutting.piece_cut.connect(_audio.play_cut)
	add_child(_cutting)
	add_child(_audio)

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


func _reset() -> void:
	_holding = false
	_folding = false
	_cranking = false
	_feed_frames_left = 0
	_clear_cutting()
	_load_fresh_dough()


func _load_fresh_dough() -> void:
	var sheet := SheetModel.create_hand_made(COLUMNS, ROWS, CELL, START_THICKNESS, 1.0)
	_roller = RollerModel.new(sheet)
	_audio.reset_crank()
	_sheet_mesh.set_sheet(sheet)
	_insert(_sheet_mesh)
	_place_sheet()


func _connect_cutting_controls() -> void:
	_lay_out_button.pressed.connect(_lay_out)
	var one_tool := ButtonGroup.new()
	one_tool.allow_unpress = true
	for button: Button in _tool_buttons.values():
		button.toggle_mode = true
		button.button_group = one_tool


func _tool_in_hand() -> CuttingPlace.Tool:
	for tool: CuttingPlace.Tool in _tool_buttons:
		if _tool_buttons[tool].button_pressed:
			return tool
	return CuttingPlace.Tool.NONE


func _put_down_tools() -> void:
	for button: Button in _tool_buttons.values():
		button.set_pressed_no_signal(false)
	_cutting.hover(Vector2.INF, CuttingPlace.Tool.NONE)


## Take every piece off the cutting place and show the samples again.
func _clear_cutting() -> void:
	_cutting.clear()
	for mesh in _laid_out:
		mesh.show()
	_laid_out.clear()
	_put_down_tools()


func _is_laid_out() -> bool:
	return _laid_out.has(_sheet_mesh)


func _can_use_cutting_place() -> bool:
	return _is_laid_out()


func _wants_cutting_view() -> bool:
	return _is_laid_out()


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
## straight. Its mesh by the machine is hidden. Scenes can opt in to returning
## the intact sheet. Returns false when the sheet cannot be laid out.
func _lay_out() -> bool:
	if not _can_lay_out() or not _cutting.lay_out(_sheet_mesh):
		return false
	_settle_frames_left = 0
	_laid_out.append(_sheet_mesh)
	_sheet_mesh.hide()
	_audio.play_lay_out()
	_place_sheet()
	return true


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
	_audio.play_fold()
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
	_audio.play_fold()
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
	_audio.play_turn()
	_place_sheet()
	return true


## Carry the sheet from the bench back into the top of the machine. The sheet goes
## in with row 0 first and keeps its state; the pass count does not change.
##
## A laid stack is carried as it is: it turns over the machine onto the bench
## behind it, so row 0, at the bottom near the machine, comes on top near the
## machine. Then row 0 goes in, and the layers under the top one stay in the stack
## behind the machine until the crank pulls them in (see SagGrid.feed()).
func _feed_again() -> void:
	if not _can_feed_again() or (_is_laid_out() and not _return_laid_sheet()):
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


func _can_feed_again() -> bool:
	if (
		_roller.loaded
		or _roller.in_pass()
		or _holding
		or _folding
		or _cranking
		or _dialing
		or _feed_frames_left > 0
	):
		return false
	return _laid_sheet_to_feed() != null if _is_laid_out() else not _sheet_mesh.grid.resting


func _laid_sheet_to_feed() -> SheetMesh:
	return null


func _return_laid_sheet() -> bool:
	var piece := _laid_sheet_to_feed()
	if piece == null:
		return false
	var cutting_transform := piece.global_transform
	if not _cutting.take_piece(piece):
		return false
	_sheet_mesh.set_sheet(piece.sheet)
	for i in piece.grid.position.size():
		_sheet_mesh.grid.position[i] = _sheet_mesh.to_local(
			cutting_transform * piece.grid.position[i]
		)
	_sheet_mesh.redraw()
	_laid_out.erase(_sheet_mesh)
	_sheet_mesh.show()
	_put_down_tools()
	piece.queue_free()
	return true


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


## The grid steps while the sheet is in a pass, held, or settling, and sleeps
## otherwise, which keeps an idle frame free. The step length is fixed, so a slow
## frame does not change the stiffness. The roller applies the crank once per
## frame, so the mesh is rebuilt at most once a frame however many mouse events
## arrive.
func _physics_process(_delta: float) -> void:
	_frame()


func _frame() -> void:
	_cutting.frame(GRID_STEP)
	if _feed_frames_left > 0:
		_animate_feed_again()
		_place_sheet()
		return
	if not _holding and not _folding:
		var turned_before := _roller.turned
		if _roller.advance(GRID_STEP):
			_sheet_mesh.rebuild()
		var turned_delta := _roller.turned - turned_before
		if turned_delta > 0.0:
			_audio.on_crank_turned(turned_delta, _roller.crank_load(), _roller.slipping())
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
	_feed_again_button.disabled = not _can_feed_again()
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
	var cutting_view := _wants_cutting_view()
	if cutting_view != _viewing_cutting:
		_viewing_cutting = cutting_view
		_put_down_tools()
		_aim(_cutting_camera_view if cutting_view else MACHINE_VIEW)
	_lay_out_button.disabled = not _can_lay_out()
	var can_cut := _can_use_cutting_place() and _cutting.has_pieces()
	for button: Button in _tool_buttons.values():
		button.disabled = not can_cut
	if not can_cut:
		_put_down_tools()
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
		var point := _bench_point(event.position)
		_cutting.cancel_pinch_after_motion(point)
		_cutting.hover(point, _tool_in_hand())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_press(button.position)
			else:
				_release()
		elif (
			button.pressed
			and (
				button.button_index == MOUSE_BUTTON_WHEEL_UP
				or button.button_index == MOUSE_BUTTON_WHEEL_DOWN
			)
		):
			_scroll_dial(1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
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
			var before_dial := _roller.dial
			_roller.dial_gesture(
				RollerModel.angle_delta(dial_hub, _gesture_mouse, motion.position, DIAL_DEAD_RADIUS)
			)
			if _roller.dial != before_dial:
				_audio.play_dial()
			_gesture_mouse = motion.position
			_place_sheet()


func _roller_input_enabled() -> bool:
	return true


func _scroll_dial(steps: int) -> void:
	if (
		not _roller_input_enabled()
		or _viewing_cutting
		or _is_laid_out()
		or _feed_frames_left > 0
		or _roller.in_pass()
		or _holding
		or _folding
		or _cranking
	):
		return
	var before_dial := _roller.dial
	_roller.turn_dial(steps)
	if _roller.dial != before_dial:
		_audio.play_dial()
		_place_sheet()


## The crank and the dial are hit-tested before the sheet. The sheet is lifted only
## when it is out of the machine, between passes.
func _press(screen_position: Vector2) -> void:
	if _feed_frames_left > 0:
		return
	if _roller_input_enabled() and _on_crank(screen_position):
		_cranking = true
		_gesture_mouse = screen_position
	elif _roller_input_enabled() and _near(_rig.dial_position(), screen_position):
		# The dial turns by a drag around it, like the crank, not by taps: a tap
		# could jump several settings at once without the hand noticing.
		_dialing = true
		_gesture_mouse = screen_position
	elif (
		_can_use_cutting_place() and _cutting.press(_bench_point(screen_position), _tool_in_hand())
	):
		_place_sheet()
	elif _roller_input_enabled() and _roller.in_pass():
		_press_hanging(screen_position)
	elif _roller_input_enabled() and not _roller.loaded and not _is_laid_out():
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
		if _folded:
			_audio.play_fold()


## The hand lets go of the hanging part, which then hangs from the gap again.
func _end_fold() -> void:
	_folding = false
	_sheet_mesh.grid.drag_point = Vector2.INF
	_settle_frames_left = SETTLE_FRAMES
	_place_sheet()


func _update_roller_label() -> void:
	_roller_label.text = "다이얼 %d · 롤러 간격 %.1f mm" % [_roller.dial, _roller.gap() * 1000.0]
