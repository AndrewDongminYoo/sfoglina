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
##   PIECE_GAP apart, and the pieces past the cut move PIECE_GAP on with them; when
##   that would push a piece off the bench, the other side moves, and with no room
##   on either side no gap opens.
## - Without the knife, a press on a piece takes it; released off the bench, it is
##   gone, and released on the bench it goes back where it lay.

const LAY_OUT_FRAMES := 45
## How high the hands carry the sheet on the way.
const LAY_OUT_LIFT := 0.05
## Gap between two pieces after a cut, so the cut shows.
const PIECE_GAP := 0.01
## Gap between a sheet laid out and the pieces already here.
const LAY_OUT_GAP := 0.03
## A plain straight edge, with no marks: the player judges sizes by eye.
const RULER_SIZE := Vector2(0.03, 0.003)
const KNIFE_SIZE := Vector3(0.0015, 0.025, 0.08)
## Height of the ruler's underside above the bench: on top of a thin sheet.
const RULER_HEIGHT := 0.001

## Where a laid-out sheet is centered, and the bench top, both in (X, Z).
var center := Vector2.ZERO
var bench := Rect2()
var pieces: Array[SheetMesh] = []
var _ruler := MeshInstance3D.new()
var _knife := MeshInstance3D.new()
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
	var ruler_material := StandardMaterial3D.new()
	ruler_material.albedo_color = Color(0.78, 0.79, 0.8)
	ruler_material.metallic = 0.6
	ruler_material.roughness = 0.35
	_ruler.mesh = BoxMesh.new()
	_ruler.material_override = ruler_material
	_ruler.hide()
	add_child(_ruler)
	var knife_material := StandardMaterial3D.new()
	knife_material.albedo_color = Color(0.25, 0.26, 0.28)
	knife_material.metallic = 0.8
	knife_material.roughness = 0.3
	var blade := BoxMesh.new()
	blade.size = KNIFE_SIZE
	_knife.mesh = blade
	_knife.material_override = knife_material
	_knife.hide()
	add_child(_knife)


func has_pieces() -> bool:
	return not pieces.is_empty()


## True while a sheet moves here.
func moving() -> bool:
	return _move_frames_left > 0


## True while the knife or the hand holds something here.
func busy() -> bool:
	return _cutting or _dragged != null


func clear() -> void:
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
	_laid_frame = piece.global_transform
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
		_knife.hide()
		if not moving():
			cut(_press, CutLine.snapped_end(_press, _pointer))
	elif _dragged != null:
		var piece := _dragged
		_dragged = null
		if _drag_pointer.is_finite() and bench.has_point(_drag_pointer):
			piece.position = _drag_start
		else:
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
## line and a gap between them. The pieces on the far side of the line move the
## gap on with the far piece; when that would push one off the bench, the near
## side moves instead, and when neither side has room, no gap opens.
func _split(target: SheetMesh, cut_pieces: Array[SheetModel], line: float, across: bool) -> void:
	var axis := Vector3(0.0, 0.0, 1.0) if across else Vector3(1.0, 0.0, 0.0)
	var sizes := [cut_pieces[0].length(), cut_pieces[1].length()]
	if not across:
		sizes = [cut_pieces[0].width(), cut_pieces[1].width()]
	var frame_of := target.global_transform
	pieces.erase(target)
	remove_child(target)
	target.queue_free()
	var places := {}
	for side in [1.0, -1.0, 0.0]:
		var gap: float = PIECE_GAP * absf(side)
		var first: Vector3 = (
			frame_of * (axis * (line - sizes[0] * 0.5 - (gap if side < 0.0 else 0.0)))
		)
		var rest: Vector3 = (
			frame_of * (axis * (line + sizes[1] * 0.5 + (gap if side > 0.0 else 0.0)))
		)
		places = {"first": first, "rest": rest, "moved": {}}
		var fits := _on_bench(first, cut_pieces[0]) and _on_bench(rest, cut_pieces[1])
		for other in pieces:
			var past := (frame_of.affine_inverse() * other.global_position).dot(axis) - line
			if side != 0.0 and past * side > 0.0:
				var moved: Vector3 = (
					other.global_position + frame_of.basis * axis * PIECE_GAP * side
				)
				places["moved"][other] = moved
				fits = fits and _on_bench(moved, other.sheet)
		if fits or side == 0.0:
			break
	for other in places["moved"]:
		other.global_position = places["moved"][other]
	_add_piece(cut_pieces[0], places["first"])
	_add_piece(cut_pieces[1], places["rest"])


## True when a piece of `sheet` centered at `center` lies on the bench.
func _on_bench(center: Vector3, sheet: SheetModel) -> bool:
	var half := Vector2(sheet.width(), sheet.length()) * 0.5
	var area := Rect2(Vector2(center.x, center.z) - half, half * 2.0)
	return bench.grow(1e-6).encloses(area)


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
	pieces.append(piece)
	return piece


func _local(piece: SheetMesh, point: Vector2) -> Vector2:
	var local := piece.to_local(Vector3(point.x, 0.0, point.y))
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
			var ga := target.to_global(Vector3(x, 0.0, la.y))
			var gb := target.to_global(Vector3(x, 0.0, lb.y))
			a = Vector2(ga.x, ga.z)
			b = Vector2(gb.x, gb.z)
	var length := maxf(a.distance_to(b), 0.001)
	var along := (b - a) / length if a.distance_to(b) > 0.0 else Vector2(1.0, 0.0)
	var side := Vector2(-along.y, along.x)
	var middle := (a + b) * 0.5 + side * RULER_SIZE.x * 0.5
	(_ruler.mesh as BoxMesh).size = Vector3(RULER_SIZE.x, RULER_SIZE.y, length)
	_ruler.position = Vector3(middle.x, RULER_HEIGHT + RULER_SIZE.y * 0.5, middle.y)
	_ruler.rotation = Vector3(0.0, atan2(along.x, along.y), 0.0)
	_ruler.show()
	_knife.position = Vector3(b.x, RULER_HEIGHT + KNIFE_SIZE.y * 0.5, b.y)
	_knife.rotation = _ruler.rotation
	_knife.show()
