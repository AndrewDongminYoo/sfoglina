class_name WavyEdge
extends RefCounted

## The zigzag outline of a side that the pinking wheel cut (SheetModel.wavy).
##
## The zigzag moves the points of the outline along the sheet, to one side of the cut
## line and then to the other. The teeth have a fixed size and a fixed place on the sheet
## that the piece was cut from (SheetModel.cut_from), whatever the size of the piece and
## of its cells. So the teeth of both pieces of a cut fit together, and two wavy sides of
## a narrow ribbon run parallel and do not meet. Where a piece of the cut is narrower than
## a tooth, the teeth of both pieces stop before its far side (SheetModel.teeth_room). Where
## the cut line ran on beside the dough, the original edge stays straight
## (SheetModel.cut_span), and the teeth get smaller toward it. The part of the sheet between
## the outline and the next grid line stretches with it. UVs stay those of the straight
## outline, so the shader still measures its distance to the edge from the cut side.

## Length of one tooth along the cut line, in meters. Teeth point to one side and to the
## other in turn.
const TOOTH := 0.005
## How far a tooth reaches from the cut line, in meters. Its slope must stay below 1 (see
## Quad.warp()), and it must be less than the spacing of a grid with four or more lines.
const DEPTH := 0.00175
## Slope of a tooth, and of the line in which the teeth get smaller toward the original edge.
const SLOPE := DEPTH * 2.0 / TOOTH
## A tooth takes no more than this share of a piece with a straight far side.
const MAX_SHARE := 0.95


## Distance from the cut line, as a share of the depth, `teeth` tooth lengths from the
## start of the sheet that the piece was cut from.
static func wave(teeth: float) -> float:
	var phase := fposmod(teeth, 2.0)
	return 1.0 - absf(phase * 2.0 - 1.0) if phase < 1.0 else absf(phase * 2.0 - 3.0) - 1.0


## How one grid line of a piece moves with the teeth of the two sides parallel to it.
## All distances are in meters.
class Teeth:
	extends RefCounted

	## Place of the piece along the cut line.
	var _start := 0.0
	## How much the line moves with the teeth of the first and of the last side.
	var _shares := Vector2.ZERO
	## The teeth of the first and of the last side stop at these distances from the line.
	var _low := Vector2.ZERO
	var _high := Vector2.ZERO
	## SheetModel.cut_span of the first and of the last side.
	var _spans: Array[Vector2] = []

	## `extent` is the size of the piece across the cut line. `room` is
	## SheetModel.teeth_room of the two sides, `wavy` is 1 for each side that is wavy, and
	## `spans` is SheetModel.cut_span of the two sides.
	func _init(
		start: float,
		extent: float,
		room: Vector2,
		wavy: Vector2,
		shares: Vector2,
		spans: Array[Vector2]
	) -> void:
		_start = start
		_shares = shares
		_spans = spans
		var reach := WavyEdge._reach(room, wavy)
		var first := reach.x
		var last := reach.y
		# A piece that a tool cut has room for its teeth (see has_room()). These limits keep
		# the outline of any other sheet from folding over.
		_low = Vector2(-first, -minf(last, first + extent * MAX_SHARE))
		_high = Vector2(minf(first, last + extent * MAX_SHARE), last)

	func moves() -> bool:
		return _shares != Vector2.ZERO

	func offset(along: float) -> float:
		if not moves():
			return 0.0
		return _side_offset(0, along) * _shares.x + _side_offset(1, along) * _shares.y

	func _side_offset(side: int, along: float) -> float:
		var most := _taper(side, along)
		return clampf(_tooth(side, along), -most, most)

	func _tooth(side: int, along: float) -> float:
		var tooth := WavyEdge.wave((along + _start) / TOOTH) * DEPTH
		return clampf(tooth, _low[side], _high[side])

	## How far the teeth may reach so near to the end of the cut; 0 past it.
	func _taper(side: int, along: float) -> float:
		var at := along + _start
		return maxf(0.0, minf(at - _spans[side].x, _spans[side].y - at) * SLOPE)

	## The places in from..to at which the zigzag changes direction.
	func turns(from: float, to: float) -> PackedFloat32Array:
		var places := PackedFloat32Array()
		for side in 2:
			if _shares[side] != 0.0:
				places.append_array(_tooth_turns(side, from, to))
				places.append_array(_taper_turns(side, from, to))
		return places

	func _tooth_turns(side: int, from: float, to: float) -> PackedFloat32Array:
		var places := PackedFloat32Array()
		var high := _high[side] / DEPTH * 0.5
		var low := -_low[side] / DEPTH * 0.5
		var pair := floorf((from + _start) / (TOOTH * 2.0))
		while pair * TOOTH * 2.0 - _start < to:
			for phase: float in [high, 1.0 - high, 1.0 + low, 2.0 - low]:
				var place := (pair * 2.0 + phase) * TOOTH - _start
				if place > from and place < to:
					places.append(place)
			pair += 1.0
		return places

	## The turns that an end of the cut makes: where the taper starts and stops, and where
	## the line of a tooth meets it. Both are straight between two neighbors in `stops`.
	func _taper_turns(side: int, from: float, to: float) -> PackedFloat32Array:
		var places := PackedFloat32Array()
		for end in 2:
			var stop := _spans[side][end] - _start
			if not is_finite(stop):
				continue
			var inner := stop + DEPTH / SLOPE * (1.0 if end == 0 else -1.0)
			var stops := _tooth_turns(side, minf(stop, inner), maxf(stop, inner))
			stops.append_array([stop, inner])
			stops.sort()
			var meets := PackedFloat32Array()
			for k in stops.size() - 1:
				for sign_of: float in [-1.0, 1.0]:
					var a := _tooth(side, stops[k]) - sign_of * _taper(side, stops[k])
					var b := _tooth(side, stops[k + 1]) - sign_of * _taper(side, stops[k + 1])
					if a * b < 0.0:
						meets.append(lerpf(stops[k], stops[k + 1], a / (a - b)))
			for place in stops + meets:
				if place > from and place < to:
					places.append(place)
		return places


## One grid quad that a wavy side moves. It maps a point of the quad, given as shares
## of it across and along (0 to 1), to the same point with the zigzag.
class Quad:
	extends RefCounted

	## Shares at which the quad is divided, across and along.
	var across := PackedFloat32Array([0.0, 1.0])
	var along := PackedFloat32Array([0.0, 1.0])
	## The first corner and the size of the quad on the piece, in meters.
	var _from := Vector2.ZERO
	var _span := Vector2.ONE
	## The first and the last edge of the quad across, and along.
	var _columns: Array[Teeth] = []
	var _rows: Array[Teeth] = []

	## Where two wavy sides meet, each zigzag is read at the place that the other one gives,
	## so both outlines stay on their own cut and cross once. The slope of a tooth is below
	## 1, so the loop converges, and no two points of the quad get the same place.
	func warp(at: Vector2) -> Vector2:
		var start := _from + at * _span
		var to := start
		for step in 24:
			var last := to
			to.y = start.y + lerpf(_rows[0].offset(to.x), _rows[1].offset(to.x), at.y)
			to.x = start.x + lerpf(_columns[0].offset(to.y), _columns[1].offset(to.y), at.x)
			if to == last:
				break
		return (to - _from) / _span

	## Divide the quad so that each turn of a tooth on one of its edges gets a point.
	func _divide() -> void:
		var columns: Array[float] = [0.0, 1.0]
		var rows: Array[float] = [0.0, 1.0]
		var reach := Vector2(DEPTH, DEPTH)
		var low := _from - reach
		var high := _from + _span + reach
		for edge in 2:
			# warp() solved for the share, at a place where the outline turns.
			if _columns[edge].moves():
				for place in _columns[edge].turns(low.y, high.y):
					var x := _from.x + _span.x * edge + _columns[edge].offset(place)
					var near := _rows[0].offset(x)
					var far := _rows[1].offset(x)
					rows.append((place - _from.y - near) / (_span.y + far - near))
			if _rows[edge].moves():
				for place in _rows[edge].turns(low.x, high.x):
					var y := _from.y + _span.y * edge + _rows[edge].offset(place)
					var near := _columns[0].offset(y)
					var far := _columns[1].offset(y)
					columns.append((place - _from.x - near) / (_span.x + far - near))
		across = _shares(columns)
		along = _shares(rows)

	## The values in 0..1 in order, without those that are nearly the same.
	static func _shares(values: Array[float]) -> PackedFloat32Array:
		values.sort()
		var shares := PackedFloat32Array([0.0])
		for value in values:
			if value > shares[-1] + 1e-4 and value < 1.0 - 1e-4:
				shares.append(value)
		shares.append(1.0)
		return shares


## How far the teeth of the first and of the last of two opposite sides reach, in meters.
## `room` and `wavy` are as in Teeth.
static func _reach(room: Vector2, wavy: Vector2) -> Vector2:
	return (room * MAX_SHARE).min(Vector2(DEPTH, DEPTH)) * wavy


## True when the teeth of each side stop before the opposite side. Otherwise the teeth of
## the piece on the other side of the cut line reach past this piece, and the outlines of
## the two do not fit. Two wavy sides move together, so only the difference needs room.
static func has_room(sheet: SheetModel) -> bool:
	for side: int in [SheetModel.Border.FIRST_ROW, SheetModel.Border.FIRST_COLUMN]:
		var extent := sheet.length() if side == SheetModel.Border.FIRST_ROW else sheet.width()
		var room := Vector2(sheet.teeth_room[side], sheet.teeth_room[side + 1])
		var reach := _reach(room, Vector2(sheet.wavy[side], sheet.wavy[side + 1]))
		# Where only one of the two cuts parted dough, the other side does not move.
		var together := sheet.cut_span[side] == sheet.cut_span[side + 1]
		var need := absf(reach.x - reach.y) if together else maxf(reach.x, reach.y)
		# The teeth of a pinked cut can take exactly the room there is.
		if need > extent * MAX_SHARE + 1e-7:
			return false
	return true


## True when `point`, in meters from the center of the flat sheet, is inside its outline:
## the rectangle of the sheet, with each wavy side moved by its teeth.
static func has_point(sheet: SheetModel, point: Vector2) -> bool:
	var size := Vector2(sheet.width(), sheet.length())
	var at := point + size * 0.5
	var columns := _lines(sheet, false, 0, 2)
	var rows := _lines(sheet, true, 0, 2)
	return (
		at.x >= columns[0].offset(at.y)
		and at.x <= size.x + columns[1].offset(at.y)
		and at.y >= rows[0].offset(at.x)
		and at.y <= size.y + rows[1].offset(at.x)
	)


## Grid lines `line` and `line` + 1 of `count`, as [first, second]: rows, or columns. A
## piece of two quads that are narrower than a tooth moves as a whole between its two sides;
## in a larger one only the quad at a wavy side moves.
static func _lines(sheet: SheetModel, rows: bool, line: int, count: int) -> Array[Teeth]:
	var side := SheetModel.Border.FIRST_ROW if rows else SheetModel.Border.FIRST_COLUMN
	var wavy := Vector2(sheet.wavy[side], sheet.wavy[side + 1])
	var room := Vector2(sheet.teeth_room[side], sheet.teeth_room[side + 1])
	var spans: Array[Vector2] = [sheet.cut_span[side], sheet.cut_span[side + 1]]
	var start := sheet.cut_from.x if rows else sheet.cut_from.y
	var extent := sheet.length() if rows else sheet.width()
	var lines: Array[Teeth] = []
	for k: int in [line, line + 1]:
		var shares := Vector2.ZERO
		if k == 0:
			shares.x = wavy.x
		elif k == count - 1:
			shares.y = wavy.y
		elif count == 3 and extent * 0.5 * MAX_SHARE < DEPTH:
			shares = wavy * 0.5
		lines.append(Teeth.new(start, extent, room, wavy, shares, spans))
	return lines


## The quad between grid nodes (row, column) and (row + 1, column + 1), or null when no
## wavy side moves it.
static func quad(grid: SagGrid, row: int, column: int) -> Quad:
	var sheet := grid.sheet
	var columns := _lines(sheet, false, column, grid.columns)
	var rows := _lines(sheet, true, row, grid.rows)
	var moves := func(line: Teeth) -> bool: return line.moves()
	if not (columns.any(moves) or rows.any(moves)):
		return null
	var result := Quad.new()
	var size := Vector2(sheet.width(), sheet.length())
	result._from = grid.uv_at(grid.index(row, column)) * size
	result._span = grid.uv_at(grid.index(row + 1, column + 1)) * size - result._from
	result._columns = columns
	result._rows = rows
	result._divide()
	return result
