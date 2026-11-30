class_name EntryFeed
extends RefCounted

## Where the part of a sheet that is not yet through the roller gap lies while
## SagGrid feeds it: below the gap, guided straight down by the rollers; then on
## the entry path, from the gap up through the machine and down to the bench, and
## flat along +Z behind it. Chain node k is grid row k (SagGrid.Edge.FIRST_ROW).
##
## Fed again from a stack that lies on the bench behind the machine, row 0 on top
## near the machine, the top layer is pulled off and the layers under it stay
## where they lie. The part not yet through the gap runs taut along the entry path,
## over the near end of the stack, and down to the point in the stack that it just
## reaches with the sheet it has; the chain nodes after that point stay in the
## stack. When it reaches none, the whole rest is pulled toward the last node.
## Placed, with no solve. A layer that was pulled from under another moves up to
## the line by about one layer pitch. The user confirmed that a stack goes in this
## way: the top layer first, the layers under it waiting behind the machine.

## The stack's middle line (Z, Y) per chain node; empty for a straight sheet.
var stack := PackedVector2Array()
## Where each chain node behind the gap is placed in the stack by the last place().
var placed := PackedVector2Array()
## The first chain node that still lies in the stack after the last place().
var first := 0
var _path := PackedVector2Array()
var _length := 0.0


## `positions` are the grid positions of the stack, `columns` grid nodes per row;
## leave them empty for a straight sheet.
func _init(positions: PackedVector3Array, columns: int) -> void:
	for row in positions.size() / columns:
		var p := positions[row * columns + columns / 2]
		stack.append(Vector2(p.z, p.y))
	first = stack.size()


## A roll lengthens only the part through the gap, so the stack keeps its place
## counted from the far end of the sheet.
func resample(old_arc: PackedFloat32Array, arc: PackedFloat32Array) -> void:
	if stack.is_empty():
		return
	var old := stack
	var shift := old_arc[-1] - arc[-1]
	stack = PackedVector2Array()
	for k in arc.size():
		stack.append(_sample(old_arc, old, arc[k] + shift))


## Where chain node k lies, `distance` meters of sheet past the gap on the entry
## side (negative: below the gap). Call place() first in each frame.
func point(k: int, distance: float) -> Vector2:
	if distance < 0.0:
		return _path[0] + Vector2(0.0, distance)
	if distance > 0.0 and not stack.is_empty():
		return placed[k]
	if distance > _length:
		return _path[-1] + Vector2(distance - _length, 0.0)
	return _point_on(_path, distance)


## Take the entry path `path` (local Z, Y, from the gap) with row 0 `fed` meters
## out of the gap, and place the stack. `arc` is each chain node's arc from row 0.
func place(path: PackedVector2Array, arc: PackedFloat32Array, fed: float) -> void:
	_path = path
	_length = 0.0
	for k in path.size() - 1:
		_length += path[k].distance_to(path[k + 1])
	var count := stack.size()
	first = count
	if stack.is_empty():
		first = arc.size()
		return
	placed.resize(count)
	# The near end of the stack, and the top of what is left of it from each node on.
	var near_z := INF
	for p in stack:
		near_z = minf(near_z, p.x)
	var top := PackedFloat32Array()
	top.resize(count)
	var high := -INF
	for k in range(count - 1, -1, -1):
		high = maxf(high, stack[k].y)
		top[k] = high
	# Sheet left over when the line runs to node k: the first node with some left
	# over stays in the stack.
	var spare := 0.0
	for k in count:
		var left := arc[k] - fed
		if left <= 0.0:
			continue
		spare = left - _reach(stack[k], Vector2(near_z, top[k]))
		if spare >= 0.0:
			first = k
			break
	# The line ends between `first` and the node before it, where nothing is left
	# over, so it does not jump when `first` moves on by one node.
	var end := stack[count - 1]
	var end_left := arc[count - 1] - fed
	var lip := Vector2(near_z, top[count - 1])
	if first < count:
		end = stack[first]
		end_left = arc[first] - fed
		lip.y = top[first]
		var left_before := arc[first - 1] - fed if first > 0 else 0.0
		if left_before > 0.0:
			var short := left_before - _reach(stack[first - 1], lip)
			var t := clampf(short / minf(short - spare, -1e-9), 0.0, 1.0)
			end = stack[first - 1].lerp(stack[first], t)
			end_left = lerpf(left_before, end_left, t)
	var line := path.duplicate()
	line.append(lip + Vector2(0.0, LaidPath.MIN_PITCH))
	line.append(end)
	var scale := 1.0
	if first < count:
		scale = _reach(end, lip) / maxf(end_left, 1e-9)
	for k in count:
		var left := arc[k] - fed
		if k >= first:
			placed[k] = stack[k]
		elif left > 0.0:
			placed[k] = _point_on(line, left * scale)


## Length of the line from the gap along the entry path, over the near end of the
## stack one pitch above `lip`, to `point`.
func _reach(point: Vector2, lip: Vector2) -> float:
	var over := lip + Vector2(0.0, LaidPath.MIN_PITCH)
	return _length + _path[-1].distance_to(over) + over.distance_to(point)


## The point `distance` along the polyline `line`, clamped to its end.
static func _point_on(line: PackedVector2Array, distance: float) -> Vector2:
	var left := distance
	for k in line.size() - 1:
		var segment := line[k].distance_to(line[k + 1])
		if left <= segment:
			return line[k].lerp(line[k + 1], left / maxf(segment, 1e-9))
		left -= segment
	return line[-1]


static func _sample(arcs: PackedFloat32Array, values: PackedVector2Array, at: float) -> Vector2:
	if at <= arcs[0]:
		return values[0]
	for k in range(1, arcs.size()):
		if at <= arcs[k]:
			var t := (at - arcs[k - 1]) / maxf(arcs[k] - arcs[k - 1], 1e-9)
			return values[k - 1].lerp(values[k], t)
	return values[-1]
