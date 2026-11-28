extends "res://tests/harness.gd"

## RollerModel: the dial picks the gap, and the crank feeds the sheet through the
## roller a little at a time.

const STEP := 1.0 / 60.0
const START_THICKNESS := 0.003


func run(_tree: SceneTree) -> void:
	_first_setting_is_thinner_than_fresh_dough()
	_dial_is_clamped_and_locked_during_a_pass()
	_crank_feeds_the_front_first()
	_full_cranking_completes_one_pass()
	_crank_speed_is_capped()
	_crank_does_not_turn_backward()
	_angle_delta_follows_the_mouse()
	_fast_mouse_path_feeds_forward()
	_sheet_moves_through_the_roller_line()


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
func _sheet_moves_through_the_roller_line() -> void:
	var roller := _roller()
	var roller_z := -0.06
	var row0 := func() -> float:
		return roller.sheet_center_z(roller_z) - roller.sheet.length() * 0.5
	expect(absf(row0.call() - roller_z) < 1e-9, "before a pass, row 0 is at the rollers")
	_crank(roller, 2.0)
	expect(
		absf(row0.call() - (roller_z - roller.fed)) < 1e-9,
		"during a pass, row 0 is `fed` beyond the rollers"
	)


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
