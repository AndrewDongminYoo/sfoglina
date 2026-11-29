extends "res://tests/harness.gd"

## SheetModel rules: rolling keeps volume, drying only lowers moisture, the cover
## slows drying, and a fold bonds wet layers but leaves dry layers laminated.

const CELL := 0.01
const START_THICKNESS := 0.004
const EPSILON := 1e-5


func run(_tree: SceneTree) -> void:
	expect(
		SheetModel.WHITE_PATTERN_MOISTURE > SheetModel.BOND_MOISTURE,
		"the white pattern shows before folds stop bonding"
	)
	_edges_crack_before_center_stops_bonding()
	_edges_crack_after_about_ten_minutes()
	_roll_keeps_volume()
	_roll_uneven_sheet_keeps_volume()
	_roll_never_leaves_cells_above_gap()
	_repeated_roll_is_a_no_op()
	_progressive_roll_matches_full_pass()
	_progressive_roll_of_a_kneaded_sheet()
	_partial_roll_leaves_the_rest()
	expect(
		SheetModel.BRITTLE_MOISTURE < SheetModel.BOND_MOISTURE,
		"dough breaks only after folds have stopped bonding"
	)
	_fold_breaks_only_brittle_dough()
	_roll_breaks_only_brittle_dough()
	_bend_breaks_only_brittle_dough_bent_hard()
	_broken_cells_survive_roll_and_fold()
	_resample_keeps_a_narrow_break()
	_partial_roll_does_not_spread_damage()
	_partial_damage_can_break_further()
	_damage_with_volume_correction()
	_fold_maps_existing_damage()
	_damage_over_empty_cells_is_dropped()
	_roll_sets_gap_thickness_and_length()
	_roll_wider_than_sheet_changes_nothing()
	_dry_only_lowers_moisture()
	_cover_slows_drying()
	_edges_dry_faster()
	_wet_fold_bonds()
	_dry_fold_laminates()
	_uneven_fold_keeps_single_layer_rows()
	_reverse_rows_turns_the_sheet_around()
	_laminated_survives_rolling()
	_kneading_follows_pressed_thickness()
	_hand_made_sheet_kneads_in_one_or_two_folds()
	_ladder_without_folds_leaves_traces()
	_kneading_follows_fold_and_reverse()
	_springback_shortens_a_kneaded_sheet()
	_hand_made_sheet_is_a_round_disc()
	_empty_cells_have_no_dough()
	_outline_cells_dry_faster()
	_first_pass_keeps_the_ends_round()
	_letter_fold_squares_the_ends()
	_letter_fold_merges_three_layers()
	_turn_rotates_every_cell()
	_turn_refuses_a_sheet_wider_than_the_rollers()
	_turn_and_passes_widen_the_sheet()
	_shaping_keeps_volume()


## A hand-made lump as the scenes use it: 8 mm, 16 x 12 cells of 5 mm.
func _hand_made() -> SheetModel:
	return SheetModel.create_hand_made(16, 12, 0.005, 0.008, 1.0)


## Kneading means and minimums count only cells with dough: an empty cell is never
## pressed, so its value never changes and has no meaning.
func _mean_kneading(sheet: SheetModel) -> float:
	var total := 0.0
	var count := 0
	for i in sheet.kneading.size():
		if sheet.present[i] == 1:
			total += sheet.kneading[i]
			count += 1
	return total / count


func _least_kneading(sheet: SheetModel) -> float:
	var result := INF
	for i in sheet.kneading.size():
		if sheet.present[i] == 1:
			result = minf(result, sheet.kneading[i])
	return result


## A pass kneads each cell in proportion to the thickness it presses out. A folded
## sheet is twice as thick, so a fold pass kneads far more than a ladder pass.
func _kneading_follows_pressed_thickness() -> void:
	var sheet := SheetModel.create(4, 4, 0.005, 0.008, 1.0, SheetModel.HAND_KNEADED)
	sheet.roll(RollerModel.GAPS[0])
	var expected := SheetModel.HAND_KNEADED + SheetModel.KNEAD_PER_METER * (0.008 - 0.0048)
	expect(
		_all_equal(sheet.kneading, expected),
		"the first pass kneads by the 3.2 mm it presses out (%.3f)" % _mean_kneading(sheet)
	)
	var folded := SheetModel.create(4, 4, 0.005, 0.008, 1.0)
	folded.roll(RollerModel.GAPS[0])
	var ladder := SheetModel.create(4, 4, 0.005, 0.008, 1.0)
	ladder.roll(RollerModel.GAPS[0])
	var start := _mean_kneading(folded)
	folded.fold(folded.length_cells / 2)
	folded.roll(RollerModel.GAPS[0])
	ladder.roll(RollerModel.GAPS[2])
	var fold_gain := _mean_kneading(folded) - start
	var ladder_gain := _mean_kneading(ladder) - start
	print("kneading gain: fold pass %.3f, ladder pass %.3f" % [fold_gain, ladder_gain])
	expect(
		fold_gain > ladder_gain * 2.0,
		"a fold pass kneads far more than a ladder pass (%.3f vs %.3f)" % [fold_gain, ladder_gain]
	)


## The usual start: one pass at the widest setting, then fold passes there. One or
## two fold passes knead every cell fully, flour pockets included.
func _hand_made_sheet_kneads_in_one_or_two_folds() -> void:
	var sheet := _hand_made()
	expect(_least_kneading(sheet) < SheetModel.HAND_KNEADED, "a hand-made lump has flour pockets")
	sheet.roll(RollerModel.GAPS[0])
	var after_first := _least_kneading(sheet)
	var means := [_mean_kneading(sheet)]
	for fold_pass in 2:
		sheet.fold(sheet.length_cells / 2)
		sheet.reverse_rows()
		sheet.roll(RollerModel.GAPS[0])
		means.append(_mean_kneading(sheet))
	print(
		(
			"kneading: first pass mean %.3f least %.3f, one fold %.3f, two folds %.3f least %.3f"
			% [means[0], after_first, means[1], means[2], _least_kneading(sheet)]
		)
	)
	expect(after_first < 1.0, "one pass alone does not finish the kneading")
	expect(means[1] > 0.97, "one fold pass kneads nearly every cell (%.3f)" % means[1])
	expect(
		_least_kneading(sheet) == 1.0,
		"two fold passes knead every cell, pockets included (%.3f)" % _least_kneading(sheet)
	)


## Rolling thinner two settings at a time, with no fold, kneads less and leaves the
## flour pockets as faint traces.
func _ladder_without_folds_leaves_traces() -> void:
	var sheet := _hand_made()
	for setting in [0, 2, 4, 6]:
		sheet.roll(RollerModel.GAPS[setting])
	print(
		(
			"kneading after the ladder 0-2-4-6: mean %.3f least %.3f"
			% [_mean_kneading(sheet), _least_kneading(sheet)]
		)
	)
	expect(_least_kneading(sheet) < 1.0, "the ladder without folds leaves traces")
	expect(_mean_kneading(sheet) > SheetModel.HAND_KNEADED, "the ladder still kneads")


## Kneading moves with its cell: a fold takes the thickness-weighted mean of the two
## layers, and turning the sheet around reverses the rows.
func _kneading_follows_fold_and_reverse() -> void:
	var sheet := SheetModel.create(1, 4, CELL, START_THICKNESS, 1.0)
	sheet.kneading = PackedFloat32Array([0.1, 0.2, 0.3, 0.4])
	sheet.thickness[3] = START_THICKNESS * 2.0
	sheet.reverse_rows()
	expect(
		sheet.kneading == PackedFloat32Array([0.4, 0.3, 0.2, 0.1]),
		"reversing the rows moves kneading"
	)
	sheet.reverse_rows()
	sheet.fold(2)
	# Row 0 joins source rows 0 and 3 (twice as thick), row 1 joins rows 1 and 2.
	expect(
		_close(sheet.kneading[0], (0.1 + 0.4 * 2.0) / 3.0), "a fold weighs kneading by thickness"
	)
	expect(_close(sheet.kneading[1], 0.25), "layers of the same thickness average evenly")


## A fully kneaded sheet comes out 2% thicker than the gap and that much shorter,
## with its volume kept; an unkneaded sheet does not spring back. Neither is pressed
## again by a second pass at the same setting.
func _springback_shortens_a_kneaded_sheet() -> void:
	var kneaded := SheetModel.create(8, 10, CELL, START_THICKNESS, 1.0, 1.0)
	var plain := _fresh()
	var volume := kneaded.volume()
	kneaded.roll(0.002)
	plain.roll(0.002)
	expect(_close(kneaded.volume(), volume), "springback keeps the volume")
	expect(
		_all_equal(kneaded.thickness, 0.002 * 1.02),
		"a kneaded sheet comes out 2% thicker than the gap"
	)
	expect(
		_close(kneaded.length() * 1.02, plain.length()),
		"and shorter by the same share (%.4f vs %.4f)" % [kneaded.length(), plain.length()]
	)
	expect(_all_equal(plain.thickness, 0.002), "an unkneaded sheet does not spring back")
	expect(not kneaded.thicker_than(0.002), "a sprung-back sheet needs no second pass")
	expect(not kneaded.roll(0.002), "a second pass at the same setting changes nothing")


func _fresh(rows: int = 10) -> SheetModel:
	return SheetModel.create(8, rows, CELL, START_THICKNESS, 1.0)


## Relative comparison: sheet values are millimeters and cubic centimeters, so an
## absolute tolerance would accept large errors.
func _close(a: float, b: float) -> bool:
	return absf(a - b) <= maxf(1e-12, EPSILON * maxf(absf(a), absf(b)))


func _all_equal(values: PackedFloat32Array, expected: float) -> bool:
	for value in values:
		if not _close(value, expected):
			return false
	return true


func _roll_keeps_volume() -> void:
	var sheet := _fresh(7)
	var before := sheet.volume()
	for gap in [0.003, 0.0021, 0.0013, 0.0009]:
		sheet.roll(gap)
		expect(_close(sheet.volume(), before), "roll to %s keeps volume" % gap)


## Rows of one and two layers get different lengths, so the row count is rounded and
## the resample has to correct thickness.
## A partly folded sheet: rows of one and two layers.
func _partly_folded() -> SheetModel:
	var sheet := _fresh(11)
	sheet.fold(4)
	return sheet


func _thickest(sheet: SheetModel) -> float:
	var result := 0.0
	for value in sheet.thickness:
		result = maxf(result, value)
	return result


## Regression: the resample once scaled thickness to fix the volume, so cells came
## out slightly above the gap and were rolled again on every later feed.
func _roll_never_leaves_cells_above_gap() -> void:
	var sheet := _partly_folded()
	var before := sheet.volume()
	sheet.roll(0.0045)
	expect(_thickest(sheet) <= 0.0045 * (1.0 + 1e-6), "no cell is above the gap after a pass")
	expect(_close(sheet.volume(), before), "the pass keeps volume")


func _repeated_roll_is_a_no_op() -> void:
	var sheet := _partly_folded()
	sheet.roll(0.0045)
	var thickness := sheet.thickness.duplicate()
	var rows := sheet.length_cells
	var cell_length := sheet.cell_length
	sheet.roll(0.0045)
	expect(
		(
			sheet.thickness == thickness
			and sheet.length_cells == rows
			and sheet.cell_length == cell_length
		),
		"a second pass at the same gap changes nothing"
	)


## The crank feeds the sheet a little at a time. Many short feeds must end where
## one full pass ends.
func _progressive_roll_matches_full_pass() -> void:
	var full := _partly_folded()
	full.roll(0.0035)
	var fed := _partly_folded()
	var front := 0.0
	while front < fed.length() + CELL:
		front += 0.003
		fed.roll(0.0035, front)
	expect(_close(fed.volume(), full.volume()), "short feeds keep the volume of one pass")
	expect(
		absf(fed.length() - full.length()) <= CELL,
		"short feeds end within one cell of one pass (%.4f vs %.4f)" % [fed.length(), full.length()]
	)
	expect(_thickest(fed) <= 0.0035 * (1.0 + 1e-6), "short feeds leave no cell above the gap")


## The crank feeds a pass a few millimeters at a time. With kneading and springback,
## a row rolled in one short feed must not be pressed again, or knead again, by the
## next one: short feeds must end like one full pass.
func _progressive_roll_of_a_kneaded_sheet() -> void:
	var full := SheetModel.create(8, 10, CELL, START_THICKNESS, 1.0, 0.5)
	full.roll(0.0035)
	var fed := SheetModel.create(8, 10, CELL, START_THICKNESS, 1.0, 0.5)
	var front := 0.0
	while front < fed.length() + CELL:
		front += 0.003
		fed.roll(0.0035, front)
	var full_mean := 0.0
	var fed_mean := 0.0
	for i in full.kneading.size():
		full_mean += full.kneading[i] / full.kneading.size()
	for i in fed.kneading.size():
		fed_mean += fed.kneading[i] / fed.kneading.size()
	expect(
		absf(fed_mean - full_mean) < 0.01,
		"short feeds knead like one pass (%.3f vs %.3f)" % [fed_mean, full_mean]
	)
	expect(_close(fed.volume(), full.volume()), "short feeds of a kneaded sheet keep the volume")
	expect(not fed.thicker_than(0.0035), "after short feeds nothing is left to press")


func _brittle(rows: int = 10) -> SheetModel:
	return SheetModel.create(8, rows, CELL, START_THICKNESS, SheetModel.BRITTLE_MOISTURE - 0.05)


## Moisture just above the brittle stage: folds do not bond, but nothing breaks.
func _stiff_but_whole(rows: int = 10) -> SheetModel:
	return SheetModel.create(8, rows, CELL, START_THICKNESS, SheetModel.BRITTLE_MOISTURE + 0.05)


func _fold_breaks_only_brittle_dough() -> void:
	var whole := _stiff_but_whole()
	whole.fold(5)
	expect(whole.broken.count(1) == 0, "a fold above the brittle stage breaks nothing")
	var brittle := _brittle()
	brittle.fold(5)
	var crease := brittle.length_cells - 1
	expect(brittle.broken[brittle.index(crease, 3)] == 1, "a brittle fold breaks along the crease")
	expect(brittle.broken[brittle.index(0, 3)] == 0, "a brittle fold leaves the far rows whole")


func _roll_breaks_only_brittle_dough() -> void:
	var whole := _stiff_but_whole()
	whole.roll(0.002)
	expect(whole.broken.count(1) == 0, "rolling above the brittle stage breaks nothing")
	var brittle := _brittle()
	brittle.roll(0.002, 0.02)
	expect(brittle.broken[brittle.index(0, 3)] == 1, "brittle dough crumbles where it went through")
	var last := brittle.index(brittle.length_cells - 1, 3)
	expect(brittle.broken[last] == 0, "brittle dough not yet fed is still whole")


func _bend_breaks_only_brittle_dough_bent_hard() -> void:
	var cells := PackedInt32Array([0, 1, 2])
	# The curvature at which 3 mm dough reaches the breaking strain.
	var limit := 2.0 * SheetModel.BREAK_STRAIN / START_THICKNESS
	var hard := limit * 2.0
	var whole := _stiff_but_whole()
	expect(not whole.bend(cells, hard), "a hard bend above the brittle stage breaks nothing")
	var brittle := _brittle()
	expect(not brittle.bend(cells, limit * 0.5), "a gentle bend breaks nothing")
	expect(brittle.bend(cells, hard), "a hard bend breaks brittle dough")
	expect(brittle.broken[1] == 1 and brittle.broken[5] == 0, "only the bent cells break")


func _broken_cells_survive_roll_and_fold() -> void:
	var sheet := _brittle()
	sheet.fold(5)
	var before := sheet.broken.count(1)
	sheet.moisture.fill(1.0)
	sheet.roll(0.002)
	expect(sheet.broken.count(1) >= before, "rolling does not heal a break")
	expect(sheet.broken.size() == sheet.thickness.size(), "the break grid follows the sheet grid")


func _partial_roll_leaves_the_rest() -> void:
	var sheet := _fresh()
	var before := sheet.volume()
	sheet.roll(0.002, 0.02)
	expect(_close(sheet.thickness[sheet.index(0, 4)], 0.002), "the fed front is at the gap")
	var last := sheet.index(sheet.length_cells - 1, 4)
	expect(
		_close(sheet.thickness[last], START_THICKNESS), "the part not yet fed keeps its thickness"
	)
	expect(_close(sheet.volume(), before), "a partial feed keeps volume")


func _roll_uneven_sheet_keeps_volume() -> void:
	var sheet := _fresh(11)
	sheet.fold(4)
	var before := sheet.volume()
	sheet.roll(0.0055)
	expect(_close(sheet.volume(), before), "rolling a partly folded sheet keeps volume")
	sheet.roll(0.003)
	expect(_close(sheet.volume(), before), "a second pass keeps volume")


func _roll_sets_gap_thickness_and_length() -> void:
	var sheet := _fresh()
	var before_length := sheet.length()
	sheet.roll(0.002)
	expect(_all_equal(sheet.thickness, 0.002), "every cell comes out at the gap")
	expect(_close(sheet.length(), before_length * 2.0), "length doubles when thickness halves")
	expect(sheet.length_cells == 20, "row count follows the new length")
	expect(sheet.moisture.size() == sheet.thickness.size(), "moisture grid matches thickness")


func _roll_wider_than_sheet_changes_nothing() -> void:
	var sheet := _fresh()
	sheet.roll(0.005)
	expect(sheet.length_cells == 10, "a wide gap keeps the row count")
	expect(_all_equal(sheet.thickness, START_THICKNESS), "a wide gap keeps thickness")


func _dry_only_lowers_moisture() -> void:
	var sheet := _fresh()
	var previous := sheet.moisture.duplicate()
	var lowered := true
	for step in 50:
		sheet.dry(120.0, false)
		for i in sheet.moisture.size():
			if sheet.moisture[i] > previous[i] or sheet.moisture[i] < 0.0:
				lowered = false
		previous = sheet.moisture.duplicate()
	expect(lowered, "moisture never rises and never goes below zero")
	expect(_all_equal(sheet.moisture, 0.0), "a long wait dries the sheet fully")


## The cracked edge is the warning to finish. It must appear while a fold in the
## center still bonds, or the player gets no warning before the fold fails.
func _edges_crack_before_center_stops_bonding() -> void:
	var sheet := _fresh()
	var edge := sheet.index(0, 4)
	var center := sheet.index(5, 4)
	var steps := 0
	while sheet.moisture[edge] >= SheetModel.CRACK_MOISTURE and steps < 10000:
		sheet.dry(1.0, false)
		steps += 1
	expect(sheet.moisture[edge] < SheetModel.CRACK_MOISTURE, "the edge reaches the crack stage")
	expect(
		sheet.moisture[center] >= SheetModel.BOND_MOISTURE,
		"the center still bonds when the edge starts to crack"
	)


## A yolk-only dough cracks at the edge after about 10 minutes in the open.
func _edges_crack_after_about_ten_minutes() -> void:
	var sheet := _fresh()
	var edge := sheet.index(0, 4)
	sheet.dry(540.0, false)
	expect(sheet.moisture[edge] >= SheetModel.CRACK_MOISTURE, "no crack after 9 minutes")
	sheet.dry(120.0, false)
	expect(sheet.moisture[edge] < SheetModel.CRACK_MOISTURE, "the edge cracks by 11 minutes")


func _cover_slows_drying() -> void:
	var open := _fresh()
	var covered := _fresh()
	open.dry(120.0, false)
	covered.dry(120.0, true)
	var center := open.index(5, 4)
	expect(covered.moisture[center] > open.moisture[center], "the cover keeps more moisture")


func _edges_dry_faster() -> void:
	var sheet := _fresh()
	sheet.dry(120.0, false)
	expect(
		sheet.moisture[sheet.index(0, 4)] < sheet.moisture[sheet.index(5, 4)],
		"an edge cell is drier than a center cell"
	)


func _wet_fold_bonds() -> void:
	var sheet := _fresh()
	var before := sheet.volume()
	sheet.fold(5)
	expect(sheet.length_cells == 5, "an even fold halves the rows")
	expect(_all_equal(sheet.thickness, START_THICKNESS * 2.0), "wet layers add thickness")
	expect(sheet.laminated.count(1) == 0, "wet layers bond")
	expect(_close(sheet.volume(), before), "fold keeps volume")


func _dry_fold_laminates() -> void:
	var sheet := SheetModel.create(8, 10, CELL, START_THICKNESS, SheetModel.BOND_MOISTURE - 0.1)
	var before := sheet.volume()
	sheet.fold(5)
	expect(sheet.laminated.count(1) == sheet.laminated.size(), "dry layers stay laminated")
	expect(_all_equal(sheet.thickness, START_THICKNESS * 2.0), "dry layers still stack")
	expect(_close(sheet.volume(), before), "dry fold keeps volume")


func _uneven_fold_keeps_single_layer_rows() -> void:
	var sheet := _fresh()
	sheet.fold(3)
	expect(sheet.length_cells == 7, "a fold near one end keeps the longer side")
	expect(_close(sheet.thickness[sheet.index(0, 0)], START_THICKNESS), "far rows are one layer")
	expect(
		_close(sheet.thickness[sheet.index(6, 0)], START_THICKNESS * 2.0),
		"rows at the fold are two layers"
	)


## The fold control turns a folded sheet around so the crease goes in first.
func _reverse_rows_turns_the_sheet_around() -> void:
	var sheet := _fresh()
	sheet.fold(3)
	var before := sheet.volume()
	var last := sheet.length_cells - 1
	var crease := sheet.thickness[sheet.index(last, 0)]
	var far := sheet.thickness[sheet.index(0, 0)]
	sheet.moisture[sheet.index(0, 1)] = 0.6
	sheet.moisture[sheet.index(0, 2)] = SheetModel.BRITTLE_MOISTURE - 0.1
	sheet.bend(PackedInt32Array([sheet.index(0, 2)]), 1000.0)
	expect(sheet.broken[sheet.index(0, 2)] == 1, "the brittle cell broke")
	sheet.reverse_rows()
	expect(sheet.broken[sheet.index(last, 2)] == 1, "damage turns with its cell")
	expect(sheet.broken[sheet.index(0, 2)] == 0, "damage does not stay at the old row")
	expect(_close(sheet.thickness[sheet.index(0, 0)], crease), "the crease row becomes row 0")
	expect(_close(sheet.thickness[sheet.index(last, 0)], far), "the far end becomes the last row")
	expect(_close(sheet.moisture[sheet.index(last, 1)], 0.6), "moisture turns with its cell")
	expect(_close(sheet.volume(), before), "turning the sheet around keeps volume")
	var broken_before := sheet.broken.count(1)
	sheet.reverse_rows()
	expect(_close(sheet.moisture[sheet.index(0, 1)], 0.6), "turning it twice restores the order")
	expect(sheet.broken.count(1) == broken_before, "turning it twice keeps the damage")


func _laminated_survives_rolling() -> void:
	var sheet := SheetModel.create(8, 10, CELL, START_THICKNESS, SheetModel.BOND_MOISTURE - 0.1)
	sheet.fold(5)
	sheet.roll(START_THICKNESS)
	expect(sheet.laminated.count(1) == sheet.laminated.size(), "rolling does not heal lamination")


func _resample_keeps_a_narrow_break() -> void:
	var sheet := SheetModel.create(1, 3, 0.005, 0.004472, 1.0)
	sheet.thickness[1] = 0.0026
	sheet.moisture[1] = 0.5
	sheet.bend(PackedInt32Array([1]), 100.0)
	expect(sheet.broken.count(1) == 1, "fixture starts with one broken middle row")
	sheet.roll(0.0026)
	expect(sheet.broken.count(1) > 0, "resampling cannot erase a narrow broken row")


func _cracked_middle() -> SheetModel:
	var sheet := SheetModel.create(2, 24, 0.005, 0.003, 1.0)
	var crack := sheet.index(10, 0)
	sheet.moisture[crack] = 0.5
	sheet.bend(PackedInt32Array([crack]), 100.0)
	# Isolate transport of existing damage from additional brittle fractures.
	sheet.moisture.fill(1.0)
	return sheet


func _partial_roll_does_not_spread_damage() -> void:
	var full := _cracked_middle()
	full.roll(0.0026)
	for step_size in [0.001, 0.003]:
		var partial := _cracked_middle()
		var front := 0.0
		while front < partial.length():
			front += step_size
			partial.roll(0.0026, front)
		var full_extent := full.broken.count(1) * full.cell_length
		var partial_extent := partial.broken.count(1) * partial.cell_length
		print(
			(
				"damage extent: full=%.4f partial=%.4f feed=%.4f"
				% [full_extent, partial_extent, step_size]
			)
		)
		expect(
			absf(partial_extent - full_extent) <= 2.0 * partial.cell_length,
			"progressive rolling preserves damage extent within raster cell precision"
		)


func _partial_damage_can_break_further() -> void:
	var sheet := SheetModel.create(1, 4, 0.005, 0.003, 1.0)
	sheet.moisture[1] = 0.5
	sheet.bend(PackedInt32Array([1]), 100.0)
	sheet.roll(0.0026)
	expect(sheet.broken[1] == 1, "first pass leaves partial damage in row 1")
	sheet.roll(0.0013)
	expect(sheet.broken[1] == 1, "a later pass also breaks the intact part of a brittle cell")


func _damage_with_volume_correction() -> void:
	var sheet := SheetModel.create(1, 10, 0.005, 0.0026, 1.0)
	sheet.thickness[0] *= 1.4
	sheet.thickness[1] *= 1.4
	sheet.moisture[7] = 0.5
	sheet.bend(PackedInt32Array([7]), 100.0)
	sheet.moisture.fill(1.0)
	sheet.roll(0.0026, 0.0025)
	sheet.roll(0.0026, 0.0075)
	expect(
		sheet.broken[7] == 1 and sheet.broken[8] == 1, "damage follows corrected row coordinates"
	)
	expect(sheet.broken.count(1) == 2, "volume correction does not expand damage into row 9")
	var mask := sheet.broken.duplicate()
	sheet.roll(0.0026)
	expect(sheet.broken == mask, "a repeated completed pass preserves the damage mask")


## Empty cells hold no dough to break. Damage over them is not marked broken and
## is not carried onto dough by a later transform.
func _damage_over_empty_cells_is_dropped() -> void:
	var sheet := SheetModel.create(1, 4, 0.005, 0.003, 1.0)
	sheet.moisture[1] = 0.5
	sheet.bend(PackedInt32Array([1]), 100.0)
	expect(sheet.broken[1] == 1, "fixture starts with one broken cell")
	sheet.moisture.fill(1.0)
	sheet.clear_cell(1)
	sheet.reverse_rows()
	expect(sheet.broken.count(1) == 0, "an empty cell is not marked broken")
	sheet.present.fill(1)
	sheet.reverse_rows()
	expect(sheet.broken.count(1) == 0, "damage over an empty cell does not move onto dough")
	# A fold mirrors damage before the mask is read, so clear_cell itself must drop
	# the damage over the cell it empties.
	var folded := SheetModel.create(1, 4, 0.005, 0.003, 1.0)
	folded.moisture[1] = 0.5
	folded.bend(PackedInt32Array([1]), 100.0)
	expect(folded.broken[1] == 1, "fold fixture starts with one broken cell")
	folded.moisture.fill(1.0)
	folded.clear_cell(1)
	expect(folded.broken.count(1) == 0, "an emptied cell is no longer broken")
	folded.fold(2)
	expect(
		folded.broken.count(1) == 0, "a fold does not carry damage of an emptied cell onto dough"
	)


func _fold_maps_existing_damage() -> void:
	for crease in [3, 5, 7]:
		var sheet := SheetModel.create(2, 10, 0.005, 0.003, 1.0)
		# One interval crosses the crease; a separate one lies at the far edge.
		for row in [0, crease - 1, crease]:
			var cell := sheet.index(row, 0)
			sheet.moisture[cell] = 0.5
			sheet.bend(PackedInt32Array([cell]), 100.0)
		sheet.moisture.fill(1.0)
		sheet.fold(crease)
		expect(
			sheet.broken[sheet.index(sheet.length_cells - 1, 0)] == 1,
			"crease damage survives folding"
		)
		var intact_column := true
		for row in sheet.length_cells:
			intact_column = intact_column and sheet.broken[sheet.index(row, 1)] == 0
		expect(intact_column, "folding does not damage the neighboring column")
		var front := 0.0
		while front < sheet.length():
			front += 0.001
			sheet.roll(0.0026, front)
		expect(
			sheet.broken.count(1) < sheet.length_cells,
			"folded damage does not fill a rolled column"
		)
		# New damage after a transform must survive the next transform too.
		var new_cell := sheet.index(0, 1)
		sheet.moisture[new_cell] = 0.5
		expect(
			sheet.bend(PackedInt32Array([new_cell]), 100.0),
			"new damage can be registered after rolling"
		)
		sheet.moisture.fill(1.0)
		sheet.roll(0.0022)
		expect(sheet.broken[sheet.index(0, 1)] == 1, "new damage survives a later pass")


## The hand presses the lump into a round disc, an ellipse inside the 16 x 12 grid.
## The corners are empty and the ends are round.
func _hand_made_sheet_is_a_round_disc() -> void:
	var sheet := _hand_made()
	var widths := sheet.row_widths()
	print("hand-made row widths: %s" % widths)
	expect(sheet.present[sheet.index(0, 0)] == 0, "a hand-made disc has empty corners")
	expect(sheet.present[sheet.index(6, 8)] == 1, "a hand-made disc has dough in the middle")
	expect(widths[0] < widths[6] / 2, "a hand-made disc has round ends")
	var cells := sheet.present.count(1)
	expect(
		_close(sheet.volume(), cells * 0.008 * 0.005 * 0.005),
		"only the cells with dough have volume"
	)
	expect(sheet.end_fill() < 0.5, "end fill shows the round ends (%.2f)" % sheet.end_fill())


## An empty cell has no thickness after any change, and brittle dough breaks only
## where there is dough.
func _empty_cells_have_no_dough() -> void:
	var sheet := _hand_made()
	sheet.roll(RollerModel.GAPS[0])
	sheet.letter_fold()
	sheet.roll(RollerModel.GAPS[0])
	sheet.turn()
	sheet.fold(sheet.length_cells / 2)
	sheet.reverse_rows()
	var empty := 0
	var no_dough := true
	for i in sheet.present.size():
		if sheet.present[i] == 0:
			empty += 1
			no_dough = no_dough and sheet.thickness[i] == 0.0
	expect(empty > 0, "the shaped sheet still has empty cells to check")
	expect(no_dough, "empty cells have no thickness after every change")
	var brittle := _hand_made()
	brittle.moisture.fill(SheetModel.BRITTLE_MOISTURE - 0.1)
	var all := PackedInt32Array()
	for i in brittle.present.size():
		all.append(i)
	brittle.bend(all, 1000.0)
	# Rows 1 and 2 have empty cells at both sides, on both sides of this crease.
	brittle.fold(2)
	var empty_whole := true
	for i in brittle.present.size():
		if brittle.present[i] == 0 and brittle.broken[i] == 1:
			empty_whole = false
	expect(empty_whole, "brittle dough breaks only in cells with dough")
	expect(brittle.broken.count(1) > 0, "brittle dough with dough in it still breaks")


## The fast edge drying follows the outline: a cell next to an empty corner dries
## like a grid edge, and a cell in the middle of its row does not.
func _outline_cells_dry_faster() -> void:
	var sheet := _hand_made()
	sheet.dry(300.0, false)
	var rim := sheet.index(1, 3)
	var inner := sheet.index(1, 7)
	expect(sheet.present[rim] == 1 and sheet.present[sheet.index(0, 3)] == 0, "rim cell setup")
	expect(sheet.moisture[rim] < sheet.moisture[inner], "a cell on the round outline dries faster")


## The rollers make the sheet longer only. The round ends stay round, and the width
## stays the same.
func _first_pass_keeps_the_ends_round() -> void:
	var sheet := _hand_made()
	var widest := SheetModel._widest(sheet.row_widths())
	var start_length := sheet.length()
	sheet.roll(RollerModel.GAPS[0])
	print("after the first pass: row widths %s" % sheet.row_widths())
	expect(sheet.length() > start_length * 1.5, "the first pass makes the sheet longer")
	expect(
		SheetModel._widest(sheet.row_widths()) == widest and sheet.width_cells == 16,
		"the first pass does not spread the sheet sideways"
	)
	expect(sheet.end_fill() < 0.5, "the ends stay round (%.2f)" % sheet.end_fill())


## The letter fold puts the round ends inside and makes the fold lines the new
## ends. After the next pass the ends are straight and the width is even.
func _letter_fold_squares_the_ends() -> void:
	var sheet := _hand_made()
	sheet.roll(RollerModel.GAPS[0])
	var round_spread := sheet.width_spread()
	var rows := sheet.length_cells
	expect(sheet.letter_fold(), "a rolled sheet takes a letter fold")
	expect(sheet.length_cells == rows - 2 * (rows / 3), "a letter fold leaves a third")
	var layers := sheet.thickest() / RollerModel.GAPS[0]
	expect(layers > 2.9 and layers < 3.2, "a letter fold lies in three layers (%.2f)" % layers)
	sheet.roll(RollerModel.GAPS[0])
	print(
		(
			"after a letter fold and a pass: row widths %s, end fill %.2f, spread %.2f"
			% [sheet.row_widths(), sheet.end_fill(), sheet.width_spread()]
		)
	)
	# On the 5 mm grid the fold lines lie where the disc was one cell narrower at
	# each side, so the ends lose a corner cell; the round ends had well under half.
	expect(sheet.end_fill() >= 0.85, "the ends are straight (%.2f)" % sheet.end_fill())
	expect(
		sheet.width_spread() <= 0.15 and sheet.width_spread() < round_spread,
		"the width is even along the length (%.2f, was %.2f)" % [sheet.width_spread(), round_spread]
	)


## Three layers merge as two half folds do: thickness adds, kneading is the
## thickness-weighted mean, and dry layers stay laminated.
func _letter_fold_merges_three_layers() -> void:
	var sheet := SheetModel.create(1, 6, CELL, START_THICKNESS, 1.0)
	sheet.kneading = PackedFloat32Array([0.0, 0.3, 0.6, 0.6, 0.9, 0.6])
	expect(sheet.letter_fold(), "a six-row sheet takes a letter fold")
	expect(sheet.length_cells == 2, "six rows fold to two")
	expect(_all_equal(sheet.thickness, START_THICKNESS * 3.0), "three layers in every row")
	expect(_close(sheet.kneading[0] + sheet.kneading[1], 2.0 * 0.5), "kneading is a mean")
	expect(sheet.laminated.count(1) == 0, "fresh layers bond")
	var dry := SheetModel.create(1, 6, CELL, START_THICKNESS, SheetModel.BOND_MOISTURE - 0.05)
	dry.letter_fold()
	expect(dry.laminated.count(1) == 2, "dry layers stay laminated")
	var short := SheetModel.create(1, 2, CELL, START_THICKNESS, 1.0)
	expect(not short.letter_fold() and short.length_cells == 2, "two rows take no letter fold")
	expect(sheet.broken.count(1) == 0, "fresh layers do not break at either crease")
	# Row 3 is brittle and lies at the second crease, on the tip of the first flap
	# (row 0). Merged with that moist tip it is no longer brittle on average, but
	# the brittle layer still bends there and breaks.
	var brittle := SheetModel.create(1, 6, CELL, START_THICKNESS, 1.0)
	brittle.moisture[3] = SheetModel.BRITTLE_MOISTURE - 0.15
	brittle.letter_fold()
	expect(brittle.broken.count(1) > 0, "a brittle layer at the second crease breaks")


## A turn is a rotation on the bench, not a mirror. Four turns give the sheet back
## exactly, its damage included.
func _turn_rotates_every_cell() -> void:
	var sheet := SheetModel.create(2, 3, CELL, START_THICKNESS, 1.0)
	sheet.cell_length = CELL * 1.1
	sheet.kneading = PackedFloat32Array([0.0, 0.1, 0.2, 0.3, 0.4, 0.5])
	sheet.clear_cell(sheet.index(2, 1))
	sheet.moisture[sheet.index(0, 1)] = 0.4
	sheet.bend(PackedInt32Array([sheet.index(0, 1)]), 1000.0)
	sheet.laminated[sheet.index(1, 0)] = 1
	var before := [
		sheet.present.duplicate(),
		sheet.thickness.duplicate(),
		sheet.moisture.duplicate(),
		sheet.laminated.duplicate(),
		sheet.kneading.duplicate(),
		sheet.broken.duplicate(),
	]
	expect(sheet.turn(), "a short sheet turns")
	expect(sheet.width_cells == 3 and sheet.length_cells == 2, "a turn swaps rows and columns")
	expect(
		_close(sheet.cell_width, CELL * 1.1) and _close(sheet.cell_length, CELL),
		"a turn swaps the cell sizes"
	)
	# Old (row, column) goes to new (column, rows - 1 - row).
	expect(_close(sheet.kneading[sheet.index(0, 2)], 0.0), "old row 0 becomes the last column")
	expect(_close(sheet.kneading[sheet.index(1, 0)], 0.5), "old last row becomes column 0")
	expect(sheet.present[sheet.index(1, 0)] == 0, "the outline turns with the cells")
	expect(sheet.broken[sheet.index(1, 2)] == 1, "damage turns with its cell")
	expect(sheet.broken.count(1) == 1, "a turn does not spread damage")
	for n in 3:
		sheet.turn()
	var after := [
		sheet.present,
		sheet.thickness,
		sheet.moisture,
		sheet.laminated,
		sheet.kneading,
		sheet.broken
	]
	expect(after == before, "four turns give the sheet back")
	expect(sheet.width_cells == 2 and _close(sheet.cell_length, CELL * 1.1), "and its grid")


func _turn_refuses_a_sheet_wider_than_the_rollers() -> void:
	var sheet := SheetModel.create(4, 31, 0.005, START_THICKNESS, 1.0)
	var thickness := sheet.thickness.duplicate()
	expect(sheet.length() > RollerModel.ROLLER_WIDTH, "setup: the sheet is 155 mm long")
	expect(not sheet.turn(), "a sheet longer than the rollers does not turn")
	expect(
		sheet.width_cells == 4 and sheet.thickness == thickness, "a refused turn changes nothing"
	)
	var fits := SheetModel.create(4, 30, 0.005, START_THICKNESS, 1.0)
	expect(fits.turn(), "a sheet as long as the rollers turns")


## Rolled, turned, and rolled again, the sheet is wider than the hand-made disc.
func _turn_and_passes_widen_the_sheet() -> void:
	var sheet := _hand_made()
	var start_width := sheet.width()
	sheet.roll(RollerModel.GAPS[0])
	expect(sheet.turn(), "a sheet after its first pass turns")
	sheet.roll(RollerModel.GAPS[1])
	sheet.roll(RollerModel.GAPS[2])
	print("after a turn and two passes: %.1f mm wide" % (sheet.width() * 1000.0))
	expect(sheet.width() > start_width * 1.15, "a turn makes the sheet wider")


## Every shaping step keeps the volume.
func _shaping_keeps_volume() -> void:
	var sheet := _hand_made()
	var volume := sheet.volume()
	var kept := true
	var steps := [
		func() -> void: sheet.roll(RollerModel.GAPS[0]),
		func() -> void: sheet.letter_fold(),
		func() -> void: sheet.roll(RollerModel.GAPS[0]),
		func() -> void: sheet.turn(),
		func() -> void: sheet.roll(RollerModel.GAPS[1], 0.02),
		func() -> void: sheet.roll(RollerModel.GAPS[1]),
		func() -> void: sheet.fold(sheet.length_cells / 2),
		func() -> void: sheet.reverse_rows(),
		func() -> void: sheet.letter_fold(),
		func() -> void: sheet.roll(RollerModel.GAPS[0]),
	]
	for n in steps.size():
		steps[n].call()
		if not _close(sheet.volume(), volume):
			kept = false
			printerr("volume changed at step %d: %s vs %s" % [n, sheet.volume(), volume])
	expect(kept, "every shaping step keeps the volume")
