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
