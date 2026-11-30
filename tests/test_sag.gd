extends "res://tests/harness.gd"

## SagGrid as a strip: the sheet bends only across the held edge and stays straight
## along it. Each case below once broke in the preview, so each runs at the
## preview's step length.
##
## The main stiffness pair is the one experiment 1 compares: two sheets of the same
## thickness, one fresh and one left on the bench until the white pattern shows.

const CELL := 0.005
const THICKNESS := 0.003
const STEP := 1.0 / 60.0
const RAMP_FRAMES := 60
const HOLD_FRAMES := 180
const RELEASE_FRAMES := 240
const LIFT := 0.03
## The white-pattern stage: the center is just below WHITE_PATTERN_MOISTURE.
const WHITE_PATTERN_SECONDS := 720.0
## The dry sheet must lift off over at least this much more length, in meters,
## so the difference is visible, not only measurable.
const VISIBLE_MARGIN := 0.01
## The machine's entry path in sheet-local Z and Y: the roller gap at 105 mm, up
## through the slot on top, over the back of the machine, and down to the bench.
const ENTRY_PATH: Array[Vector2] = [
	Vector2(0.0, 0.105), Vector2(0.0, 0.14), Vector2(0.04, 0.145), Vector2(0.2, 0.0)
]
## Sheet-local Z of the front edge of the bench in scenes/sheet_preview.gd.
const BENCH_FRONT_Z := -0.75
## Feed per frame of a crank turned at half its top speed, as in the preview.
const FEED_PER_FRAME := RollerModel.ROLLER_RADIUS * RollerModel.MAX_CRANK_SPEED * STEP * 0.5


func run(_tree: SceneTree) -> void:
	_rest_stays_flat()
	for edge in [SagGrid.Edge.FIRST_ROW, SagGrid.Edge.LAST_COLUMN]:
		for rolled in [false, true]:
			_lift_to_cap_and_release(edge, rolled, RAMP_FRAMES)
			# A fast mouse drag reaches the cap in one frame. The strip once folded
			# back onto itself after such a yank and lay in two overlapping layers.
			_lift_to_cap_and_release(edge, rolled, 1)
	_lift_is_capped()
	_drying_sheet_lifts_off_further()
	_kneading_leaves_sag()
	_thicker_sheet_lifts_off_further()
	_lifting_breaks_only_brittle_dough()
	_fed_sheet_hangs_and_lands()
	_progressive_feed_does_not_kick()
	_side_lift_keeps_the_bench_offset()
	_drying_sheet_hangs_stiffer()
	_round_disc_lifts_like_a_strip()
	_hole_under_the_chain_has_no_mass()
	_empty_cell_moisture_does_not_set_stiffness()
	_dough_between_nodes_has_mass()
	_long_sheet_lays_to_the_front_and_over_the_edge()
	_hand_support_is_air()
	_fold_lays_the_next_part_on_top()
	_laying_keeps_the_sheet_state()
	_release_lets_the_rest_settle()
	_release_over_the_edge_has_no_jump()
	_laid_folds_do_not_break_brittle_dough()
	_new_pass_forgets_the_stack()


func _sheet(thickness: float = THICKNESS) -> SheetModel:
	return SheetModel.create(16, 24, CELL, thickness, 1.0)


func _rest_stays_flat() -> void:
	var grid := SagGrid.new(_sheet())
	for n in 60:
		grid.step(STEP)
	expect(_highest(grid) < 1e-6, "an untouched sheet stays flat on the bench")


## Short edge (first row) and long edge (last column), on a fresh sheet and on a
## sheet rolled out to three times its length, raised over `ramp` frames.
## The stretch while held is checked for a gradual lift only; a one-frame yank may
## stretch for a moment, but the sheet must still come back flat and in order.
func _lift_to_cap_and_release(edge: int, rolled: bool, ramp: int) -> void:
	var sheet := _sheet()
	if rolled:
		sheet.roll(0.0025)
		sheet.roll(0.002)
		sheet.roll(0.001)
	var grid := SagGrid.new(sheet)
	var label := "edge %d%s ramp %d" % [edge, " rolled" if rolled else "", ramp]
	grid.hold_edge(edge)
	var cap := grid.max_lift()
	var held_stretch := 1.0
	for frame in ramp + HOLD_FRAMES:
		grid.set_lift(cap * minf(1.0, float(frame + 1) / ramp))
		grid.step(STEP)
		if frame >= ramp:
			held_stretch = maxf(held_stretch, _max_stretch(grid))
	var held_height := grid.chain_height(0)
	var grip := grid.chain_along(1)
	var contact := grid.first_contact_along()
	print(
		(
			"%s: cap=%.4f held=%.4f stretch=%.3f grip=%.4f contact=%.4f"
			% [label, cap, held_height, held_stretch, grip, contact]
		)
	)
	expect(absf(held_height - cap) < 1e-6, "%s: the held edge reaches the cap" % label)
	expect(held_stretch < 1.02, "%s: lifting stretches under 2%% (%.3f)" % [label, held_stretch])
	expect(contact > grip, "%s: the sheet meets the bench beyond the held edge" % label)
	grid.release()
	for frame in RELEASE_FRAMES:
		grid.step(STEP)
	var released_stretch := _max_stretch(grid)
	var highest := _highest(grid)
	print("%s: released stretch=%.3f highest=%.5f" % [label, released_stretch, highest])
	expect(
		released_stretch < 1.01,
		"%s: released sheet is unstretched (%.3f)" % [label, released_stretch]
	)
	expect(highest < 0.0005, "%s: released sheet lies flat (%.4f m)" % [label, highest])
	var smallest_gap := INF
	for k in range(1, grid.chain_count()):
		smallest_gap = minf(smallest_gap, grid.chain_along(k) - grid.chain_along(k - 1))
	expect(
		smallest_gap > 0.5 * SagGrid.NODE_SPACING,
		"%s: released sheet lies in order, not folded onto itself (%.4f)" % [label, smallest_gap]
	)


func _lift_is_capped() -> void:
	var grid := SagGrid.new(_sheet())
	grid.hold_edge(SagGrid.Edge.FIRST_ROW)
	grid.set_lift(1.0)
	var first_frame := 0.0
	for frame in HOLD_FRAMES:
		grid.step(STEP)
		if frame == 0:
			first_frame = grid.chain_height(0)
	expect(
		first_frame <= SagGrid.MAX_LIFT_SPEED * STEP + 1e-6,
		"the hand rises no faster than MAX_LIFT_SPEED (%.4f m in one frame)" % first_frame
	)
	expect(absf(grid.chain_height(0) - grid.max_lift()) < 1e-6, "a lift above the cap is clamped")


func _drying_sheet_lifts_off_further() -> void:
	var fresh := SagGrid.new(_sheet())
	fresh.lift_edge(LIFT, RAMP_FRAMES + HOLD_FRAMES, STEP)
	var drying_sheet := _sheet()
	drying_sheet.dry(WHITE_PATTERN_SECONDS, false)
	var drying := SagGrid.new(drying_sheet)
	drying.lift_edge(LIFT, RAMP_FRAMES + HOLD_FRAMES, STEP)
	var a := fresh.lift_off_length()
	var b := drying.lift_off_length()
	print("lift-off fresh=%.4f drying=%.4f" % [a, b])
	expect(
		b - a >= VISIBLE_MARGIN,
		"a sheet at the white-pattern stage lifts off visibly further (%.4f vs %.4f)" % [b, a]
	)


## Sag follows thickness and moisture, not kneading: a sheet that holds too much
## water sags, not a sheet that is less kneaded (the user, 2026-11-29).
func _kneading_leaves_sag() -> void:
	var lengths := PackedFloat32Array()
	for kneading in [0.0, 1.0]:
		var grid := SagGrid.new(SheetModel.create(16, 24, CELL, THICKNESS, 1.0, kneading))
		grid.lift_edge(LIFT, RAMP_FRAMES + HOLD_FRAMES, STEP)
		lengths.append(grid.lift_off_length())
	expect(
		lengths[0] == lengths[1],
		"kneading does not change sag (%.4f vs %.4f)" % [lengths[0], lengths[1]]
	)


func _thicker_sheet_lifts_off_further() -> void:
	var thin := SagGrid.new(_sheet(0.0015))
	thin.lift_edge(LIFT, RAMP_FRAMES + HOLD_FRAMES, STEP)
	var thick := SagGrid.new(_sheet(THICKNESS))
	thick.lift_edge(LIFT, RAMP_FRAMES + HOLD_FRAMES, STEP)
	var a := thin.lift_off_length()
	var b := thick.lift_off_length()
	print("lift-off thin=%.4f thick=%.4f" % [a, b])
	expect(b > a, "a thicker sheet lifts off further (%.4f vs %.4f)" % [b, a])


## Lifting the edge bends the sheet hardest next to the fingers. Fresh dough and
## dough at the white-pattern stage take it; dough past the brittle stage breaks.
func _lifting_breaks_only_brittle_dough() -> void:
	for case in [["fresh", 0.0], ["white pattern", WHITE_PATTERN_SECONDS], ["brittle", 1800.0]]:
		var sheet := _sheet()
		sheet.dry(case[1], false)
		var grid := SagGrid.new(sheet)
		grid.hold_edge(SagGrid.Edge.FIRST_ROW)
		var sharpest := 0.0
		for frame in RAMP_FRAMES + HOLD_FRAMES:
			grid.set_lift(LIFT * minf(1.0, float(frame + 1) / RAMP_FRAMES))
			grid.step(STEP)
			sharpest = maxf(sharpest, grid.max_curvature())
		var count := sheet.broken.count(1)
		print("%s: sharpest bend=%.1f /m broken cells=%d" % [case[0], sharpest, count])
		if case[0] == "brittle":
			expect(count > 0, "lifting brittle dough breaks it")
		else:
			expect(count == 0, "lifting %s dough breaks nothing" % case[0])


## Feed a sheet through the gap up to `upto` meters, then stop the crank for
## `settle` frames. Returns the grid and the most it stretched on the way.
func _feed(sheet: SheetModel, upto: float, settle: int) -> Array:
	var grid := SagGrid.new(sheet)
	var path := PackedVector2Array(ENTRY_PATH)
	var fed := 0.0
	var stretch := 1.0
	while fed < upto:
		fed = minf(upto, fed + FEED_PER_FRAME)
		grid.feed(path, fed)
		grid.step(STEP)
		stretch = maxf(stretch, _max_stretch(grid))
	for frame in settle:
		grid.feed(path, fed)
		grid.step(STEP)
	return [grid, stretch]


## A sheet laid on the bench in front of the machine sits at `lay_offset` along Z.
## Holding a side edge once wrote every node back at its centered rest Z, so the
## whole sheet jumped toward the machine on the first step.
func _side_lift_keeps_the_bench_offset() -> void:
	for edge in [SagGrid.Edge.FIRST_COLUMN, SagGrid.Edge.LAST_COLUMN]:
		var grid := SagGrid.new(_sheet())
		grid.lay_offset = -0.1
		grid.rebuild()
		var before := _mean_z(grid)
		grid.hold_edge(edge)
		grid.step(STEP)
		var moved := absf(_mean_z(grid) - before)
		expect(
			moved < 0.001, "holding side edge %d keeps the sheet in place (%.4f m)" % [edge, moved]
		)


func _mean_z(grid: SagGrid) -> float:
	var total := 0.0
	for p in grid.position:
		total += p.z
	return total / grid.position.size()


## A pass as the preview runs it: each frame rolls the next rows, rebuilds the grid,
## moves the feed, and steps. The other feed cases roll the sheet first, so only
## this one goes through the rebuild during a pass. A node freed from the guide
## must not jump.
func _progressive_feed_does_not_kick() -> void:
	var sheet := _sheet()
	var grid := SagGrid.new(sheet)
	var path := PackedVector2Array(ENTRY_PATH)
	var fed := 0.0
	var worst := 0.0
	var frames := 0
	while fed < sheet.length() and frames < 2000:
		fed += FEED_PER_FRAME
		if sheet.roll(0.0015, fed):
			grid.rebuild()
		grid.feed(path, fed)
		worst = maxf(worst, _step_and_measure(grid))
		frames += 1
	print("progressive feed: frames=%d worst move=%.4f" % [frames, worst])
	expect(frames < 2000, "the progressive pass ends")
	expect(worst < 0.01, "no node jumps during a progressive pass (%.4f m)" % worst)


## Step once and return the largest distance any chain node moved.
func _step_and_measure(grid: SagGrid) -> float:
	var before := PackedVector2Array()
	for k in grid.chain_count():
		before.append(Vector2(grid.chain_along(k), grid.chain_height(k)))
	grid.step(STEP)
	var most := 0.0
	for k in mini(before.size(), grid.chain_count()):
		var after := Vector2(grid.chain_along(k), grid.chain_height(k))
		most = maxf(most, after.distance_to(before[k]))
	return most


## The fed part hangs from the gap, reaches the bench, and lies down in front of
## the machine; the part not yet fed stays on the entry path.
func _fed_sheet_hangs_and_lands() -> void:
	var sheet := _sheet()
	sheet.roll(0.0015)
	var fed := 0.2
	var result := _feed(sheet, fed, 60)
	var grid: SagGrid = result[0]
	var middle := grid.columns / 2
	print("feed: length=%.3f stretch=%.3f" % [sheet.length(), result[1]])
	expect(result[1] < 1.05, "feeding stretches the sheet by under 5%% (%.3f)" % result[1])
	var lowest := INF
	for row in grid.rows:
		lowest = minf(lowest, grid.position[grid.index(row, middle)].y)
	expect(lowest >= 0.0, "no node goes below the bench (%.5f)" % lowest)
	# Row 0 stays where it first touched the bench, and the sheet is laid from it
	# toward the front: the laid part runs the other way from the hanging part.
	expect(grid.laid != null, "the fed sheet is laid on the bench")
	if grid.laid != null:
		var forward := 0.0
		var laid_rows := 0
		for row in range(1, grid.rows):
			if grid._arc[row] > grid.laid.tip:
				break
			laid_rows += 1
			forward = maxf(
				forward,
				(
					grid.position[grid.index(row, middle)].z
					- grid.position[grid.index(row - 1, middle)].z
				)
			)
		expect(
			laid_rows > 2 and forward <= 1e-6,
			"from row 0 the laid part runs to the front (%d rows, %.6f)" % [laid_rows, forward]
		)
	var lead := grid.position[grid.index(0, middle)]
	expect(lead.z < 0.0 and lead.y < 0.001, "row 0 lies on the bench in front (%s)" % lead)
	# A row still above the gap sits on the entry path.
	var spacing := sheet.length() / (grid.rows - 1)
	var row := ceili((fed + 0.02) / spacing)
	var on_path := grid.position[grid.index(row, middle)]
	var expected := _path_point(row * spacing - fed)
	expect(
		Vector2(on_path.z, on_path.y).distance_to(expected) < 1e-4,
		"the unfed part follows the entry path (%s vs %s)" % [on_path, expected]
	)
	grid.release()
	for frame in RELEASE_FRAMES:
		grid.step(STEP)
	expect(_max_stretch(grid) < 1.05, "after the feed ends the sheet settles unstretched")


## The pair experiment 1 compares, hanging from the gap while the pass lays it:
## the sheet at the white-pattern stage is stiffer and sags less, so its bend from
## the bench up to the gap is wider.
##
## The hand lays the sheet, so the laying geometry sets where it lands, and that
## point moves by about 2 mm only: less than the node spacing. The check reads the
## hanging part instead, where it rises past the top of the curl (2 * LAID_CURL),
## above the stack, the curl and the hand support. The difference comes from the
## slack law of SagGrid.LAID_SAG, a tuning value; without it the two hangs
## were within 1 mm there. _drying_sheet_lifts_off_further() checks the solver's
## bending on its own.
func _drying_sheet_hangs_stiffer() -> void:
	var height := 2.0 * SagGrid.LAID_CURL
	var hang := []
	for seconds in [0.0, WHITE_PATTERN_SECONDS]:
		var sheet := _sheet()
		sheet.roll(0.0015)
		sheet.dry(seconds, false)
		var grid: SagGrid = _feed(sheet, 0.15, 60)[0]
		hang.append(_hang_distance(grid, height))
	print("hang at %.3f m: fresh=%.4f drying=%.4f" % [height, hang[0], hang[1]])
	expect(
		hang[1] - hang[0] >= 0.005,
		"a sheet at the white-pattern stage hangs further out (%.4f vs %.4f)" % [hang[1], hang[0]]
	)


## Distance in front of the gap where the hanging part, going up from the bench,
## first reaches `height`, between the two rows on each side of it.
func _hang_distance(grid: SagGrid, height: float) -> float:
	var middle := grid.columns / 2
	for row in range(1, grid.rows):
		var low := grid.position[grid.index(row - 1, middle)]
		var high := grid.position[grid.index(row, middle)]
		if low.y < height and high.y >= height:
			var t := (height - low.y) / (high.y - low.y)
			return ENTRY_PATH[0].x - lerpf(low.z, high.z, t)
	return -INF


func _path_point(distance: float) -> Vector2:
	var left := distance
	for k in ENTRY_PATH.size() - 1:
		var segment := ENTRY_PATH[k].distance_to(ENTRY_PATH[k + 1])
		if left <= segment:
			return ENTRY_PATH[k].lerp(ENTRY_PATH[k + 1], left / segment)
		left -= segment
	return ENTRY_PATH[-1] + Vector2(left, 0.0)


func _highest(grid: SagGrid) -> float:
	var highest := 0.0
	for p in grid.position:
		highest = maxf(highest, p.y)
	return highest


func _max_stretch(grid: SagGrid) -> float:
	var longest := 0.0
	for row in grid.rows:
		for column in grid.columns:
			var i := grid.index(row, column)
			for neighbor in [[row, column + 1], [row + 1, column]]:
				if neighbor[0] < grid.rows and neighbor[1] < grid.columns:
					var j := grid.index(neighbor[0], neighbor[1])
					var ratio := (
						grid.position[i].distance_to(grid.position[j])
						/ grid.rest[i].distance_to(grid.rest[j])
					)
					longest = maxf(longest, ratio)
	return longest


## The hand-made disc after its first pass: empty corners and round ends. Lifted by
## a round end or a long side, it rises and lies flat again like a full sheet.
func _round_disc_lifts_like_a_strip() -> void:
	# The disc as pressed by hand, before any pass: its grid corner is empty and
	# 14 mm from the dough, inside the grab reach. A press there still misses.
	var disc := SagGrid.new(SheetModel.create_hand_made(16, 12, CELL, 0.008, 1.0))
	for node in [disc.index(0, 0), disc.index(disc.rows - 1, disc.columns - 1)]:
		var empty := disc.position[node]
		expect(
			disc.nearest_edge(Vector2(empty.x, empty.z), SagGrid.GRAB_REACH) == -1,
			"unrolled disc: a press on an empty corner misses the sheet"
		)
	# A full sheet keeps the whole reach: a press on the bench off its corner,
	# within the reach, still takes it.
	var full := SagGrid.new(_sheet())
	var off_corner := full.position[full.index(0, 0)]
	expect(
		(
			full.nearest_edge(
				Vector2(off_corner.x - 0.008, off_corner.z - 0.008), SagGrid.GRAB_REACH
			)
			!= -1
		),
		"full sheet: a press beside its corner takes the sheet"
	)
	for edge in [SagGrid.Edge.FIRST_ROW, SagGrid.Edge.LAST_COLUMN]:
		var sheet := SheetModel.create_hand_made(16, 12, CELL, 0.008, 1.0)
		sheet.roll(RollerModel.GAPS[0])
		var grid := SagGrid.new(sheet)
		var label := "round disc edge %d" % edge
		# The corner of the grid is empty: a press there misses the sheet, while a
		# press on the tip of the round end takes that end.
		var corner := grid.position[grid.index(0, 0)]
		var tip := grid.position[grid.index(0, grid.columns / 2)]
		expect(
			grid.nearest_edge(Vector2(corner.x, corner.z), SagGrid.GRAB_REACH) == -1,
			"%s: a press on an empty corner misses the sheet" % label
		)
		expect(
			grid.nearest_edge(Vector2(tip.x, tip.z), SagGrid.GRAB_REACH) == SagGrid.Edge.FIRST_ROW,
			"%s: a press on the round end takes it" % label
		)
		# Where the outline curves away from the grid border, a press on the visible
		# edge of the dough still takes the sheet.
		var row := grid.rows / 5
		var column := 0
		while grid.thickness_at(grid.index(row, column)) <= 0.0:
			column += 1
		var curve := grid.position[grid.index(row, column)]
		expect(
			column > 0 and grid.nearest_edge(Vector2(curve.x, curve.z), SagGrid.GRAB_REACH) != -1,
			"%s: a press on the curved outline takes the sheet" % label
		)
		grid.lift_edge(grid.max_lift(), RAMP_FRAMES + HOLD_FRAMES, STEP, edge)
		expect(_finite(grid), "%s: every node stays finite" % label)
		expect(_max_stretch(grid) < 1.02, "%s: lifting stretches under 2%%" % label)
		grid.release()
		for frame in RELEASE_FRAMES:
			grid.step(STEP)
		expect(_highest(grid) < 0.0005, "%s: released disc lies flat" % label)


## Empty cells hold no dough. Where they lie under the chain's middle line, the
## chain node takes its mass and stiffness from the dough on its grid line, not
## from the empty cells, which once gave it zero mass and turned the sheet to NaN.
func _hole_under_the_chain_has_no_mass() -> void:
	var sheet := _sheet()
	for row in [10, 11]:
		for column in range(6, 10):
			sheet.clear_cell(sheet.index(row, column))
	var grid := SagGrid.new(sheet)
	grid.lift_edge(LIFT, RAMP_FRAMES + HOLD_FRAMES, STEP)
	expect(_finite(grid), "a hole under the middle line keeps every node finite")
	expect(_max_stretch(grid) < 1.02, "a sheet with a hole lifts like a strip")


## An empty cell under a chain node beside dough has a positive corner height, but
## its moisture is not dough's. The node reads the moisture of its grid line.
func _empty_cell_moisture_does_not_set_stiffness() -> void:
	var sheet := _sheet()
	var grid := SagGrid.new(sheet)
	var k := grid.chain_count() / 2
	var cell := grid._cell_at(grid._middle_node(k))
	sheet.clear_cell(cell)
	expect(grid.thickness_at(grid._middle_node(k)) > 0.0, "fixture: dough beside the hole")
	sheet.moisture[cell] = 0.1
	grid.refresh_from_sheet()
	var dry_hole := grid._bend_compliance[k]
	sheet.moisture[cell] = 1.0
	grid.refresh_from_sheet()
	expect(
		is_equal_approx(grid._bend_compliance[k], dry_hole),
		"an empty cell's moisture does not change the node's stiffness"
	)


## Cells smaller than the node spacing: some cells lie between grid nodes. A strip
## of dough one cell wide that no node lands on is still dough, so the lines across
## it and the line beside it have mass.
func _dough_between_nodes_has_mass() -> void:
	var sheet := SheetModel.create(20, 20, 0.002, THICKNESS, 1.0)
	var grid := SagGrid.new(sheet)
	# Find a cell column that no grid column lands on.
	var landed := PackedInt32Array()
	for column in grid.columns:
		landed.append(grid._cell_at(grid.index(0, column)) % sheet.width_cells)
	var between := -1
	for column in sheet.width_cells:
		if not landed.has(column):
			between = column
			break
	expect(between >= 0, "fixture: a cell column lies between grid nodes")
	for i in sheet.present.size():
		if i % sheet.width_cells != between:
			sheet.clear_cell(i)
	grid.hold_edge(SagGrid.Edge.FIRST_ROW)
	var lines := grid._lines_dough()
	var all_lines := true
	for dough in lines:
		if not is_equal_approx(dough.x, 1.0 / sheet.width_cells):
			all_lines = false
	expect(all_lines, "each row line counts the dough between its nodes")
	expect(is_equal_approx(lines[0].y, THICKNESS), "a row line reads that dough's thickness")
	grid.hold_edge(SagGrid.Edge.FIRST_COLUMN)
	lines = grid._lines_dough()
	var with_dough := 0
	for dough in lines:
		if dough.x > 0.0:
			with_dough += 1
	expect(with_dough > 0, "a column line next to the strip counts its dough")


func _finite(grid: SagGrid) -> bool:
	for point in grid.position:
		if not point.is_finite():
			return false
	return true


## A long thin sheet, as at setting 8 (0.6 mm): 0.6 m.
func _long_sheet() -> SheetModel:
	var sheet := _sheet()
	sheet.roll(0.0006)
	return sheet


## Feed `grid` from `from` to `upto` meters, a crank at half speed, and call
## `on_frame` after each step.
func _feed_on(
	grid: SagGrid, from: float, upto: float, on_frame: Callable = func() -> void: pass
) -> void:
	var path := PackedVector2Array(ENTRY_PATH)
	var fed := from
	while fed < upto:
		fed = minf(upto, fed + FEED_PER_FRAME)
		grid.feed(path, fed)
		grid.step(STEP)
		on_frame.call()


## Feed the whole sheet through, and fold `folds` times, as the hand would: each
## time 9 cm more is laid since the last fold. Two folds leave the last layer going
## to the front, so the rest is not stopped at the machine end.
func _lay_in_zigzag(grid: SagGrid, folds: int) -> void:
	var path := PackedVector2Array(ENTRY_PATH)
	var upto := grid.sheet.length() - 0.01
	var fed := 0.0
	while fed < upto:
		fed = minf(upto, fed + FEED_PER_FRAME)
		grid.feed(path, fed)
		grid.step(STEP)
		var laid := grid.laid
		if laid == null or laid.folds.size() >= folds:
			continue
		var last := laid.folds[-1] if not laid.folds.is_empty() else 0.0
		if laid.tip - last >= 0.09:
			laid.fold_at_tip()


## Bottom-face position (Z, Y) of every middle-line node with arc at or below `arc`.
func _laid_nodes(grid: SagGrid, arc: float) -> PackedVector2Array:
	var nodes := PackedVector2Array()
	var middle := grid.columns / 2
	for row in grid.rows:
		if grid._arc[row] > arc:
			break
		var p := grid.position[grid.index(row, middle)]
		nodes.append(Vector2(p.z, p.y))
	return nodes


func _same_nodes(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var most := 0.0
	for k in mini(a.size(), b.size()):
		most = maxf(most, a[k].distance_to(b[k]))
	return most if a.size() <= b.size() else INF


## A sheet long enough to reach the front edge of the bench in the preview while it
## is laid: 1.8 m at 0.6 mm. The part that hangs from the gap to the tip is about
## as long as the laid part, and the edge is 0.74 m in front of row 0.
func _longer_sheet() -> SheetModel:
	var sheet := SheetModel.create(16, 72, CELL, THICKNESS, 1.0)
	sheet.roll(0.0006)
	return sheet


## With no fold, a long sheet is laid from row 0 toward the front. At the front edge
## of the bench in the preview it goes over in a loop that hangs down, while the
## pass is still running, so the player sees it in time to fold. It does not
## crumple. Row 0 stays where it first touched the bench.
func _long_sheet_lays_to_the_front_and_over_the_edge() -> void:
	var sheet := _longer_sheet()
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = BENCH_FRONT_Z
	var state := {
		"row0": Vector2.INF,
		"moved": 0.0,
		"stretch": 1.0,
		"over_at": INF,
		"below": 0.0,
		"past": 0.0,
		"finite": true,
	}
	var fed := {"value": 0.0}
	var watch := func() -> void:
		fed["value"] += FEED_PER_FRAME
		if grid.laid == null:
			return
		var p := grid.position[grid.index(0, grid.columns / 2)]
		if not state["row0"].is_finite():
			state["row0"] = Vector2(p.z, p.y)
		state["moved"] = maxf(state["moved"], Vector2(p.z, p.y).distance_to(state["row0"]))
		state["stretch"] = maxf(state["stretch"], _max_stretch(grid))
		state["finite"] = state["finite"] and _finite(grid)
		if not grid.feeding or not grid.laid.overhangs():
			return
		state["over_at"] = minf(state["over_at"], fed["value"])
		for q in _laid_nodes(grid, grid.laid.tip):
			state["below"] = minf(state["below"], q.y)
			state["past"] = minf(state["past"], q.x - grid.bench_front_z)
	_feed_on(grid, 0.0, sheet.length() - 0.01, watch)
	print(
		(
			"long sheet: length=%.3f tip=%.3f row0 moved=%.5f stretch=%.3f over at fed=%.3f"
			% [
				sheet.length(),
				grid.laid.tip if grid.laid else -1.0,
				state["moved"],
				state["stretch"],
				state["over_at"],
			]
		)
	)
	expect(grid.laid != null, "a long sheet is laid on the bench")
	if grid.laid == null:
		return
	expect(grid.laid.direction() < 0.0, "with no fold the sheet is laid toward the front")
	expect(state["row0"].y < 0.001, "row 0 lies on the bench (%s)" % state["row0"])
	expect(state["moved"] < 1e-5, "row 0 stays where it landed (%.6f m)" % state["moved"])
	expect(state["stretch"] < 1.05, "laying stretches under 5%% (%.3f)" % state["stretch"])
	expect(
		state["over_at"] < sheet.length() - 0.1,
		"during the pass the sheet hangs over the front edge (from fed %.3f m)" % state["over_at"]
	)
	expect(
		state["below"] < -0.02, "the overhang hangs below the bench top (%.4f m)" % state["below"]
	)
	expect(
		state["past"] > -0.012,
		"the overhang stays at the edge, not out in the air (%.4f m)" % state["past"]
	)
	expect(state["finite"], "every node stays finite while laid")


## The hand that holds the hanging part up is not drawn, so a node that rests on its
## support line is in the air, not on the bench. The laid stack is a few
## millimeters, so a free node 1 cm up is above every real floor.
func _hand_support_is_air() -> void:
	var sheet := _long_sheet()
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = BENCH_FRONT_Z
	var state := {"high": 0, "opaque": 0}
	var watch := func() -> void:
		if grid.laid == null:
			return
		for row in grid.rows:
			var k := row
			if k < grid._free_first or grid.chain_height(k) <= 0.01:
				continue
			state["high"] += 1
			if grid.air[grid.index(row, grid.columns / 2)] == 0:
				state["opaque"] += 1
	_feed_on(grid, 0.0, sheet.length() - 0.01, watch)
	expect(state["high"] > 0, "while laid, part of the sheet hangs above the bench")
	expect(
		state["opaque"] == 0,
		(
			"a node on the hand support is in the air (%d of %d drawn on the bench)"
			% [state["opaque"], state["high"]]
		)
	)


## At the end of a pass the rollers let go. The laid part stays as it is, and the
## part that still hangs falls onto the bench or the stack by the solve, as a
## sheet that is let go does: no node is put down in one step, and no fold is made
## that the player did not make.
func _release_lets_the_rest_settle() -> void:
	for folded in [false, true]:
		var label := "folded" if folded else "straight"
		var sheet := _long_sheet()
		var grid := SagGrid.new(sheet)
		grid.bench_front_z = BENCH_FRONT_Z
		_lay_in_zigzag(grid, 2 if folded else 0)
		var layers := grid.laid.layers() if grid.laid != null else 0
		var laid := _laid_nodes(grid, grid.laid.tip if grid.laid != null else 0.0)
		var before := grid.position.duplicate()
		grid.release()
		var jump := 0.0
		for i in before.size():
			jump = maxf(jump, before[i].distance_to(grid.position[i]))
		var worst := 0.0
		for frame in RELEASE_FRAMES:
			var previous := grid.position.duplicate()
			grid.step(STEP)
			for i in previous.size():
				worst = maxf(worst, previous[i].distance_to(grid.position[i]))
		print("release %s: jump=%.4f worst step=%.4f" % [label, jump, worst])
		expect(jump < 0.001, "%s: release puts no node down at once (%.4f m)" % [label, jump])
		# No node moves faster in a frame than one that falls from the roller gap.
		var fall := sqrt(2.0 * 9.81 * ENTRY_PATH[0].y) * STEP
		expect(worst < fall, "%s: the rest settles with no jump (%.4f m)" % [label, worst])
		expect(
			grid.laid != null and grid.laid.layers() == layers,
			"%s: release makes no fold (%d layers)" % [label, layers]
		)
		if grid.laid == null:
			continue
		expect(
			_same_nodes(laid, _laid_nodes(grid, grid.laid.tip)) < 1e-6,
			"%s: the laid part stays as it is" % label
		)
		var lowest := INF
		for p in grid.position:
			lowest = minf(lowest, p.y)
		expect(lowest > -0.001, "%s: the rest lies on the bench (%.4f m)" % [label, lowest])


## A long sheet with no fold hangs over the front edge of the bench in a loop when
## the pass ends. The rest that the hand lays down makes that loop longer, so the
## loop moves too, but over the frames of the rest, not at once.
func _release_over_the_edge_has_no_jump() -> void:
	var sheet := _longer_sheet()
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = BENCH_FRONT_Z
	_lay_in_zigzag(grid, 0)
	expect(
		grid.laid != null and grid.laid.overhangs(), "setup: the sheet hangs over the front edge"
	)
	if grid.laid == null:
		return
	grid.release()
	var worst := 0.0
	var finite := true
	for frame in RELEASE_FRAMES:
		var previous := grid.position.duplicate()
		grid.step(STEP)
		finite = finite and _finite(grid)
		for i in previous.size():
			worst = maxf(worst, previous[i].distance_to(grid.position[i]))
	print("release over the edge: worst step=%.4f" % worst)
	var fall := sqrt(2.0 * 9.81 * ENTRY_PATH[0].y) * STEP
	expect(worst < fall, "the loop over the edge moves with no jump (%.4f m)" % worst)
	expect(finite, "every node stays finite while the rest is laid down")
	expect(grid.laid.overhangs(), "the sheet still hangs over the front edge")


## A fold at the tip reverses the lay direction. Cranking again lays the next part
## on top of the last layer, toward the machine. The layers already laid do not
## move during the pass or while the player drags the hanging part.
func _fold_lays_the_next_part_on_top() -> void:
	var sheet := _long_sheet()
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = BENCH_FRONT_Z
	var fed := 0.0
	var path := PackedVector2Array(ENTRY_PATH)
	while grid.laid == null or grid.laid.tip < 0.2:
		fed += FEED_PER_FRAME
		grid.feed(path, fed)
		grid.step(STEP)
		if fed > sheet.length():
			break
	expect(grid.laid != null and grid.laid.tip >= 0.2, "setup: 20 cm is laid")
	if grid.laid == null:
		return
	var first := _laid_nodes(grid, grid.laid.tip)
	var fold_z := first[-1].x
	# The player presses the hanging part and drags it back toward the machine.
	for frame in 30:
		grid.drag_point = Vector2(-0.05 + frame * 0.002, 0.06)
		grid.feed(path, fed)
		grid.step(STEP)
	var hanging := grid.hanging_nodes()
	var on_curve := hanging.size() > 0
	for i in hanging:
		var p := grid.position[i]
		on_curve = on_curve and p.y > 0.0
	expect(on_curve, "the dragged part follows the pointer above the bench")
	# A pointer far past the reach of the hanging part pulls it taut, no longer.
	grid.drag_point = Vector2(-0.6, 0.3)
	grid.feed(path, fed)
	grid.step(STEP)
	expect(
		_max_stretch(grid) < 1.02,
		"a far drag does not stretch the sheet (%.3f)" % _max_stretch(grid)
	)
	# Low over the bench and the stack, the curve may run under them; lifted onto
	# them, it still does not stretch.
	for hand in [Vector2(-0.1, 0.0), Vector2(0.02, 0.0), Vector2(-0.3, 0.01)]:
		grid.drag_point = hand
		grid.feed(path, fed)
		grid.step(STEP)
		var low := _max_stretch(grid)
		expect(low < 1.02, "a drag low at %s does not stretch the sheet (%.3f)" % [hand, low])
	grid.drag_point = Vector2.INF
	expect(
		_same_nodes(first, _laid_nodes(grid, grid.laid.tip)) < 1e-6,
		"dragging the hanging part does not move the laid layer"
	)
	var tip := grid.laid.tip
	expect(grid.laid.fold_at_tip(), "a fold is made at the tip")
	expect(
		grid.laid.layers() == 2 and is_equal_approx(grid.laid.folds[0], tip),
		"the fold is at the tip (%d layers)" % grid.laid.layers()
	)
	expect(grid.laid.direction() > 0.0, "after the fold the sheet is laid toward the machine")
	var moved := {"most": 0.0}
	var watch := func() -> void:
		moved["most"] = maxf(moved["most"], _same_nodes(first, _laid_nodes(grid, tip)))
	_feed_on(grid, fed, fed + 0.15, watch)
	print("fold: tip before=%.3f after=%.3f moved=%.6f" % [tip, grid.laid.tip, moved["most"]])
	expect(grid.laid.tip > tip + 0.03, "cranking again lays more of the sheet")
	expect(moved["most"] < 1e-6, "the first layer does not move during the pass")
	var second := PackedVector2Array()
	var middle := grid.columns / 2
	for row in grid.rows:
		if grid._arc[row] > tip + 0.005 and grid._arc[row] <= grid.laid.tip:
			var p := grid.position[grid.index(row, middle)]
			second.append(Vector2(p.z, p.y))
	var on_top := second.size() > 2
	var backward := second.size() > 2
	for k in second.size():
		on_top = on_top and second[k].y > first[0].y + 0.0006
		if k > 0:
			backward = backward and second[k].x > second[k - 1].x
	expect(on_top, "the next part lies on top of the first layer")
	expect(backward and second[0].x > fold_z - 0.006, "the next part runs back from the fold")
	var row0 := grid.position[grid.index(0, middle)]
	expect(
		Vector2(row0.z, row0.y).distance_to(first[0]) < 1e-6 and row0.y < 0.001,
		"the first-out end stays at the bottom"
	)


## Laying and folding are presentation: the dough state and volume do not change.
## A pass that ends with a fold keeps its stack. A straight sheet is taken by the
## edge lift where it lies, with no jump.
func _laying_keeps_the_sheet_state() -> void:
	for folded in [false, true]:
		var sheet := _long_sheet()
		sheet.moisture.fill(0.6)
		var thickness := sheet.thickness.duplicate()
		var moisture := sheet.moisture.duplicate()
		var volume := sheet.volume()
		var grid := SagGrid.new(sheet)
		grid.bench_front_z = BENCH_FRONT_Z
		_lay_in_zigzag(grid, 2 if folded else 0)
		grid.release()
		for frame in RELEASE_FRAMES:
			grid.step(STEP)
		var label := "folded" if folded else "straight"
		expect(sheet.thickness == thickness, "%s: laying keeps the thickness" % label)
		expect(sheet.moisture == moisture, "%s: laying keeps the moisture" % label)
		# is_equal_approx() takes 1e-5 as its least tolerance, more than the volume.
		var change := absf(sheet.volume() - volume) / volume
		expect(change < 1e-6, "%s: laying keeps the volume (%.7f)" % [label, change])
		var highest := 0.0
		for row in grid.rows:
			highest = maxf(highest, grid.position[grid.index(row, grid.columns / 2)].y)
		expect(highest < 0.008, "%s: the sheet lies on the bench (%.4f m)" % [label, highest])
		var row0 := grid.position[grid.index(0, grid.columns / 2)]
		var edge := grid.nearest_edge(Vector2(row0.x, row0.z), SagGrid.GRAB_REACH)
		if folded:
			expect(grid.laid != null, "folded: the stack stays after the pass")
			expect(not grid.can_hold_edge, "folded: the edge lift leaves a stack alone")
			continue
		expect(grid.can_hold_edge, "straight: the edge lift takes a straight laid sheet")
		expect(edge == SagGrid.Edge.FIRST_ROW, "straight: a press on row 0 takes that edge")
		var before := grid.position.duplicate()
		grid.hold_edge(SagGrid.Edge.FIRST_ROW)
		grid.step(STEP)
		var jump := 0.0
		for i in before.size():
			jump = maxf(jump, before[i].distance_to(grid.position[i]))
		expect(jump < 0.005, "straight: taking the edge moves no node far (%.4f m)" % jump)
		grid.lift_edge(grid.max_lift(), RAMP_FRAMES + HOLD_FRAMES, STEP)
		expect(_max_stretch(grid) < 1.02, "straight: the laid sheet lifts like a strip")


## A fold of a stack is laid, not bent by the solve: brittle dough does not break
## at a fold or under the laid layers. Moisture is below
## SheetModel.BRITTLE_MOISTURE, so a bend the solve made there would break it. The
## part that hangs may break, as before.
func _laid_folds_do_not_break_brittle_dough() -> void:
	var sheet := _long_sheet()
	sheet.moisture.fill(SheetModel.BRITTLE_MOISTURE - 0.05)
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = BENCH_FRONT_Z
	var path := PackedVector2Array(ENTRY_PATH)
	var fed := 0.0
	var laid_breaks := 0
	while fed < sheet.length() - 0.01:
		fed = minf(sheet.length() - 0.01, fed + FEED_PER_FRAME)
		grid.feed(path, fed)
		var before := sheet.broken.duplicate()
		grid.step(STEP)
		var laid := grid.laid
		if laid == null:
			continue
		for k in grid.chain_count():
			if not grid._is_laid(k):
				break
			var cell := grid._cell_at(grid._middle_node(k))
			if sheet.broken[cell] == 1 and before[cell] == 0:
				laid_breaks += 1
		var last := laid.folds[-1] if not laid.folds.is_empty() else 0.0
		if laid.folds.size() < 2 and laid.tip - last >= 0.09:
			laid.fold_at_tip()
	expect(grid.laid.layers() == 3, "setup: three layers (%d)" % grid.laid.layers())
	expect(laid_breaks == 0, "brittle dough does not break where it is laid (%d)" % laid_breaks)


## A new pass starts from row 0 at the gap and forgets the stack of the last one.
func _new_pass_forgets_the_stack() -> void:
	var sheet := _long_sheet()
	var grid := SagGrid.new(sheet)
	grid.bench_front_z = BENCH_FRONT_Z
	_feed_on(grid, 0.0, 0.35)
	grid.laid.fold_at_tip()
	_feed_on(grid, 0.35, sheet.length() - 0.01)
	grid.release()
	expect(grid.laid != null and grid.laid.layers() >= 2, "setup: a folded stack")
	grid.feed(PackedVector2Array(ENTRY_PATH), 0.0)
	var row0 := grid.position[grid.index(0, grid.columns / 2)]
	expect(grid.laid == null, "a new pass forgets the stack")
	expect(
		Vector2(row0.z, row0.y).distance_to(ENTRY_PATH[0]) < 1e-4,
		"row 0 goes in first, at the gap (%s)" % row0
	)
