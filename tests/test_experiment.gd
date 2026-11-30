extends "res://tests/harness.gd"

const Preview := preload("res://scenes/sheet_preview.gd")
const Experiment := preload("res://scenes/experiment_1.gd")


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	var scene: Experiment = load("res://scenes/experiment_1.tscn").instantiate()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	expect(scene._roller_label.is_visible_in_tree(), "roller gap is visible")
	expect("4.8 mm" in scene._roller_label.text, "initial gap is displayed in millimeters")
	scene._roller.turn_dial(2)
	scene._physics_process(1.0 / 60.0)
	expect("3.1 mm" in scene._roller_label.text, "gap display follows dial changes")
	scene._reset()
	expect("4.8 mm" in scene._roller_label.text, "reset refreshes the gap display")
	var fresh: SheetModel = scene._samples[0].sheet
	var drying: SheetModel = scene._samples[1].sheet
	expect(fresh != drying, "samples own independent state")
	expect(fresh.thickness == drying.thickness, "comparison starts at the same thickness")
	expect(fresh.moisture != drying.moisture, "comparison differs in moisture")
	var before := fresh.moisture.duplicate()
	scene._physics_process(1.0)
	expect(fresh.moisture == before, "comparison clock starts frozen")
	scene._clock_button.toggled.emit(true)
	scene._physics_process(1.0)
	var middle := fresh.index(fresh.length_cells / 2, fresh.width_cells / 2)
	expect(fresh.moisture[middle] < before[middle], "clock toggle advances real dough state")
	scene._reset()
	# Exercise the same signal and gesture path as the rendered controls.
	scene._selection_buttons[1].pressed.emit()
	expect(scene._roller.sheet == scene._samples[1].sheet, "B button loads the second sheet")
	var camera: Camera3D = scene._camera
	# The knob extends outward along X; measure its orbit around that axis point.
	var axis_point := scene._rig._crank_arm.to_global(
		Vector3(scene._rig._crank_knob.position.x, 0.0, 0.0)
	)
	var visual_hub := camera.unproject_position(axis_point)
	var knob_before := camera.unproject_position(scene._rig._crank_knob.global_position)
	scene._press(knob_before)
	var motion := InputEventMouseMotion.new()
	scene._rig._crank_arm.rotation.x -= 0.1
	motion.position = camera.unproject_position(scene._rig._crank_knob.global_position)
	scene._place_sheet()
	scene._unhandled_input(motion)
	scene._physics_process(1.0 / 60.0)
	expect(scene._roller.fed > 0.0, "circular pointer gesture feeds B")
	var knob_after := camera.unproject_position(scene._rig._crank_knob.global_position)
	var visible_turn := RollerModel.angle_delta(visual_hub, knob_before, knob_after, 0.0)
	for step in 8:
		scene._rig.set_crank_angle(step * TAU / 8.0)
		var a := camera.unproject_position(scene._rig._crank_knob.global_position)
		scene._rig.set_crank_angle((step + 1) * TAU / 8.0)
		var b := camera.unproject_position(scene._rig._crank_knob.global_position)
		var turn := RollerModel.angle_delta(visual_hub, a, b, 0.0)
		expect(turn > 0.0, "forward crank stays clockwise at phase %d (%f)" % [step, turn])
	expect(
		visible_turn > 0.0,
		"clockwise pointer turns the visible crank clockwise (%f)" % visible_turn
	)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = scene._fold_button.get_global_rect().get_center()
	tree.root.push_input(release, true)
	expect(not scene._cranking, "release over UI stops cranking")
	scene._select_sample(0)
	expect(scene._selected == 1, "cannot switch a partly fed sheet")
	scene._fold()
	expect(scene._samples[1].sheet.length_cells >= Preview.ROWS, "cannot fold a partly fed sheet")
	scene._letter_fold_button.pressed.emit()
	expect(
		scene._samples[1].sheet.length_cells >= Preview.ROWS,
		"cannot letter fold a partly fed sheet"
	)
	var fed_width: int = scene._samples[1].sheet.width_cells
	scene._turn_button.pressed.emit()
	expect(scene._samples[1].sheet.width_cells == fed_width, "cannot turn a partly fed sheet")
	expect(
		scene._letter_fold_button.disabled and scene._turn_button.disabled,
		"shaping controls are disabled during a pass"
	)
	for i in 2:
		scene._reset()
		scene._select_sample(i)
		scene._fold_button.pressed.emit()
		expect(
			scene._sheet_mesh.sheet.length_cells == Preview.ROWS / 2,
			"fold control folds sample %d" % i
		)
		expect(not scene._roller.loaded, "a folded sheet lies on the bench")
		scene._crank_now(3.0)
		expect(scene._roller.passes == 0, "the crank spins idle while the sheet is out")
		_feed_again(scene)
		scene._crank_now(30.0)
		expect(scene._roller.passes == 1, "sample %d folds and finishes a pass" % i)
		scene._roller.turn_dial(2)
		scene._select_sample(1 - i)
		expect(scene._roller.dial == 2, "one roller keeps its setting when switching")
	scene._reset()
	var mesh: SheetMesh = scene._sheet_mesh
	scene._press(_front_edge_pointer(scene))
	expect(not scene._holding, "a sheet in the machine cannot be lifted")
	scene._release()
	scene._crank_now(30.0)
	expect(scene._roller.passes == 1 and not scene._roller.loaded, "a pass leaves the sheet out")
	var pointer := _front_edge_pointer(scene)
	scene._press(pointer)
	expect(scene._holding and not scene._cranking, "pointer hits the sheet edge, not the crank")
	motion.position = pointer - Vector2(0, 100)
	scene._unhandled_input(motion)
	for frame in 12:
		scene._physics_process(1.0 / 60.0)
	expect(mesh.grid.chain_height(0) > 0.0, "upward pointer drag lifts the edge")
	tree.root.push_input(release, true)
	expect(not scene._holding, "release over UI also releases the sheet")
	var released_height := mesh.grid.chain_height(0)
	scene._select_sample(1)
	expect(scene._selected == 1, "released sheet can be parked")
	expect(mesh.grid.chain_height(0) == released_height, "switching does not synchronously settle")
	for frame in 90:
		scene._physics_process(1.0 / 60.0)
	expect(mesh.grid.chain_height(0) < released_height, "parked sheet settles across frames")
	# A pass laid it and an edge lift made it a plain sheet: switched back, it still
	# waits on the bench for "feed again".
	scene._select_sample(0)
	expect(
		scene._sheet_mesh == mesh and not mesh.grid.feeding and not scene._roller.loaded,
		"a lifted sheet switched back to waits for feed again"
	)
	# Repeated folds reach one row; another press must not assert.
	scene._reset()
	for i in 10:
		scene._fold()
	expect(scene._sheet_mesh.sheet.length_cells == 1, "fold safely stops at one row")
	_shaping_controls(scene)
	scene._reset()
	expect(scene._selected == 0 and not scene._clock_running, "reset restores selection and clock")
	expect(scene._samples[0].sheet.length_cells == Preview.ROWS, "reset restores original geometry")
	_knob_gestures(scene)
	_circle_drags(scene)
	_knob_stays_clear(scene)
	scene._reset()
	scene._crank_now(30.0)
	_feed_again(scene)
	_fold_on_the_table(scene)
	_switch_back_while_laying(scene)
	_feed_again_over_the_edge(scene)
	_stack_that_cannot_roll(scene)
	scene.queue_free()
	await tree.process_frame

	var preview := Preview.new()
	tree.root.add_child(preview)
	preview.set_physics_process(false)
	await tree.process_frame
	_knob_gestures(preview)
	_circle_drags(preview)
	_knob_stays_clear(preview)
	preview.queue_free()
	await tree.process_frame


func _knob_gestures(scene: Preview) -> void:
	for phase in 16:
		scene._reset()
		var start := phase * TAU / 16.0
		scene._roller.turned = start
		scene._place_sheet()
		var pointer := scene._camera.unproject_position(scene._rig._crank_knob.global_position)
		# Build the next point on the same physical knob orbit, clockwise on screen.
		var camera_side := signf(
			scene._camera.global_position.x - scene._rig._crank_knob.global_position.x
		)
		scene._rig._crank_arm.rotation.x -= 0.05 * camera_side
		var target := scene._camera.unproject_position(scene._rig._crank_knob.global_position)
		scene._place_sheet()
		scene._press(pointer)
		var motion := InputEventMouseMotion.new()
		motion.position = target
		scene._unhandled_input(motion)
		scene._physics_process(1.0 / 60.0)
		expect(scene._roller.turned > start, "visible knob drag advances phase %d" % phase)
		var result := scene._camera.unproject_position(scene._rig._crank_knob.global_position)
		expect(result.distance_to(target) < 0.5, "knob follows the pointer at phase %d" % phase)
		scene._release()


## One turn a second, one pointer move a frame, is half the crank speed cap. The
## crank must turn one full turn whether the hand draws a round circle or follows
## the knob on its thin on-screen orbit. A round circle once turned the crank in
## bursts that the cap dropped (about 0.4 turns reached it), and wide circles lost
## input. Radius 0 is the knob's own orbit.
func _circle_drags(scene: Preview) -> void:
	for radius in [0.0, 40.0, 90.0, 130.0]:
		var path := "knob orbit" if radius == 0.0 else "%d px circle" % radius
		scene._reset()
		var center := scene._rig.crank_axis_position()
		var hub := scene._camera.unproject_position(center)
		var knob_start := scene._camera.unproject_position(scene._rig._crank_knob.global_position)
		scene._press(knob_start)
		expect(scene._cranking, "crank is grabbed for the %s" % path)
		var motion := InputEventMouseMotion.new()
		var start: float = scene._roller.turned
		if radius > 0.0:
			motion.position = hub + Vector2(radius, 0.0)
			scene._unhandled_input(motion)
			for frame in 30:
				scene._physics_process(1.0 / 60.0)
			start = scene._roller.turned
		var moves := 60
		for i in range(1, moves + 1):
			var angle := i * TAU / moves
			if radius > 0.0:
				motion.position = hub + Vector2(cos(angle), sin(angle)) * radius
			else:
				motion.position = _knob_orbit_point(scene, start + angle)
			scene._unhandled_input(motion)
			scene._physics_process(1.0 / 60.0)
		var at_stop: float = scene._roller.turned
		var catch_up := 0
		while catch_up < 60:
			scene._physics_process(1.0 / 60.0)
			if scene._roller.turned == at_stop:
				break
			at_stop = scene._roller.turned
			catch_up += 1
		var turns: float = (scene._roller.turned - start) / TAU
		print("crank %s: %.2f turns, catch-up %d frames" % [path, turns, catch_up])
		expect(absf(turns - 1.0) < 0.05, "the %s turns the crank once (%.2f)" % [path, turns])
		expect(catch_up <= 16, "the crank stops soon after the hand (%d frames)" % catch_up)
		scene._release()
	# A flick queues more turn than one frame applies; letting go drops the rest.
	scene._reset()
	scene._press(scene._camera.unproject_position(scene._rig._crank_knob.global_position))
	scene._roller.crank(TAU)
	scene._physics_process(1.0 / 60.0)
	scene._release()
	var released: float = scene._roller.turned
	scene._physics_process(1.0 / 60.0)
	expect(scene._roller.turned == released, "the crank stops when the hand lets go")


## Screen point on the middle of the front edge (row 0) of the selected sheet.
func _front_edge_pointer(scene: Preview) -> Vector2:
	var grid := scene._sheet_mesh.grid
	var point := scene._sheet_mesh.to_global(grid.position[grid.index(0, grid.columns / 2)])
	return scene._camera.unproject_position(point)


## "Feed again" carries the sheet from the bench into the top of the machine, row 0
## first. The sheet state and the pass count do not change, and the crank does not
## feed while the sheet is moving.
func _feed_again(scene: Preview) -> void:
	var sheet := scene._sheet_mesh.sheet
	var thickness := sheet.thickness.duplicate()
	var moisture := sheet.moisture.duplicate()
	var passes: int = scene._roller.passes
	scene._feed_again_button.pressed.emit()
	expect(scene._feed_frames_left > 0, "feed again starts the move")
	for frame in Preview.FEED_AGAIN_FRAMES:
		if frame == Preview.FEED_AGAIN_FRAMES / 2:
			scene._roller.crank(1.0)
		scene._physics_process(1.0 / 60.0)
		if frame == Preview.FEED_AGAIN_FRAMES / 2:
			expect(scene._roller.fed == 0.0, "the crank does not feed a sheet on its way in")
	scene._physics_process(1.0 / 60.0)
	expect(scene._roller.fed == 0.0, "turn queued during the move does not feed afterwards")
	expect(scene._roller.loaded, "after the move the sheet is in the machine")
	expect(sheet.thickness == thickness, "feeding again keeps thickness")
	expect(sheet.moisture == moisture, "feeding again keeps moisture")
	expect(scene._roller.passes == passes, "feeding again keeps the pass count")
	var grid := scene._sheet_mesh.grid
	var row0 := scene._sheet_mesh.to_global(grid.position[grid.index(0, grid.columns / 2)])
	expect(
		row0.distance_to(scene._rig.nip_position()) < 0.002,
		"row 0 goes in first, at the roller gap (%s)" % row0
	)


## At every crank angle the knob stays out of the bench and on screen.
func _knob_stays_clear(scene: Preview) -> void:
	var size := Vector2(scene.get_viewport().get_visible_rect().size)
	var clear := true
	var visible := true
	for step in 64:
		var knob: Vector3 = scene._rig.knob_position_at(step * TAU / 64.0)
		# The knob is 60 mm long across X and 11 mm in radius.
		if knob.x - 0.03 <= Preview.BENCH_EDGE_X and knob.y - 0.011 <= 0.0:
			clear = false
		var screen := scene._camera.unproject_position(knob)
		if (
			scene._camera.is_position_behind(knob)
			or not Rect2(Vector2.ZERO, size).has_point(screen)
		):
			visible = false
	expect(clear, "the knob never enters the bench")
	expect(visible, "the knob stays on screen at every angle")


## Screen position of the knob when the crank has turned `turned` radians.
func _knob_orbit_point(scene: Preview, turned: float) -> Vector2:
	var saved: float = scene._roller.turned
	scene._rig.set_crank_angle(turned, scene._camera)
	var point := scene._camera.unproject_position(scene._rig._crank_knob.global_position)
	scene._rig.set_crank_angle(saved, scene._camera)
	return point


## The letter fold and the turn follow the fold's guards. A sheet in the machine
## does not turn; a sheet out on the bench turns, and its length becomes its width.
func _shaping_controls(scene: Experiment) -> void:
	scene._reset()
	var sheet: SheetModel = scene._sheet_mesh.sheet
	expect(scene._turn_button.disabled, "the turn control waits while the sheet is in the machine")
	scene._turn()
	expect(sheet.width_cells == Preview.COLUMNS, "a sheet in the machine does not turn")
	scene._crank_now(30.0)
	expect(not scene._roller.loaded, "setup: the first pass leaves the sheet out")
	var rows := sheet.length_cells
	expect(not scene._letter_fold_button.disabled, "the letter fold control is ready on the bench")
	scene._letter_fold_button.pressed.emit()
	expect(
		sheet.length_cells == rows - 2 * (rows / 3),
		"letter fold control folds the sheet in three (%d of %d rows)" % [sheet.length_cells, rows]
	)
	expect(not scene._roller.loaded, "a letter-folded sheet lies on the bench")
	_feed_again(scene)
	scene._crank_now(60.0)
	expect(scene._roller.passes == 2, "a letter-folded sheet finishes a pass")
	var length := sheet.length_cells
	expect(not scene._turn_button.disabled, "the turn control is ready on the bench")
	scene._turn_button.pressed.emit()
	expect(
		sheet.width_cells == length and sheet.length_cells == Preview.COLUMNS,
		"turn control turns the sheet 90 degrees"
	)
	expect(scene._roller.fits(), "a turned sheet fits between the rollers")
	_feed_again(scene)
	# A kneaded sheet came out at the gap and springs back no more than the
	# margin, so the next pass is one setting thinner.
	scene._roller.turn_dial(1)
	scene._crank_now(60.0)
	expect(scene._roller.passes == 3, "a turned sheet finishes a pass")
	scene._reset()
	for i in 6:
		scene._letter_fold()
	var stopped: SheetModel = scene._sheet_mesh.sheet
	var rows_left := stopped.length_cells
	var thickest := stopped.thickest()
	scene._letter_fold_button.pressed.emit()
	expect(
		(
			rows_left == 2
			and stopped.length_cells == 2
			and is_equal_approx(stopped.thickest(), thickest)
		),
		"letter fold stops at two rows (%d rows, then %d)" % [rows_left, stopped.length_cells]
	)
	expect(scene._letter_fold_button.disabled, "letter fold control waits under three rows")
	scene._reset()


## A long sheet is laid as it comes out. The hand stops the crank, takes the part
## that hangs from the rollers, and drags it back toward the machine: the sheet
## folds where it meets the bench. "Feed again" carries the stack over the machine
## as it is, and switching to the other sample keeps it.
func _fold_on_the_table(scene: Experiment) -> void:
	scene._reset()
	scene._thin_to(6)
	var grid: SagGrid = scene._sheet_mesh.grid
	_crank_until_laid(scene, 0.06)
	expect(grid.laid != null and scene._roller.in_pass(), "setup: a long sheet is laid in a pass")
	if grid.laid == null:
		return
	var hanging := grid.hanging_nodes()
	expect(hanging.size() > 2, "part of the sheet hangs from the rollers")
	# The side of the hanging part, as far from the middle line as there is dough.
	var middle := hanging[hanging.size() / 2]
	var side := middle
	for i in grid.hanging_nodes(true):
		var off := absf(grid.rest[i].x - grid.rest[middle].x)
		if grid.thickness_at(i) > 0.0 and off > absf(grid.rest[side].x - grid.rest[middle].x):
			side = i
	var side_press := scene._camera.unproject_position(
		scene._sheet_mesh.to_global(grid.position[side])
	)
	var middle_press := scene._camera.unproject_position(
		scene._sheet_mesh.to_global(grid.position[middle])
	)
	expect(
		side_press.distance_to(middle_press) > scene.HANDLE_REACH,
		"setup: the side of the sheet is out of reach of the middle line"
	)
	scene._press(side_press)
	expect(scene._folding, "a press on the side of the hanging part takes it")
	scene._release()
	var press := scene._camera.unproject_position(
		scene._sheet_mesh.to_global(grid.position[hanging[hanging.size() / 2]])
	)
	var motion := InputEventMouseMotion.new()
	# Dragged toward the front, the way it is laid: no fold.
	scene._press(press)
	expect(scene._folding and not scene._cranking, "a press on the hanging part takes it")
	motion.position = _toward(scene, press, -0.5)
	scene._unhandled_input(motion)
	scene._physics_process(1.0 / 60.0)
	expect(grid.laid.layers() == 1, "a drag the way it is laid does not fold")
	var stretch := _hanging_stretch(grid)
	expect(
		stretch < 1.02, "a far drag the way it is laid does not stretch the sheet (%.3f)" % stretch
	)
	scene._release()
	var tip: float = grid.laid.tip
	var laid := _middle_line(grid, tip)
	scene._press(press)
	motion.position = _toward(scene, press, 0.05)
	scene._unhandled_input(motion)
	for frame in 10:
		scene._physics_process(1.0 / 60.0)
	expect(
		_middle_line(grid, tip) == laid,
		"pressing and dragging the hanging part leaves the laid layer"
	)
	expect(
		scene._folding and grid.laid.layers() == 2 and is_equal_approx(grid.laid.folds[0], tip),
		"a drag back toward the machine folds the sheet at the tip before the hand lets go"
	)
	motion.position = _toward(scene, press, 0.1)
	scene._unhandled_input(motion)
	scene._physics_process(1.0 / 60.0)
	scene._release()
	expect(grid.laid.layers() == 2, "one drag makes one fold")
	expect(grid.laid.direction() > 0.0, "after the fold the sheet is laid toward the machine")
	# Fold again before the layer reaches the machine end, so the last layer goes to
	# the front.
	_crank_until_laid(scene, grid.laid.limit() - 0.005)
	grid.laid.fold_at_tip()
	scene._crank_now(60.0)
	expect(
		not scene._roller.loaded and grid.laid != null, "the pass ends with the stack on the bench"
	)
	var row0 := grid.position[grid.index(0, grid.columns / 2)]
	scene._press(scene._camera.unproject_position(scene._sheet_mesh.to_global(row0)))
	expect(not scene._holding, "a stack is not lifted by an edge")
	scene._release()
	_feed_again_from_a_stack(scene)
	# Lay and fold again, one setting thinner, and park the stack: switching samples
	# keeps it.
	scene._roller.turn_dial(1)
	_crank_until_laid(scene, 0.06)
	scene._sheet_mesh.grid.laid.fold_at_tip()
	scene._crank_now(60.0)
	var parked: SagGrid = scene._sheet_mesh.grid
	expect(parked.laid != null, "setup: a second stack")
	var stack := parked.position.duplicate()
	scene._select_sample(1)
	for frame in 5:
		scene._physics_process(1.0 / 60.0)
	expect(
		parked.laid != null and parked.position == stack, "switching samples keeps the parked stack"
	)
	# Back to the first sample: its stack stays on the bench in front of the machine,
	# as it is, until "feed again" carries it in.
	scene._select_sample(0)
	for frame in 5:
		scene._physics_process(1.0 / 60.0)
	expect(
		scene._sheet_mesh.grid == parked and parked.laid != null and parked.position == stack,
		"switching back to a sample keeps its stack"
	)
	expect(
		not scene._roller.loaded and not scene._feed_again_button.disabled,
		"a stack switched back to waits for feed again"
	)


## Right after a pass the hand still lays the rest of the sheet down. Switching to
## the other sample and back at once must let it finish, not freeze it halfway.
func _switch_back_while_laying(scene: Experiment) -> void:
	scene._reset()
	scene._thin_to(6)
	var grid: SagGrid = scene._sheet_mesh.grid
	_crank_until_laid(scene, 0.06)
	var frames := 0
	while scene._roller.in_pass() and frames < 3000:
		scene._roller.crank(RollerModel.MAX_CRANK_SPEED / 60.0)
		scene._physics_process(1.0 / 60.0)
		frames += 1
	scene._roller.stop_crank()
	expect(grid.laid != null and grid._rest_frames > 0, "setup: the hand lays the rest down")
	scene._feed_again_button.pressed.emit()
	expect(
		scene._feed_frames_left == 0 and scene._feed_again_button.disabled,
		"feed again waits until the hand has laid the rest down"
	)
	scene._select_sample(1)
	scene._select_sample(0)
	for frame in SagGrid.REST_FRAMES + 5:
		scene._physics_process(1.0 / 60.0)
	expect(
		grid._rest_frames == 0,
		"switching back while laying lets the hand finish (%d left)" % grid._rest_frames
	)


## A sheet laid over the front edge of the bench is not a tidy stack: "feed again"
## takes it in straight, so the loop over the edge does not turn up into the air
## behind the machine.
func _feed_again_over_the_edge(scene: Experiment) -> void:
	scene._reset()
	var grid: SagGrid = scene._sheet_mesh.grid
	scene._sheet_mesh.bench_front_z = -0.12
	grid.bench_front_z = -0.12
	_lay_a_pass(scene, 6)
	expect(grid.laid != null and grid.laid.overhangs(), "setup: the sheet hangs over the edge")
	scene._feed_again_button.pressed.emit()
	expect(
		scene._feed_frames_left > 0 and scene._feed_turned.is_empty() and not grid.fed_from_stack,
		"a sheet over the front edge goes in straight, not turned over"
	)
	scene._sheet_mesh.bench_front_z = Preview.BENCH_FRONT_Z
	grid.bench_front_z = Preview.BENCH_FRONT_Z
	scene._reset()


## A stack fed again at a setting with nothing to press does not hold the samples:
## the crank cannot pull it in, so switching takes it out of the machine.
func _stack_that_cannot_roll(scene: Experiment) -> void:
	scene._reset()
	var grid: SagGrid = scene._sheet_mesh.grid
	_lay_a_pass(scene, 6)
	scene._feed_again_button.pressed.emit()
	for frame in Preview.FEED_AGAIN_FRAMES + 1:
		scene._physics_process(1.0 / 60.0)
	expect(grid.fed_from_stack, "setup: the laid sheet is fed again as it lies")
	# As if the sheet were rolled at the thinnest setting already.
	var sheet := scene._sheet_mesh.sheet
	for i in sheet.thickness.size():
		if sheet.thickness[i] > 0.0:
			sheet.thickness[i] = RollerModel.GAPS[-1]
	scene._roller.turn_dial(RollerModel.GAPS.size())
	expect(not scene._roller.can_feed(), "setup: nothing to press at the thinnest setting")
	scene._select_sample(1)
	expect(scene._selected == 1, "a stack that cannot be rolled does not block switching")
	scene._reset()
	# A stack that dried too much to grip while it waited cannot go in either.
	_lay_a_pass(scene, 6)
	scene._feed_again_button.pressed.emit()
	for frame in Preview.FEED_AGAIN_FRAMES + 1:
		scene._physics_process(1.0 / 60.0)
	expect(scene._sheet_mesh.grid.fed_from_stack, "setup: a second stack is fed again")
	scene._sheet_mesh.sheet.moisture.fill(RollerModel.GRIP_MOISTURE * 0.5)
	expect(scene._roller.slipping(), "setup: the rollers slip on the dry stack")
	scene._select_sample(1)
	expect(scene._selected == 1, "a stack too dry to grip does not block switching")
	scene._reset()


## Finish a pass at setting `dial` and wait until the hand has laid the sheet down.
func _lay_a_pass(scene: Experiment, dial: int) -> void:
	scene._thin_to(dial)
	scene._finish_pass_now()
	var grid: SagGrid = scene._sheet_mesh.grid
	var frames := 0
	while (scene._settle_frames_left > 0 or grid.resting) and frames < 3000:
		scene._physics_process(1.0 / 60.0)
		frames += 1


## Crank until `length` of the sheet is laid in this pass.
func _crank_until_laid(scene: Experiment, length: float) -> void:
	var frames := 0
	while frames < 3000:
		var laid: LaidPath = scene._sheet_mesh.grid.laid
		if laid != null and scene._roller.in_pass() and laid.tip >= length:
			break
		scene._roller.crank(RollerModel.MAX_CRANK_SPEED / 120.0)
		scene._physics_process(1.0 / 60.0)
		frames += 1
	scene._roller.stop_crank()


## "Feed again" on a stack: it turns over the machine as it is, lands behind the
## machine still in layers, then goes in row 0 first with its state and the pass
## count kept (see _feed_again()).
func _feed_again_from_a_stack(scene: Experiment) -> void:
	var grid: SagGrid = scene._sheet_mesh.grid
	var sheet := scene._sheet_mesh.sheet
	var thickness := sheet.thickness.duplicate()
	var passes: int = scene._roller.passes
	scene._feed_again_button.pressed.emit()
	var turned_frame := int(Preview.FEED_AGAIN_FRAMES * 0.6)
	for frame in turned_frame:
		scene._physics_process(1.0 / 60.0)
	var behind := true
	var low := INF
	var high := -INF
	for p in scene._feed_turned:
		behind = behind and p.z > Preview.ENTRY_PATH[-1].x
		low = minf(low, p.y)
		high = maxf(high, p.y)
	expect(
		not scene._feed_turned.is_empty() and behind,
		"feed again turns the stack over onto the bench behind the machine"
	)
	expect(
		high - low > 0.001,
		"behind the machine the stack is still in layers (%.4f m)" % (high - low)
	)
	for frame in Preview.FEED_AGAIN_FRAMES - turned_frame + 1:
		scene._physics_process(1.0 / 60.0)
	expect(scene._roller.loaded and grid.laid == null, "after the move the sheet is in the machine")
	expect(sheet.thickness == thickness, "feeding a stack again keeps thickness")
	expect(scene._roller.passes == passes, "feeding a stack again keeps the pass count")
	var row0 := scene._sheet_mesh.to_global(grid.position[grid.index(0, grid.columns / 2)])
	expect(
		row0.distance_to(scene._rig.nip_position()) < 0.002,
		"a stack goes in from its first-out end, at the roller gap (%s)" % row0
	)
	# What is drawn, not the target of the move: the sheet behind the machine stays
	# off the flat entry path, before the crank turns and while it turns.
	expect(
		_highest_behind(scene) > 0.001,
		"after the move the stack is still behind the machine (%.4f m)" % _highest_behind(scene)
	)
	var selected := scene._selected
	scene._select_sample(1 - selected)
	expect(
		scene._selected == selected and _highest_behind(scene) > 0.001,
		"a stack fed again stays in the machine until the crank pulls it in"
	)
	for frame in 30:
		scene._roller.crank(RollerModel.MAX_CRANK_SPEED / 120.0)
		scene._physics_process(1.0 / 60.0)
	scene._roller.stop_crank()
	expect(
		_highest_behind(scene) > 0.001,
		"while cranking the stack is still behind the machine (%.4f m)" % _highest_behind(scene)
	)


## Highest middle-line node of the sheet on the bench behind the machine, 2 cm or
## more past the end of the entry path.
func _highest_behind(scene: Experiment) -> float:
	var grid: SagGrid = scene._sheet_mesh.grid
	var high := 0.0
	for row in grid.rows:
		var p := grid.position[grid.index(row, grid.columns / 2)]
		if p.z > Preview.ENTRY_PATH[-1].x + 0.02:
			high = maxf(high, p.y)
	return high


## Screen point `meters` along the bench (+Z toward the machine) from `from`, at
## the height of the press.
func _toward(scene: Experiment, from: Vector2, meters: float) -> Vector2:
	var point: Vector2 = scene._hand_point(from)
	var local := Vector3(0.0, point.y, point.x + meters)
	return scene._camera.unproject_position(scene._sheet_mesh.to_global(local))


## Longest middle-line step of the hanging part over its rest spacing.
func _hanging_stretch(grid: SagGrid) -> float:
	var nodes := grid.hanging_nodes()
	var longest := 0.0
	for n in range(1, nodes.size()):
		var i := nodes[n - 1]
		var j := nodes[n]
		var ratio := (
			grid.position[i].distance_to(grid.position[j]) / grid.rest[i].distance_to(grid.rest[j])
		)
		longest = maxf(longest, ratio)
	return longest


func _middle_line(grid: SagGrid, arc: float) -> PackedVector3Array:
	var line := PackedVector3Array()
	for row in grid.rows:
		if grid._arc[row] <= arc:
			line.append(grid.position[grid.index(row, grid.columns / 2)])
	return line
