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

var sheet: SheetModel
var dial := 0
## Rolled sheet out of the roller in this pass, in meters, measured from row 0.
var fed := 0.0
## Completed passes.
var passes := 0
## Total crank turn applied, in radians. The rig turns the crank arm by this.
var turned := 0.0
var _pending_angle := 0.0


func _init(value: SheetModel) -> void:
	sheet = value


func gap() -> float:
	return GAPS[dial]


func in_pass() -> bool:
	return fed > 0.0


## Move the dial by `steps`. The dial does not move while a sheet is in the roller.
func turn_dial(steps: int) -> void:
	if in_pass():
		return
	dial = clampi(dial + steps, 0, GAPS.size() - 1)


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
