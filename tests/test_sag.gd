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
	var back_step := 0.0
	for row in grid.rows:
		var p := grid.position[grid.index(row, middle)]
		lowest = minf(lowest, p.y)
		if row > 0:
			back_step = maxf(back_step, grid.position[grid.index(row - 1, middle)].z - p.z)
	expect(lowest >= 0.0, "no node goes below the bench (%.5f)" % lowest)
	expect(
		back_step < 1e-5,
		"going from row 0 to the gap, the sheet never doubles back (%.6f)" % back_step
	)
	var lead := grid.position[grid.index(0, middle)]
	expect(lead.z < -0.02 and lead.y < 0.001, "row 0 lies on the bench in front (%s)" % lead)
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


## The pair experiment 1 compares, hanging from the gap: the sheet at the
## white-pattern stage is stiffer, so it curves onto the bench over a wider bend
## and first touches the bench further in front of the gap.
func _drying_sheet_hangs_stiffer() -> void:
	var landing := []
	for seconds in [0.0, WHITE_PATTERN_SECONDS]:
		var sheet := _sheet()
		sheet.roll(0.0015)
		sheet.dry(seconds, false)
		var grid: SagGrid = _feed(sheet, 0.15, 60)[0]
		landing.append(_landing_distance(grid))
	print("landing fresh=%.4f drying=%.4f" % [landing[0], landing[1]])
	expect(
		landing[1] - landing[0] >= 0.005,
		(
			"a sheet at the white-pattern stage lands further out (%.4f vs %.4f)"
			% [landing[1], landing[0]]
		)
	)


## Distance in front of the gap where the hanging part first rests on the bench.
func _landing_distance(grid: SagGrid) -> float:
	var middle := grid.columns / 2
	for row in range(grid.rows - 1, -1, -1):
		var p := grid.position[grid.index(row, middle)]
		if p.y <= 0.0005 and p.z < ENTRY_PATH[0].x - 1e-4:
			return ENTRY_PATH[0].x - p.z
	return INF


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
