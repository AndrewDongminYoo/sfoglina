class_name RollerModel
extends RefCounted

## The hand-cranked roller. The dial picks the gap; the crank feeds the sheet
## through, row 0 first, and the sheet thins and lengthens as it comes out, so the
## crank is the work itself and not a progress bar.

## Gap per dial setting, in meters. Unmeasured: a guess at a manual pasta machine,
## from just under fresh dough (3 mm) to the thinnest setting.
const GAPS: Array[float] = [0.0026, 0.0022, 0.0019, 0.0016, 0.0013, 0.0011, 0.0009, 0.0007, 0.0006]
const ROLLER_RADIUS := 0.015
## Fastest the crank turns, in radians per second. A fast mouse flick is fed at
## this speed over the next frames instead of in one jump.
const MAX_CRANK_SPEED := TAU * 2.0
## The draft is how much thinner one pass makes the sheet: its thickest part minus
## the gap. Up to EASY_DRAFT the crank turns freely. Beyond it the crank gets heavy:
## it turns less than the hand drags, down to HEAVY_GAIN at MAX_DRAFT. Beyond
## MAX_DRAFT the rollers cannot bite: the crank turns and nothing goes in. Skipping
## the steps of the dial is the point of having them. Tuning values, unmeasured:
## EASY_DRAFT lets the usual two settings at a time stay easy all the way down.
const EASY_DRAFT := 0.00075
const MAX_DRAFT := 0.0013
const HEAVY_GAIN := 0.25
## Experimental grip threshold, independent of the fracture threshold.
## Mean moisture avoids a few dry edge cells stopping the entire sheet.
const GRIP_MOISTURE := 0.55
## Dial turn in radians between two settings, for the dial gesture.
const DIAL_STEP_ANGLE := 0.6

var sheet: SheetModel
var dial := 0
## Rolled sheet out of the roller in this pass, in meters, measured from row 0.
var fed := 0.0
## Completed passes.
var passes := 0
## Total crank turn applied, in radians. The rig turns the crank arm by this.
var turned := 0.0
var _pending_angle := 0.0
var _dial_angle := 0.0


func _init(value: SheetModel) -> void:
	sheet = value


func gap() -> float:
	return GAPS[dial]


func in_pass() -> bool:
	return fed > 0.0


## False when nothing is thicker than the gap: the crank then spins the rollers
## idle and no sheet goes in. Feeding anyway started a pass that changed nothing but
## locked the dial, and a circular drag rarely stops exactly where a pass ends.
## Thickness is stored as 32-bit floats, so a cell rolled to the gap can read a hair
## above it; the comparison has a small tolerance.
func can_feed() -> bool:
	return in_pass() or sheet.thickest() > gap() * (1.0 + 1e-6)


## Move the dial by `steps`. The dial does not move while a sheet is in the roller.
func turn_dial(steps: int) -> void:
	if in_pass():
		return
	dial = clampi(dial + steps, 0, GAPS.size() - 1)


## Turn the dial by `angle` radians from the dial gesture; clockwise on screen is
## positive and makes the gap thinner. Every DIAL_STEP_ANGLE moves one setting, and
## what is left over counts toward the next.
func dial_gesture(angle: float) -> void:
	if in_pass():
		_dial_angle = 0.0
		return
	_dial_angle += angle
	var steps := int(_dial_angle / DIAL_STEP_ANGLE)
	if steps != 0:
		_dial_angle -= steps * DIAL_STEP_ANGLE
		turn_dial(steps)


func draft() -> float:
	return maxf(0.0, sheet.thickest() - gap())


## 0 when the crank turns freely, rising to 1 at MAX_DRAFT.
func crank_load() -> float:
	var draft_load := 0.0
	if not _widest():
		draft_load = clampf((draft() - EASY_DRAFT) / (MAX_DRAFT - EASY_DRAFT), 0.0, 1.0)
	var dry_load := clampf((1.0 - mean_moisture()) / (1.0 - GRIP_MOISTURE), 0.0, 1.0)
	return maxf(draft_load, dry_load)


func slipping() -> bool:
	return mean_moisture() < GRIP_MOISTURE or (not _widest() and draft() > MAX_DRAFT)


func mean_moisture() -> float:
	var total := 0.0
	for value in sheet.moisture:
		total += value
	return total / sheet.moisture.size()


## The widest setting is where dough is folded and rolled again and again, so dough
## folded two or three times must go through it. The draft limit starts at the
## second setting.
func _widest() -> bool:
	return dial == 0


## Add a crank turn in radians; forward is positive. The crank only turns forward.
func crank(angle: float) -> void:
	if angle > 0.0:
		_pending_angle += angle


## Apply the crank turned since the last frame, up to the speed cap. Returns true
## when the sheet changed shape, so the caller rebuilds the mesh at most once a frame.
func advance(dt: float) -> bool:
	var turn := minf(_pending_angle, MAX_CRANK_SPEED * dt)
	_pending_angle = 0.0
	if turn <= 0.0:
		return false
	# Once gripped, finish this pass. Resampling can change mean moisture as dry
	# edge rows stretch; it must not strand a sheet with its dial locked.
	if not can_feed() or (not in_pass() and slipping()):
		turned += turn
		return false
	# A heavy crank turns less than the hand drags it.
	turn *= lerpf(1.0, HEAVY_GAIN, crank_load())
	turned += turn
	fed += ROLLER_RADIUS * turn
	var changed := sheet.roll(gap(), fed)
	if fed >= sheet.length():
		passes += 1
		fed = 0.0
	return changed


## Z of the sheet's center so that row 0 has come `fed` past the roller line at
## `roller_z`, moving toward -Z. Between passes `fed` is 0: the sheet waits on the
## entry side with row 0 at the rollers.
func sheet_center_z(roller_z: float) -> float:
	return roller_z + sheet.length() * 0.5 - fed


## Signed turn in radians from `previous` to `current` around `hub`, on screen.
## Screen Y points down, so a clockwise turn on screen is positive. Pointer moves
## within `dead_radius` of the hub are ignored, where the angle turns to noise.
static func angle_delta(
	hub: Vector2, previous: Vector2, current: Vector2, dead_radius: float
) -> float:
	var a := previous - hub
	var b := current - hub
	if a.length() < dead_radius or b.length() < dead_radius:
		return 0.0
	return wrapf(b.angle() - a.angle(), -PI, PI)
