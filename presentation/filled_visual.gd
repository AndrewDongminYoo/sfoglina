class_name FilledVisual
extends Node3D

## Draws what a SheetMesh does not: the filling, the cover with its bulges, and a stamped
## piece. It reads a DoughLayers and keeps no state of the dough.
##
## Over each dollop lies a bulge, a round part of the cover that is drawn on top of the flat
## one. Where the ring is open, air holds the cover up to BULGE_RADIUS; where it is sealed,
## the cover goes down to the lower sheet right beside the filling. A cut edge is joined but
## keeps its air, so the piece is only puffy.

const BULGE_HEIGHT := 0.0065
const BULGE_RADIUS := 0.024
const BULGE_RINGS := 14
const BULGE_SIDES := DoughLayers.RING_PLACES
## Where the cover comes down to the lower sheet: beside a sealed and beside an open place.
const SEALED_FOOT := 0.0135
const OPEN_FOOT := 0.023
## The dough that the finger pushed aside.
const RIDGE := 0.0006
## Shade of the dough where the finger pressed the two layers together.
const PRESSED := Color(0.86, 0.78, 0.62)
## A bulge lies this far above the flat cover, so that the two do not flicker.
const CLEARANCE := 0.0001
## How far an open seam lifts the edge of a stamped piece.
const SEAM_LIFT := 0.002
## How far the cover draws back from the edge there, and how wide the dark slit in front of it
## is. So the open seam shows from above too, on whichever side it is.
const SEAM_PULL := 0.011
const SEAM_SLIT := 0.004
const PIECE_RINGS := 16
## A stamped piece is drawn this much smaller than its hole, so the cut shows around it.
const PIECE_SCALE := 0.975

var _layers: DoughLayers
var _cover_mesh: SheetMesh = null
var _bulges: Array[MeshInstance3D] = []
## Sealed places of each dollop when its bulge was drawn.
var _drawn: Array[int] = []


func build(piece: SheetMesh) -> void:
	_layers = piece.filled
	if _layers is StampedPiece:
		_build_piece(piece)
		return
	var sheet := _layers as FilledSheet
	piece.holes = sheet.holes.duplicate()
	for dollop in sheet.dollops:
		_add_filling(dollop, _on_sheet.bind(sheet, dollop.at))
	if sheet.cover == null:
		return
	_cover_mesh = SheetMesh.new()
	add_child(_cover_mesh)
	for hole in sheet.holes:
		_cover_mesh.holes.append(hole - sheet.cover_at)
	_cover_mesh.set_sheet(sheet.cover)
	_cover_mesh.position = Vector3(sheet.cover_at.x, sheet.lower.thickest(), sheet.cover_at.y)
	for dollop in sheet.dollops:
		var bulge := _add_mesh(_to_mesh(bulge_arrays(sheet, dollop)), _cover_mesh.material_override)
		_bulges.append(bulge)
		_drawn.append(dollop.sealed.count(1))


## Draw the bulges again whose rings have changed.
func refresh_rings() -> void:
	for i in _bulges.size():
		var count := _layers.dollops[i].sealed.count(1)
		if count != _drawn[i]:
			_drawn[i] = count
			_bulges[i].mesh = _to_mesh(bulge_arrays(_layers, _layers.dollops[i]))


func refresh_state() -> void:
	if _cover_mesh != null:
		_cover_mesh.refresh_state()


func _add_mesh(mesh: Mesh, surface: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = surface
	add_child(part)
	return part


static func _to_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_filling(dollop: DoughLayers.Dollop, bounds: Callable) -> void:
	var filling := _add_mesh(FillingMesh.build(bounds), FillingMesh.material())
	filling.name = "Filling%d" % get_child_count()
	var height := DoughCutout.thickness_at(_layers.lower, dollop.at - _layers.lower_at)
	filling.position = Vector3(dollop.at.x, height, dollop.at.y)


## A tool that cut a dollop leaves the rest of it beside the hole or the straight edge.
static func _on_sheet(point: Vector2, sheet: FilledSheet, middle: Vector2) -> Vector2:
	var half := Vector2(sheet.lower.width(), sheet.lower.length()) * 0.5
	point = (point + middle).clamp(-half, half) - middle
	for hole in sheet.holes:
		var from_hole := point + middle - hole
		if from_hole.length() < DoughCutout.RADIUS + DoughCutout.DEPTH:
			return hole + from_hole.normalized() * (DoughCutout.RADIUS + DoughCutout.DEPTH) - middle
	return point


static func _inside_piece(point: Vector2, middle: Vector2) -> Vector2:
	return (point + middle).limit_length(DoughCutout.RADIUS - DoughCutout.DEPTH) - middle


## 1 where the ring of `dollop` is open in the direction `way`, 0 where it is sealed, and
## between the two beside the end of an open part.
static func openness(dollop: DoughLayers.Dollop, way: Vector2) -> float:
	var at := fposmod(way.angle() / TAU * DoughLayers.RING_PLACES, DoughLayers.RING_PLACES)
	var place := floori(at)
	var a := 1.0 - dollop.sealed[place % DoughLayers.RING_PLACES]
	var b := 1.0 - dollop.sealed[(place + 1) % DoughLayers.RING_PLACES]
	return lerpf(a, b, at - place)


## Height of the cover over where it lies flat, `distance` from the middle of a dollop.
static func bulge_height(distance: float, open: float) -> float:
	var foot := lerpf(SEALED_FOOT, OPEN_FOOT, open)
	var dome := BULGE_HEIGHT * (1.0 - smoothstep(0.004, foot, distance))
	var ridge := sin(PI * clampf((distance - SEALED_FOOT - 0.001) / 0.008, 0.0, 1.0))
	return dome + RIDGE * ridge * (1.0 - open)


## Color of the cover `distance` from the middle of a dollop.
static func _shade(distance: float, open: float) -> Color:
	var band := smoothstep(0.0105, 0.0125, distance) * (1.0 - smoothstep(0.017, 0.021, distance))
	return Color.WHITE.lerp(PRESSED, band * (1.0 - open))


## The part of the cover over `dollop`, in the frame of the layers.
static func bulge_arrays(layers: DoughLayers, dollop: DoughLayers.Dollop) -> Array:
	var cover := layers.cover
	var base := layers.lower.thickest() + CLEARANCE
	var points: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	var through := SheetVisual.opacity(cover.thickest())
	for ring in BULGE_RINGS + 1:
		points.append(PackedVector3Array())
		colors.append(PackedColorArray())
	var drawn := PackedByteArray()
	for side in BULGE_SIDES:
		var way := Vector2.from_angle(TAU * side / BULGE_SIDES)
		var open := openness(dollop, way)
		var span := _dough_span(layers, dollop.at, way)
		drawn.append(int(span.y > span.x))
		for ring in BULGE_RINGS + 1:
			var distance := clampf(BULGE_RADIUS * ring / BULGE_RINGS, span.x, span.y)
			var at := dollop.at + way * distance
			var height := bulge_height(distance, open)
			if span.y < BULGE_RADIUS:
				height *= smoothstep(0.0, 0.004, span.y - distance)
			if span.x > 0.0:
				height *= smoothstep(0.0, 0.004, distance - span.x)
			height += base + DoughCutout.thickness_at(cover, at - layers.cover_at)
			points[ring].append(Vector3(at.x, height, at.y))
			var color := _shade(distance, open)
			color.a = lerpf(through, 1.0, smoothstep(0.006, 0.0105, distance))
			colors[ring].append(color)
	var out := DoughCutout.empty_arrays()
	_add_rings(out, points, colors, cover, layers.cover_at, drawn)
	return out


## Where the cover over a dollop starts and ends from `from` in the direction `way`, up to
## BULGE_RADIUS. It starts after 0 when a stamp cut a hole into the dollop, and the two are
## the same when no dough lies on that way.
static func _dough_span(layers: DoughLayers, from: Vector2, way: Vector2) -> Vector2:
	var start := 0.0
	while start < BULGE_RADIUS and not layers.two_layers_at(from + way * (start + 0.001)):
		start += 0.001
	if start >= BULGE_RADIUS:
		return Vector2(BULGE_RADIUS, BULGE_RADIUS)
	var reach := start
	# The teeth of a wavy side reach inside the cut line.
	var teeth := WavyEdge.DEPTH if layers.lower.wavy.has(1) else 0.0
	while reach < BULGE_RADIUS:
		if not layers.two_layers_at(from + way * (reach + 0.001)):
			return Vector2(start, maxf(start, reach - teeth))
		reach += 0.001
	return Vector2(start, BULGE_RADIUS)


## Add the upper side of a surface given as closed rings of points from the middle out. With no
## `colors` it is plain dough. With `drawn`, a 0 there leaves out the part beside that side.
static func _add_rings(
	out: Array,
	points: Array[PackedVector3Array],
	colors: Array[PackedColorArray],
	sheet: SheetModel,
	middle: Vector2,
	drawn := PackedByteArray()
) -> void:
	var sides := points[0].size()
	var normals: Array[PackedVector3Array] = []
	for ring in points.size():
		var line := PackedVector3Array()
		for side in sides:
			# The middle has no ring of its own to measure across.
			var across_ring := maxi(ring, 1)
			var across := points[across_ring][(side + 1) % sides] - points[across_ring][side - 1]
			var out_ring := mini(ring + 1, points.size() - 1)
			var outward := points[out_ring][side] - points[maxi(ring - 1, 0)][side]
			var normal := across.cross(outward)
			line.append(normal.normalized() if normal.length() > 1e-12 else Vector3.UP)
		if ring == 0:
			line.fill(Vector3.UP)
		normals.append(line)
	for ring in points.size() - 1:
		for side in sides:
			var next := (side + 1) % sides
			if not drawn.is_empty() and (drawn[side] == 0 or drawn[next] == 0):
				continue
			for corner: Vector2i in [
				Vector2i(ring, side),
				Vector2i(ring + 1, side),
				Vector2i(ring + 1, next),
				Vector2i(ring, side),
				Vector2i(ring + 1, next),
				Vector2i(ring, next),
			]:
				var point := points[corner.x][corner.y]
				DoughCutout.add_point(
					out,
					point,
					normals[corner.x][corner.y],
					DoughCutout.uv_at(sheet, Vector2(point.x, point.z) - middle),
					-1.0,
					colors[corner.x][corner.y] if not colors.is_empty() else Color.WHITE
				)


func _build_piece(piece: SheetMesh) -> void:
	var stamped := _layers as StampedPiece
	scale = Vector3(PIECE_SCALE, 1.0, PIECE_SCALE)
	for dollop in stamped.dollops:
		_add_filling(dollop, _inside_piece.bind(dollop.at))
	_add_mesh(_to_mesh(_piece_lower(stamped)), piece.material_override)
	_cover_mesh = SheetMesh.new()
	add_child(_cover_mesh)
	_cover_mesh.set_sheet(stamped.cover)
	_cover_mesh.mesh = _to_mesh(piece_cover(stamped))
	if not stamped.is_sound():
		var gap := StandardMaterial3D.new()
		gap.albedo_color = Color(0.2, 0.11, 0.05)
		gap.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_mesh(_to_mesh(_slit_arrays(stamped)), gap).name = "OpenSeam"


static func _piece_lower(stamped: StampedPiece) -> Array:
	var out := DoughCutout.empty_arrays()
	var points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var rim := DoughCutout.outline()
	low.resize(rim.size())
	for point in rim:
		var top := DoughCutout.thickness_at(stamped.lower, point - stamped.lower_at)
		points[0].append(Vector3(0.0, top, 0.0))
		points[1].append(Vector3(point.x, top, point.y))
		high.append(top)
		uvs.append(DoughCutout.uv_at(stamped.lower, point - stamped.lower_at))
	_add_rings(out, points, [], stamped.lower, stamped.lower_at)
	DoughCutout.add_wall(out, rim, low, high, uvs)
	return out


## 1 where the edge of the dough does not hold in the direction `way` from `dollop`, 0 where it
## does, and between the two beside the end of an open part.
static func _looseness(dollop: DoughLayers.Dollop, way: Vector2) -> float:
	var at := fposmod(way.angle() / TAU * DoughLayers.RING_PLACES, DoughLayers.RING_PLACES)
	var place := floori(at)
	var a := float(not dollop.holds(place % DoughLayers.RING_PLACES))
	var b := float(not dollop.holds((place + 1) % DoughLayers.RING_PLACES))
	return lerpf(a, b, at - place)


## How far the seam is open at `point` of a stamped piece, from 0 to 1.
static func seam_open(stamped: StampedPiece, point: Vector2) -> float:
	if stamped.is_sound():
		return 0.0
	var open := 0.0
	for dollop in stamped.dollops:
		var way := point - dollop.at
		var distance := way.length()
		if dollop.at.length() + DoughLayers.DOLLOP_RADIUS > DoughLayers.STAMP_RADIUS - 1e-6:
			open = maxf(open, 1.0 - smoothstep(DoughLayers.DOLLOP_RADIUS, 0.022, distance))
		elif distance > 0.0:
			open = maxf(open, _looseness(dollop, way) * smoothstep(0.012, 0.028, distance))
	return open


## Underside of the cover of a stamped piece at `point`.
static func _cover_bottom(stamped: StampedPiece, point: Vector2) -> float:
	var bulge := 0.0
	for dollop in stamped.dollops:
		var way := point - dollop.at
		bulge = maxf(bulge, bulge_height(way.length(), openness(dollop, way)))
	return stamped.lower.thickest() + bulge + seam_open(stamped, point) * SEAM_LIFT


## The edge of the cover of a stamped piece.
static func _cover_rim(stamped: StampedPiece) -> PackedVector2Array:
	var rim := DoughCutout.outline()
	for k in rim.size():
		rim[k] -= rim[k].normalized() * SEAM_PULL * seam_open(stamped, rim[k])
	return rim


static func piece_cover(stamped: StampedPiece) -> Array:
	var out := DoughCutout.empty_arrays()
	var cover := stamped.cover
	var rim := _cover_rim(stamped)
	var points: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var through := SheetVisual.opacity(cover.thickest())
	for ring in PIECE_RINGS + 1:
		points.append(PackedVector3Array())
		colors.append(PackedColorArray())
		for tip in rim:
			var point := tip * ring / PIECE_RINGS
			var bottom := _cover_bottom(stamped, point)
			var top := bottom + DoughCutout.thickness_at(cover, point - stamped.cover_at)
			points[ring].append(Vector3(point.x, top, point.y))
			var color := Color.WHITE
			var nearest := INF
			for dollop in stamped.dollops:
				var way := point - dollop.at
				color *= _shade(way.length(), openness(dollop, way))
				nearest = minf(nearest, way.length())
			# The filling shows through the cover, as on the sheet.
			color.a = lerpf(through, 1.0, smoothstep(0.006, 0.0105, nearest))
			colors[ring].append(color)
			if ring == PIECE_RINGS:
				low.append(bottom)
				high.append(top)
				uvs.append(DoughCutout.uv_at(cover, point - stamped.cover_at))
	_add_rings(out, points, colors, cover, stamped.cover_at)
	DoughCutout.add_wall(out, rim, low, high, uvs)
	return out


## The dark inside of an open seam: a band from under the edge of the cover out to the slit in
## front of it. It has no width where the seam is closed.
static func _slit_arrays(stamped: StampedPiece) -> Array:
	var out := DoughCutout.empty_arrays()
	var points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var base := stamped.lower.thickest()
	var edge := DoughCutout.outline()
	var rim := _cover_rim(stamped)
	for k in rim.size():
		var tip := rim[k]
		var open := seam_open(stamped, edge[k])
		var inner := tip - tip.normalized() * 0.002
		var outer := tip + tip.normalized() * SEAM_SLIT * open
		points[0].append(Vector3(inner.x, base + SEAM_LIFT * seam_open(stamped, tip), inner.y))
		points[1].append(Vector3(outer.x, base + CLEARANCE * open, outer.y))
	_add_rings(out, points, [], stamped.lower, stamped.lower_at)
	return out
