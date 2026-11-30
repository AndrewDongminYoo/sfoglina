class_name HandSupport
extends RefCounted

## The free hand holds the part of a sheet that hangs from the roller gap during a
## pass, under its middle (from the user). It is modeled as a support line from
## the tip of the laid sheet up to SHARE of the height of the roller exit, under
## the gap. The part rests on it or, when stiff, arches over it. Points are
## sheet-local (Z, Y). Tuning values.
const SHARE := 0.5
const SLOPE := 1.0
const GAP := 0.03
## Samples along the curve of a dragged part.
const CURVE_SAMPLES := 64


## The top of the support line, under the roller exit.
static func top(tip: Vector2, exit: Vector2) -> Vector2:
	return Vector2(exit.x, tip.y + SHARE * (exit.y - tip.y))


## Height of the support at `z`, from the tip to its top. 0 off that span.
static func height_at(z: float, tip: Vector2, exit: Vector2) -> float:
	if absf(exit.x - tip.x) < 1e-6 or (z - tip.x) * (exit.x - z) < 0.0:
		return 0.0
	var t := (z - tip.x) / (exit.x - tip.x)
	var line := tip.y + t * (top(tip, exit).y - tip.y)
	# Next to the tip the hand is not under the sheet, and past that the support
	# rises no steeper than SLOPE.
	return minf(line, tip.y + maxf(0.0, absf(z - tip.x) - GAP) * SLOPE)


## Where the hand lays the hanging part while it drags it, as points (Z, Y) at
## `offsets` meters of sheet from `tip`. The part lies on a curve from the tip
## through `hand` to the roller `exit`, with no solve. A hand beyond the reach of
## `length` of sheet is drawn back toward the middle of tip and exit until the
## curve is that long, so the sheet is pulled taut and does not stretch. The curve
## does not go under the bench or `floor` (Z from x to y at height z), and its
## length is measured after that. Points are spaced by distance along the curve.
static func drag_points(
	tip: Vector2,
	hand: Vector2,
	exit: Vector2,
	length: float,
	offsets: PackedFloat32Array,
	floor: Vector3
) -> PackedVector2Array:
	var middle := (tip + exit) * 0.5
	var reach := hand
	if _curve_length(tip, hand, exit, floor) > length:
		var low := 0.0
		var high := 1.0
		for i in 24:
			var t := (low + high) * 0.5
			if _curve_length(tip, middle.lerp(hand, t), exit, floor) > length:
				high = t
			else:
				low = t
		reach = middle.lerp(hand, low)
	var samples := _curve_samples(tip, reach, exit, floor)
	var along := PackedFloat32Array([0.0])
	for i in range(1, samples.size()):
		along.append(along[-1] + samples[i - 1].distance_to(samples[i]))
	# A curve shorter than the sheet (the hand near the bench) holds it closer.
	var scale := minf(1.0, along[-1] / maxf(length, 1e-9))
	var points := PackedVector2Array()
	var i := 1
	for offset in offsets:
		var at := offset * scale
		while i < along.size() - 1 and along[i] < at:
			i += 1
		var t := (at - along[i - 1]) / maxf(along[i] - along[i - 1], 1e-9)
		points.append(samples[i - 1].lerp(samples[i], clampf(t, 0.0, 1.0)))
	return points


## A quadratic curve from `tip` through `hand` (at its middle) to `exit`, sampled,
## and lifted onto the bench and `floor` where it runs under them.
static func _curve_samples(
	tip: Vector2, hand: Vector2, exit: Vector2, floor: Vector3
) -> PackedVector2Array:
	var control := hand * 2.0 - (tip + exit) * 0.5
	var samples := PackedVector2Array()
	for n in CURVE_SAMPLES + 1:
		var u := float(n) / CURVE_SAMPLES
		var p := tip.lerp(control, u).lerp(control.lerp(exit, u), u)
		var under := floor.z if p.x >= floor.x and p.x <= floor.y else 0.0
		samples.append(Vector2(p.x, maxf(p.y, under)))
	return samples


static func _curve_length(tip: Vector2, hand: Vector2, exit: Vector2, floor: Vector3) -> float:
	var samples := _curve_samples(tip, hand, exit, floor)
	var total := 0.0
	for n in range(1, samples.size()):
		total += samples[n - 1].distance_to(samples[n])
	return total
