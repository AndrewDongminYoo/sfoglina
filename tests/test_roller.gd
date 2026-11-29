extends "res://tests/harness.gd"

## RollerModel: the dial picks the gap, and the crank feeds the sheet through the
## roller a little at a time.

const STEP := 1.0 / 60.0
## Dough pressed flat by hand before its first pass (the user's usual 8 mm).
const START_THICKNESS := 0.008


func run(_tree: SceneTree) -> void:
	_first_setting_is_thinner_than_fresh_dough()
	_dial_is_clamped_and_locked_during_a_pass()
	_crank_feeds_the_front_first()
	_full_cranking_completes_one_pass()
	_crank_speed_is_capped()
	_crank_does_not_turn_backward()
	_cranking_past_a_pass_leaves_the_dial_free()
	_angle_delta_follows_the_mouse()
	_fast_mouse_path_feeds_forward()
	_sheet_moves_through_the_roller_line()
	_crank_feel_follows_the_draft()
	_skipping_two_settings_stays_easy()
	_dial_gesture_steps_by_angle()
	_widest_setting_takes_folded_dough()
	_moisture_changes_load_and_grip()
	_kneading_leaves_crank_feel()
	_gripped_sheet_finishes_near_drying_boundary()
	_sheet_wider_than_the_rollers_does_not_go_in()
	_grip_reads_only_cells_with_dough()


func _roller() -> RollerModel:
	return RollerModel.new(SheetModel.create(16, 24, 0.005, START_THICKNESS, 1.0))


## Turn the crank by `angle`, spread over frames so the speed cap does not bind.
func _crank(roller: RollerModel, angle: float) -> void:
	var per_frame := RollerModel.MAX_CRANK_SPEED * STEP * 0.5
	var left := angle
	while left > 0.0:
		var turn := minf(left, per_frame)
		roller.crank(turn)
		roller.advance(STEP)
		left -= turn


## Feed through one complete pass at the current setting.
func _finish_pass(roller: RollerModel) -> void:
	roller.feed_again()
	var start := roller.passes
	var frames := 0
	while roller.passes == start and frames < 20000:
		roller.crank(RollerModel.MAX_CRANK_SPEED * STEP * 0.5)
		roller.advance(STEP)
		frames += 1
	expect(roller.passes == start + 1, "each requested pass finishes within the frame limit")


## The draft is how much thinner the rollers make the sheet in one pass. A small
## draft turns easily, a larger one is heavy, and too large a draft slips: the
## rollers cannot bite, so the crank turns and nothing goes in.
func _crank_feel_follows_the_draft() -> void:
	# A 3.1 mm sheet (setting 2) against settings 4, 5, and 6: 42%, 52%, and 68%.
	var easy := _roller_at(0.0031, 4)
	expect(
		easy.crank_load() == 0.0,
		"skipping two settings is easy (draft %.0f%%)" % (easy.draft() * 100.0)
	)
	_crank(easy, 1.0)
	expect(
		absf(easy.fed - RollerModel.ROLLER_RADIUS * 1.0) < 1e-6,
		"an easy crank feeds radius x angle"
	)

	var heavy := _roller_at(0.0031, 5)
	var crank_load := heavy.crank_load()
	expect(
		crank_load > 0.0 and crank_load < 1.0,
		"skipping three settings is heavy (load %.2f)" % crank_load
	)
	_crank(heavy, 1.0)
	expect(
		heavy.fed > 0.0 and heavy.fed < RollerModel.ROLLER_RADIUS * 1.0,
		"a heavy crank feeds less than it is turned (%.4f)" % heavy.fed
	)

	var slipping := _roller_at(0.0031, 6)
	expect(slipping.slipping(), "skipping four settings slips")
	_crank(slipping, 3.0)
	expect(slipping.fed == 0.0 and not slipping.in_pass(), "a slipping crank feeds nothing")
	expect(slipping.turned > 0.0, "a slipping crank still turns")
	slipping.turn_dial(-1)
	expect(slipping.dial == 5, "slipping does not lock the dial")


func _roller_at(thickness: float, setting: int) -> RollerModel:
	var roller := RollerModel.new(SheetModel.create(16, 24, 0.005, thickness, 1.0))
	roller.turn_dial(setting)
	return roller


## In practice the dial is turned about two settings at a time. From the first pass
## at setting 0 that must stay easy all the way down to the thinnest setting.
func _skipping_two_settings_stays_easy() -> void:
	var roller := RollerModel.new(SheetModel.create(16, 12, 0.005, START_THICKNESS, 1.0))
	_finish_pass(roller)
	var easy := true
	for steps in [2, 2, 2, 2, 1]:
		roller.turn_dial(steps)
		if roller.crank_load() > 0.0:
			easy = false
		_finish_pass(roller)
	expect(easy, "skipping two settings at a time never makes the crank heavy")
	expect(roller.dial == RollerModel.GAPS.size() - 1, "the ladder reaches the thinnest setting")


## The first two settings are where dough is folded and rolled again and again.
## Dough folded two or three times must still go through them, easily; the draft
## limit applies from setting 2 on.
func _widest_setting_takes_folded_dough() -> void:
	for folds in [2, 3]:
		var roller := _roller()
		for n in folds:
			roller.sheet.fold(roller.sheet.length_cells / 2)
		var thick := roller.sheet.thickest()
		expect(
			not roller.slipping() and roller.crank_load() == 0.0,
			(
				"dough folded %d times (%.1f mm) turns easily at the widest setting"
				% [folds, thick * 1000.0]
			)
		)
		_finish_pass(roller)
		expect(
			roller.sheet.thickest() <= roller.gap() * (1.0 + 1e-6),
			"dough folded %d times comes out at the widest gap" % folds
		)
	var lamination := _roller_at(0.0048, 1)
	lamination.sheet.fold(lamination.sheet.length_cells / 2)
	expect(
		not lamination.slipping() and lamination.crank_load() == 0.0,
		"a sheet folded in half turns easily at setting 1"
	)
	var narrow := _roller()
	narrow.sheet.fold(narrow.sheet.length_cells / 2)
	narrow.sheet.fold(narrow.sheet.length_cells / 2)
	narrow.turn_dial(RollerModel.FREE_SETTINGS)
	expect(narrow.slipping(), "the same folded dough still slips after the free settings")


func _dial_gesture_steps_by_angle() -> void:
	var roller := _roller()
	roller.dial_gesture(RollerModel.DIAL_STEP_ANGLE * 2.5)
	expect(roller.dial == 2, "turning the dial by 2.5 steps clockwise moves it 2 settings thinner")
	roller.dial_gesture(-RollerModel.DIAL_STEP_ANGLE * 1.0)
	expect(
		roller.dial == 2, "the half step left over counts toward the next one (%d)" % roller.dial
	)
	roller.dial_gesture(-RollerModel.DIAL_STEP_ANGLE * 1.0)
	expect(roller.dial == 1, "turning it back moves it thicker")
	roller.turn_dial(-1)
	_crank(roller, 1.0)
	roller.dial_gesture(RollerModel.DIAL_STEP_ANGLE * 3.0)
	expect(roller.dial == 0, "the dial gesture does nothing during a pass")


func _first_setting_is_thinner_than_fresh_dough() -> void:
	expect(RollerModel.GAPS[0] < START_THICKNESS, "the first dial setting rolls fresh dough")
	var sorted := true
	for i in range(1, RollerModel.GAPS.size()):
		if RollerModel.GAPS[i] >= RollerModel.GAPS[i - 1]:
			sorted = false
	expect(sorted, "each dial setting is thinner than the one before")


func _dial_is_clamped_and_locked_during_a_pass() -> void:
	var roller := _roller()
	roller.turn_dial(-1)
	expect(roller.dial == 0, "the dial stops at the first setting")
	for n in 20:
		roller.turn_dial(1)
	expect(roller.dial == RollerModel.GAPS.size() - 1, "the dial stops at the last setting")
	roller.turn_dial(-(RollerModel.GAPS.size() - 1))
	_crank(roller, 1.0)
	expect(roller.in_pass(), "a little cranking starts a pass")
	roller.turn_dial(1)
	expect(roller.dial == 0, "the dial does not move during a pass")


func _crank_feeds_the_front_first() -> void:
	var roller := _roller()
	_crank(roller, 2.0)
	var expected := RollerModel.ROLLER_RADIUS * 2.0
	expect(absf(roller.fed - expected) < 1e-5, "the crank feeds radius x angle (%.4f)" % roller.fed)
	var sheet := roller.sheet
	expect(
		absf(sheet.thickness[sheet.index(0, 4)] - roller.gap()) < 1e-6,
		"the fed front comes out at the gap"
	)
	var last := sheet.index(sheet.length_cells - 1, 4)
	expect(
		absf(sheet.thickness[last] - START_THICKNESS) < 1e-6,
		"the part not yet fed keeps its thickness"
	)


func _full_cranking_completes_one_pass() -> void:
	var roller := _roller()
	var volume := roller.sheet.volume()
	var frames := 0
	while roller.passes == 0 and frames < 10000:
		roller.crank(RollerModel.MAX_CRANK_SPEED * STEP * 0.5)
		roller.advance(STEP)
		frames += 1
	expect(roller.passes == 1, "cranking through the whole sheet completes one pass")
	expect(not roller.in_pass(), "the pass is over")
	var thickest := 0.0
	for value in roller.sheet.thickness:
		thickest = maxf(thickest, value)
	expect(thickest <= roller.gap() * (1.0 + 1e-6), "the whole sheet is at the gap after a pass")
	expect(absf(roller.sheet.volume() - volume) <= volume * 1e-5, "a pass keeps volume")


func _crank_speed_is_capped() -> void:
	var roller := _roller()
	roller.crank(100.0)
	roller.advance(STEP)
	# Without the cap, the whole sheet passed in one frame and fed reset to 0, so
	# "fed <= cap" passed anyway. Check that the pass is still running instead.
	var most := RollerModel.ROLLER_RADIUS * RollerModel.MAX_CRANK_SPEED * STEP
	expect(roller.passes == 0, "a flick does not push the whole sheet through in one frame")
	expect(
		absf(roller.fed - most) < 1e-9, "one frame feeds exactly the speed cap (%.4f)" % roller.fed
	)


## Regression: a circular drag rarely stops exactly at the end of a pass. The extra
## turn started a new pass at the same gap, which changed nothing but locked the
## dial until the whole sheet went through again.
func _cranking_past_a_pass_leaves_the_dial_free() -> void:
	var roller := _roller()
	var frames := 0
	while roller.passes == 0 and frames < 10000:
		roller.crank(RollerModel.MAX_CRANK_SPEED * STEP * 0.5)
		roller.advance(STEP)
		frames += 1
	_crank(roller, 3.0)
	expect(not roller.in_pass(), "with the sheet out on the bench, the crank spins idle")
	roller.feed_again()
	_crank(roller, 3.0)
	expect(not roller.in_pass(), "with nothing to roll at this gap, the crank spins idle")
	roller.turn_dial(1)
	expect(roller.dial == 1, "the dial turns after a pass even if the crank kept going")
	_crank(roller, 1.0)
	expect(roller.in_pass(), "a thinner setting starts the next pass")
	# A kneaded sheet springs back above the gap; that alone must not start a pass.
	var kneaded := RollerModel.new(SheetModel.create(16, 24, 0.005, START_THICKNESS, 1.0, 1.0))
	_finish_pass(kneaded)
	kneaded.feed_again()
	_crank(kneaded, 3.0)
	expect(not kneaded.in_pass(), "a sprung-back sheet at the same gap spins the crank idle")
	kneaded.turn_dial(1)
	expect(kneaded.dial == 1, "the dial stays free after a sprung-back sheet")


func _crank_does_not_turn_backward() -> void:
	var roller := _roller()
	_crank(roller, 1.0)
	var fed := roller.fed
	roller.crank(-1.0)
	roller.advance(STEP)
	expect(roller.fed == fed, "turning the crank backward feeds nothing")


func _angle_delta_follows_the_mouse() -> void:
	var hub := Vector2(100, 100)
	# Screen Y points down, so right -> down is clockwise on screen: forward.
	var quarter := RollerModel.angle_delta(hub, Vector2(150, 100), Vector2(100, 150), 10.0)
	expect(absf(quarter - PI / 2.0) < 1e-5, "a clockwise quarter turn is +pi/2 (%.3f)" % quarter)
	var near := RollerModel.angle_delta(hub, Vector2(103, 100), Vector2(100, 103), 10.0)
	expect(near == 0.0, "pointer moves next to the hub are ignored")


## Row 0 leads: before a pass it sits on the roller line, and during a pass it is
## `fed` beyond it.
## A finished pass leaves the sheet out of the machine. Only feed_again puts it
## back, and that changes neither the sheet nor the pass count.
func _sheet_moves_through_the_roller_line() -> void:
	var roller := _roller()
	expect(roller.loaded, "a new sheet starts in the top of the machine")
	_finish_pass(roller)
	expect(not roller.loaded, "a finished pass leaves the sheet out")
	var before := roller.sheet.thickness.duplicate()
	var turned := roller.turned
	_crank(roller, 2.0)
	expect(roller.fed == 0.0 and roller.turned > turned, "an empty machine spins idle")
	roller.feed_again()
	expect(roller.loaded and roller.passes == 1, "feeding again keeps the pass count")
	expect(roller.sheet.thickness == before, "feeding again does not change the sheet")


## A fast drag sends few, far-apart mouse events. Each step stays under pi, so the
## turn reads forward and the feed only grows.
func _fast_mouse_path_feeds_forward() -> void:
	var roller := _roller()
	var hub := Vector2(200, 200)
	var previous := hub + Vector2(60, 0)
	var monotonic := true
	var last_fed := 0.0
	for k in range(1, 40):
		var current := hub + Vector2(60, 0).rotated(k * 2.5)
		roller.crank(RollerModel.angle_delta(hub, previous, current, 10.0))
		roller.advance(STEP)
		if roller.fed < last_fed and roller.passes == 0:
			monotonic = false
		last_fed = roller.fed
		previous = current
	expect(monotonic, "a fast drag around the hub only feeds forward")
	expect(roller.fed > 0.0 or roller.passes > 0, "a fast drag feeds the sheet")


func _moisture_changes_load_and_grip() -> void:
	var fresh := _roller()
	var drying := _roller()
	drying.sheet.dry(840.0, false)
	expect(drying.crank_load() > fresh.crank_load(), "drying adds load at the same gap")
	expect(not drying.slipping(), "moderately dry dough can still be gripped")
	_crank(fresh, 1.0)
	_crank(drying, 1.0)
	expect(drying.fed > 0.0 and drying.fed < fresh.fed, "drying feeds less for the same drag")
	_finish_pass(drying)
	expect(drying.passes == 1, "moderately dry dough completes a pass")
	drying.sheet.fold(drying.sheet.length_cells / 2)
	_finish_pass(drying)
	expect(drying.passes == 2, "moderately dry dough can be folded and rolled again")
	var dry := _roller()
	dry.sheet.dry(1800.0, false)
	var before := dry.sheet.thickness.duplicate()
	expect(dry.slipping(), "severely dry dough slips even at the widest setting")
	_crank(dry, 2.0)
	expect(dry.turned > 0.0 and dry.fed == 0.0, "dry slip spins without feeding")
	expect(dry.sheet.thickness == before, "ungripped dough is not rolled")
	expect(dry.sheet.broken.count(1) == 0, "ungripped dough is not crushed")


func _gripped_sheet_finishes_near_drying_boundary() -> void:
	var roller := _roller()
	roller.sheet.dry(1450.0, false)
	roller.sheet.fold(roller.sheet.length_cells / 2)
	expect(not roller.slipping(), "boundary sheet can be gripped initially")
	_finish_pass(roller)
	expect(roller.passes == 1, "resampling moisture cannot strand a gripped sheet")


## Crank load and grip follow the draft and moisture, not kneading: two sheets of the
## same shape that differ only in kneading feel the same on every setting.
func _kneading_leaves_crank_feel() -> void:
	var same := true
	for setting in RollerModel.GAPS.size():
		var feel := []
		for kneading in [0.0, 1.0]:
			var roller := RollerModel.new(SheetModel.create(16, 24, 0.005, 0.0031, 1.0, kneading))
			roller.turn_dial(setting)
			feel.append([roller.crank_load(), roller.slipping()])
		if feel[0] != feel[1]:
			same = false
	expect(same, "kneading does not change crank load or grip at any setting")


## A sheet wider than the 150 mm rollers does not go in: the crank spins idle.
func _sheet_wider_than_the_rollers_does_not_go_in() -> void:
	var wide := RollerModel.new(SheetModel.create(31, 10, 0.005, START_THICKNESS, 1.0))
	expect(not wide.fits() and not wide.can_feed(), "a 155 mm wide sheet does not go in")
	_crank(wide, 3.0)
	expect(wide.fed == 0.0 and wide.passes == 0, "the crank spins idle for a wide sheet")
	var fits := RollerModel.new(SheetModel.create(30, 10, 0.005, START_THICKNESS, 1.0))
	expect(fits.fits() and fits.can_feed(), "a 150 mm wide sheet goes in")


## Empty cells outside the outline have no moisture, so they do not change the grip.
func _grip_reads_only_cells_with_dough() -> void:
	var sheet := SheetModel.create_hand_made(16, 12, 0.005, START_THICKNESS, 1.0)
	for i in sheet.present.size():
		if sheet.present[i] == 0:
			sheet.moisture[i] = 0.0
	var roller := RollerModel.new(sheet)
	expect(roller.mean_moisture() == 1.0, "mean moisture skips empty cells")
	expect(not roller.slipping(), "a fresh round disc grips")
