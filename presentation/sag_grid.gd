class_name SagGrid
extends RefCounted

## Shape of a lifted sheet, as a strip: the sheet bends only across the held edge
## and stays straight along it.
##
## One chain of nodes runs across the held edge, through the middle of the sheet.
## XPBD solves that chain, and every parallel grid line takes its profile. A full
## 2D cloth crumpled when a patch was lifted, stretched by half when part of an
## edge was lifted, and folded over itself when a long edge was lifted; fixing that
## needs self-collision, and PRODUCT.md section 6 does not ask for full dough
## physics. Lifting a corner or a part of an edge waits for a later experiment.
##
## Bending stiffness comes from the model on every refresh, so this grid keeps no
## copy of dough state. Wet or thin dough bends easily; drying dough stiffens.
## The bench is the plane y = 0.

enum Edge { FIRST_ROW, LAST_ROW, FIRST_COLUMN, LAST_COLUMN }

const NODE_SPACING := 0.005
## A press farther than this from every outline node misses the sheet.
const GRAB_REACH := 0.015
const GRAVITY := -9.8
## Each step() runs this many substeps. Short substeps hold a long chain at its
## length far better than more iterations on one long step.
const SUBSTEPS := 8
const ITERATIONS := 20
const DAMPING := 0.98
## Friction coefficient of floured dough on the board, and the height below which a
## node counts as resting on it.
const BENCH_FRICTION := 0.6
const CONTACT_HEIGHT := 1e-5
## Below this height, neighbors keep at least ORDER_GAP of their spacing apart.
const ORDER_BAND := 0.004
const ORDER_GAP := 0.5
## Fastest the hand raises or lowers the held edge, in meters per second.
const MAX_LIFT_SPEED := 0.25
## The held edge rises at most this fraction of the span across it. Higher, the
## held edge is pulled in past the middle and the strip folds over itself.
const LIFT_CAP_FRACTION := 1.0 / 3.0
## A hand rarely lifts a sheet edge higher than this. On a long rolled sheet the
## fraction alone allowed 12 cm, and the hanging part stretched by almost 9%.
const MAX_HAND_LIFT := 0.06
## Node mass is proportional to thickness * spacing, relative to these. Both mass
## and stiffness scale with the spacing, so the shape does not depend on it.
const REFERENCE_THICKNESS := 0.003
const REFERENCE_SPACING := 0.01
## Bending stiffness k = BEND_MODULUS * (t / h)^3 * exp(DRY_STIFFENING * (1 - m)),
## for thickness t, node spacing h and moisture m. The midpoint deviation of a bend
## of fixed curvature grows with h^2, so k must grow as 1 / h^3 to keep the energy.
## Tuning values, chosen so that a sheet at the white-pattern stage lifts off the
## bench over a visibly longer span than a fresh sheet of the same thickness.
const BEND_MODULUS := 2.0e5
const DRY_STIFFENING := 8.0
## Bending stiffness of a broken line: next to nothing, so it acts as a hinge.
const BROKEN_STIFFNESS := 1.0
## Below the roller gap the rollers still guide the sheet straight down for this
## far; past it the sheet hangs free.
const EXIT_GUIDE := 0.012
## Least share of dough a grid line counts as, so a line with no dough under it
## still has a small mass and stiffness and never divides by zero.
const MIN_DOUGH_SHARE := 0.05

var sheet: SheetModel
## Grid node count across (X) and along (Z) the sheet.
var columns: int
var rows: int
var rest: PackedVector3Array
var position: PackedVector3Array
## Local Z offset of a flat sheet's rest layout. The machine moves a sheet that is
## not in it in front of the gap; the rest layout itself stays centered for UVs.
var lay_offset := 0.0
## True while the sheet runs through the roller gap (see feed()).
var feeding: bool:
	get:
		return _feeding

## The chain: node k lies on grid line k counted from the held edge. `along` is
## the distance from the held edge's rest line into the sheet; `height` is Y.
var _edge := Edge.FIRST_ROW
var _holding := false
var _lift := 0.0
var _target_lift := 0.0
var _along := PackedFloat32Array()
var _height := PackedFloat32Array()
var _previous_along := PackedFloat32Array()
var _previous_height := PackedFloat32Array()
var _spacing := PackedFloat32Array()
var _inverse_mass := PackedFloat32Array()
var _bend_compliance := PackedFloat32Array()
## Arc length of each chain node from row 0, along the sheet at rest.
var _arc := PackedFloat32Array()

## Feed mode: the sheet runs through the roller gap. `_path` is the entry path in
## local Z and Y, from the gap up through the machine and down to the bench, then
## flat along +Z. `_fed` is how far row 0 has come out of the gap.
var _feeding := false
var _path := PackedVector2Array()
var _fed := 0.0


func _init(value: SheetModel) -> void:
	sheet = value
	rebuild()


## Recreate the grid after roll or fold. A sheet outside the machine lies flat on
## the bench, `lay_offset` along Z. A sheet in the machine keeps its shape: the
## part still above the gap goes back on the entry path, and the part that hangs
## takes the old profile at the same distance from row 0.
func rebuild() -> void:
	var old_arc := _arc.duplicate()
	var old_z := PackedFloat32Array()
	var old_height := _height.duplicate()
	var old_previous_z := PackedFloat32Array()
	var old_previous_height := _previous_height.duplicate()
	if _feeding:
		var old_origin := _axis_value(rest[_middle_node(0)])
		for k in _along.size():
			old_z.append(old_origin + _along[k])
			old_previous_z.append(old_origin + _previous_along[k])
	var width := sheet.width_cells * sheet.cell_width
	var length := sheet.length()
	columns = maxi(3, roundi(width / NODE_SPACING) + 1)
	rows = maxi(3, roundi(length / NODE_SPACING) + 1)
	rest = PackedVector3Array()
	for row in rows:
		for column in columns:
			var u := float(column) / (columns - 1)
			var v := float(row) / (rows - 1)
			rest.append(Vector3((u - 0.5) * width, 0.0, (v - 0.5) * length))
	position = rest.duplicate()
	if not _feeding:
		for i in position.size():
			position[i].z += lay_offset
	_holding = false
	_lift = 0.0
	_target_lift = 0.0
	_start_chain(Edge.FIRST_ROW)
	if _feeding and not old_arc.is_empty():
		var origin := _axis_value(rest[_middle_node(0)])
		for k in chain_count():
			if _is_held(k):
				continue
			_along[k] = _sample(old_arc, old_z, _arc[k]) - origin
			_height[k] = _sample(old_arc, old_height, _arc[k])
			_previous_along[k] = _sample(old_arc, old_previous_z, _arc[k]) - origin
			_previous_height[k] = _sample(old_arc, old_previous_height, _arc[k])
		_project_held_and_bench()
		_write_profile()


## Read thickness and moisture from the model. Call after dry.
## Empty cells are not dough: a grid line that is partly empty is lighter and bends
## more easily by the share it lacks. Where the middle line has no dough, the node
## reads the dough on the rest of its grid line.
func refresh_from_sheet() -> void:
	var count := chain_count()
	_inverse_mass.resize(count)
	_bend_compliance.resize(count)
	var lines := _lines_dough()
	for k in count:
		var i := _middle_node(k)
		var spacing := _node_spacing(k)
		var dough := lines[k]
		var share := maxf(dough.x, MIN_DOUGH_SHARE)
		var thickness := thickness_at(i)
		var moisture := _moisture_at(i)
		if sheet.present[_cell_at(i)] != 1:
			moisture = dough.z
		if thickness <= 0.0:
			thickness = maxf(dough.y, REFERENCE_THICKNESS * MIN_DOUGH_SHARE)
			moisture = dough.z
		_inverse_mass[k] = (
			(REFERENCE_THICKNESS * REFERENCE_SPACING) / (thickness * spacing * share)
		)
		_bend_compliance[k] = 1.0 / (_bend_stiffness(i, spacing, thickness, moisture) * share)


## Dough on the grid line of each chain node: x is the share of its cells with
## dough, y their mean thickness, z their mean moisture. A line owns every cell
## along it and, across it, the band of cells half a node spacing to each side, so
## dough between nodes counts when cells are smaller than the node spacing.
func _lines_dough() -> PackedVector3Array:
	var across_rows := _across_rows()
	var cells_along := sheet.width_cells if across_rows else sheet.length_cells
	var cells_across := sheet.length_cells if across_rows else sheet.width_cells
	var result := PackedVector3Array()
	for k in chain_count():
		var band := _line_band(_line_of(k), chain_count(), cells_across)
		var cells := 0
		var filled := 0
		var thickness := 0.0
		var moisture := 0.0
		for a in range(band.x, band.y + 1):
			for b in cells_along:
				cells += 1
				var cell := sheet.index(a, b) if across_rows else sheet.index(b, a)
				if sheet.present[cell] == 1:
					filled += 1
					thickness += sheet.thickness[cell]
					moisture += sheet.moisture[cell]
		if filled == 0:
			result.append(Vector3.ZERO)
		else:
			result.append(Vector3(float(filled) / cells, thickness / filled, moisture / filled))
	return result


## First and last cell index across grid line `line` of `lines`, on an axis of
## `cells` cells: the cells that overlap half a node spacing to each side of it.
static func _line_band(line: int, lines: int, cells: int) -> Vector2i:
	var low := clampf((line - 0.5) / (lines - 1), 0.0, 1.0) * cells
	var high := clampf((line + 0.5) / (lines - 1), 0.0, 1.0) * cells
	var first := clampi(floori(low), 0, cells - 1)
	var last := clampi(ceili(high) - 1, first, cells - 1)
	return Vector2i(first, last)


func index(row: int, column: int) -> int:
	return row * columns + column


## UV of a node on the sheet, from its rest position.
func uv_at(i: int) -> Vector2:
	var width := sheet.width_cells * sheet.cell_width
	return Vector2(rest[i].x / width + 0.5, rest[i].z / sheet.length() + 0.5)


func thickness_at(i: int) -> float:
	var uv := uv_at(i)
	var row := roundi(uv.y * sheet.length_cells)
	var column := roundi(uv.x * sheet.width_cells)
	return SheetVisual.corner_height(sheet, row, column)


func _moisture_at(i: int) -> float:
	return sheet.moisture[_cell_at(i)]


## The SheetModel cell under grid node `i`.
func _cell_at(i: int) -> int:
	var uv := uv_at(i)
	var row := clampi(floori(uv.y * sheet.length_cells), 0, sheet.length_cells - 1)
	var column := clampi(floori(uv.x * sheet.width_cells), 0, sheet.width_cells - 1)
	return sheet.index(row, column)


## A broken line has nothing left to resist bending, so the sheet folds there.
func _bend_stiffness(i: int, spacing: float, thickness: float, moisture: float) -> float:
	if sheet.broken[_cell_at(i)] == 1:
		return BROKEN_STIFFNESS
	var ratio := thickness / spacing
	return BEND_MODULUS * ratio * ratio * ratio * exp(DRY_STIFFENING * (1.0 - moisture))


## Rest spacing around chain node k: the mean of its two segments.
func _node_spacing(k: int) -> float:
	if _spacing.is_empty():
		return NODE_SPACING
	var before := _spacing[k - 1] if k > 0 else _spacing[k]
	var after := _spacing[k] if k < _spacing.size() else _spacing[k - 1]
	return (before + after) * 0.5


## Start holding `edge`. The chain restarts from the current shape, so a sheet
## that has settled flat can be lifted by another edge.
func hold_edge(edge: Edge) -> void:
	_feeding = false
	_start_chain(edge)
	_holding = true
	_lift = 0.0
	_target_lift = 0.0


## Height the held edge moves toward, clamped to max_lift(). The hand follows at
## no more than MAX_LIFT_SPEED: a mouse drag can jump to the cap in one frame, and
## that yank left the held sheet stretched by up to half.
func set_lift(height: float) -> void:
	_target_lift = clampf(height, 0.0, max_lift())


## Let go of the sheet: of a held edge, or at the end of a pass, of the rollers.
## Every node then hangs or lies free and settles where it is.
func release() -> void:
	_holding = false
	_feeding = false


## Run the sheet through the roller gap with row 0 `fed` meters out. Call every
## frame of a pass, before step(). `path` is the entry path in local Z and Y: it
## starts at the gap and must not turn back toward -Z.
func feed(path: PackedVector2Array, fed: float) -> void:
	var starting := not _feeding or _edge != Edge.FIRST_ROW
	_path = path
	_fed = fed
	_holding = false
	if starting:
		_feeding = true
		_start_chain(Edge.FIRST_ROW)
		for k in chain_count():
			_previous_along[k] = _along[k]
			_previous_height[k] = _height[k]
		_project_held_and_bench()
		for k in chain_count():
			_previous_along[k] = _along[k]
			_previous_height[k] = _height[k]
		_write_profile()


## The highest the held edge may rise: a fraction of the span across it.
func max_lift() -> float:
	var span := 0.0
	for spacing in _spacing:
		span += spacing
	return minf(span * LIFT_CAP_FRACTION, MAX_HAND_LIFT)


## The edge nearest `point` (X, Z on the bench) within `reach`, or -1. A press
## nearest an empty node is beside a round end, inside the grid but off the dough,
## so it must lie next to the outline (one diagonal node step) to take the sheet.
## Otherwise the empty corner of a hand-made disc is within reach of its curve.
func nearest_edge(point: Vector2, reach: float) -> int:
	var nearest := 0
	for i in position.size():
		var distance := Vector2(position[i].x, position[i].z).distance_to(point)
		if distance < Vector2(position[nearest].x, position[nearest].z).distance_to(point):
			nearest = i
	if thickness_at(nearest) <= 0.0:
		reach = minf(reach, NODE_SPACING * sqrt(2.0))
	var best := -1
	var best_distance := reach
	for edge in [Edge.FIRST_ROW, Edge.LAST_ROW, Edge.FIRST_COLUMN, Edge.LAST_COLUMN]:
		for i in _outline(edge):
			var distance := Vector2(position[i].x, position[i].z).distance_to(point)
			if distance < best_distance:
				best = edge
				best_distance = distance
	return best


func chain_height(k: int) -> float:
	return _height[k]


func chain_along(k: int) -> float:
	return _along[k]


## How far into the sheet the first chain node past the grip rests on the bench,
## or INF when the whole strip is off the bench.
func first_contact_along(contact_height: float = 0.0005) -> float:
	for k in range(2, chain_count()):
		if _height[k] <= contact_height:
			return _along[k]
	return INF


## Rest length along the strip from the held edge to where it first rests on the
## bench. Used to compare stiffness.
func lift_off_length(contact_height: float = 0.0005) -> float:
	var length := 0.0
	for k in range(1, chain_count()):
		if _height[k] <= contact_height:
			var above := _height[k - 1]
			var fraction := (above - contact_height) / maxf(above - _height[k], 1e-9)
			return length + clampf(fraction, 0.0, 1.0) * _spacing[k - 1]
		length += _spacing[k - 1]
	return length


## Hold `edge` and raise it to `height` over 60 steps, then keep it there.
## Returns true when the lift broke brittle dough.
func lift_edge(
	height: float, steps: int, dt: float = 1.0 / 60.0, edge: Edge = Edge.FIRST_ROW
) -> bool:
	hold_edge(edge)
	var broke := false
	for n in steps:
		set_lift(height * minf(1.0, float(n + 1) / 60.0))
		if step(dt):
			broke = true
	return broke


## Returns true when a bend broke brittle dough, so the caller refreshes the state
## texture.
func step(dt: float) -> bool:
	for n in SUBSTEPS:
		_lift = move_toward(_lift, _target_lift, MAX_LIFT_SPEED * dt / SUBSTEPS)
		_substep(dt / SUBSTEPS)
	_write_profile()
	return _break_sharp_bends()


## Sharpest bend along the chain, as curvature (1 / radius) in 1/m.
func max_curvature() -> float:
	var sharpest := 0.0
	for k in range(1, chain_count() - 1):
		sharpest = maxf(sharpest, _curvature(k))
	return sharpest


## Curvature at chain node k from the second difference of its neighbors.
func _curvature(k: int) -> float:
	var spacing := _node_spacing(k)
	var second := Vector2(
		_along[k - 1] - 2.0 * _along[k] + _along[k + 1],
		_height[k - 1] - 2.0 * _height[k] + _height[k + 1]
	)
	return second.length() / (spacing * spacing)


## Hand each chain node's curvature to the model, for the cells of its grid line.
## The model decides whether brittle dough breaks. A new break makes that line a
## hinge, so stiffness is read again.
func _break_sharp_bends() -> bool:
	var broke := false
	for k in range(1, chain_count() - 1):
		# The entry path is placed, not bent by a hand, and its corners are not
		# dough bending.
		if _feeding and _is_held(k):
			continue
		var curvature := _curvature(k)
		if curvature <= 0.0:
			continue
		if sheet.bend(_line_cells(k), curvature):
			broke = true
	if broke:
		refresh_from_sheet()
	return broke


## The SheetModel cells under the grid line of chain node k.
func _line_cells(k: int) -> PackedInt32Array:
	var cells := PackedInt32Array()
	var line := _line_of(k)
	var count := columns if _across_rows() else rows
	for n in count:
		var i := index(line, n) if _across_rows() else index(n, line)
		var cell := _cell_at(i)
		if not cells.has(cell):
			cells.append(cell)
	return cells


func _substep(dt: float) -> void:
	var count := chain_count()
	var dt2 := dt * dt
	for k in count:
		var velocity_along := (_along[k] - _previous_along[k]) * DAMPING
		var velocity_height := (_height[k] - _previous_height[k]) * DAMPING
		_previous_along[k] = _along[k]
		_previous_height[k] = _height[k]
		_along[k] += velocity_along
		_height[k] += velocity_height + GRAVITY * dt2
	_project_held_and_bench()
	var bend_lambda := PackedVector2Array()
	bend_lambda.resize(count)
	bend_lambda.fill(Vector2.ZERO)
	for iteration in ITERATIONS:
		for k in count - 1:
			_solve_stretch(k)
		for k in range(1, count - 1):
			bend_lambda[k] = _solve_bend(k, _bend_compliance[k] / dt2, bend_lambda[k])
		_keep_order()
		_project_held_and_bench()
	# Coulomb-like friction on the velocity carried into the next step. Moving
	# positions back here froze a stretched sheet in place after release.
	var limit := BENCH_FRICTION * -GRAVITY * dt2
	for k in count:
		if _height[k] > CONTACT_HEIGHT or _is_held(k):
			continue
		var slide := _along[k] - _previous_along[k]
		var kept := signf(slide) * maxf(0.0, absf(slide) - limit)
		_previous_along[k] = _along[k] - kept


## Fingers hold the edge level, so the first two chain nodes share the height. One
## held node acts as a hinge and the strip hangs straight down at any stiffness.
## Only the height is held: a hand peels the sheet and drifts inward as it rises.
func _is_held(k: int) -> bool:
	if _feeding:
		return _arc[k] >= _fed - EXIT_GUIDE
	return _holding and k < 2


## The strip has no self-collision, so it must never pass over itself. Going out
## from the held edge, a node may not come back toward it: that rules out a curl
## in the air and lets a vertical hang through. On the bench, neighbors also keep
## half a spacing apart; a strip that folded back there lay in two layers at the
## same height after a fast lift, and the screen showed them as stripes.
func _keep_order() -> void:
	for k in chain_count() - 1:
		var near_bench := minf(_height[k], _height[k + 1]) < ORDER_BAND
		var needed := ORDER_GAP * _spacing[k] if near_bench else 0.0
		var gap := _along[k + 1] - _along[k]
		if gap >= needed:
			continue
		var wa := _inverse_mass[k]
		var wb := _inverse_mass[k + 1]
		var push := (needed - gap) / (wa + wb)
		_along[k] -= push * wa
		_along[k + 1] += push * wb


func _project_held_and_bench() -> void:
	var origin := _axis_value(rest[_middle_node(0)]) if _feeding else 0.0
	for k in chain_count():
		if _feeding and _is_held(k):
			var point := _feed_point(_arc[k] - _fed)
			_along[k] = point.x - origin
			_height[k] = point.y
		elif _is_held(k):
			_height[k] = _lift
		elif _height[k] < 0.0:
			_height[k] = 0.0


## Where the sheet is `distance` meters past the gap on the entry path (positive)
## or below the gap, guided straight down by the rollers (negative).
func _feed_point(distance: float) -> Vector2:
	if distance < 0.0:
		return _path[0] + Vector2(0.0, distance)
	var left := distance
	for k in _path.size() - 1:
		var segment := _path[k].distance_to(_path[k + 1])
		if left <= segment:
			return _path[k].lerp(_path[k + 1], left / maxf(segment, 1e-9))
		left -= segment
	return _path[-1] + Vector2(left, 0.0)


## Linear interpolation of `values` at arc length `at`, clamped to the ends.
static func _sample(arcs: PackedFloat32Array, values: PackedFloat32Array, at: float) -> float:
	if at <= arcs[0]:
		return values[0]
	for k in range(1, arcs.size()):
		if at <= arcs[k]:
			var t := (at - arcs[k - 1]) / maxf(arcs[k] - arcs[k - 1], 1e-9)
			return lerpf(values[k - 1], values[k], t)
	return values[-1]


func _solve_stretch(k: int) -> void:
	var wa := _inverse_mass[k]
	var wb := _inverse_mass[k + 1]
	var delta := Vector2(_along[k] - _along[k + 1], _height[k] - _height[k + 1])
	var distance := delta.length()
	if distance < 1e-9:
		return
	var correction := delta / distance * (distance - _spacing[k]) / (wa + wb)
	_along[k] -= correction.x * wa
	_height[k] -= correction.y * wa
	_along[k + 1] += correction.x * wb
	_height[k + 1] += correction.y * wb


## Linear bending: node k is held at the midpoint of its two neighbors. A distance
## constraint between every second node barely resisted small bends. Returns the
## new lambda.
func _solve_bend(k: int, alpha: float, lambda: Vector2) -> Vector2:
	var wa := _inverse_mass[k - 1]
	var wm := _inverse_mass[k]
	var wb := _inverse_mass[k + 1]
	var w := wm + 0.25 * wa + 0.25 * wb
	var constraint := Vector2(
		_along[k] - (_along[k - 1] + _along[k + 1]) * 0.5,
		_height[k] - (_height[k - 1] + _height[k + 1]) * 0.5
	)
	var delta_lambda := (-constraint - lambda * alpha) / (w + alpha)
	_along[k] += delta_lambda.x * wm
	_height[k] += delta_lambda.y * wm
	_along[k - 1] -= delta_lambda.x * 0.5 * wa
	_height[k - 1] -= delta_lambda.y * 0.5 * wa
	_along[k + 1] -= delta_lambda.x * 0.5 * wb
	_height[k + 1] -= delta_lambda.y * 0.5 * wb
	return lambda + delta_lambda


func _across_rows() -> bool:
	return _edge == Edge.FIRST_ROW or _edge == Edge.LAST_ROW


func chain_count() -> int:
	return rows if _across_rows() else columns


## Grid line of chain node k: row or column index, counted from the held edge.
func _line_of(k: int) -> int:
	match _edge:
		Edge.LAST_ROW:
			return rows - 1 - k
		Edge.LAST_COLUMN:
			return columns - 1 - k
	return k


## The grid node of chain node k on the middle line of the sheet.
func _middle_node(k: int) -> int:
	if _across_rows():
		return index(_line_of(k), columns / 2)
	return index(rows / 2, _line_of(k))


## +1 when the held edge is at the low end of its axis, -1 at the high end.
func _direction() -> float:
	return -1.0 if _edge == Edge.LAST_ROW or _edge == Edge.LAST_COLUMN else 1.0


func _axis_value(p: Vector3) -> float:
	return p.z if _across_rows() else p.x


func _start_chain(edge: Edge) -> void:
	_edge = edge
	var count := chain_count()
	_along.resize(count)
	_height.resize(count)
	_spacing.resize(maxi(count - 1, 0))
	var origin := _axis_value(rest[_middle_node(0)])
	for k in count:
		var i := _middle_node(k)
		_along[k] = (_axis_value(position[i]) - origin) * _direction()
		_height[k] = position[i].y
		if k > 0:
			_spacing[k - 1] = absf(_axis_value(rest[i]) - _axis_value(rest[_middle_node(k - 1)]))
	_previous_along = _along.duplicate()
	_previous_height = _height.duplicate()
	_arc.resize(count)
	var total := 0.0
	for k in count:
		_arc[k] = total
		if k < count - 1:
			total += _spacing[k]
	refresh_from_sheet()


## Every grid line parallel to the held edge takes the chain's profile.
func _write_profile() -> void:
	var origin := _axis_value(rest[_middle_node(0)])
	var direction := _direction()
	for row in rows:
		for column in columns:
			var i := index(row, column)
			var k := _chain_index(row, column)
			var along := origin + _along[k] * direction
			if _across_rows():
				position[i] = Vector3(rest[i].x, _height[k], along)
			else:
				# A sheet laid on the bench sits at lay_offset along Z; keep it there.
				var z := rest[i].z + (0.0 if _feeding else lay_offset)
				position[i] = Vector3(along, _height[k], z)


func _chain_index(row: int, column: int) -> int:
	var line := row if _across_rows() else column
	match _edge:
		Edge.LAST_ROW:
			return rows - 1 - line
		Edge.LAST_COLUMN:
			return columns - 1 - line
	return line


## The visible outline seen from `edge`: on each line across that edge, the first
## node with dough next to it. A line with no dough adds nothing, so an empty corner
## or the curve of a round end is not taken for the edge.
func _outline(edge: Edge) -> PackedInt32Array:
	var line := PackedInt32Array()
	var across_rows := edge == Edge.FIRST_ROW or edge == Edge.LAST_ROW
	var lines := columns if across_rows else rows
	var depth := rows if across_rows else columns
	for a in lines:
		for d in depth:
			var inward := d
			if edge == Edge.LAST_ROW or edge == Edge.LAST_COLUMN:
				inward = depth - 1 - d
			var i := index(inward, a) if across_rows else index(a, inward)
			if thickness_at(i) > 0.0:
				line.append(i)
				break
	return line
