class_name CuttingPlace
extends Node3D

signal piece_cut
signal piece_discarded(piece: Node3D)

## What the hand holds over the bench.
enum Tool { NONE, KNIFE, PINKING_WHEEL, MULTI_WHEEL, FILLING, PRESSING, ROUND_STAMP }

## The free place on the bench beside the machine where a finished sheet is laid
## out straight and cut with a knife or a pinking wheel against a ruler, or with a
## multi-wheel cutter.
##
## Each piece is a SheetMesh that lies flat at rest, turned as a sheet that came
## out of the machine (row 0 toward the front of the bench). Points are (X, Z) on
## the bench plane, in world space.
## - lay_out() moves a sheet here and lays it straight at its full length, in one
##   move of LAY_OUT_FRAMES frames. A stack unfolds on the way.
## - With the knife, a press, a drag and a release lay the ruler from the press
##   toward the pointer, snapped to across or along the sheet, and cut the piece
##   under it from edge to edge on release. The two pieces lie where they were cut,
##   and no other piece moves; each piece is drawn SEAM smaller, so the cut shows as
##   a thin gap. With the knife taken, the knife follows the pointer (hover()).
## - The pinking wheel works as the knife does, and leaves a wavy edge on both pieces.
## - The multi-wheel cutter cuts only along the sheet, one straight line under each of its
##   wheels in one stroke. The press sets the place of the middle wheel. Each line is a
##   cut of the knife, so a wheel beside the dough cuts nothing.
## - Without a tool, a press on a piece takes it; released off the bench, it is
##   gone, and released on the bench it goes back where it lay.
## - In free sale, a stationary press pleats one piece. Moving the hand or releasing
##   early flattens it again and a completed pinch stays in the dough.
## - FillingBench does the work with the filling, the pressing hand, and the round stamp, and
##   cuts a piece with filling. Such a piece is dragged as any other, but not pinched.

const LAY_OUT_FRAMES := 45
## How high the hands carry the sheet on the way.
const LAY_OUT_LIFT := 0.05
## Each piece is drawn this much shorter and narrower than it is, so a cut shows
## as a thin gap. Only the drawing is scaled; lines are measured on the piece.
const SEAM := 0.001
## Gap between a sheet laid out and the pieces already here.
const LAY_OUT_GAP := 0.03
## A centimeter ruler; its positive X edge lies on the actual cut line.
const RULER_SIZE := Vector2(0.03, 0.003)
## The imported knife's tip is at the origin. Tilt it so the blade shows from above.
const KNIFE_MODEL := preload("res://assets/pasta_knife.glb")
const KNIFE_TILT := 0.35
## Height of the ruler's underside above the bench: on top of a thin sheet.
const RULER_HEIGHT := 0.001
## The spacing of the wheels of the multi-wheel cutter is set in cells of the sheet. A step
## is the nominal size of a cell, in meters.
const SPACING_STEP := 0.005
const DEFAULT_SPACING := 2
const MAX_SPACING := 8
const PINCH_DRAG_DISTANCE := 0.003
const PINCH_SECONDS := 0.55

## Where a laid-out sheet is centered, and the bench top, both in (X, Z).
var center := Vector2.ZERO
var bench := Rect2()
var pieces: Array[SheetMesh] = []
var selected: SheetMesh = null
var filling := FillingBench.new(self)
var wheel_spacing := DEFAULT_SPACING:
	set = set_wheel_spacing
var _ruler := MeasuringRuler.new()
var _knife := KNIFE_MODEL.instantiate() as Node3D
var _wheel := PinkingWheel.new()
var _multi_wheel := MultiWheelCutter.new()
var _moving: SheetMesh = null
var _move_frames_left := 0
var _move_from := PackedVector3Array()
var _move_to := PackedVector3Array()
## The laid-out sheet's frame and size (width, length), for lines measured on it.
var _laid_frame := Transform3D.IDENTITY
var _laid_size := Vector2.ZERO
## Tool drag: true while it runs, the tool, the press, and the last pointer point.
var _cutting := false
var _tool := Tool.NONE
var _press := Vector2.ZERO
var _pointer := Vector2.ZERO
## Piece drag: the piece, where it lay, the press, and the last pointer point.
var _dragged: SheetMesh = null
var _drag_start := Vector3.ZERO
var _drag_press := Vector2.ZERO
var _drag_pointer := Vector2.ZERO
## Negative while the hand is only dragging.
var _pinch_elapsed := -1.0


func _init() -> void:
	_ruler.hide()
	add_child(_ruler)
	_knife.hide()
	add_child(_knife)
	_wheel.hide()
	add_child(_wheel)
	_multi_wheel.hide()
	add_child(_multi_wheel)
	add_child(filling)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and (_pinch_elapsed >= 0.0 or filling.busy()):
		release()


## The taken tool follows the pointer at bench point `point` while no cut runs; it
## hides when it is put down or the pointer leaves the bench. With no point (not
## finite), a taken tool stays where it is.
func hover(point: Vector2, taken: Tool) -> void:
	if _cutting:
		return
	for other: Tool in [Tool.KNIFE, Tool.PINKING_WHEEL, Tool.MULTI_WHEEL]:
		if other != taken:
			_tool_model(other).hide()
	filling.hover(point, taken)
	if taken in FillingBench.TOOLS:
		return
	if taken != Tool.NONE and point.is_finite():
		if bench.has_point(point):
			_place_tool(taken, point, 0.0)
		else:
			_tool_model(taken).hide()


func _tool_model(taken: Tool) -> Node3D:
	match taken:
		Tool.PINKING_WHEEL:
			return _wheel
		Tool.MULTI_WHEEL:
			return _multi_wheel
	return _knife


## The tool with its tip at `point` and its length at `yaw` about the vertical.
func _place_tool(taken: Tool, point: Vector2, yaw: float) -> void:
	var model := _tool_model(taken)
	model.position = Vector3(point.x, RULER_HEIGHT, point.y)
	# The multi-wheel cutter stands on all its wheels, and always rolls along the bench.
	model.rotation = (Vector3.ZERO if taken == Tool.MULTI_WHEEL else Vector3(0.0, yaw, KNIFE_TILT))
	model.show()


## Set the wheels `cells` cells apart, from 1 to MAX_SPACING.
func set_wheel_spacing(cells: int) -> void:
	wheel_spacing = clampi(cells, 1, MAX_SPACING)
	_multi_wheel.set_gap(wheel_spacing * SPACING_STEP)
	if _cutting and _tool == Tool.MULTI_WHEEL:
		_show_tracks()


func has_pieces() -> bool:
	return not pieces.is_empty()


## True while a sheet moves here.
func moving() -> bool:
	return _move_frames_left > 0


## True while a tool or the hand holds something here.
func busy() -> bool:
	return _cutting or _dragged != null or filling.busy()


## Transfer a resting piece to its new owner, which must eventually free the mesh.
func take_piece(piece: SheetMesh) -> bool:
	if moving() or busy() or not is_instance_valid(piece) or not pieces.has(piece):
		return false
	pieces.erase(piece)
	if selected == piece:
		selected = null
	remove_child(piece)
	return true


func clear() -> void:
	selected = null
	_cutting = false
	_dragged = null
	_pinch_elapsed = -1.0
	_moving = null
	_move_frames_left = 0
	_ruler.hide()
	_knife.hide()
	_wheel.hide()
	_multi_wheel.hide()
	filling.clear()
	for piece in pieces:
		remove_child(piece)
		piece.queue_free()
	pieces.clear()


## Move the sheet of `source` here and lay it straight at its full length. The
## sheet keeps its state; `source` is left as it is for the caller to hide. A sheet
## laid out while pieces lie here goes beside them, on the side away from the
## machine. Returns false, and moves nothing, while another sheet moves here or
## when the bench has no room left.
func lay_out(source: SheetMesh) -> bool:
	if moving():
		return false
	var sheet := source.sheet
	var x := center.x
	for other in pieces:
		var other_low := other.global_position.x - other.reach().x
		x = minf(x, other_low - LAY_OUT_GAP - sheet.width() * 0.5)
	if x - sheet.width() * 0.5 < bench.position.x:
		return false
	var z := center.y
	var half := sheet.length() * 0.5
	if sheet.length() < bench.size.y:
		z = clampf(z, bench.position.y + half, bench.end.y - half)
	var piece := _add_piece(sheet, Vector3(x, 0.0, z))
	_laid_frame = piece.global_transform.orthonormalized()
	_laid_size = Vector2(sheet.width(), sheet.length())
	_move_to = piece.grid.position.duplicate()
	if source.grid.position.size() != _move_to.size():
		return true
	_move_from = PackedVector3Array()
	for p in source.grid.position:
		_move_from.append(piece.to_local(source.to_global(p)))
	_moving = piece
	_move_frames_left = LAY_OUT_FRAMES
	piece.grid.position = _move_from.duplicate()
	piece.redraw()
	return true


## The ends of a line on the laid-out sheet as it was laid: across it at `meters`
## from its row 0 edge, or along it at `meters` from its column 0 edge, reaching
## `beyond` past both edges. For capture mode and tests.
func laid_line(across: bool, meters: float, beyond: float = 0.02) -> PackedVector2Array:
	var half := _laid_size * 0.5
	var a: Vector3
	var b: Vector3
	if across:
		var z := -half.y + meters
		a = Vector3(-half.x - beyond, 0.0, z)
		b = Vector3(half.x + beyond, 0.0, z)
	else:
		var x := -half.x + meters
		a = Vector3(x, 0.0, -half.y - beyond)
		b = Vector3(x, 0.0, half.y + beyond)
	a = _laid_frame * a
	b = _laid_frame * b
	return PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)])


## Move a sheet that is laid out one frame on.
func frame(delta := 0.0) -> void:
	if _pinch_elapsed >= 0.0 and _pinch_elapsed < PINCH_SECONDS:
		_pinch_elapsed = minf(_pinch_elapsed + delta, PINCH_SECONDS)
		if _pinch_elapsed == PINCH_SECONDS:
			if _dragged.filled != null:
				filling.noticed.emit("no_pinch")
			else:
				_dragged.sheet.pinched = true
			if not _dragged.sheet.pinched:
				_pinch_elapsed = -1.0
		if _dragged.filled == null:
			_dragged.show_pinch(maxf(0.0, _pinch_elapsed) / PINCH_SECONDS)
	if _move_frames_left <= 0:
		return
	_move_frames_left -= 1
	var t := smoothstep(0.0, 1.0, 1.0 - float(_move_frames_left) / LAY_OUT_FRAMES)
	var lift := Vector3(0.0, sin(PI * t) * LAY_OUT_LIFT, 0.0)
	var grid := _moving.grid
	for i in grid.position.size():
		grid.position[i] = _move_from[i].lerp(_move_to[i], t) + lift
	if _move_frames_left == 0:
		grid.position = _move_to.duplicate()
	_moving.redraw()
	if _move_frames_left == 0:
		_moving = null


## A press at bench point `point` (not finite off the bench plane). With a tool
## it starts the ruler while any piece lies here; without one, a press on a piece
## takes the piece. Returns true when the press was taken.
func press(point: Vector2, taken: Tool, allow_pinch := false) -> bool:
	if busy() or not point.is_finite() or pieces.is_empty():
		return false
	if taken in FillingBench.TOOLS:
		if not moving():
			filling.press(point, taken)
		return true
	if taken != Tool.NONE:
		_cutting = true
		_tool = taken
		_press = point
		_pointer = point
		_show_cut()
		return true
	if moving():
		return false
	var piece := _piece_at(point)
	if piece == null:
		return false
	selected = piece
	_dragged = piece
	_drag_start = piece.position
	_drag_press = point
	_drag_pointer = point
	if allow_pinch and piece.sheet.can_pinch:
		_pinch_elapsed = 0.0
	return true


func cancel_pinch_after_motion(point: Vector2) -> void:
	if (
		_pinch_elapsed >= 0.0
		and _pinch_elapsed < PINCH_SECONDS
		and (not point.is_finite() or point.distance_to(_drag_press) > PINCH_DRAG_DISTANCE)
	):
		_cancel_pinch()


func _cancel_pinch() -> void:
	if _pinch_elapsed >= 0.0 and _pinch_elapsed < PINCH_SECONDS:
		_dragged.show_pinch(0.0)
	_pinch_elapsed = -1.0


func motion(point: Vector2) -> void:
	if _cutting and point.is_finite():
		_pointer = point
		_show_cut()
	elif filling.busy():
		filling.motion(point)
	elif _dragged != null and _pinch_elapsed < PINCH_SECONDS:
		cancel_pinch_after_motion(point)
		if _pinch_elapsed >= 0.0:
			return
		_drag_pointer = point
		if point.is_finite():
			var moved := point - _drag_press
			_dragged.position = _drag_start + Vector3(moved.x, 0.0, moved.y)


## Let go: the tool cuts along the ruler, or the hand puts the piece down. A piece put down
## over a sheet with filling covers it.
func release() -> void:
	if filling.busy():
		filling.release()
	elif _cutting:
		_cutting = false
		_ruler.hide()
		_multi_wheel.set_track(0.0)
		_multi_wheel.set_gap(wheel_spacing * SPACING_STEP)
		if not moving() and _tool == Tool.MULTI_WHEEL:
			cut_wheels(_press, CutLine.along_end(_press, _pointer))
		elif not moving():
			cut(_press, CutLine.snapped_end(_press, _pointer), _tool == Tool.PINKING_WHEEL)
		# The tool is still in hand: it stays at the pointer.
		hover(_pointer, _tool)
	elif _dragged != null:
		var piece := _dragged
		_cancel_pinch()
		_dragged = null
		if _drag_pointer.is_finite() and bench.has_point(_drag_pointer):
			var middle := Vector2(piece.position.x, piece.position.z)
			piece.position = _drag_start
			filling.cover_with(piece, _drag_pointer, middle)
		else:
			if selected == piece:
				selected = null
			pieces.erase(piece)
			remove_child(piece)
			if piece_discarded.get_connections().is_empty():
				piece.queue_free()
			else:
				piece_discarded.emit(piece)


## Cut every piece that the line from `a` to `b` crosses. Returns true when at least
## one piece was cut, so two perpendicular cuts can quarter a sheet in two strokes.
## `pinked` leaves a wavy edge on both sides of the cut.
func cut(a: Vector2, b: Vector2, pinked: bool = false) -> bool:
	var any_cut := false
	for target in _pieces_under(a, b):
		if target.filled != null:
			any_cut = filling.cut(target, [PackedVector2Array([a, b])], pinked) or any_cut
			continue
		var la := _local(target, a)
		var lb := _local(target, b)
		var cut_pieces := CutLine.cut(target.sheet, la, lb, pinked)
		if not cut_pieces.is_empty():
			_split(
				target,
				cut_pieces,
				CutLine.line_at(target.sheet, la, lb),
				CutLine.runs_across(la, lb)
			)
			any_cut = true
	if any_cut:
		piece_cut.emit()
	return any_cut


## Cut with every wheel of the multi-wheel cutter, with the middle one on the line from `a`
## to `b` along the bench. Each piece is cut on its own column boundaries, so the ribbons
## are as wide as the spacing on every piece. Returns true when any wheel cut.
func cut_wheels(a: Vector2, b: Vector2) -> bool:
	var any_cut := false
	for target: SheetMesh in pieces.duplicate():
		if target.filled != null:
			any_cut = filling.cut(target, _wheel_lines(target, a, b)) or any_cut
			continue
		# The parts of the piece and the X of their middles in its frame. Only the last ones
		# are drawn: a mesh for each step would stop the game for a moment on a long sheet.
		var parts: Array[SheetModel] = [target.sheet]
		var middles: Array[float] = [0.0]
		for line in _wheel_lines(target, a, b):
			for i in parts.size():
				var la := _local(target, line[0]) - Vector2(middles[i], 0.0)
				var lb := _local(target, line[1]) - Vector2(middles[i], 0.0)
				var halves := CutLine.cut(parts[i], la, lb)
				if halves.is_empty():
					continue
				var x := middles[i] + CutLine.line_at(parts[i], la, lb)
				parts[i] = halves[0]
				middles[i] = x - halves[0].width() * 0.5
				parts.append(halves[1])
				middles.append(x + halves[1].width() * 0.5)
				break
		if parts.size() > 1:
			var places: Array[Vector3] = []
			for middle in middles:
				places.append(Vector3(middle, 0.0, 0.0))
			_replace(target, parts, places)
			any_cut = true
	if any_cut:
		piece_cut.emit()
	return any_cut


## The line of each wheel, with the wheels moved together onto the column boundaries of
## `piece`. Pieces lie straight on the bench, so their columns run along its X.
func _wheel_lines(piece: SheetMesh, a: Vector2, b: Vector2) -> Array[PackedVector2Array]:
	var local := _local(piece, a)
	var boundary := Vector3(CutLine.boundary_at(piece.sheet, local.x), 0.0, local.y)
	var middle := (piece.global_transform.orthonormalized() * boundary).x
	var lines: Array[PackedVector2Array] = []
	for wheel in MultiWheelCutter.WHEELS:
		var x := middle + MultiWheelCutter.offset(wheel, wheel_spacing * piece.sheet.cell_width)
		lines.append(PackedVector2Array([Vector2(x, a.y), Vector2(x, b.y)]))
	return lines


## Put the two pieces of `target` in its place, with the cut edge of each on the
## line. No other piece moves.
func _split(target: SheetMesh, cut_pieces: Array[SheetModel], line: float, across: bool) -> void:
	var axis := Vector3(0.0, 0.0, 1.0) if across else Vector3(1.0, 0.0, 0.0)
	var sizes := [cut_pieces[0].length(), cut_pieces[1].length()]
	if not across:
		sizes = [cut_pieces[0].width(), cut_pieces[1].width()]
	_replace(target, cut_pieces, [axis * (line - sizes[0] * 0.5), axis * (line + sizes[1] * 0.5)])


## Put `parts` on the bench in place of `target`, with their middles at `places` in its frame.
func _replace(target: SheetMesh, parts: Array[SheetModel], places: Array[Vector3]) -> void:
	if selected == target:
		selected = null
	var frame_of := target.global_transform.orthonormalized()
	pieces.erase(target)
	remove_child(target)
	target.queue_free()
	for i in parts.size():
		_add_piece(parts[i], frame_of * places[i])


## Put the parts of a cut sheet with filling in its place.
func _replace_filled(target: SheetMesh, parts: Array[FilledSheet.Part]) -> void:
	var sheets: Array[SheetModel] = []
	var places: Array[Vector3] = []
	for part in parts:
		sheets.append(part.sheet)
		places.append(Vector3(part.middle.x, 0.0, part.middle.y))
	_replace(target, sheets, places)
	for i in parts.size():
		if parts[i].filled != null:
			pieces[pieces.size() - parts.size() + i].set_filled(parts[i].filled)


## Dry every piece on the open bench.
func dry(seconds: float) -> void:
	for piece in pieces:
		if piece.filled != null:
			piece.filled.dry(seconds)
		else:
			piece.sheet.dry(seconds, false)
		piece.refresh_state()


## Set the moisture of every cell of every piece, for the preview's slider.
func set_moisture(value: float) -> void:
	for piece in pieces:
		piece.sheet.moisture.fill(value)
		piece.refresh_state()


## Free a piece whose sheet went to another one.
func drop_piece(piece: SheetMesh) -> void:
	pieces.erase(piece)
	remove_child(piece)
	piece.queue_free()


## Put a stamped piece on the bench with the middle of the stamp at `at`.
func add_stamped(stamped: StampedPiece, at: Vector3) -> SheetMesh:
	var piece := _add_piece(stamped.lower, at)
	piece.set_filled(stamped)
	return piece


func _add_piece(sheet: SheetModel, at: Vector3) -> SheetMesh:
	var piece := SheetMesh.new()
	add_child(piece)
	piece.position = Vector3(at.x, 0.0, at.z)
	piece.rotation = Vector3(0.0, PI, 0.0)
	piece.set_sheet(sheet)
	# Drawn SEAM smaller, about its center, so two pieces that meet show a gap; a
	# piece shorter than the seam is drawn at half its size, never at none.
	piece.scale = Vector3(
		1.0 - minf(SEAM / sheet.width(), 0.5), 1.0, 1.0 - minf(SEAM / sheet.length(), 0.5)
	)
	pieces.append(piece)
	return piece


func _local(piece: SheetMesh, point: Vector2) -> Vector2:
	# Without the drawn scale (SEAM), so lines are measured on the piece itself.
	var local := (
		piece.global_transform.orthonormalized().affine_inverse() * Vector3(point.x, 0.0, point.y)
	)
	return Vector2(local.x, local.z)


## The piece that the most of the line lies over, or null.
func _piece_under(a: Vector2, b: Vector2) -> SheetMesh:
	var under := _pieces_under(a, b)
	return under[0] if not under.is_empty() else null


## The pieces that the line lies over, the one it lies over most first.
func _pieces_under(a: Vector2, b: Vector2) -> Array[SheetMesh]:
	var under: Array[SheetMesh] = []
	if not CutLine.long_enough(a, b):
		return under
	var covered := {}
	for piece in pieces:
		var length := CutLine.overlap(piece.sheet, _local(piece, a), _local(piece, b))
		if length > 0.0:
			covered[piece] = length
			under.append(piece)
	under.sort_custom(func(p: SheetMesh, q: SheetMesh) -> bool: return covered[p] > covered[q])
	return under


func _piece_at(point: Vector2) -> SheetMesh:
	# The dough of a piece with filling is not its grid: it has holes or a round outline.
	for piece in pieces:
		if piece.filled != null and piece.filled.has_point(_local(piece, point)):
			return piece
	# What is drawn under the pointer comes first; a press in the gap between two pieces
	# (SEAM) still takes one.
	for piece in pieces:
		if piece.filled != null:
			continue
		var drawn := piece.to_local(Vector3(point.x, 0.0, point.y))
		var outline_point := Vector2(drawn.x, drawn.z)
		if piece.sheet.pinched:
			var size := Vector2(piece.sheet.width(), piece.sheet.length())
			outline_point = SheetVisual.flat_outline_point(outline_point, size)
		if WavyEdge.has_point(piece.sheet, outline_point):
			return piece
	for piece in pieces:
		if (
			piece.filled == null
			and not piece.sheet.pinched
			and WavyEdge.has_point(piece.sheet, _local(piece, point))
		):
			return piece
	return null


## Show what a release would cut now.
func _show_cut() -> void:
	if _tool == Tool.MULTI_WHEEL:
		_show_tracks()
	else:
		_show_ruler()


## Stand the cutter at the pointer with a track from the press behind each wheel. Each wheel
## stands on the line that it will cut in the piece that it lies over most; a wheel beside the
## dough keeps the spacing from the piece that all the wheels lie over most.
func _show_tracks() -> void:
	var b := CutLine.along_end(_press, _pointer)
	var xs := PackedFloat64Array()
	for wheel in MultiWheelCutter.WHEELS:
		xs.append(_press.x + MultiWheelCutter.offset(wheel, wheel_spacing * SPACING_STEP))
	var beside := xs.duplicate()
	var most := 0.0
	var most_under := PackedFloat64Array()
	most_under.resize(MultiWheelCutter.WHEELS)
	var top := 0.0
	for piece in pieces:
		var lines := _wheel_lines(piece, _press, b)
		var total := 0.0
		for wheel in lines.size():
			var la := _local(piece, lines[wheel][0])
			var covered := CutLine.overlap(piece.sheet, la, _local(piece, lines[wheel][1]))
			total += covered
			if covered > most_under[wheel]:
				most_under[wheel] = covered
				xs[wheel] = lines[wheel][0].x
		if total > 0.0:
			top = maxf(top, piece.sheet.thickest())
		if total > most:
			most = total
			for wheel in lines.size():
				beside[wheel] = lines[wheel][0].x
	for wheel in xs.size():
		if most_under[wheel] == 0.0:
			xs[wheel] = beside[wheel]
	var middle := xs[MultiWheelCutter.WHEELS / 2]
	for wheel in xs.size():
		xs[wheel] -= middle
	_multi_wheel.set_wheels(xs)
	_multi_wheel.set_track(_press.y - b.y, maxf(0.0, top - RULER_HEIGHT))
	_place_tool(_tool, Vector2(middle, b.y), 0.0)


## Lay the ruler from the press to the snapped pointer, with its edge on the line
## the tool will cut. A line along a piece snaps to that piece's column boundary,
## so what is drawn is where the sheet separates.
func _show_ruler() -> void:
	var a := _press
	var b := CutLine.snapped_end(_press, _pointer)
	var target := _piece_under(a, b)
	if target != null:
		var la := _local(target, a)
		var lb := _local(target, b)
		if not CutLine.runs_across(la, lb):
			var x := CutLine.line_at(target.sheet, la, lb)
			var frame := target.global_transform.orthonormalized()
			var ga := frame * Vector3(x, 0.0, la.y)
			var gb := frame * Vector3(x, 0.0, lb.y)
			a = Vector2(ga.x, ga.z)
			b = Vector2(gb.x, gb.z)
	var length := maxf(a.distance_to(b), 0.001)
	var along := (b - a) / length if a.distance_to(b) > 0.0 else Vector2(1.0, 0.0)
	var side := Vector2(-along.y, along.x)
	var middle := (a + b) * 0.5 + side * RULER_SIZE.x * 0.5
	_ruler.set_length(length)
	_ruler.position = Vector3(middle.x, RULER_HEIGHT + RULER_SIZE.y * 0.5, middle.y)
	_ruler.rotation = Vector3(0.0, atan2(along.x, along.y), 0.0)
	_ruler.show()
	_place_tool(_tool, b, _ruler.rotation.y)
