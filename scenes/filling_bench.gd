class_name FillingBench
extends Node3D

## The work on filled pasta at the cutting place: filling, covering, pressing, and stamping.
##
## CuttingPlace owns the pieces and hands this node the pointer while one of TOOLS is in
## hand, and each piece that the empty hand lets go of. Points are (X, Z) on the bench plane,
## in world space. The dough state is in FilledSheet and StampedPiece, which a SheetMesh holds
## in `filled`.
## - The filling puts a dollop on a flat sheet, or takes one away.
## - A piece that is let go of over a sheet with filling covers it.
## - The pressing hand seals the dough that it is drawn over, from the press to the release.
## - The round stamp cuts one piece out at each press. The piece lies in its hole.
## - The straight cutters cut through both layers, and each part stays where it lay.

## Something happened or was refused. `event` is a key of LINES in filled_copy.gd.
signal noticed(event: String)

const TOOLS: Array[CuttingPlace.Tool] = [
	CuttingPlace.Tool.FILLING, CuttingPlace.Tool.PRESSING, CuttingPlace.Tool.ROUND_STAMP
]

## Returns where other things lie on the bench, as (X, Z) rectangles: the extruded bundles.
var bundle_areas := func() -> Array[Rect2]: return []
var _place: CuttingPlace
var _tools := FillingTools.new()
## The finger is down, and where it was last.
var _pressing := false
var _pointer := Vector2.ZERO


func _init(place: CuttingPlace) -> void:
	_place = place
	add_child(_tools)


func busy() -> bool:
	return _pressing


func hover(point: Vector2, taken: CuttingPlace.Tool) -> void:
	var model: Node3D = null
	match taken:
		CuttingPlace.Tool.FILLING:
			model = _tools.spoon
		CuttingPlace.Tool.PRESSING:
			model = _tools.finger
		CuttingPlace.Tool.ROUND_STAMP:
			model = _tools.stamp
	# With no point, a taken tool stays where it is.
	if model == null or point.is_finite():
		_tools.show_at(model, point if _place.bench.has_point(point) else Vector2.INF)


## A press with one of TOOLS in hand.
func press(point: Vector2, taken: CuttingPlace.Tool) -> void:
	match taken:
		CuttingPlace.Tool.FILLING:
			_fill(point)
		CuttingPlace.Tool.PRESSING:
			_pressing = true
			_pointer = point
			_start_press(point)
		CuttingPlace.Tool.ROUND_STAMP:
			_stamp(point)


func motion(point: Vector2) -> void:
	if not _pressing or not point.is_finite():
		return
	var from := _pointer
	_pointer = point
	_tools.show_at(_tools.finger, point if _place.bench.has_point(point) else Vector2.INF)
	var dry := false
	for piece in _place.pieces:
		var sheet := piece.filled as FilledSheet
		if sheet == null or sheet.cover == null:
			continue
		dry = (
			sheet.press(_local(piece, from), _local(piece, point)) == FilledSheet.Press.TOO_DRY
			or dry
		)
		piece.refresh_rings()
	if dry:
		noticed.emit("press_dry")


func release() -> void:
	_pressing = false


func clear() -> void:
	_pressing = false
	_tools.show_at(null, Vector2.INF)


func _local(piece: SheetMesh, point: Vector2) -> Vector2:
	return _place._local(piece, point)


func _fill(point: Vector2) -> void:
	var piece := _place._piece_at(point)
	if piece == null:
		noticed.emit("filling_miss")
		return
	if piece.filled is StampedPiece:
		noticed.emit("filling_covered")
		return
	if piece.sheet.pinched:
		noticed.emit("filling_pinched")
		return
	var local := _local(piece, point)
	var sheet := piece.filled as FilledSheet
	if sheet != null and sheet.take_dollop(local):
		piece.set_filled(null if sheet.dollops.is_empty() else sheet)
		noticed.emit("filling_taken")
		return
	if sheet == null:
		sheet = FilledSheet.new(piece.sheet)
	var reason := sheet.dollop_reason(local)
	if reason == "":
		sheet.add_dollop(local)
		piece.set_filled(sheet)
	noticed.emit(reason if reason != "" else "filled")


## Lay `piece` over the sheet with filling that it was let go of over, at `point`; `middle`
## is where its own middle was then. Returns true when it is a cover now, and no longer a
## piece. A refused piece stays as it is.
func cover_with(piece: SheetMesh, point: Vector2, middle: Vector2) -> bool:
	# A stamped piece lies close to its sheet, so a small move of it is no attempt to cover.
	if piece.filled is StampedPiece:
		return false
	var target := _filled_sheet_at(point, piece)
	if target == null:
		target = _filled_sheet_at(middle, piece)
	if target == null:
		return false
	var reason := "cover_filled"
	if piece.filled == null:
		reason = (target.filled as FilledSheet).cover_reason(piece.sheet)
	# Pieces on the bench do not move, so a cover over another one would hide it.
	var cells: Array[Rect2] = []
	if reason == "":
		cells = _cover_cells(target, piece)
	if reason == "" and _over_another(target, piece, cells):
		reason = "cover_over"
	# A part off the bench would be taken as a piece that the hand carries off and throws away.
	if reason == "" and _off_bench(cells):
		reason = "cover_off_bench"
	if reason != "":
		noticed.emit(reason)
		return false
	(target.filled as FilledSheet).lay_cover(piece.sheet)
	_place.drop_piece(piece)
	target.set_filled(target.filled)
	_place.selected = target
	noticed.emit("covered")
	return true


## Each cell of `cover`, laid over `target`, as a rectangle on the bench. The pieces lie square
## to the bench.
func _cover_cells(target: SheetMesh, cover: SheetMesh) -> Array[Rect2]:
	var frame := target.global_transform.orthonormalized()
	var points := (target.filled as FilledSheet).cover_points(cover.sheet)
	var half := Vector2(cover.sheet.cell_width, cover.sheet.cell_length) * 0.5
	var cells: Array[Rect2] = []
	for point in points:
		var a := frame * Vector3(point.x - half.x, 0.0, point.y - half.y)
		var b := frame * Vector3(point.x + half.x, 0.0, point.y + half.y)
		cells.append(Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)))
	return cells


## Cut the layers of `piece` along each of `lines`, which run on the bench plane, as a straight
## tool does. Returns true when any line cut.
func cut(piece: SheetMesh, lines: Array[PackedVector2Array], pinked := false) -> bool:
	if piece.filled is StampedPiece:
		for line in lines:
			if CutLine.covers(piece.sheet, _local(piece, line[0]), _local(piece, line[1])):
				noticed.emit("no_cut")
				break
		return false
	var covered := piece.filled.cover != null
	var whole := FilledSheet.Part.new()
	whole.sheet = piece.sheet
	whole.filled = piece.filled
	var parts: Array[FilledSheet.Part] = [whole]
	for line in lines:
		for i in parts.size():
			var a := _local(piece, line[0]) - parts[i].middle
			var b := _local(piece, line[1]) - parts[i].middle
			var halves := _halves(parts[i], a, b, pinked)
			if halves.is_empty():
				continue
			for half in halves:
				half.middle += parts[i].middle
			parts[i] = halves[0]
			parts.append(halves[1])
			break
	if parts.size() == 1:
		return false
	_place._replace_filled(piece, parts)
	if parts.any(_has_cut_filling):
		noticed.emit("cut_filling")
	elif covered:
		noticed.emit("cut")
	return true


func _halves(
	part: FilledSheet.Part, a: Vector2, b: Vector2, pinked: bool
) -> Array[FilledSheet.Part]:
	var parts: Array[FilledSheet.Part] = []
	if not CutLine.covers(part.sheet, a, b):
		return parts
	if part.filled == null:
		# The side of an earlier cut with no filling is a plain sheet.
		var line_at := CutLine.line_at(part.sheet, a, b)
		var across := CutLine.runs_across(a, b)
		var axis := Vector2(0.0, 1.0) if across else Vector2(1.0, 0.0)
		var sheets := CutLine.cut(part.sheet, a, b, pinked)
		for i in sheets.size():
			var plain := FilledSheet.Part.new()
			plain.sheet = sheets[i]
			var size := sheets[i].length() if across else sheets[i].width()
			plain.middle = axis * (line_at + size * (i - 0.5))
			parts.append(plain)
		return parts
	var line := CutLine.line_at(part.sheet, a, b)
	var halves := part.filled.cut(CutLine.runs_across(a, b), line, pinked)
	for half in halves:
		if not WavyEdge.has_room(half.sheet):
			return parts
		if half.filled != null and half.filled.cover != null:
			if not WavyEdge.has_room(half.filled.cover):
				return parts
	return halves


static func _has_cut_filling(part: FilledSheet.Part) -> bool:
	return part.filled != null and part.filled.open_seam() == "cut"


## True when a cell of the cover reaches past the bench.
func _off_bench(cells: Array[Rect2]) -> bool:
	var bench := _place.bench.grow(1e-6)
	for cell in cells:
		if not bench.encloses(cell):
			return true
	return false


## True when the `cells` of `cover`, laid over `target`, lie over a third piece or a bundle.
## Each cell is checked as a whole. The pieces of a cut grid lie edge to edge, so the cover may
## reach over the edge of the piece beside it by one cell.
func _over_another(target: SheetMesh, cover: SheetMesh, cells: Array[Rect2]) -> bool:
	for rect: Rect2 in bundle_areas.call():
		for cell in cells:
			if cell.intersects(rect):
				return true
	var half := Vector2(target.sheet.width(), target.sheet.length()) * 0.5
	var near := Vector2(target.sheet.cell_width, target.sheet.cell_length) + Vector2.ONE * 1e-4
	var allowed := Rect2(-half - near, (half + near) * 2.0)
	for other in _place.pieces:
		if other == target or other == cover:
			continue
		for cell in cells:
			var over := Rect2(_local(target, cell.position), Vector2.ZERO)
			if allowed.encloses(over.expand(_local(target, cell.end))):
				continue
			var a := _local(other, cell.position)
			var local := Rect2(a, Vector2.ZERO).expand(_local(other, cell.end))
			if (
				other.filled.dough_in_rect(local)
				if other.filled != null
				else DoughLayers.dough_in(other.sheet, Vector2.ZERO, local)
			):
				return true
	return false


## The sheet with filling, covered or not, that lies at `point`, other than `besides`.
func _filled_sheet_at(point: Vector2, besides: SheetMesh) -> SheetMesh:
	for piece in _place.pieces:
		if piece != besides and piece.filled is FilledSheet:
			if piece.filled.has_point(_local(piece, point)):
				return piece
	return null


func _start_press(point: Vector2) -> void:
	var piece := _place._piece_at(point)
	if piece != null and piece.filled is StampedPiece:
		noticed.emit("press_stamped")
	elif piece != null and (piece.filled == null or piece.filled.cover == null):
		noticed.emit("press_uncovered")
	motion(point)


func _stamp(point: Vector2) -> void:
	var target: SheetMesh = null
	for piece in _place.pieces:
		var layers := piece.filled as FilledSheet
		if layers != null and layers.cover != null:
			var local := _local(piece, point)
			if layers.has_point(local) or layers.in_hole(local):
				target = piece
	if target == null:
		noticed.emit("stamp_uncovered" if _place._piece_at(point) != null else "stamp_off")
		return
	var sheet := target.filled as FilledSheet
	var at := _local(target, point)
	var reason := sheet.stamp_reason(at)
	if reason != "":
		noticed.emit(reason)
		return
	var stamped := sheet.stamp(at)
	target.set_filled(sheet)
	var frame_of := target.global_transform.orthonormalized()
	_place.selected = _place.add_stamped(stamped, frame_of * Vector3(at.x, 0.0, at.y))
	noticed.emit("stamped" if stamped.is_sound() else "stamped_" + stamped.seam_reason)
