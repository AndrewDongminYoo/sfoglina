class_name CutLine
extends RefCounted

## The line of a knife drawn against a ruler on the bench, and what it cuts.
##
## Points are (X, Z) on the bench plane. The functions that take a sheet measure
## the points in the frame of that sheet's piece: columns run along X from
## -width / 2 and rows along Z from -length / 2, as in SagGrid.rest.

## A drag shorter than this, in meters, cuts nothing.
const MIN_DRAG := 0.03
## Fraction of the dough span along the cut line that the drag must cover to cut.
const MIN_COVERAGE := 0.7


## The end of the ruler for a drag from `press` to `pointer`. The ruler goes
## through the press and snaps to the nearer of the two directions of the sheet,
## because lasagna pieces are rectangles.
static func snapped_end(press: Vector2, pointer: Vector2) -> Vector2:
	if absf(pointer.x - press.x) >= absf(pointer.y - press.y):
		return Vector2(pointer.x, press.y)
	return Vector2(press.x, pointer.y)


## The end of a drag that cuts only along the sheet, whatever way the pointer went.
static func along_end(press: Vector2, pointer: Vector2) -> Vector2:
	return Vector2(press.x, pointer.y)


static func long_enough(a: Vector2, b: Vector2) -> bool:
	return a.distance_to(b) >= MIN_DRAG


## True when the line from `a` to `b` runs across the sheet, to set a length.
static func runs_across(a: Vector2, b: Vector2) -> bool:
	return absf(b.x - a.x) >= absf(b.y - a.y)


## Where the cut lands on its axis: Z for a line across, X for a line along. A line
## along snaps to the nearest column boundary.
static func line_at(sheet: SheetModel, a: Vector2, b: Vector2) -> float:
	if runs_across(a, b):
		return a.y
	return boundary_at(sheet, a.x)


## The column boundary nearest to `x`. The boundaries go on at the same step past both
## sides of the sheet.
static func boundary_at(sheet: SheetModel, x: float) -> float:
	return -sheet.width() * 0.5 + _column(sheet, x) * sheet.cell_width


## Length of the line over the dough of the piece; 0 when it misses. Cells outside
## the outline (the corners of a round end) do not count.
static func overlap(sheet: SheetModel, a: Vector2, b: Vector2) -> float:
	if sheet.pinched:
		return 0.0
	var half := Vector2(sheet.width(), sheet.length()) * 0.5
	var covered := 0.0
	if runs_across(a, b):
		if absf(a.y) >= half.y:
			return 0.0
		var row := mini(floori((a.y + half.y) / sheet.cell_length), sheet.length_cells - 1)
		for column in sheet.width_cells:
			if sheet.present[sheet.index(row, column)] == 1:
				var low := -half.x + column * sheet.cell_width
				covered += _span(a.x, b.x, low, low + sheet.cell_width)
		return covered
	var boundary := _column(sheet, a.x)
	if boundary < 1 or boundary >= sheet.width_cells:
		return 0.0
	# Only where dough lies on both sides does the line part it; along the outline
	# of a round end it parts nothing.
	for row in sheet.length_cells:
		var on_left := sheet.present[sheet.index(row, boundary - 1)] == 1
		if on_left and sheet.present[sheet.index(row, boundary)] == 1:
			var low := -half.y + row * sheet.cell_length
			covered += _span(a.y, b.y, low, low + sheet.cell_length)
	return covered


## Total length of dough along the full cut line across or along `sheet`.
static func cut_span(sheet: SheetModel, a: Vector2, b: Vector2) -> float:
	if sheet.pinched:
		return 0.0
	var half := Vector2(sheet.width(), sheet.length()) * 0.5
	var total := 0.0
	if runs_across(a, b):
		if absf(a.y) >= half.y:
			return 0.0
		var row := mini(floori((a.y + half.y) / sheet.cell_length), sheet.length_cells - 1)
		for column in sheet.width_cells:
			if sheet.present[sheet.index(row, column)] == 1:
				total += sheet.cell_width
		return total
	var boundary := _column(sheet, a.x)
	if boundary < 1 or boundary >= sheet.width_cells:
		return 0.0
	for row in sheet.length_cells:
		var on_left := sheet.present[sheet.index(row, boundary - 1)] == 1
		if on_left and sheet.present[sheet.index(row, boundary)] == 1:
			total += sheet.cell_length
	return total


## Length of the part of the segment from `p` to `q` that lies in [low, high].
static func _span(p: float, q: float, low: float, high: float) -> float:
	return maxf(0.0, minf(maxf(p, q), high) - maxf(minf(p, q), low))


## True when a drag from `a` to `b` is long enough and covers enough of the dough to cut it.
static func covers(sheet: SheetModel, a: Vector2, b: Vector2) -> bool:
	var total := cut_span(sheet, a, b)
	return long_enough(a, b) and total > 0.0 and overlap(sheet, a, b) >= total * MIN_COVERAGE - 1e-6


## Cut the piece from edge to edge along the line from `a` to `b`. Returns the two
## pieces (see SheetModel.cut_across and cut_along), or none when the drag is too
## short, misses the dough, or covers less than MIN_COVERAGE of the dough span.
## `pinked` leaves a wavy edge on both sides of the cut. A cut that runs through the teeth
## of a wavy side gives none too: the teeth of the piece beside it lie past the line.
static func cut(
	sheet: SheetModel, a: Vector2, b: Vector2, pinked: bool = false
) -> Array[SheetModel]:
	var none: Array[SheetModel] = []
	if not covers(sheet, a, b):
		return none
	var pieces: Array[SheetModel]
	if runs_across(a, b):
		pieces = sheet.cut_across(a.y + sheet.length() * 0.5, pinked)
	else:
		pieces = sheet.cut_along(_column(sheet, a.x), pinked)
	return pieces if pieces.all(WavyEdge.has_room) else none


static func _column(sheet: SheetModel, x: float) -> int:
	return roundi((x + sheet.width() * 0.5) / sheet.cell_width)
