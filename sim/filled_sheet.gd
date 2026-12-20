class_name FilledSheet
extends DoughLayers

## A sheet with filling on it. The player puts dollops on it, lays a second sheet over
## them, presses the air out around each dollop, and stamps the pieces out.
##
## A refused action returns the id of its reason and changes nothing.

## What a press did: nothing new, sealed a place, or found dough too dry to seal.
enum Press { NOTHING, SEALED, TOO_DRY }

## Two layers may differ in thickness by this share of the thicker one.
const THICKNESS_TOLERANCE := SaleModel.FreeSale.DIMENSION_TOLERANCE
## Filled pasta is rolled thinner than 1 mm. A sheet thinner than about 0.5 mm lets the
## filling show through and tears.
const THICKEST := 0.001
const THINNEST := 0.0005
## The finger seals the places of the ring that it passes, when it is outside the filling
## and no farther than this from the middle of the dollop.
const PRESS_REACH := 0.024
const FINGER_RADIUS := 0.006
## A drag is followed in steps of this length, so a fast one skips nothing.
const PRESS_STEP := 0.002
## Points checked on the edge of a dollop and of the stamp.
const EDGE_POINTS := 120
const STAMP_CHECKS := 12
## Rings that the dough under the stamp is measured on.
const STAMP_RINGS := 30

## Middles of the stamped holes.
var holes := PackedVector2Array()


func _init(sheet: SheetModel) -> void:
	lower = sheet


func two_layers_at(point: Vector2) -> bool:
	return not in_hole(point) and super.two_layers_at(point)


func has_point(point: Vector2) -> bool:
	return not in_hole(point) and super.has_point(point)


## The edge of a hole still has dough, with the same tolerance as stamp_reason(), so that
## a stamp can touch the hole beside it.
func in_hole(point: Vector2) -> bool:
	for hole in holes:
		if hole.distance_to(point) < STAMP_RADIUS - 1e-6:
			return true
	return false


## The dollop that covers `point`, or null.
func dollop_at(point: Vector2) -> Dollop:
	for dollop in dollops:
		if dollop.at.distance_to(point) <= DOLLOP_RADIUS:
			return dollop
	return null


## Why no dollop goes down at `point`; empty when one does.
func dollop_reason(point: Vector2) -> String:
	if cover != null:
		return "filling_covered"
	if thickness_reason(lower) != "":
		return "filling_" + thickness_reason(lower)
	for dollop in dollops:
		if dollop.at.distance_to(point) < DOLLOP_RADIUS * 2.0 - 1e-6:
			return "filling_overlap"
	if not _on_lower(point):
		return "filling_edge"
	return ""


func _on_lower(point: Vector2) -> bool:
	for k in EDGE_POINTS:
		var way := Vector2.from_angle(TAU * k / EDGE_POINTS)
		# Also halfway, so that a notch in the outline does not pass.
		for radius: float in [DOLLOP_RADIUS, DOLLOP_RADIUS * 0.5]:
			if cell_at(lower, lower_at, point + way * radius) < 0:
				return false
	return cell_at(lower, lower_at, point) >= 0


func add_dollop(point: Vector2) -> bool:
	if dollop_reason(point) != "":
		return false
	dollops.append(Dollop.new(point))
	return true


## Take the dollop at `point` away again, as long as the sheet is not covered.
func take_dollop(point: Vector2) -> bool:
	var dollop := dollop_at(point)
	if cover != null or dollop == null:
		return false
	dollops.erase(dollop)
	return true


## Why `sheet` cannot cover this one; empty when it can.
func cover_reason(sheet: SheetModel) -> String:
	if cover != null:
		return "cover_twice"
	if sheet.pinched:
		return "cover_pinched"
	if not _fits(sheet, false) and not _fits(sheet, true):
		return "cover_small"
	if not _covers_dollops(sheet):
		return "cover_filling"
	if thickness_reason(sheet) != "":
		return "cover_" + thickness_reason(sheet)
	var a := mean_thickness(lower)
	var b := mean_thickness(sheet)
	return "cover_thickness" if absf(a - b) > maxf(a, b) * THICKNESS_TOLERANCE + 1e-9 else ""


## Lay `sheet` on top, with the middle of its dough over the middle of the dough below. The
## hand turns it end for end when it only fits that way: the two halves of a sheet have
## their round ends on opposite sides.
func lay_cover(sheet: SheetModel) -> bool:
	if cover_reason(sheet) != "":
		return false
	var middle := cover_middle(sheet)
	if _turned(sheet):
		sheet.reverse_rows()
	cover = sheet
	cover_at = middle
	return true


## Where the middle of the grid of `sheet` goes when lay_cover() lays it.
func cover_middle(sheet: SheetModel) -> Vector2:
	return _middle_as(sheet, _turned(sheet))


func _middle_as(sheet: SheetModel, turned: bool) -> Vector2:
	var middle := _dough_middle(sheet)
	if turned:
		middle.y = -middle.y
	return lower_at + _dough_middle(lower) - middle


## True when lay_cover() turns `sheet` end for end: when it fits only that way, or when it
## fits both ways and only that way has dough over all of every dollop.
func _turned(sheet: SheetModel) -> bool:
	if not _fits(sheet, false):
		return true
	return (
		_fits(sheet, true)
		and not _covers_dollops_as(sheet, false)
		and _covers_dollops_as(sheet, true)
	)


## The middles of the cells with dough of `sheet`, where lay_cover() would put them.
func cover_points(sheet: SheetModel) -> PackedVector2Array:
	var turned := _turned(sheet)
	var at := cover_middle(sheet)
	var corner := Vector2(sheet.width(), sheet.length()) * -0.5
	var cell := Vector2(sheet.cell_width, sheet.cell_length)
	var points := PackedVector2Array()
	for row in sheet.length_cells:
		for column in sheet.width_cells:
			if sheet.present[sheet.index(row, column)] == 1:
				var point := corner + Vector2(column + 0.5, row + 0.5) * cell
				if turned:
					point.y = -point.y
				points.append(at + point)
	return points


## "thick" or "thin" when `sheet` is outside the range for filled pasta; empty when inside.
static func thickness_reason(sheet: SheetModel) -> String:
	if sheet.thickest() >= THICKEST:
		return "thick"
	if mean_thickness(sheet) < THINNEST - 1e-9:
		return "thin"
	return ""


static func mean_thickness(sheet: SheetModel) -> float:
	return sheet.volume() / (sheet.present.count(1) * sheet.cell_width * sheet.cell_length)


## The middle of the rows and columns with dough, from the middle of the grid.
static func _dough_middle(sheet: SheetModel) -> Vector2:
	var bounds := SaleModel.footprint(sheet)
	var cell := Vector2(sheet.cell_width, sheet.cell_length)
	return (
		(Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * cell
		- Vector2(sheet.width(), sheet.length()) * 0.5
	)


## True when `sheet` covers the dough of the lower sheet. A cut gives whole rows to each
## piece, so a cover may be short by one cell, and its outline may be off by one.
func _fits(sheet: SheetModel, turned: bool) -> bool:
	var cell := Vector2(
		maxf(lower.cell_width, sheet.cell_width), maxf(lower.cell_length, sheet.cell_length)
	)
	var size := Vector2(SaleModel.footprint(sheet).size)
	size *= Vector2(sheet.cell_width, sheet.cell_length)
	var need := Vector2(SaleModel.footprint(lower).size)
	need *= Vector2(lower.cell_width, lower.cell_length)
	if size.x < need.x - cell.x - 1e-6 or size.y < need.y - cell.y - 1e-6:
		return false
	var middle := _dough_middle(lower)
	var sheet_middle := _dough_middle(sheet)
	var corner := Vector2(lower.width(), lower.length()) * -0.5
	for row in lower.length_cells:
		for column in lower.width_cells:
			if lower.present[lower.index(row, column)] != 1:
				continue
			var point := (
				corner + Vector2((column + 0.5) * lower.cell_width, (row + 0.5) * lower.cell_length)
			)
			var on_sheet := point - middle
			if turned:
				on_sheet.y = -on_sheet.y
			if not _dough_near(sheet, on_sheet + sheet_middle, cell):
				return false
	return true


## True when `sheet`, laid where lay_cover() lays it, has dough over all of every dollop.
## _fits() lets a cover be one cell short, so a dollop near that edge can be left open.
func _covers_dollops(sheet: SheetModel) -> bool:
	return _covers_dollops_as(sheet, _turned(sheet))


func _covers_dollops_as(sheet: SheetModel, turned: bool) -> bool:
	var at := _middle_as(sheet, turned)
	for dollop in dollops:
		for k in EDGE_POINTS + 1:
			var point := dollop.at - at
			if k < EDGE_POINTS:
				point += Vector2.from_angle(TAU * k / EDGE_POINTS) * DOLLOP_RADIUS
			if turned:
				point.y = -point.y
			if cell_at(sheet, Vector2.ZERO, point) < 0:
				return false
	return true


static func _dough_near(sheet: SheetModel, point: Vector2, cell: Vector2) -> bool:
	for row: int in [0, 1, -1]:
		for column: int in [0, 1, -1]:
			if cell_at(sheet, Vector2.ZERO, point + Vector2(column, row) * cell) >= 0:
				return true
	return false


## Draw the finger over the cover from `from` to `to`, and seal the places that it passes.
## Dough that is too dry at any of them is what the player needs to hear about.
func press(from: Vector2, to: Vector2) -> Press:
	if cover == null:
		return Press.NOTHING
	var result := Press.NOTHING
	var steps := maxi(1, ceili(from.distance_to(to) / PRESS_STEP))
	for step in steps + 1:
		result = maxi(result, _press_at(from.lerp(to, float(step) / steps))) as Press
	return result


func _press_at(point: Vector2) -> Press:
	var result := Press.NOTHING
	# The finger presses the layers together only where there are two of them.
	if dollop_at(point) != null or not two_layers_at(point):
		return result
	for dollop in dollops:
		var distance := dollop.at.distance_to(point)
		if distance > PRESS_REACH:
			continue
		for place in RING_PLACES:
			if dollop.sealed[place] == 1:
				continue
			var under := dollop.at + Dollop.direction(place) * distance
			if under.distance_to(point) <= FINGER_RADIUS:
				result = maxi(result, _seal(dollop, place)) as Press
	return result


func _seal(dollop: Dollop, place: int) -> Press:
	var point := dollop.ring_point(place)
	# The filling of a neighbor keeps the layers apart, and beside the dough there is nothing.
	if dollop_at(point) != null or not two_layers_at(point):
		return Press.NOTHING
	if (
		lower.moisture[cell_at(lower, lower_at, point)] < SheetModel.BOND_MOISTURE
		or cover.moisture[cell_at(cover, cover_at, point)] < SheetModel.BOND_MOISTURE
	):
		return Press.TOO_DRY
	dollop.sealed[place] = 1
	return Press.SEALED


## Why the round stamp does nothing at `point`; empty when it cuts a piece out.
func stamp_reason(point: Vector2) -> String:
	if cover == null:
		return "stamp_uncovered"
	for hole in holes:
		if hole.distance_to(point) < STAMP_RADIUS * 2.0 - 1e-6:
			return "stamp_hole"
	for k in EDGE_POINTS:
		var way := Vector2.from_angle(TAU * k / EDGE_POINTS)
		for step in range(STAMP_CHECKS, 0, -1):
			if not two_layers_at(point + way * STAMP_RADIUS * step / STAMP_CHECKS):
				return "stamp_off"
	if _dollops_under(point).is_empty():
		return "stamp_empty"
	return ""


## The dollops that the stamp at `point` holds or cuts.
func _dollops_under(point: Vector2) -> Array[Dollop]:
	var under: Array[Dollop] = []
	for dollop in dollops:
		if dollop.at.distance_to(point) < STAMP_RADIUS + DOLLOP_RADIUS - 1e-6:
			under.append(dollop)
	return under


## Cut a round piece out at `point` and leave a hole. Returns null when the stamp does
## nothing. The dough inside the hole moves to the piece. A dollop that the edge cut stays
## on both sides of it.
func stamp(point: Vector2) -> StampedPiece:
	if stamp_reason(point) != "":
		return null
	var piece := StampedPiece.new()
	piece.dough_volume = _dough_under(point)
	for dollop in _dollops_under(point):
		piece.dollops.append(dollop.moved(point))
		if dollop.at.distance_to(point) + DOLLOP_RADIUS <= STAMP_RADIUS:
			dollops.erase(dollop)
	piece.seam_reason = piece.find_open_seam()
	piece.lower = _take_patch(lower, lower_at - point)
	piece.lower_at = _patch_middle(lower, lower_at - point)
	piece.cover = _take_patch(cover, cover_at - point)
	piece.cover_at = _patch_middle(cover, cover_at - point)
	_clear_under(lower, lower_at - point)
	_clear_under(cover, cover_at - point)
	holes.append(point)
	return piece


## Volume of both layers under the stamp. Whole cells are too coarse for a round piece, so
## this reads the thickness at points that each stand for the same share of their ring.
func _dough_under(point: Vector2) -> float:
	var total := 0.0
	var ring := STAMP_RADIUS / STAMP_RINGS
	for r in STAMP_RINGS:
		var radius := (r + 0.5) * ring
		var area := TAU * radius * ring / EDGE_POINTS
		for k in EDGE_POINTS:
			var at := point + Vector2.from_angle(TAU * (k + 0.5) / EDGE_POINTS) * radius
			for layer: Array in [[lower, lower_at], [cover, cover_at]]:
				var cell := cell_at(layer[0], layer[1], at)
				if cell >= 0:
					total += layer[0].thickness[cell] * area
	return total


## The cells of `sheet` that the stamp touches, as [columns, rows] from first to past the
## last. `middle` is the middle of its grid, from the middle of the stamp.
static func _cells_under(sheet: SheetModel, middle: Vector2) -> Array[Vector2i]:
	var corner := middle - Vector2(sheet.width(), sheet.length()) * 0.5
	var ranges: Array[Vector2i] = []
	for axis: Array in [
		[corner.x, sheet.cell_width, sheet.width_cells],
		[corner.y, sheet.cell_length, sheet.length_cells]
	]:
		ranges.append(
			Vector2i(
				clampi(floori((-STAMP_RADIUS - axis[0]) / axis[1] + 1e-4), 0, axis[2]),
				clampi(ceili((STAMP_RADIUS - axis[0]) / axis[1] - 1e-4), 0, axis[2])
			)
		)
	return ranges


static func _take_patch(sheet: SheetModel, middle: Vector2) -> SheetModel:
	var cells := _cells_under(sheet, middle)
	return sheet.patch(cells[0], cells[1])


## The middle of that patch, from the middle of the stamp.
static func _patch_middle(sheet: SheetModel, middle: Vector2) -> Vector2:
	var cells := _cells_under(sheet, middle)
	var corner := middle - Vector2(sheet.width(), sheet.length()) * 0.5
	return (
		corner
		+ Vector2(
			(cells[0].x + cells[0].y) * 0.5 * sheet.cell_width,
			(cells[1].x + cells[1].y) * 0.5 * sheet.cell_length
		)
	)


## Empty the cells that lie whole inside the hole. A cell on its edge still has dough outside.
static func _clear_under(sheet: SheetModel, middle: Vector2) -> void:
	var cells := _cells_under(sheet, middle)
	var corner := middle - Vector2(sheet.width(), sheet.length()) * 0.5
	var size := Vector2(sheet.cell_width, sheet.cell_length)
	for row in range(cells[1].x, cells[1].y):
		for column in range(cells[0].x, cells[0].y):
			var center := corner + Vector2(column + 0.5, row + 0.5) * size
			if (center.abs() + size * 0.5).length() <= STAMP_RADIUS:
				sheet.clear_cell(sheet.index(row, column))
