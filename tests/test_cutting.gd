extends "res://tests/harness.gd"

## Cutting lasagna sheets (docs/specs/2026-12-01-lasagna-cutting-design.md): the
## model cut, the line of the knife, and the cutting place in both scenes.

const Preview := preload("res://scenes/sheet_preview.gd")
const Experiment := preload("res://scenes/experiment_1.gd")
const FRAME := 1.0 / 60.0
const MM := 0.001


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_across_meets_the_line()
	_round_ends_stay_near_the_line()
	_along_halves()
	_cells_keep_their_state()
	_a_line_off_the_dough_cuts_nothing()
	_the_line_snaps()
	var preview := Preview.new()
	tree.root.add_child(preview)
	preview.set_physics_process(false)
	await tree.process_frame
	_worktop_matches_cutting_plane(preview)
	_no_cut_before_lay_out(preview)
	_folded_sheet_waits(preview)
	_stack_lays_out_straight(preview)
	_lasagna_piece_by_scene_input(preview)
	_repeated_cuts_do_not_overlap(preview)
	_release_over_a_panel(preview)
	_no_lay_out_while_one_moves(preview)
	_cutting_view_holds_a_meter(preview)
	_short_drag_and_moving_sheet(preview)
	_preview_dries_the_pieces(preview)
	_piece_off_the_bench(preview)
	_ruler_on_the_cut(preview)
	_knife_skips_a_piece_it_cannot_cut(preview)
	_a_cut_moves_no_other_piece(preview)
	_knife_shows_before_the_drag(preview)
	preview.queue_free()
	await tree.process_frame
	var scene: Experiment = load("res://scenes/experiment_1.tscn").instantiate()
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	await tree.process_frame
	_experiment_controls(scene)
	scene.queue_free()
	await tree.process_frame


## A hand-made disc, rolled once, letter folded, and rolled to `gap`: a long sheet
## with straight ends.
func _shaped_sheet(gap: float) -> SheetModel:
	var sheet := SheetModel.create_hand_made(
		Preview.COLUMNS, Preview.ROWS, Preview.CELL, Preview.START_THICKNESS, 1.0
	)
	sheet.roll(RollerModel.GAPS[0])
	sheet.letter_fold()
	for setting in RollerModel.GAPS.size():
		if RollerModel.GAPS[setting] >= gap * 0.999:
			sheet.roll(RollerModel.GAPS[setting])
	return sheet


func _across_meets_the_line() -> void:
	var sheet := _shaped_sheet(RollerModel.GAPS[8])
	var volume := sheet.volume()
	var worst := 0.0
	var worst_volume := 0.0
	var cuts := 0
	var at := 0.013
	while at < sheet.length() - 0.01:
		var pieces := sheet.cut_across(at)
		if pieces.size() == 2:
			cuts += 1
			worst = maxf(worst, absf(pieces[0].length() - at))
			worst_volume = maxf(
				worst_volume, absf(pieces[0].volume() + pieces[1].volume() - volume) / volume
			)
		at += 0.0137
	expect(cuts > 30, "a sweep across a rolled sheet cuts it (%d cuts)" % cuts)
	expect(
		worst <= MM,
		"a cut across ends the first piece at the line within 1 mm (worst %.2f mm)" % (worst / MM)
	)
	expect(worst_volume < 1e-5, "the pieces hold the volume of the sheet (%.7f)" % worst_volume)


## A round end has rows with less dough: a cut there still ends near the line.
func _round_ends_stay_near_the_line() -> void:
	var sheet := SheetModel.create_hand_made(
		Preview.COLUMNS, Preview.ROWS, Preview.CELL, Preview.START_THICKNESS, 1.0
	)
	sheet.roll(RollerModel.GAPS[0])
	sheet.roll(RollerModel.GAPS[2])
	var volume := sheet.volume()
	var worst := 0.0
	var worst_volume := 0.0
	var at := 0.003
	while at < sheet.length():
		var pieces := sheet.cut_across(at)
		if pieces.size() == 2:
			worst = maxf(worst, absf(pieces[0].length() - at))
			worst = maxf(worst, absf(pieces[1].length() - (sheet.length() - at)))
			worst_volume = maxf(
				worst_volume, absf(pieces[0].volume() + pieces[1].volume() - volume) / volume
			)
		at += 0.0031
	expect(
		worst <= sheet.cell_length * 0.5 + 1e-6,
		"across a round end a piece ends within half a row (worst %.2f mm)" % (worst / MM)
	)
	expect(worst_volume < 1e-5, "across a round end the volume is kept (%.7f)" % worst_volume)


func _along_halves() -> void:
	var sheet := _shaped_sheet(RollerModel.GAPS[6])
	var pieces := sheet.cut_along(sheet.width_cells / 2)
	expect(pieces.size() == 2, "a cut along makes two pieces")
	if pieces.size() != 2:
		return
	expect(
		(
			pieces[0].width_cells == sheet.width_cells / 2
			and pieces[1].width_cells == sheet.width_cells / 2
		),
		"a cut along the middle halves the sheet"
	)
	expect(
		(
			is_equal_approx(pieces[0].length(), sheet.length())
			and is_equal_approx(pieces[1].length(), sheet.length())
		),
		"a cut along keeps the length"
	)
	expect(
		is_equal_approx(pieces[0].volume() + pieces[1].volume(), sheet.volume()),
		"a cut along keeps the volume"
	)


## Every cell of a piece is the cell it came from: thickness, moisture, kneading,
## laminated state, presence, and breaks.
func _cells_keep_their_state() -> void:
	var sheet := _shaped_sheet(RollerModel.GAPS[4])
	sheet.dry(1800.0, false)
	sheet.fold(sheet.length_cells / 2)
	sheet.reverse_rows()
	var bent := PackedInt32Array()
	for column in sheet.width_cells:
		bent.append(sheet.index(sheet.length_cells / 3, column))
	sheet.bend(bent, 200.0)
	var broken := 0
	var laminated := 0
	for i in sheet.broken.size():
		broken += sheet.broken[i]
		laminated += sheet.laminated[i]
	expect(broken > 0 and laminated > 0, "setup: the sheet has breaks and laminated cells")
	var at := (sheet.length_cells / 3 + 2.4) * sheet.cell_length
	var across := sheet.cut_across(at)
	expect(across.size() == 2, "setup: a cut across")
	if across.size() == 2:
		var split := across[0].length_cells
		expect(
			_same_cells(sheet, across[0], 0, 0) and _same_cells(sheet, across[1], split, 0),
			"a cut across keeps every cell's state"
		)
	var along := sheet.cut_along(5)
	expect(along.size() == 2, "setup: a cut along")
	if along.size() == 2:
		expect(
			_same_cells(sheet, along[0], 0, 0) and _same_cells(sheet, along[1], 0, 5),
			"a cut along keeps every cell's state"
		)


## True when every cell of `piece` equals the cell of `sheet` at the same row and
## column, offset by `row` and `column`.
func _same_cells(sheet: SheetModel, piece: SheetModel, row: int, column: int) -> bool:
	for r in piece.length_cells:
		for c in piece.width_cells:
			var i := piece.index(r, c)
			var j := sheet.index(r + row, c + column)
			if (
				piece.present[i] != sheet.present[j]
				or piece.thickness[i] != sheet.thickness[j]
				or piece.moisture[i] != sheet.moisture[j]
				or piece.kneading[i] != sheet.kneading[j]
				or piece.laminated[i] != sheet.laminated[j]
				or piece.broken[i] != sheet.broken[j]
			):
				return false
	return true


func _a_line_off_the_dough_cuts_nothing() -> void:
	var sheet := SheetModel.create_hand_made(
		Preview.COLUMNS, Preview.ROWS, Preview.CELL, Preview.START_THICKNESS, 1.0
	)
	expect(sheet.cut_across(0.0).is_empty(), "a line on the edge cuts nothing")
	expect(sheet.cut_across(sheet.length() + 0.01).is_empty(), "a line past the end cuts nothing")
	expect(sheet.cut_along(0).is_empty(), "a line along the side cuts nothing")
	# The first row of the round disc holds only a few cells in the middle: a cut
	# that leaves only empty cells on one side misses.
	var empty := SheetModel.create(4, 4, Preview.CELL, 0.001, 1.0)
	for row in 4:
		empty.clear_cell(empty.index(row, 0))
	expect(empty.cut_along(1).is_empty(), "a cut that leaves no dough on one side cuts nothing")
	var line := [Vector2(-0.1, 0.0), Vector2(0.1, 0.0)]
	var far := [Vector2(-0.1, 1.0), Vector2(0.1, 1.0)]
	expect(not CutLine.cut(sheet, line[0], line[1]).is_empty(), "a line across the middle cuts")
	expect(
		CutLine.cut(sheet, far[0], far[1]).is_empty(), "a line that misses the sheet cuts nothing"
	)
	# A round end: the corner cells of the first rows hold no dough. A line inside
	# the grid that lies only over them misses; one that reaches the dough cuts.
	var corner := SheetModel.create(16, 12, Preview.CELL, 0.001, 1.0)
	for row in 2:
		for column in 8:
			corner.clear_cell(corner.index(row, column))
	var z := -corner.length() * 0.5 + 0.0075
	var miss := CutLine.cut(corner, Vector2(-0.05, z), Vector2(-0.005, z))
	expect(miss.is_empty(), "a line over the empty corner cuts nothing")
	var partial := CutLine.cut(corner, Vector2(-0.05, z), Vector2(0.01, z))
	expect(partial.is_empty(), "a line covering under 70% of the dough cuts nothing")
	var full := CutLine.cut(corner, Vector2(-0.05, z), Vector2(0.035, z))
	expect(full.size() == 2, "a line covering at least 70% of the dough cuts it")
	var x := -corner.width() * 0.5 + 2 * Preview.CELL
	var empty_along := CutLine.cut(corner, Vector2(x, -0.02), Vector2(x, -0.06))
	expect(empty_along.is_empty(), "a line along over the empty corner cuts nothing")
	# Along the outline of a round end, dough lies on one side of the line only: the
	# line parts no dough there, even though rows past the drag hold dough on both
	# sides.
	var outline := SheetModel.create(4, 12, Preview.CELL, 0.001, 1.0)
	for row in 8:
		for column in [2, 3]:
			outline.clear_cell(outline.index(row, column))
	var top := -outline.length() * 0.5
	var edge_line := CutLine.cut(outline, Vector2(0.0, top + 0.001), Vector2(0.0, top + 0.039))
	expect(edge_line.is_empty(), "a line along the outline parts nothing and cuts nothing")


func _the_line_snaps() -> void:
	var press := Vector2(0.1, 0.2)
	expect(CutLine.snapped_end(press, Vector2(0.3, 0.25)) == Vector2(0.3, 0.2), "snaps across")
	expect(CutLine.snapped_end(press, Vector2(0.12, -0.1)) == Vector2(0.1, -0.1), "snaps along")
	expect(not CutLine.long_enough(press, press + Vector2(0.02, 0.0)), "a 2 cm drag is too short")
	var sheet := SheetModel.create(16, 40, Preview.CELL, 0.001, 1.0)
	expect(
		CutLine.cut(sheet, Vector2(-0.01, 0.0), Vector2(0.01, 0.0)).is_empty(), "short cuts none"
	)
	var half_along := CutLine.cut(sheet, Vector2(0.006, -0.05), Vector2(0.006, 0.05))
	expect(half_along.is_empty(), "a drag along covering 50% of the sheet cuts nothing")
	var along := CutLine.cut(sheet, Vector2(0.006, -0.08), Vector2(0.006, 0.08))
	expect(along.size() == 2 and along[0].width_cells == 9, "line along snaps to column boundary")


## Before "Lay out", nothing is cut: not in a pass, not on a lifted sheet, not on a
## stack.
func _no_cut_before_lay_out(scene: Preview) -> void:
	scene._reset()
	var sheet: SheetModel = scene._sheet_mesh.sheet
	expect(
		scene._lay_out_button.disabled and scene._knife_button.disabled,
		"lay out and the knife wait while the sheet is in the machine"
	)
	scene._crank_now(0.5)
	expect(scene._roller.in_pass(), "setup: a pass")
	scene._knife_button.button_pressed = true
	expect(not scene._lay_out(), "a sheet in a pass is not laid out")
	var x := Preview.MACHINE_X
	_drag_line(scene, Vector2(x - 0.06, 0.05), Vector2(x + 0.06, 0.05))
	expect(
		scene._sheet_mesh.sheet == sheet and scene._cutting.pieces.is_empty(), "no cut in a pass"
	)
	scene._finish_pass_now()
	_settle(scene)
	var grid: SagGrid = scene._sheet_mesh.grid
	var edge := grid.position[grid.index(0, grid.columns / 2)]
	scene._press(scene._camera.unproject_position(scene._sheet_mesh.to_global(edge)))
	expect(scene._holding, "setup: the sheet is lifted by an edge")
	expect(not scene._lay_out(), "a lifted sheet is not laid out")
	expect(scene._knife_button.disabled, "no knife while the cutting place is empty")
	scene._release()


## A sheet folded on the bench and not rolled since is several layers: it is not
## laid out until a pass presses it.
func _folded_sheet_waits(scene: Preview) -> void:
	scene._reset()
	scene._shape_step("pass")
	scene._shape_step("fold")
	expect(not scene._lay_out(), "a sheet folded in half and not rolled is not laid out")
	expect(scene._lay_out_button.disabled, "lay out waits after a fold")
	scene._reset()
	scene._shape_step("pass")
	scene._shape_step("letter")
	expect(not scene._lay_out(), "a letter-folded sheet that is not rolled is not laid out")
	scene._shape_step("pass")
	_settle(scene)
	expect(scene._lay_out(), "a folded sheet rolled again is laid out")


## A zigzag stack laid out at the cutting place lies straight at its full length,
## with its state, in view of the camera.
func _stack_lays_out_straight(scene: Preview) -> void:
	scene._reset()
	scene._thin_to(6)
	scene._lay_steps("0.06,end")
	var source: SheetMesh = scene._sheet_mesh
	expect(source.grid.laid != null and source.grid.laid.layers() > 1, "setup: a zigzag stack")
	var sheet := source.sheet
	var volume := sheet.volume()
	var thickness := sheet.thickness.duplicate()
	var moisture := sheet.moisture.duplicate()
	expect(not scene._lay_out_button.disabled, "lay out is ready for a sheet out on the bench")
	scene._lay_out_button.pressed.emit()
	expect(scene._cutting.moving(), "the sheet moves to the cutting place")
	expect(not source.visible, "the sheet leaves the machine")
	for frame in CuttingPlace.LAY_OUT_FRAMES:
		scene._physics_process(FRAME)
	expect(not scene._cutting.moving(), "the move ends")
	var pieces: Array[SheetMesh] = scene._cutting.pieces
	expect(pieces.size() == 1, "one sheet lies at the cutting place")
	if pieces.size() != 1:
		return
	var piece := pieces[0]
	var straight := true
	for i in piece.grid.position.size():
		straight = straight and piece.grid.position[i].is_equal_approx(piece.grid.rest[i])
	expect(straight, "the stack lies straight at its full length")
	expect(
		piece.sheet.length() == sheet.length() and is_equal_approx(piece.sheet.volume(), volume),
		"laid out, the sheet keeps its length and volume"
	)
	expect(
		piece.sheet.thickness == thickness and piece.sheet.moisture == moisture,
		"laid out, the sheet keeps its state"
	)
	var place := Vector2(piece.global_position.x, piece.global_position.z)
	expect(
		absf(place.x - Preview.CUT_PLACE.x) < 1e-6,
		"the sheet lies at the cutting place (%s)" % place
	)
	expect(_in_view(scene, piece), "the laid-out sheet is in view of the camera")
	expect(
		(
			scene._feed_again_button.disabled
			and scene._turn_button.disabled
			and scene._letter_fold_button.disabled
			and not scene._fold()
		),
		"a laid-out sheet does not go back to the machine or the shaping controls"
	)


## The hand-made disc, squared by a letter fold and rolled to 0.6 mm, gives a
## 75 x 250 mm piece of whole dough with the knife, by pointer input.
func _lasagna_piece_by_scene_input(scene: Preview) -> void:
	scene._reset()
	scene._shape_step("pass")
	scene._shape_step("letter")
	scene._thin_to(8)
	expect(is_equal_approx(scene._roller.gap(), 0.0006), "setup: the dial at 0.6 mm")
	scene._finish_pass_now()
	_settle(scene)
	expect(scene._lay_out(), "the 0.6 mm sheet is laid out")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	scene._knife_button.button_pressed = true
	var laid: SheetMesh = scene._cutting.pieces[0]
	var sheet: SheetModel = laid.sheet
	# Along at 75 mm from the column 0 edge.
	var along: PackedVector2Array = scene._cutting.laid_line(false, 0.075)
	_drag_line(scene, along[0], along[1])
	expect(scene._cutting.pieces.size() == 2, "a cut along by pointer makes two pieces")
	var wide := _widest_piece(scene)
	if wide == null:
		return
	expect(
		is_equal_approx(wide.sheet.width(), 0.075),
		"the wide piece is 75 mm (%.4f)" % wide.sheet.width()
	)
	# Trim the end where the rows are not yet whole.
	var first_whole := 0
	while first_whole < wide.sheet.length_cells and not _whole_row(wide.sheet, first_whole):
		first_whole += 1
	var trim := first_whole * wide.sheet.cell_length + 0.001
	_drag_across(scene, wide, trim)
	var rest := _longest_piece(scene, 0.075)
	expect(rest != null and scene._cutting.pieces.size() >= 3, "the end is trimmed")
	if rest == null:
		return
	_drag_across(scene, rest, 0.25)
	var lasagna: SheetMesh = null
	for piece in scene._cutting.pieces:
		if absf(piece.sheet.length() - 0.25) <= MM and is_equal_approx(piece.sheet.width(), 0.075):
			lasagna = piece
	expect(lasagna != null, "the disc at 0.6 mm gives a 75 x 250 mm piece by pointer input")
	if lasagna == null:
		for piece in scene._cutting.pieces:
			printerr("piece %.4f x %.4f" % [piece.sheet.width(), piece.sheet.length()])
		return
	var whole := true
	for row in lasagna.sheet.length_cells:
		whole = whole and _whole_row(lasagna.sheet, row)
	expect(whole, "the lasagna piece is whole dough, with no empty corner")
	expect(sheet != null, "setup: the laid-out sheet")


## Cuts again and again in the gap side of earlier cuts, across and along, leave
## every piece at least a gap from every other one.
func _repeated_cuts_do_not_overlap(scene: Preview) -> void:
	scene._reset()
	scene._shape_step("pass")
	scene._shape_step("letter")
	scene._thin_to(8)
	scene._finish_pass_now()
	_settle(scene)
	expect(scene._lay_out(), "setup: lay out for repeated cuts")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	scene._knife_button.button_pressed = true
	var pieces: Array[SheetMesh] = scene._cutting.pieces
	_drag_across(scene, pieces[0], 0.2)
	# The near piece, then the middle piece that fills the first gap.
	_drag_across(scene, pieces[-2], 0.1)
	_drag_across(scene, pieces[-1], 0.05)
	expect(pieces.size() == 4, "setup: three cuts across")
	_drag_along(scene, pieces[0], 0.03)
	_drag_along(scene, pieces[-2], 0.01)
	_drag_along(scene, pieces[-1], 0.005)
	expect(pieces.size() >= 7, "setup: three cuts along")
	var apart := true
	for i in pieces.size():
		for j in range(i + 1, pieces.size()):
			apart = apart and _gap_between(pieces[i], pieces[j]) >= -1e-5
	expect(apart, "repeated cuts leave no piece over another")


## Without the knife, a piece taken on the bench and let go over a panel, where no
## motion arrives, is let go where the button comes up: off the bench, it is gone.
## With the knife, the cut ends where the button comes up.
func _release_over_a_panel(scene: Preview) -> void:
	var pieces: Array[SheetMesh] = scene._cutting.pieces
	var count := pieces.size()
	expect(count > 1, "setup: pieces to let go over a panel")
	if count <= 1:
		return
	scene._knife_button.button_pressed = false
	var thrown: SheetMesh = pieces[0]
	var at := Vector2(thrown.global_position.x, thrown.global_position.z)
	scene._press(scene._camera.unproject_position(Vector3(at.x, 0.0, at.y)))
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(Vector3(at.x, 0.0, at.y + 0.01))
	scene._unhandled_input(motion)
	_release_by_input(scene, Vector2(at.x, 0.75))
	expect(
		pieces.size() == count - 1 and not pieces.has(thrown),
		"a piece let go off the bench over a panel is gone"
	)
	scene._knife_button.button_pressed = true
	count = pieces.size()
	var piece := pieces[0]
	for other in pieces:
		if other.sheet.length() > piece.sheet.length():
			piece = other
	var half := Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
	var a := piece.to_global(Vector3(-half.x - 0.02, 0.0, 0.0))
	var b := piece.to_global(Vector3(half.x + 0.02, 0.0, 0.0))
	scene._press(scene._camera.unproject_position(a))
	motion = InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(a + Vector3(0.002, 0.0, 0.0))
	scene._unhandled_input(motion)
	_release_by_input(scene, Vector2(b.x, b.z))
	expect(pieces.size() > count, "the knife cuts to where the button comes up over a panel")


## The button comes up at bench point `point`, through _input only.
func _release_by_input(scene: Preview, point: Vector2) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = false
	button.position = scene._camera.unproject_position(Vector3(point.x, 0.0, point.y))
	scene._input(button)


## The widest gap between two pieces on the bench along X or Z; less than zero
## when they lie over each other.
func _gap_between(p: SheetMesh, q: SheetMesh) -> float:
	var dx := (
		absf(p.global_position.x - q.global_position.x) - (p.sheet.width() + q.sheet.width()) * 0.5
	)
	var dz := (
		absf(p.global_position.z - q.global_position.z)
		- (p.sheet.length() + q.sheet.length()) * 0.5
	)
	return maxf(dx, dz)


## A drag along `piece` at `meters` from its column 0 edge, by pointer.
func _drag_along(scene: Preview, piece: SheetMesh, meters: float) -> void:
	var half := Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
	var a := piece.to_global(Vector3(-half.x + meters, 0.0, -half.y - 0.02))
	var b := piece.to_global(Vector3(-half.x + meters, 0.0, half.y + 0.02))
	_drag_line(scene, Vector2(a.x, a.z), Vector2(b.x, b.z))


## A drag across `piece` at `meters` from its row 0 edge, by pointer.
func _drag_across(scene: Preview, piece: SheetMesh, meters: float) -> void:
	var half := Vector2(piece.sheet.width(), piece.sheet.length()) * 0.5
	var a := piece.to_global(Vector3(-half.x - 0.02, 0.0, -half.y + meters))
	var b := piece.to_global(Vector3(half.x + 0.02, 0.0, -half.y + meters))
	_drag_line(scene, Vector2(a.x, a.z), Vector2(b.x, b.z))


func _whole_row(sheet: SheetModel, row: int) -> bool:
	for column in sheet.width_cells:
		if sheet.present[sheet.index(row, column)] == 0:
			return false
	return true


func _widest_piece(scene: Preview) -> SheetMesh:
	var best: SheetMesh = null
	for piece in scene._cutting.pieces:
		if best == null or piece.sheet.width() > best.sheet.width():
			best = piece
	return best


## The longest piece `width` wide.
func _longest_piece(scene: Preview, width: float) -> SheetMesh:
	var best: SheetMesh = null
	for piece in scene._cutting.pieces:
		if not is_equal_approx(piece.sheet.width(), width):
			continue
		if best == null or piece.sheet.length() > best.sheet.length():
			best = piece
	return best


## A drag that is too short cuts nothing, and nothing is cut while the sheet moves.
func _short_drag_and_moving_sheet(scene: Preview) -> void:
	scene._reset()
	scene._finish_pass_now()
	_settle(scene)
	expect(scene._lay_out(), "setup: lay out")
	scene._knife_button.button_pressed = true
	var line: PackedVector2Array = scene._cutting.laid_line(true, 0.05)
	_drag_line(scene, line[0], line[1])
	expect(scene._cutting.pieces.size() == 1, "nothing is cut while the sheet moves")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	var middle := (line[0] + line[1]) * 0.5
	_drag_line(scene, middle, middle + Vector2(0.02, 0.0))
	expect(scene._cutting.pieces.size() == 1, "a short drag cuts nothing")
	_drag_line(scene, line[0] + Vector2(0.0, 0.5), line[1] + Vector2(0.0, 0.5))
	expect(scene._cutting.pieces.size() == 1, "a line that misses the sheet cuts nothing")
	_drag_line(scene, line[0], line[1])
	expect(scene._cutting.pieces.size() == 2, "a drag across the sheet cuts it")
	if scene._cutting.pieces.size() != 2:
		return
	# The round end of this sheet is where a piece's length is least exact: the cut
	# edge of each piece is still put on the drawn line.
	var first: SheetMesh = scene._cutting.pieces[0]
	var rest: SheetMesh = scene._cutting.pieces[1]
	var on_first := _unscaled_local(first, middle).z
	var on_rest := _unscaled_local(rest, middle).z
	expect(
		absf(on_first - first.sheet.length() * 0.5) <= MM,
		(
			"the first piece's cut edge is on the line (%.2f mm off)"
			% ((on_first - first.sheet.length() * 0.5) / MM)
		)
	)
	expect(absf(on_rest + rest.sheet.length() * 0.5) <= MM, "the other piece starts at the line")


## Once the sheet is laid out, Dry and the moisture slider act on the pieces that
## are shown, not on the hidden mesh by the machine.
func _preview_dries_the_pieces(scene: Preview) -> void:
	var pieces: Array[SheetMesh] = scene._cutting.pieces
	expect(pieces.size() == 2, "setup: two pieces to dry")
	if pieces.size() != 2:
		return
	var before := [pieces[0].sheet.mean_moisture(), pieces[1].sheet.mean_moisture()]
	scene._dry(Preview.DRY_STEP_SECONDS)
	expect(
		pieces[0].sheet.mean_moisture() < before[0] and pieces[1].sheet.mean_moisture() < before[1],
		"Dry dries the pieces at the cutting place"
	)
	var sheet := pieces[0].sheet
	var center := sheet.index(sheet.length_cells / 2, sheet.width_cells / 2)
	expect(
		absf(scene._moisture_slider.value - sheet.moisture[center]) <= 0.01,
		"the moisture slider shows a piece after Dry"
	)
	scene._moisture_slider.value = 0.5
	expect(
		(
			is_equal_approx(pieces[0].sheet.mean_moisture(), 0.5)
			and is_equal_approx(pieces[1].sheet.mean_moisture(), 0.5)
		),
		"the moisture slider sets the pieces"
	)


## The ruler of a cut along lies on the column boundary where the sheet separates,
## also when the drag is a little off it.
func _ruler_on_the_cut(scene: Preview) -> void:
	scene._reset()
	scene._finish_pass_now()
	_settle(scene)
	expect(scene._lay_out(), "setup: lay out for the ruler")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	scene._knife_button.button_pressed = true
	var line: PackedVector2Array = scene._cutting.laid_line(false, 8 * Preview.CELL + 0.002)
	scene._press(scene._camera.unproject_position(Vector3(line[0].x, 0.0, line[0].y)))
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(Vector3(line[1].x, 0.0, line[1].y))
	scene._unhandled_input(motion)
	var ruler: MeshInstance3D = scene._cutting._ruler
	expect(ruler.visible, "setup: the ruler is laid")
	var edge := ruler.to_global(Vector3(CuttingPlace.RULER_SIZE.x * 0.5, 0.0, 0.0)).x
	scene._release()
	expect(scene._cutting.pieces.size() == 2, "setup: a cut along")
	if scene._cutting.pieces.size() != 2:
		return
	var first: SheetMesh = scene._cutting.pieces[0]
	# The cut edge of the piece itself; it is drawn SEAM / 2 inside it.
	var cut_edge := (
		(first.global_transform.orthonormalized() * Vector3(first.sheet.width() * 0.5, 0.0, 0.0)).x
	)
	expect(
		absf(edge - cut_edge) <= 1e-4,
		"the ruler lies where the sheet separates (%.2f mm off)" % ((edge - cut_edge) / MM)
	)
	scene._reset()


## Without the knife, a piece dragged off the bench is gone; the others stay. A
## piece let go on the bench goes back where it lay.
func _piece_off_the_bench(scene: Preview) -> void:
	expect(scene._cutting.pieces.size() == 2, "setup: two pieces")
	if scene._cutting.pieces.size() != 2:
		return
	scene._knife_button.button_pressed = false
	var kept: SheetMesh = scene._cutting.pieces[0]
	var thrown: SheetMesh = scene._cutting.pieces[1]
	var at := thrown.global_position
	var where := Vector2(at.x, at.z)
	_drag_line(scene, where, where + Vector2(0.0, 0.1))
	expect(
		scene._cutting.pieces.size() == 2 and thrown.global_position.is_equal_approx(at),
		"a piece let go on the bench goes back where it lay"
	)
	# Off the front edge of the bench.
	_drag_line(scene, where, Vector2(where.x, 0.75))
	expect(
		scene._cutting.pieces.size() == 1 and scene._cutting.pieces[0] == kept,
		"a piece dragged off the bench is gone and the other stays"
	)
	scene._reset()
	expect(
		scene._cutting.pieces.is_empty() and scene._sheet_mesh.visible,
		"reset clears the cutting place"
	)


## In experiment 1: the controls, a laid-out sample that does not come back, and
## the other sample still in the machine.
func _experiment_controls(scene: Experiment) -> void:
	scene._reset()
	expect(
		scene._lay_out_button.text == "펼치기" and scene._knife_button.text == "파스타 커터",
		"experiment 1 has the lay out and knife controls"
	)
	# The drier sample is laid out first; the fresh one is then rolled thin.
	scene._select_sample(1)
	var parked: SheetMesh = scene._samples[0]
	scene._crank_now(30.0)
	_settle(scene)
	scene._lay_out_button.pressed.emit()
	expect(scene._cutting.pieces.size() == 1, "the selected sample is laid out")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	var first: SheetMesh = scene._cutting.pieces[0]
	var parked_high := parked.global_position.x + parked.sheet.width() * 0.5
	expect(
		_low_x(first) > parked_high,
		(
			"the cutting place keeps clear of the parked sample (%.3f > %.3f)"
			% [_low_x(first), parked_high]
		)
	)
	expect(
		scene._fold_button.disabled and scene._feed_again_button.disabled,
		"a laid-out sample does not fold or go back"
	)
	scene._knife_button.button_pressed = true
	var line: PackedVector2Array = scene._cutting.laid_line(true, 0.02)
	_drag_line(scene, line[0], line[1])
	expect(scene._cutting.pieces.size() == 2, "experiment 1 cuts with the knife")
	scene._select_sample(0)
	expect(scene._selected == 0 and scene._roller.loaded, "the other sample goes into the machine")
	expect(scene._selection_buttons[1].disabled, "the laid-out sample stays at the cutting place")
	scene._select_sample(1)
	expect(scene._selected == 0, "a laid-out sample is not selected again")
	expect(
		scene._knife_button.disabled and not scene._knife_button.button_pressed,
		"the knife is put down while the selected sample is at the machine"
	)
	_other_sample_keeps_its_dough_play(scene)
	scene._clock_button.toggled.emit(true)
	var piece: SheetMesh = scene._cutting.pieces[0]
	var before := piece.sheet.mean_moisture()
	scene._physics_process(1.0)
	expect(piece.sheet.mean_moisture() < before, "the bench clock dries the pieces")
	scene._reset()
	expect(scene._cutting.pieces.is_empty(), "reset clears the cutting place")


## With the first sample's pieces at the cutting place, the second sample is still
## lifted and stacked at the machine, is not cut there, and is laid out beside the
## pieces and cut.
func _other_sample_keeps_its_dough_play(scene: Experiment) -> void:
	var pieces := scene._cutting.pieces.size()
	scene._thin_to(4)
	scene._finish_pass_now()
	_settle(scene)
	# Even with the knife held, a press on the sheet at the machine lifts it.
	scene._knife_button.button_pressed = true
	var grid: SagGrid = scene._sheet_mesh.grid
	var edge := grid.position[grid.index(0, grid.columns / 2)]
	scene._press(scene._camera.unproject_position(scene._sheet_mesh.to_global(edge)))
	expect(
		scene._holding and not scene._cutting.busy(),
		"a press on the other sample's edge lifts it, not the knife"
	)
	scene._release()
	scene._roller.turn_dial(1)
	scene._thin_to(6)
	scene._lay_steps("0.06,end")
	var stack: SheetMesh = scene._sheet_mesh
	expect(
		stack.grid.laid != null and stack.grid.laid.layers() > 1, "setup: a stack at the machine"
	)
	var rows := stack.sheet.length_cells
	scene._knife_button.button_pressed = true
	var middle := stack.to_global(stack.grid.position[0])
	var a := Vector2(middle.x - 0.06, middle.z)
	var b := Vector2(middle.x + 0.06, middle.z)
	scene._press(scene._camera.unproject_position(Vector3(a.x, 0.0, a.y)))
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(Vector3(b.x, 0.0, b.y))
	scene._unhandled_input(motion)
	expect(not scene._cutting.busy(), "a drag on a stack does not take the knife")
	scene._release()
	expect(
		(
			stack.sheet.length_cells == rows
			and stack.grid.laid != null
			and scene._cutting.pieces.size() == pieces
		),
		"no cut on a stack"
	)
	expect(scene._lay_out(), "the second sample is laid out beside the pieces")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	var laid: SheetMesh = scene._cutting.pieces[-1]
	var in_view := true
	var clear := true
	for piece in scene._cutting.pieces:
		in_view = in_view and _in_view(scene, piece)
		if piece != laid:
			clear = clear and (_low_x(piece) > _high_x(laid) or _high_x(piece) < _low_x(laid))
	expect(clear, "the second sample lies clear of the first one's pieces")
	expect(in_view, "every piece at the cutting place is in view")
	expect(not scene._knife_button.disabled, "the knife is ready for the second sample")
	scene._knife_button.button_pressed = true
	var line: PackedVector2Array = scene._cutting.laid_line(true, 0.05)
	_drag_line(scene, line[0], line[1])
	expect(scene._cutting.pieces.size() == pieces + 2, "the second sample is cut")


## A second sheet is not laid out while the first one still moves, so the first
## one ends its move straight at the cutting place.
func _no_lay_out_while_one_moves(scene: Preview) -> void:
	scene._reset()
	scene._finish_pass_now()
	_settle(scene)
	expect(scene._lay_out(), "setup: the sheet is laid out")
	for frame in 10:
		scene._physics_process(FRAME)
	expect(scene._cutting.moving(), "setup: the sheet still moves")
	var other := SheetMesh.new()
	scene.add_child(other)
	other.set_sheet(_shaped_sheet(RollerModel.GAPS[4]))
	expect(not scene._cutting.lay_out(other), "no lay out while a sheet moves")
	expect(scene._cutting.pieces.size() == 1, "nothing more lies at the cutting place")
	while scene._cutting.moving():
		scene._physics_process(FRAME)
	var piece: SheetMesh = scene._cutting.pieces[0]
	var straight := true
	for i in piece.grid.position.size():
		straight = straight and piece.grid.position[i].is_equal_approx(piece.grid.rest[i])
	expect(straight, "the first sheet ends its move straight")
	scene.remove_child(other)
	other.free()


## The cutting view holds a 1 m sheet of the widest kind laid at the cutting
## place, and the far left of the bench where a second sheet goes, right of the
## panel.
func _cutting_view_holds_a_meter(scene: Preview) -> void:
	scene._aim(Preview.CUTTING_VIEW)
	var viewport := Rect2(Vector2(470, 0), Vector2(810, 720))
	var half := Vector2(RollerModel.ROLLER_WIDTH, 1.0) * 0.5
	var left := Preview.BENCH_EDGE_X - Preview.BENCH_SIZE.x
	var points: Array[Vector3] = []
	for corner in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		var at: Vector2 = Preview.CUT_PLACE + corner * half
		points.append(Vector3(at.x, 0.0, at.y))
		points.append(Vector3(left, 0.0, at.y))
	var outside := []
	for point in points:
		var screen := scene._camera.unproject_position(point)
		if not viewport.has_point(screen):
			outside.append(screen)
	expect(outside.is_empty(), "the cutting view holds a 1 m sheet (off screen: %s)" % [outside])


## A line across two pieces: the one it lies over most is a single row and cannot
## be cut across, so the knife cuts the other one.
func _knife_skips_a_piece_it_cannot_cut(scene: Preview) -> void:
	var place: CuttingPlace = scene._cutting
	place.clear()
	var strip := SheetModel.create(16, 1, Preview.CELL, 0.001, 1.0)
	var narrow := SheetModel.create(4, 12, Preview.CELL, 0.001, 1.0)
	place._add_piece(strip, Vector3(-0.1, 0.0, 0.3))
	place._add_piece(narrow, Vector3(0.0, 0.0, 0.3))
	var z := 0.3 + 0.001
	var split := place.cut(Vector2(-0.19, z), Vector2(0.02, z))
	expect(split and place.pieces.size() == 3, "line skips uncuttable piece and cuts the other")
	place.clear()
	place._add_piece(SheetModel.create(16, 20, Preview.CELL, 0.001, 1.0), Vector3(0.0, 0.0, 0.3))
	var first := place.cut(Vector2(0.0, 0.2), Vector2(0.0, 0.4))
	var second := place.cut(Vector2(-0.1, 0.3), Vector2(0.1, 0.3))
	expect(first and second and place.pieces.size() == 4, "two perpendicular cuts quarter a sheet")
	place.clear()


## A cut moves no piece: the two new pieces meet at the line, and the pieces that
## were not cut stay where they lay. Each piece is drawn SEAM smaller, so the cut
## shows as a thin gap.
func _a_cut_moves_no_other_piece(scene: Preview) -> void:
	var place: CuttingPlace = scene._cutting
	place.clear()
	var middle := place.bench.get_center()
	for side in [-1.0, 0.0, 1.0]:
		place._add_piece(
			SheetModel.create(16, 12, Preview.CELL, 0.001, 1.0),
			Vector3(middle.x + side * 0.1, 0.0, middle.y)
		)
	var outer := [place.pieces[0].global_position, place.pieces[2].global_position]
	var cut := place.cut(
		Vector2(middle.x + 0.001, middle.y - 0.025), Vector2(middle.x + 0.001, middle.y + 0.025)
	)
	expect(cut and place.pieces.size() == 4, "setup: the middle piece is cut along")
	expect(
		place.pieces[0].global_position == outer[0] and place.pieces[1].global_position == outer[1],
		"a cut moves no other piece"
	)
	var halves: Array[SheetMesh] = [place.pieces[2], place.pieces[3]]
	var meet := absf(_gap_between(halves[0], halves[1]))
	expect(meet <= 1e-5, "the two new pieces meet at the line (%.4f m apart)" % meet)
	var drawn: float = halves[0].scale.x * halves[0].sheet.width()
	expect(
		absf(halves[0].sheet.width() - drawn - CuttingPlace.SEAM) <= 1e-6,
		"a piece is drawn a seam smaller than it is (%.4f m)" % (halves[0].sheet.width() - drawn)
	)
	# A sliver shorter than the seam is still drawn, at half its length or more.
	var sliver := SheetModel.create(16, 1, Preview.CELL, 0.001, 1.0)
	sliver.cell_length = CuttingPlace.SEAM * 0.8
	var thin := place._add_piece(sliver, Vector3(middle.x, 0.0, middle.y + 0.1))
	expect(
		thin.scale.z >= 0.5, "a piece shorter than the seam is still drawn (%.2f)" % thin.scale.z
	)
	place.clear()


## With the knife taken, the knife follows the pointer over the bench before the
## drag, blade and handle, tilted so that the blade shows from above.
func _knife_shows_before_the_drag(scene: Preview) -> void:
	var place: CuttingPlace = scene._cutting
	place.clear()
	var middle := place.bench.get_center()
	place._add_piece(
		SheetModel.create(16, 12, Preview.CELL, 0.001, 1.0), Vector3(middle.x, 0.0, middle.y)
	)
	place.hover(middle, CuttingPlace.Tool.KNIFE)
	expect(place._knife.visible, "the knife shows at the pointer before the drag")
	expect(place._knife.get_child_count() >= 2, "the knife has a blade and a handle")
	var blade := place._knife.find_child("Blade", true, false) as MeshInstance3D
	expect(blade != null, "the knife has an imported blade")
	if blade != null:
		var local := place._knife.global_transform.affine_inverse() * blade.global_transform
		var bounds := local * blade.get_aabb()
		expect(
			(
				is_zero_approx(bounds.get_center().x)
				and is_zero_approx(bounds.position.y)
				and is_zero_approx(bounds.get_center().z)
				and is_equal_approx(bounds.size.z, 0.068)
			),
			"the pizza cutter wheel touches the cursor at the bench plane"
		)
	expect(absf(place._knife.rotation.z) > 0.3, "the knife is tilted so that the blade shows")
	place.press(middle, CuttingPlace.Tool.KNIFE)
	place.motion(middle + Vector2(0.06, 0.0))
	place.release()
	expect(place._knife.visible, "after a cut the knife stays at the pointer")
	place.hover(middle, CuttingPlace.Tool.NONE)
	expect(not place._knife.visible, "without the knife taken, no knife shows")
	place.clear()


func _worktop_matches_cutting_plane(scene: Preview) -> void:
	var mesh := scene.find_child("Worktop", true, false) as MeshInstance3D
	expect(mesh != null, "the scene uses the imported worktop")
	if mesh == null:
		return
	var top := mesh.global_transform * mesh.get_aabb()
	var bench := scene._cutting.bench
	var expected := AABB(
		Vector3(bench.position.x, -Preview.BENCH_SIZE.y, bench.position.y), Preview.BENCH_SIZE
	)
	expect(top.is_equal_approx(expected), "worktop preserves the cutting plane and clamp edge")


## `point` (X, Z) on the bench in the frame of `piece`, without its drawn scale.
func _unscaled_local(piece: SheetMesh, point: Vector2) -> Vector3:
	return (
		piece.global_transform.orthonormalized().affine_inverse() * Vector3(point.x, 0.0, point.y)
	)


func _low_x(piece: SheetMesh) -> float:
	return piece.global_position.x - piece.sheet.width() * 0.5


func _high_x(piece: SheetMesh) -> float:
	return piece.global_position.x + piece.sheet.width() * 0.5


## True when the four corners of `piece` are on screen, right of the panel, which
## takes the top left.
func _in_view(scene: Preview, piece: SheetMesh) -> bool:
	var viewport := Rect2(Vector2(470, 0), Vector2(810, 720))
	for corner in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		var local := Vector3(
			corner.x * piece.sheet.width() * 0.5, 0.0, corner.y * piece.sheet.length() * 0.5
		)
		if not viewport.has_point(scene._camera.unproject_position(piece.to_global(local))):
			return false
	return true


## Press at bench point `a`, drag to `b`, and let go, through the scene's input.
func _drag_line(scene: Preview, a: Vector2, b: Vector2) -> void:
	scene._press(scene._camera.unproject_position(Vector3(a.x, 0.0, a.y)))
	var motion := InputEventMouseMotion.new()
	motion.position = scene._camera.unproject_position(Vector3(b.x, 0.0, b.y))
	scene._unhandled_input(motion)
	scene._release()


func _settle(scene: Preview) -> void:
	var frames := 0
	while (scene._settle_frames_left > 0 or scene._sheet_mesh.grid.resting) and frames < 3000:
		scene._physics_process(FRAME)
		frames += 1
