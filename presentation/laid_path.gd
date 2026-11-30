class_name LaidPath
extends RefCounted

## A sheet laid on the bench in front of the machine, as a path in sheet-local Z and
## Y (+Z is the back of the machine, the bench top is Y = 0).
##
## The path starts at row 0, which lies where it first touched the bench and stays
## at the bottom. It runs to the tip, the point where the part that hangs from the
## rollers meets the bench. A fold reverses the lay direction: even layers go to the
## front (-Z), odd layers go back to the machine (+Z) on top of them. All positions
## are in meters of sheet from row 0, so they survive the row resampling of a roll.
##
## The path gives the bottom of each layer, where SagGrid nodes lie; SheetVisual
## draws the sheet upward from there. Both faces of the dough look the same, so
## which face is up in a layer is not tracked. This keeps no dough state: the
## caller passes the thickness on each call.

## Room between two layers, so that their faces do not draw at the same depth.
const LAYER_GAP := 0.0002
## See _pitch().
const MIN_PITCH := 0.002
## Least radius of the loop that hangs over the front edge of the bench.
const LOOP_RADIUS := 0.004
## A fold closer than this to the last one makes no new layer.
const MIN_LAYER := 0.01

## Z of row 0 on the bench.
var start_z := 0.0
## Z of the front edge of the bench. A layer that goes to the front hangs over it.
var front_z := -INF
## Arcs of the folds, in order.
var folds := PackedFloat32Array()
## Arc of the tip: how much of the sheet is laid.
var tip := 0.0
## Radius of the turn where the sheet comes down onto a layer that goes to the
## front: the part after the tip curls up and back toward the gap. 0 for none.
var curl := 0.0


func _init(row0_z: float, bench_front_z: float) -> void:
	start_z = row0_z
	front_z = bench_front_z


func layers() -> int:
	return folds.size() + 1


## -1 when the next part of the sheet is laid toward the front, +1 toward the machine.
func direction() -> float:
	return _layer_direction(folds.size())


## Arc of the end of the placed part: the tip, and the curl after it while the sheet
## is laid toward the front.
func end() -> float:
	return tip + (PI * curl if direction() < 0.0 else 0.0)


## Fold at the tip. Returns false when the layer since the last fold is too short.
func fold_at_tip() -> bool:
	var last := folds[-1] if not folds.is_empty() else 0.0
	if tip - last < MIN_LAYER:
		return false
	folds.append(tip)
	return true


## The arc where the current layer can grow no more, or INF. A layer that goes to
## the machine stops at the Z of row 0.
func limit() -> float:
	if direction() < 0.0:
		return INF
	var start := folds[-1]
	return start + maxf(0.0, start_z - _layer_start_z(folds.size()))


## True when a layer hangs over the front edge of the bench.
func overhangs() -> bool:
	for layer in layers():
		if _layer_direction(layer) < 0.0 and _layer_reach(layer) > _to_edge(layer) + 1e-6:
			return true
	return false


## Bottom face of the sheet at arc `s` (clamped to end()), as Vector2(Z, Y).
func point(s: float, thickness: float) -> Vector2:
	if s > tip and end() > tip:
		var base := point(tip, thickness)
		var angle := (minf(s, end()) - tip) / curl
		var center := base + Vector2(0.0, curl)
		return center + Vector2(-sin(angle), -cos(angle)) * curl
	var at := clampf(s, 0.0, tip)
	var layer := 0
	while layer < folds.size() and at > folds[layer]:
		layer += 1
	var along := at - (folds[layer - 1] if layer > 0 else 0.0)
	var y := _layer_height(layer, thickness)
	var z0 := _layer_start_z(layer)
	var direction_z := _layer_direction(layer)
	if direction_z > 0.0 or along <= _to_edge(layer):
		return Vector2(z0 + direction_z * along, y)
	return _loop_point(along - _to_edge(layer), _layer_reach(layer) - _to_edge(layer), y)


## The stack on the bench top for a sheet of `thickness`: x and y are the least and
## the greatest Z it covers, z is the height of its top.
func extent(thickness: float) -> Vector3:
	var low := start_z
	var high := start_z
	var top := 0.0
	for layer in layers():
		var a := _layer_start_z(layer)
		var b := _layer_end_z(layer)
		low = minf(low, minf(a, b))
		high = maxf(high, maxf(a, b))
		top = maxf(top, _layer_height(layer, thickness))
	return Vector3(low, high, top + _pitch(thickness) + LAYER_GAP)


## Height of the bottom of layer `layer`.
static func _layer_height(layer: int, thickness: float) -> float:
	return (_pitch(thickness) + LAYER_GAP) * layer


## Height of one layer in the stack. Floured layers do not press flat onto each
## other, and a fold keeps a little round: a thin sheet stacks at least
## MIN_PITCH per layer, so the folds show. A look, not a measurement.
static func _pitch(thickness: float) -> float:
	return maxf(thickness, MIN_PITCH)


static func _layer_direction(layer: int) -> float:
	return -1.0 if layer % 2 == 0 else 1.0


## Length of sheet in layer `layer`, up to the tip.
func _layer_reach(layer: int) -> float:
	var start := folds[layer - 1] if layer > 0 else 0.0
	var finish := folds[layer] if layer < folds.size() else tip
	return maxf(0.0, finish - start)


## Length a front-going layer runs on the bench before it reaches the edge.
func _to_edge(layer: int) -> float:
	if _layer_direction(layer) > 0.0:
		return INF
	return maxf(0.0, _layer_start_z(layer) - front_z)


func _layer_start_z(layer: int) -> float:
	var z := start_z
	for n in layer:
		z = _layer_end_z_from(n, z)
	return z


func _layer_end_z(layer: int) -> float:
	return _layer_end_z_from(layer, _layer_start_z(layer))


## Z where layer `layer`, starting at `z0`, leaves the bench top: a layer that goes
## over the front edge ends there.
func _layer_end_z_from(layer: int, z0: float) -> float:
	var reach := _layer_reach(layer)
	if _layer_direction(layer) > 0.0:
		return z0 + reach
	return z0 - minf(reach, _to_edge_from(z0))


func _to_edge_from(z0: float) -> float:
	return maxf(0.0, z0 - front_z)


## A point `over` meters past the front edge, on a loop that hangs over it and holds
## `total` meters: down the face of the bench, round, and back up to the top.
func _loop_point(over: float, total: float, y: float) -> Vector2:
	var radius := LOOP_RADIUS
	var drop := maxf(0.0, (total - PI * radius) * 0.5)
	if total < PI * radius:
		radius = total / PI
	var outer := front_z
	if over <= drop:
		return Vector2(outer, y - over)
	var turned := over - drop
	if turned <= PI * radius:
		var angle := turned / maxf(radius, 1e-9)
		var center := Vector2(outer - radius, y - drop)
		return center + Vector2(cos(angle), -sin(angle)) * radius
	return Vector2(outer - 2.0 * radius, y - drop + (turned - PI * radius))
