class_name StampedPiece
extends DoughLayers

## A round piece that the stamp cut out of a FilledSheet. The origin of its frame is the
## middle of the stamp. Its layers are the cells under the stamp, so they reach a little past
## the round outline, which is always STAMP_RADIUS.

## Dough of both layers inside the round outline, in cubic meters. Filling does not count.
var dough_volume := 0.0
## Why the seam is open: "cut" when the stamp cut the filling, "air" when the ring around it
## was not sealed all around. Empty for a sound piece. Nothing repairs a seam.
var seam_reason := ""


func is_sound() -> bool:
	return seam_reason == ""


func grams() -> float:
	return dough_volume * SaleModel.FreeSale.GRAMS_PER_CUBIC_METER


func has_point(point: Vector2) -> bool:
	return point.length() <= STAMP_RADIUS


## True when the round outline reaches inside `rect`. The cells of the layers reach past it.
func dough_in_rect(rect: Rect2) -> bool:
	return Vector2.ZERO.clamp(rect.position, rect.end).length() < STAMP_RADIUS


func find_open_seam() -> String:
	for dollop in dollops:
		if dollop.at.length() + DOLLOP_RADIUS > STAMP_RADIUS - 1e-6:
			return "cut"
	for dollop in dollops:
		for place in RING_PLACES:
			if dollop.sealed[place] == 0 and not _in_other(dollop, place):
				return "air"
	return ""


## True where the ring around `dollop` runs through another dollop of the piece. The two
## share one pocket, and the ring around the pocket does not pass there.
func _in_other(dollop: Dollop, place: int) -> bool:
	for other in dollops:
		if other != dollop and other.at.distance_to(dollop.ring_point(place)) <= DOLLOP_RADIUS:
			return true
	return false
