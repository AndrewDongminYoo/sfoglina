class_name DoughLayers
extends RefCounted

## Dough on the bench with filling on it: a lower sheet, dollops, and a cover over them.
## FilledSheet is a sheet that is worked on, or a piece cut from one with straight sides, and
## StampedPiece is a round piece stamped out of it.
##
## The layers are SheetModels, which own thickness and moisture. Points are (X, Z) in meters
## in one frame for both layers, turned as the sheets are: columns run along X and rows
## along Z.

## How the edge of the dough is joined in the direction of a place of the ring: not at all,
## by the tool that cut through both layers there, or not because the dough was too dry.
enum Edge { OPEN, JOINED, DRY }

## Size of one dollop, and of the round stamp, from the middle to the edge.
const DOLLOP_RADIUS := 0.01
const STAMP_RADIUS := 0.03
## The ring around a dollop where the layers seal, in places of equal angle.
const RING_RADIUS := 0.013
const RING_PLACES := 48


## One portion of filling. The finger seals places of the ring around it, which pushes the air
## out there. A tool joins the edge that it cuts. A place holds when either was done.
class Dollop:
	extends RefCounted

	var at := Vector2.ZERO
	var sealed := PackedByteArray()
	## Edge for each place.
	var edges := PackedByteArray()
	## A tool cut through it.
	var cut := false

	func _init(point: Vector2) -> void:
		at = point
		sealed.resize(RING_PLACES)
		edges.resize(RING_PLACES)

	## The place of the ring in the direction `way` from the middle.
	static func place_toward(way: Vector2) -> int:
		return posmod(roundi(way.angle() / TAU * RING_PLACES), RING_PLACES)

	static func direction(place: int) -> Vector2:
		return Vector2.from_angle(TAU * place / RING_PLACES)

	func ring_point(place: int) -> Vector2:
		return at + direction(place) * RING_RADIUS

	## The same dollop for a frame whose origin is at `origin` in this one.
	func moved(origin: Vector2) -> Dollop:
		var copy := Dollop.new(at - origin)
		copy.sealed = sealed.duplicate()
		copy.edges = edges.duplicate()
		copy.cut = cut
		return copy

	func holds(place: int) -> bool:
		return sealed[place] == 1 or edges[place] == Edge.JOINED

	func has_air() -> bool:
		return sealed.has(0)


var lower: SheetModel
## Null until the sheet is covered.
var cover: SheetModel = null
## The middle of the grid of each layer.
var lower_at := Vector2.ZERO
var cover_at := Vector2.ZERO
var dollops: Array[Dollop] = []


## The cell of `sheet`, with the middle of its grid at `middle`, that has dough at `point`,
## or -1. A point on the outline counts as dough.
static func cell_at(sheet: SheetModel, middle: Vector2, point: Vector2) -> int:
	var corner := middle - Vector2(sheet.width(), sheet.length()) * 0.5
	var column := (point.x - corner.x) / sheet.cell_width
	var row := (point.y - corner.y) / sheet.cell_length
	if (
		minf(column, row) < -1e-4
		or column > sheet.width_cells + 1e-4
		or row > sheet.length_cells + 1e-4
	):
		return -1
	var i := sheet.index(
		clampi(floori(row), 0, sheet.length_cells - 1),
		clampi(floori(column), 0, sheet.width_cells - 1)
	)
	return i if sheet.present[i] == 1 else -1


## True when a cell of `sheet` with dough, with the middle of its grid at `middle`, reaches
## inside `rect`. A cell that only touches its edge does not.
static func dough_in(sheet: SheetModel, middle: Vector2, rect: Rect2) -> bool:
	var corner := middle - Vector2(sheet.width(), sheet.length()) * 0.5
	var cell := Vector2(sheet.cell_width, sheet.cell_length)
	var low := ((rect.position - corner) / cell + Vector2.ONE * 1e-4).floor()
	var high := ((rect.end - corner) / cell - Vector2.ONE * 1e-4).ceil() - Vector2.ONE
	var first := Vector2i(maxi(int(low.x), 0), maxi(int(low.y), 0))
	var last := Vector2i(
		mini(int(high.x), sheet.width_cells - 1), mini(int(high.y), sheet.length_cells - 1)
	)
	for row in range(first.y, last.y + 1):
		for column in range(first.x, last.x + 1):
			if sheet.present[sheet.index(row, column)] == 1:
				return true
	return false


## True when dough of either layer reaches inside `rect`.
func dough_in_rect(rect: Rect2) -> bool:
	return dough_in(lower, lower_at, rect) or (cover != null and dough_in(cover, cover_at, rect))


## True where both layers have dough at `point`.
func two_layers_at(point: Vector2) -> bool:
	return (
		cover != null
		and cell_at(lower, lower_at, point) >= 0
		and cell_at(cover, cover_at, point) >= 0
	)


## True when `point` is on the dough as it lies.
func has_point(point: Vector2) -> bool:
	return (
		cell_at(lower, lower_at, point) >= 0
		or (cover != null and cell_at(cover, cover_at, point) >= 0)
	)


## True where the ring around `dollop` runs through another dollop. The two share one pocket,
## and the ring around the pocket does not pass there.
func _in_other(dollop: Dollop, place: int) -> bool:
	for other in dollops:
		if other != dollop and other.at.distance_to(dollop.ring_point(place)) <= DOLLOP_RADIUS:
			return true
	return false


## Why the seam is not whole: "cut" when a tool cut the filling, "dry" when an edge was too
## dry to join, "open" when an edge is not joined yet. Empty when it is whole.
func open_seam() -> String:
	var reason := ""
	for dollop in dollops:
		if dollop.cut:
			return "cut"
		for place in RING_PLACES:
			if dollop.holds(place) or _in_other(dollop, place):
				continue
			if dollop.edges[place] == Edge.DRY:
				reason = "dry"
			elif reason == "":
				reason = "open"
	return reason


## True when a dollop still has air around it, so that the piece is puffy.
func has_air() -> bool:
	return dollops.any(func(dollop: Dollop) -> bool: return dollop.has_air())


## What a tool that cuts both layers at `point` does to the edge there.
func _joined_at(point: Vector2) -> Edge:
	var below := cell_at(lower, lower_at, point)
	var above := cell_at(cover, cover_at, point)
	if below < 0 or above < 0:
		return Edge.OPEN
	var driest := minf(lower.moisture[below], cover.moisture[above])
	return Edge.JOINED if driest >= SheetModel.BOND_MOISTURE else Edge.DRY


## Why this cannot go into a bag, as a key of LINES in filled_copy.gd; empty when it can.
func pack_reason() -> String:
	return "pack_uncovered"


## Weight of the dough of both layers. Filling does not count.
func grams() -> float:
	var volume := lower.volume() + (cover.volume() if cover != null else 0.0)
	return volume * SaleModel.FreeSale.GRAMS_PER_CUBIC_METER


## The form that the finished shape gives, or "".
func form() -> String:
	return ""


## Both layers lie open on the bench and dry at the rate of a single sheet.
func dry(seconds: float) -> void:
	lower.dry(seconds, false)
	if cover != null:
		cover.dry(seconds, false)
