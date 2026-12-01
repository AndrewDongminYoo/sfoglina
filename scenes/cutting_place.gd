class_name CuttingPlace
extends Node3D

## The free place on the bench beside the machine where a finished sheet is laid
## out straight and cut with a knife against a ruler.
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
## - Without the knife, a press on a piece takes it; released off the bench, it is
##   gone, and released on the bench it goes back where it lay.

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
## A small kitchen knife: blade (thickness, height, length) and handle. It lies
## tilted about its length, so the blade shows from the camera above the bench.
const BLADE_SIZE := Vector3(0.0015, 0.022, 0.09)
const HANDLE_SIZE := Vector3(0.012, 0.016, 0.09)
const KNIFE_TILT := 0.7
## Height of the ruler's underside above the bench: on top of a thin sheet.
const RULER_HEIGHT := 0.001

## Where a laid-out sheet is centered, and the bench top, both in (X, Z).
var center := Vector2.ZERO
var bench := Rect2()
var pieces: Array[SheetMesh] = []
var selected: SheetMesh = null
var _ruler := MeasuringRuler.new()
var _knife := Node3D.new()
var _moving: SheetMesh = null
var _move_frames_left := 0
var _move_from := PackedVector3Array()
var _move_to := PackedVector3Array()
## The laid-out sheet's frame and size (width, length), for lines measured on it.
var _laid_frame := Transform3D.IDENTITY
var _laid_size := Vector2.ZERO
## Knife drag: true while it runs, the press, and the last pointer point.
var _cutting := false
var _press := Vector2.ZERO
var _pointer := Vector2.ZERO
## Piece drag: the piece, where it lay, the press, and the last pointer point.
var _dragged: SheetMesh = null
var _drag_start := Vector3.ZERO
var _drag_press := Vector2.ZERO
var _drag_pointer := Vector2.ZERO


func _init() -> void:
	_ruler.hide()
	add_child(_ruler)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.82, 0.83, 0.85)
	steel.metallic = 0.9
	steel.roughness = 0.2
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.2, 0.12)
	wood.roughness = 0.6
	# The tip is at the knife's origin, and the knife runs along +Z from it.
	for part in [
		[BLADE_SIZE, steel, BLADE_SIZE.z * 0.5],
		[HANDLE_SIZE, wood, BLADE_SIZE.z + HANDLE_SIZE.z * 0.5]
	]:
		var box := BoxMesh.new()
		box.size = part[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.material_override = part[1]
		mesh.position = Vector3(0.0, part[0].y * 0.5, part[2])
		_knife.add_child(mesh)
	_knife.hide()
	add_child(_knife)


## The knife follows the pointer at bench point `point` while it is taken and no
## cut runs; it hides when it is put down or the pointer leaves the bench. With no
## point (not finite), a taken knife stays where it is.
func hover(point: Vector2, knife_taken: bool) -> void:
	if _cutting:
		return
	if not knife_taken:
		_knife.hide()
	elif point.is_finite():
		if bench.has_point(point):
			_place_knife(point, 0.0)
		else:
			_knife.hide()


## The knife with its tip at `point` and its length at `yaw` about the vertical.
func _place_knife(point: Vector2, yaw: float) -> void:
	_knife.position = Vector3(point.x, RULER_HEIGHT, point.y)
	_knife.rotation = Vector3(0.0, yaw, KNIFE_TILT)
	_knife.show()


func has_pieces() -> bool:
	return not pieces.is_empty()


## True while a sheet moves here.
func moving() -> bool:
	return _move_frames_left > 0


## True while the knife or the hand holds something here.
func busy() -> bool:
	return _cutting or _dragged != null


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
	_moving = null
	_move_frames_left = 0
	_ruler.hide()
	_knife.hide()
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
		var other_low := other.global_position.x - other.sheet.width() * 0.5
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
func frame() -> void:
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


## A press at bench point `point` (not finite off the bench plane). With the knife
## it starts the ruler while any piece lies here; without it, a press on a piece
## takes the piece. Returns true when the press was taken.
func press(point: Vector2, knife: bool) -> bool:
	if not point.is_finite() or pieces.is_empty():
		return false
	if knife:
		_cutting = true
		_press = point
		_pointer = point
		_show_ruler()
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
	return true


func motion(point: Vector2) -> void:
	if _cutting and point.is_finite():
		_pointer = point
		_show_ruler()
	elif _dragged != null:
		_drag_pointer = point
		if point.is_finite():
			var moved := point - _drag_press
			_dragged.position = _drag_start + Vector3(moved.x, 0.0, moved.y)


## Let go: the knife cuts along the ruler, or the hand puts the piece down.
func release() -> void:
	if _cutting:
		_cutting = false
		_ruler.hide()
		if not moving():
			cut(_press, CutLine.snapped_end(_press, _pointer))
		# The knife is still in hand: it stays at the pointer.
		hover(_pointer, true)
	elif _dragged != null:
		var piece := _dragged
		_dragged = null
		if _drag_pointer.is_finite() and bench.has_point(_drag_pointer):
			piece.position = _drag_start
		else:
			if selected == piece:
				selected = null
			pieces.erase(piece)
			remove_child(piece)
			piece.queue_free()


## Cut the piece that the most of the line from `a` to `b` lies over. Returns true
## when it was cut.
## The pieces under the line are tried in that order, so a piece that cannot be
## cut there does not stop the knife on another one.
func cut(a: Vector2, b: Vector2) -> bool:
	for target in _pieces_under(a, b):
		var la := _local(target, a)
		var lb := _local(target, b)
		var cut_pieces := CutLine.cut(target.sheet, la, lb)
		if not cut_pieces.is_empty():
			_split(
				target,
				cut_pieces,
				CutLine.line_at(target.sheet, la, lb),
				CutLine.runs_across(la, lb)
			)
			return true
	return false


## Put the two pieces of `target` in its place, with the cut edge of each on the
## line. No other piece moves.
func _split(target: SheetMesh, cut_pieces: Array[SheetModel], line: float, across: bool) -> void:
	if selected == target:
		selected = null
	var axis := Vector3(0.0, 0.0, 1.0) if across else Vector3(1.0, 0.0, 0.0)
	var sizes := [cut_pieces[0].length(), cut_pieces[1].length()]
	if not across:
		sizes = [cut_pieces[0].width(), cut_pieces[1].width()]
	var frame_of := target.global_transform.orthonormalized()
	pieces.erase(target)
	remove_child(target)
	target.queue_free()
	_add_piece(cut_pieces[0], frame_of * (axis * (line - sizes[0] * 0.5)))
	_add_piece(cut_pieces[1], frame_of * (axis * (line + sizes[1] * 0.5)))


## Dry every piece on the open bench.
func dry(seconds: float) -> void:
	for piece in pieces:
		piece.sheet.dry(seconds, false)
		piece.refresh_state()


## Set the moisture of every cell of every piece, for the preview's slider.
func set_moisture(value: float) -> void:
	for piece in pieces:
		piece.sheet.moisture.fill(value)
		piece.refresh_state()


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
	for piece in pieces:
		var local := _local(piece, point)
		var sheet := piece.sheet
		if absf(local.x) <= sheet.width() * 0.5 and absf(local.y) <= sheet.length() * 0.5:
			return piece
	return null


## Lay the ruler from the press to the snapped pointer, with its edge on the line
## the knife will cut. A line along a piece snaps to that piece's column boundary,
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
	_place_knife(b, _ruler.rotation.y)
