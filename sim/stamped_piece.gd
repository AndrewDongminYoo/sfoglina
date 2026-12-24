class_name StampedPiece
extends DoughLayers

## A round piece that the stamp cut out of a FilledSheet. The origin of its frame is the
## middle of the stamp. Its layers are the cells under the stamp, so they reach a little past
## the round outline, which is always STAMP_RADIUS.

## Dough of both layers inside the round outline, in cubic meters. Filling does not count.
var dough_volume := 0.0
## Why the seam is open: "cut" when the stamp cut the filling, "dry" when the dough at the
## edge was too dry to join. Empty for a sound piece. Nothing repairs a seam.
var seam_reason := ""


func is_sound() -> bool:
	return seam_reason == ""


func grams() -> float:
	return dough_volume * SaleModel.FreeSale.GRAMS_PER_CUBIC_METER


func form() -> String:
	return "ravioli_tondi"


func pack_reason() -> String:
	return "" if is_sound() else "pack_" + seam_reason


func has_point(point: Vector2) -> bool:
	return point.length() <= STAMP_RADIUS


## True when the round outline reaches inside `rect`. The cells of the layers reach past it.
func dough_in_rect(rect: Rect2) -> bool:
	return Vector2.ZERO.clamp(rect.position, rect.end).length() < STAMP_RADIUS
