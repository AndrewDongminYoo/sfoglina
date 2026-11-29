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
	expect("2.6 mm" in scene._roller_label.text, "initial gap is displayed in millimeters")
	scene._roller.turn_dial(2)
	scene._physics_process(1.0 / 60.0)
	expect("1.9 mm" in scene._roller_label.text, "gap display follows dial changes")
	scene._reset()
	expect("2.6 mm" in scene._roller_label.text, "reset refreshes the gap display")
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
	expect(fresh.moisture[0] < before[0], "clock toggle advances real dough state")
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
	expect(scene._samples[1].sheet.length_cells >= 24, "cannot fold a partly fed sheet")
	for i in 2:
		scene._reset()
		scene._select_sample(i)
		scene._fold_button.pressed.emit()
		expect(scene._sheet_mesh.sheet.length_cells == 12, "fold control folds sample %d" % i)
		scene._crank_now(30.0)
		expect(scene._roller.passes == 1, "sample %d folds and finishes a pass" % i)
		scene._roller.turn_dial(2)
		scene._select_sample(1 - i)
		expect(scene._roller.dial == 2, "one roller keeps its setting when switching")
	scene._reset()
	var mesh: SheetMesh = scene._sheet_mesh
	var edge_point := mesh.to_global(Vector3(0.0, 0.0, mesh.sheet.length() * 0.5))
	var pointer := camera.unproject_position(edge_point)
	scene._press(pointer)
	expect(scene._holding, "pointer hits the sheet edge")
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
	# Repeated folds reach one row; another press must not assert.
	scene._reset()
	for i in 10:
		scene._fold()
	expect(scene._sheet_mesh.sheet.length_cells == 1, "fold safely stops at one row")
	scene._reset()
	expect(scene._selected == 0 and not scene._clock_running, "reset restores selection and clock")
	expect(scene._samples[0].sheet.length_cells == 24, "reset restores original geometry")
	_knob_gestures(scene)
	scene._reset()
	var side_edge := camera.unproject_position(Vector3(0.04, 0.0, -0.03))
	scene._press(side_edge)
	expect(scene._holding, "sheet edge beside the roller is not captured by the crank")
	scene._release()
	scene.queue_free()
	await tree.process_frame

	var preview := Preview.new()
	tree.root.add_child(preview)
	preview.set_physics_process(false)
	await tree.process_frame
	_knob_gestures(preview)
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
