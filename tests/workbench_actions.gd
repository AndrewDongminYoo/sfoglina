extends RefCounted

## Bounded test actions through the real workbench controls and pointer input.
const STEP := 1.0 / 60.0


static func settle(scene: Node3D) -> void:
	for frame in 120:
		scene._frame()


static func finish_pass(scene: Node3D) -> bool:
	var passes: int = scene._roller.passes
	for frame in 20000:
		scene._roller.crank(RollerModel.MAX_CRANK_SPEED * STEP)
		scene._frame()
		if scene._roller.passes != passes:
			settle(scene)
			return true
	return false


static func feed_again(scene: Node3D) -> bool:
	settle(scene)
	scene._feed_again()
	for frame in 120:
		scene._frame()
	return scene._roller.loaded


static func cut_line(scene: Node3D, a: Vector2, b: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = scene._camera.unproject_position(Vector3(a.x, 0.0, a.y))
	scene._unhandled_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(Vector3(b.x, 0.0, b.y))
	scene._unhandled_input(motion)
	press.pressed = false
	press.position = motion.position
	scene._input(press)


static func across(scene: Node3D, piece: SheetMesh, distance: float) -> void:
	var frame := piece.global_transform.orthonormalized()
	var z := -piece.sheet.length() * 0.5 + distance
	var a := frame * Vector3(-piece.sheet.width() * 0.5 - 0.02, 0.0, z)
	var b := frame * Vector3(piece.sheet.width() * 0.5 + 0.02, 0.0, z)
	cut_line(scene, Vector2(a.x, a.z), Vector2(b.x, b.z))


static func longest(scene: Node3D) -> SheetMesh:
	var result: SheetMesh = null
	for piece in scene._cutting.pieces:
		if is_equal_approx(piece.sheet.width(), 0.075):
			if result == null or piece.sheet.length() > result.sheet.length():
				result = piece
	return result


static func make_lasagna(scene: Node3D) -> SheetMesh:
	if not finish_pass(scene) or not scene._letter_fold():
		printerr("ACTION: initial pass or letter fold failed")
		return null
	for dial in 9:
		if not feed_again(scene):
			printerr("ACTION: feed failed at dial ", dial)
			return null
		scene._roller.turn_dial(dial - scene._roller.dial)
		if not finish_pass(scene):
			printerr("ACTION: pass failed at dial ", dial)
			return null
	if not scene._lay_out():
		printerr("ACTION: lay out failed")
		return null
	settle(scene)
	scene._knife_button.set_pressed_no_signal(true)
	var line: PackedVector2Array = scene._cutting.laid_line(false, 0.075)
	cut_line(scene, line[0], line[1])
	var wide := longest(scene)
	if wide == null:
		printerr("ACTION: no 75 mm piece after cut")
		return null
	var first_whole := 0
	for row in wide.sheet.length_cells:
		var whole := true
		for column in wide.sheet.width_cells:
			whole = whole and wide.sheet.present[wide.sheet.index(row, column)] == 1
		if whole:
			break
		first_whole += 1
	across(scene, wide, first_whole * wide.sheet.cell_length + 0.001)
	wide = longest(scene)
	if wide == null:
		printerr("ACTION: no 75 mm piece after cut")
		return null
	across(scene, wide, 0.22)
	scene._knife_button.set_pressed_no_signal(false)
	for piece in scene._cutting.pieces:
		if (
			absf(piece.sheet.length() - 0.22) < 0.001
			and is_equal_approx(piece.sheet.width(), 0.075)
		):
			return piece
	# trunk-ignore(gdlint/max-returns): each guard stops at the step that failed.
	return null
