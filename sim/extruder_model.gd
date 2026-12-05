class_name ExtruderModel
extends RefCounted

## Motorized long-pasta extruder state. Owns hopper dough mass, active die,
## hanging strand length, tangling threshold, and bundle cutting with no scene-tree dependency.

enum Die { SPAGHETTI, LINGUINE }

const LUMP_GRAMS := 30.0
const MAX_HOPPER_GRAMS := 60.0
const FEED_SPEED := 0.07
const MIN_CUT_LENGTH := 0.03
const MAX_HANG_LENGTH := 0.34
const TANGLE_STOP_LENGTH := 0.38
const SPAGHETTI_GRAMS_PER_METER := 20.4
const LINGUINE_GRAMS_PER_METER := 23.0

var die := Die.SPAGHETTI
var hopper_grams := 0.0
var hanging_length := 0.0
var hanging_tangled := false
var motor_on := false


class ExtrudedBundle:
	extends RefCounted

	var die: int
	var length: float
	var grams: float
	var moisture := 1.0
	var tangled := false
	var broken := false

	func _init(
		bundle_die: int, bundle_length: float, bundle_grams: float, is_tangled: bool = false
	) -> void:
		die = bundle_die
		length = bundle_length
		grams = bundle_grams
		tangled = is_tangled

	func dry(seconds: float) -> void:
		if seconds <= 0.0:
			return
		moisture = maxf(0.0, moisture - SheetModel.DRY_RATE * seconds)
		if moisture < SheetModel.BRITTLE_MOISTURE:
			broken = true


static func grams_per_meter(selected_die: int) -> float:
	return LINGUINE_GRAMS_PER_METER if selected_die == Die.LINGUINE else SPAGHETTI_GRAMS_PER_METER


static func die_key(selected_die: int) -> String:
	return "linguine" if selected_die == Die.LINGUINE else "spaghetti"


static func die_label(selected_die: int) -> String:
	return "링귀니" if selected_die == Die.LINGUINE else "스파게티"


func can_load() -> bool:
	return hopper_grams + LUMP_GRAMS <= MAX_HOPPER_GRAMS + 1e-6


func load_dough() -> bool:
	if not can_load():
		return false
	hopper_grams = minf(MAX_HOPPER_GRAMS, hopper_grams + LUMP_GRAMS)
	return true


func can_switch_die() -> bool:
	return not motor_on and hanging_length <= 0.0


func set_die(new_die: int) -> bool:
	if not can_switch_die():
		return false
	die = new_die
	return true


func can_run_motor() -> bool:
	return hopper_grams > 1e-6 and hanging_length < TANGLE_STOP_LENGTH - 1e-9


func set_motor(on: bool) -> void:
	motor_on = on and can_run_motor()


func advance(dt: float) -> float:
	if not motor_on or dt <= 0.0:
		return 0.0
	if not can_run_motor():
		motor_on = false
		return 0.0
	var rate := grams_per_meter(die)
	var max_by_hopper := hopper_grams / rate
	var max_by_cap := maxf(0.0, TANGLE_STOP_LENGTH - hanging_length)
	var delta_len := minf(FEED_SPEED * dt, minf(max_by_hopper, max_by_cap))
	if delta_len <= 0.0:
		motor_on = false
		return 0.0
	hanging_length += delta_len
	hopper_grams = maxf(0.0, hopper_grams - delta_len * rate)
	if hanging_length > MAX_HANG_LENGTH + 1e-9:
		hanging_tangled = true
	if hopper_grams <= 1e-6 or hanging_length >= TANGLE_STOP_LENGTH - 1e-9:
		motor_on = false
	return delta_len


func can_cut() -> bool:
	return (
		hanging_length >= MIN_CUT_LENGTH - 1e-9 or (hopper_grams <= 1e-6 and hanging_length > 0.0)
	)


func cut() -> ExtrudedBundle:
	if not can_cut():
		return null
	var cut_length := hanging_length
	var was_tangled := hanging_tangled
	hanging_length = 0.0
	hanging_tangled = false
	if cut_length < MIN_CUT_LENGTH - 1e-9:
		return null
	var grams := cut_length * grams_per_meter(die)
	return ExtrudedBundle.new(die, cut_length, grams, was_tangled)


func reset() -> void:
	die = Die.SPAGHETTI
	hopper_grams = 0.0
	hanging_length = 0.0
	hanging_tangled = false
	motor_on = false
