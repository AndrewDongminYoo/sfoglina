class_name RollerModel
extends RefCounted

## The hand-cranked roller. The dial picks the gap; the crank feeds the sheet
## through, row 0 first, and the sheet thins and lengthens as it comes out, so the
## crank is the work itself and not a progress bar.

## Gap per dial setting, in meters: the approximate sheet thickness of each setting
## of a Marcato Atlas 150, 0 (thickest) to 9, from the manufacturer's chart.
## Approximate values, not measurements.
const GAPS: Array[float] = [
	0.0048, 0.0037, 0.0031, 0.0024, 0.0018, 0.0015, 0.0010, 0.0008, 0.0006, 0.0005
]
## Estimated from photos of the machine, as in tools/blender/pasta_machine.py.
const ROLLER_RADIUS := 0.016
## Length of the rollers: the 150 in Marcato Atlas 150. A wider sheet does not go in.
const ROLLER_WIDTH := 0.150
## Fastest the crank turns, in radians per second. A fast mouse flick is fed at
## this speed over the next frames instead of in one jump.
const MAX_CRANK_SPEED := TAU * 2.0
## Crank turn above the speed cap waits for the next frames, up to this much, so
## the crank stops soon after the hand does.
const MAX_PENDING_CRANK := TAU * 0.5
## The draft is how much thinner one pass makes the sheet, as a share of its
## thickest part. Up to EASY_DRAFT the crank turns freely. Beyond it the crank gets
## heavy: it turns less than the hand drags, down to HEAVY_GAIN at MAX_DRAFT. Beyond
## MAX_DRAFT the rollers cannot bite: the crank turns and nothing goes in. A share,
## not a length, because the thick settings are far apart: the usual two settings
## at a time thin the sheet by 35 to 44% all the way down. Tuning values the user
## confirmed by feel, not measurements.
const EASY_DRAFT := 0.45
const MAX_DRAFT := 0.60
const HEAVY_GAIN := 0.25
## The first settings take dough folded in half or more without a draft limit: the
## user's chart names setting 1 for the first folding passes, and folded dough
## there turns easily.
const FREE_SETTINGS := 2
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
## True while the sheet sits in the top of the machine, ready for a pass or in one.
## A finished pass leaves the sheet on the bench in front of the machine, and the
## crank spins idle until feed_again() puts the sheet back in.
var loaded := true
var _pending_angle := 0.0
var _dial_angle := 0.0


func _init(value: SheetModel) -> void:
	sheet = value


func gap() -> float:
	return GAPS[dial]


func in_pass() -> bool:
	return fed > 0.0


## False when nothing is thick enough for the rollers to press: the crank then spins
## the rollers idle and no sheet goes in. Feeding anyway started a pass that changed
## nothing but locked the dial, and a circular drag rarely stops exactly where a pass
## ends. A kneaded sheet springs back a little thicker than the gap, so the check uses
## the same margin as SheetModel.roll.
## A sheet wider than the rollers does not go in.
func can_feed() -> bool:
	return loaded and fits() and (in_pass() or sheet.thicker_than(gap()))


func fits() -> bool:
	return sheet.width() <= ROLLER_WIDTH * (1.0 + 1e-6)


## Put a sheet that came out back into the top of the machine. The sheet goes in
## with the end that came out first, so its rows keep their order.
func feed_again() -> void:
	if not in_pass():
		loaded = true


## Take a sheet that waits in the top of the machine out onto the bench, to fold
## it. A sheet in a pass stays in.
func take_out() -> void:
	if not in_pass():
		loaded = false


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


## Share of the thickest part that one pass at the current gap rolls away.
func draft() -> float:
	var thickest := sheet.thickest()
	if thickest <= 0.0:
		return 0.0
	return maxf(0.0, 1.0 - gap() / thickest)


## 0 when the crank turns freely, rising to 1 at MAX_DRAFT.
func crank_load() -> float:
	var draft_load := 0.0
	if not _draft_free():
		draft_load = clampf((draft() - EASY_DRAFT) / (MAX_DRAFT - EASY_DRAFT), 0.0, 1.0)
	var dry_load := clampf((1.0 - mean_moisture()) / (1.0 - GRIP_MOISTURE), 0.0, 1.0)
	return maxf(draft_load, dry_load)


func slipping() -> bool:
	return mean_moisture() < GRIP_MOISTURE or (not _draft_free() and draft() > MAX_DRAFT)


## Mean over the cells with dough; empty cells have no moisture.
func mean_moisture() -> float:
	var total := 0.0
	var count := 0
	for i in sheet.moisture.size():
		if sheet.present[i] == 1:
			total += sheet.moisture[i]
			count += 1
	return total / count if count > 0 else 0.0


## Dough is folded and rolled again and again at the first settings, so dough
## folded two or three times must go through them. The draft limit starts after
## FREE_SETTINGS.
func _draft_free() -> bool:
	return dial < FREE_SETTINGS


## Add a crank turn in radians; forward is positive. The crank only turns forward.
func crank(angle: float) -> void:
	if angle > 0.0:
		_pending_angle += angle


## Drop crank turn that has not been applied yet, when the hand lets go.
func stop_crank() -> void:
	_pending_angle = 0.0


## Apply the crank turned since the last frame, up to the speed cap. Returns true
## when the sheet changed shape, so the caller rebuilds the mesh at most once a frame.
func advance(dt: float) -> bool:
	var turn := minf(_pending_angle, MAX_CRANK_SPEED * dt)
	# The camera sees the crank's orbit almost edge-on, so an even hand motion
	# arrives in bursts; dropping the turn above the cap lost over half of it.
	_pending_angle = minf(_pending_angle - turn, MAX_PENDING_CRANK)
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
		loaded = false
	return changed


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
