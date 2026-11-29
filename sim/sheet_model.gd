class_name SheetModel
extends RefCounted

## The only owner of dough sheet state. Renderers, the sag grid and fold animations
## read this model; they never keep their own copy of thickness or moisture.
##
## The grid is `width_cells` columns across and `length_cells` rows along the sheet.
## Index of a cell: row * width_cells + column. Units are meters and seconds.
## Moisture is 1.0 for fresh dough and 0.0 for fully dry dough.

## Below this moisture the white flour pattern shows. It must be above BOND_MOISTURE:
## the player sees the pattern before folds stop bonding (PRODUCT.md section 3).
const WHITE_PATTERN_MOISTURE := 0.8
## Below this moisture an edge cell starts to crack. Edges dry faster, so this is the
## early warning to finish the sheet: it shows while the center still bonds.
const CRACK_MOISTURE := 0.75
## Moisture at or above this value lets two layers bond when folded.
const BOND_MOISTURE := 0.7
## Below this moisture dough has lost its give: a fold, a hard bend, or a pass
## through the roller breaks it, and the sheet can no longer be shaped. A tuning
## value: the center of a sheet left open reaches it after about 27 minutes.
const BRITTLE_MOISTURE := 0.55
## Brittle dough breaks when a bend stretches its outer face by more than this
## fraction. Bending strain is curvature * thickness / 2, so a thick sheet breaks at
## a gentler bend than a thin one. A curvature limit did not work: dry dough is so
## stiff that it never bent past one. A tuning value: 3 mm dough breaks at a bend
## radius under 3 cm.
const BREAK_STRAIN := 0.05
## Moisture lost per second on the open bench. Tuned for a yolk-only dough, whose
## edges crack after about 10 minutes in the open: an edge cell reaches
## CRACK_MOISTURE at (1 - CRACK_MOISTURE) / (DRY_RATE * EDGE_FACTOR) = 600 s.
## Wetter doughs dry slower; one rate is enough while experiment 1 uses one dough.
const DRY_RATE := 1.0 / 3600.0
## Fraction of DRY_RATE that applies under the dough cover.
const COVER_FACTOR := 0.1
## Edge cells dry this many times faster than inner cells.
const EDGE_FACTOR := 1.5
## Kneading gained per meter of thickness a pass presses out of a cell. A folded
## sheet is twice as thick, so a fold pass kneads far more than a pass of the usual
## ladder. Tuned so that the first pass (8 to 4.8 mm) and one or two fold passes at
## the widest setting knead a hand-made sheet fully, flour pockets included, while
## the ladder 0, 2, 4, 6 without a fold leaves faint traces.
const KNEAD_PER_METER := 100.0
## Kneading of a hand-made lump before its first pass, and of its flour pockets.
const HAND_KNEADED := 0.25
const POCKET_KNEADED := 0.0
## Share of cells that start as unmixed flour pockets, placed by a fixed seed so
## every run and capture is the same.
const POCKET_SHARE := 0.03
const POCKET_SEED := 20261130
## A fully kneaded cell springs back this much thicker after a pass, so its row
## comes out shorter by the same share; an unkneaded cell does not spring back.
## A tuning value the user confirmed, to adjust after play.
const SPRINGBACK := 0.02
## A cell is pressed only when it is thicker than the gap by more than springback,
## so a row that already came through is not pressed again on the next feed.
const PRESS_MARGIN := (1.0 + SPRINGBACK) * (1.0 + 1e-6)

var width_cells: int
var length_cells: int
## Cell size across the sheet. Constant.
var cell_width: float
## Cell size along the sheet. Rolling rounds the row count, so this stays near
## cell_width but is not exactly equal to it.
var cell_length: float
var thickness: PackedFloat32Array
var moisture: PackedFloat32Array
## 1 where layers did not bond in a fold, 0 elsewhere.
var laminated: PackedByteArray
## 0 for dough that hand kneading did not finish, 1 for fully kneaded dough.
var kneading: PackedFloat32Array
## Derived cell mask for rendering and bending. Mutations go through the model.
var broken: PackedByteArray
## Exact damage intervals per column in current row coordinates.
## Never reconstruct these from the mask: repeated rasterization expands cracks.
var _damage: Array[PackedVector2Array] = []


static func create(
	columns: int,
	rows: int,
	cell_size: float,
	start_thickness: float,
	start_moisture: float,
	start_kneading: float = 0.0
) -> SheetModel:
	var sheet := SheetModel.new()
	sheet.width_cells = columns
	sheet.length_cells = rows
	sheet.cell_width = cell_size
	sheet.cell_length = cell_size
	var count := columns * rows
	sheet.thickness.resize(count)
	sheet.thickness.fill(start_thickness)
	sheet.moisture.resize(count)
	sheet.moisture.fill(start_moisture)
	sheet.laminated.resize(count)
	sheet.laminated.fill(0)
	sheet.kneading.resize(count)
	sheet.kneading.fill(start_kneading)
	sheet.broken.resize(count)
	sheet.broken.fill(0)
	for column in columns:
		sheet._damage.append(PackedVector2Array())
	return sheet


## A lump kneaded by hand: firm dough that hand kneading leaves uneven, with a few
## pockets of flour that did not mix in. The machine finishes the kneading.
static func create_hand_made(
	columns: int, rows: int, cell_size: float, start_thickness: float, start_moisture: float
) -> SheetModel:
	var sheet := create(columns, rows, cell_size, start_thickness, start_moisture, HAND_KNEADED)
	var rng := RandomNumberGenerator.new()
	rng.seed = POCKET_SEED
	var pockets := maxi(1, roundi(columns * rows * POCKET_SHARE))
	var placed := 0
	while placed < pockets:
		var i := sheet.index(rng.randi_range(1, rows - 2), rng.randi_range(1, columns - 2))
		if sheet.kneading[i] > POCKET_KNEADED:
			sheet.kneading[i] = POCKET_KNEADED
			placed += 1
	return sheet


## True when some cell is thick enough for a pass at `gap` to press it.
func thicker_than(gap: float) -> bool:
	return thickest() > gap * PRESS_MARGIN


## Bend the given cells to `curvature` (1/m). Brittle cells whose bending strain
## exceeds BREAK_STRAIN break. Returns true when a cell broke.
func bend(cells: PackedInt32Array, curvature: float) -> bool:
	var changed := false
	for i in cells:
		if curvature * thickness[i] * 0.5 > BREAK_STRAIN and _breaks(i):
			_record_break(i)
			changed = true
	return changed


## True when cell `i` is brittle and has intact material that stress can break.
func _breaks(i: int) -> bool:
	if moisture[i] >= BRITTLE_MOISTURE:
		return false
	var row := i / width_cells
	for span in _damage[i % width_cells]:
		if span.x <= row and span.y >= row + 1:
			return false
	return true


func index(row: int, column: int) -> int:
	return row * width_cells + column


func length() -> float:
	return length_cells * cell_length


func volume() -> float:
	var total := 0.0
	for value in thickness:
		total += value
	return total * cell_width * cell_length


func thickest() -> float:
	var result := 0.0
	for value in thickness:
		result = maxf(result, value)
	return result


## A pass through the roller at `gap`, starting at row 0. Cells thicker than the
## gap come out at the gap thickness, and the sheet gets longer so that the volume
## stays the same. Width does not change.
##
## `front` is how much rolled sheet has come out of the roller, measured from row
## 0. Only rows that start before it are rolled, so the crank can feed the sheet a
## little at a time; rows already through are at the gap and do not change again.
## Brittle cells that the rollers press thinner crumble and break.
##
## A pressed cell gains kneading in proportion to the thickness pressed out of it,
## and springs back by SPRINGBACK times the kneading it had going in: it comes out a
## little thicker than the gap, and its row a little shorter, with the volume kept.
## Returns true when the sheet changed.
func roll(gap: float, front: float = INF) -> bool:
	var row_lengths := PackedFloat32Array()
	row_lengths.resize(length_cells)
	var new_thickness := thickness.duplicate()
	var total_length := 0.0
	var thinned := false
	var cracked := false
	for row in length_cells:
		row_lengths[row] = cell_length
		if total_length < front:
			var before := 0.0
			var after := 0.0
			for column in width_cells:
				var i := index(row, column)
				before += thickness[i]
				if thickness[i] > gap * PRESS_MARGIN:
					new_thickness[i] = gap * (1.0 + SPRINGBACK * kneading[i])
					kneading[i] = minf(1.0, kneading[i] + KNEAD_PER_METER * (thickness[i] - gap))
					if _breaks(i):
						_record_break(i)
						cracked = true
				after += new_thickness[i]
			if after < before:
				row_lengths[row] = cell_length * before / after
				thinned = true
		total_length += row_lengths[row]
	if thinned:
		_resample_rows(new_thickness, row_lengths, total_length)
	return thinned or cracked


## Lose moisture for `seconds` on the bench. Under the cover, drying is slower.
func dry(seconds: float, covered: bool) -> void:
	var rate := DRY_RATE * (COVER_FACTOR if covered else 1.0)
	for row in length_cells:
		for column in width_cells:
			var i := index(row, column)
			var factor := EDGE_FACTOR if _is_edge(row, column) else 1.0
			moisture[i] = maxf(0.0, moisture[i] - rate * factor * seconds)


## Fold the sheet along the line between rows `at_row - 1` and `at_row`.
## Rows from `at_row` on turn over onto the rows before it. Where two layers meet,
## thickness adds. If either layer is below BOND_MOISTURE, the layers do not bond
## and the cell is marked laminated. Brittle cells on both sides of the fold line
## break along the crease. Row 0 of the result is the edge farthest from the fold
## line.
func fold(at_row: int) -> void:
	assert(at_row > 0 and at_row < length_cells, "fold line must be inside the sheet")
	for row in [at_row - 1, at_row]:
		for column in width_cells:
			if _breaks(index(row, column)):
				_record_break(index(row, column))
	var base_rows := at_row
	var flap_rows := length_cells - at_row
	var rows := maxi(base_rows, flap_rows)
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_thickness.resize(rows * width_cells)
	new_moisture.resize(rows * width_cells)
	new_laminated.resize(rows * width_cells)
	new_kneading.resize(rows * width_cells)
	for new_row in rows:
		var distance := rows - 1 - new_row
		var base_row := at_row - 1 - distance
		var flap_row := at_row + distance
		for column in width_cells:
			var out := new_row * width_cells + column
			if distance < base_rows and distance < flap_rows:
				var a := index(base_row, column)
				var b := index(flap_row, column)
				var total := thickness[a] + thickness[b]
				var bonded := minf(moisture[a], moisture[b]) >= BOND_MOISTURE
				new_thickness[out] = total
				new_moisture[out] = (
					(moisture[a] * thickness[a] + moisture[b] * thickness[b]) / total
				)
				var was_laminated := laminated[a] == 1 or laminated[b] == 1
				new_laminated[out] = 1 if was_laminated or not bonded else 0
				new_kneading[out] = (
					(kneading[a] * thickness[a] + kneading[b] * thickness[b]) / total
				)
			else:
				var only := index(base_row if distance < base_rows else flap_row, column)
				new_thickness[out] = thickness[only]
				new_moisture[out] = moisture[only]
				new_laminated[out] = laminated[only]
				new_kneading[out] = kneading[only]
	_fold_damage(at_row, rows)
	length_cells = rows
	thickness = new_thickness
	moisture = new_moisture
	laminated = new_laminated
	kneading = new_kneading
	_refresh_broken()


## Turn the sheet end for end on the bench: the last row becomes row 0. fold()
## leaves the crease in the last row, and the folded edge goes into the machine
## first, so the fold control turns the sheet around after folding. Every cell keeps
## its state, and damage intervals are mirrored with it.
func reverse_rows() -> void:
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_thickness.resize(thickness.size())
	new_moisture.resize(moisture.size())
	new_laminated.resize(laminated.size())
	new_kneading.resize(kneading.size())
	for row in length_cells:
		for column in width_cells:
			var from := index(length_cells - 1 - row, column)
			var to := index(row, column)
			new_thickness[to] = thickness[from]
			new_moisture[to] = moisture[from]
			new_laminated[to] = laminated[from]
			new_kneading[to] = kneading[from]
	thickness = new_thickness
	moisture = new_moisture
	laminated = new_laminated
	kneading = new_kneading
	for column in width_cells:
		for i in _damage[column].size():
			var span := _damage[column][i]
			_damage[column][i] = Vector2(length_cells - span.y, length_cells - span.x)
	_refresh_broken()


func _is_edge(row: int, column: int) -> bool:
	return row == 0 or row == length_cells - 1 or column == 0 or column == width_cells - 1


## Rebuild the rows on a regular grid after each source row got its own length.
## Each new row takes the state of the source row under its center. The cell length
## then absorbs the rounding error, so the volume is exact and thickness stays as
## sampled. Scaling thickness instead left cells slightly above the gap, and every
## later feed rolled them again.
func _resample_rows(
	source_thickness: PackedFloat32Array, row_lengths: PackedFloat32Array, total_length: float
) -> void:
	var source_volume := 0.0
	for row in length_cells:
		for column in width_cells:
			source_volume += source_thickness[index(row, column)] * row_lengths[row]
	source_volume *= cell_width
	var rows := maxi(1, roundi(total_length / cell_width))
	var new_cell_length := total_length / rows
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_thickness.resize(rows * width_cells)
	new_moisture.resize(rows * width_cells)
	new_laminated.resize(rows * width_cells)
	new_kneading.resize(rows * width_cells)
	var source_row := 0
	var source_end := row_lengths[0]
	var resampled_volume := 0.0
	for new_row in rows:
		var center := (new_row + 0.5) * new_cell_length
		while center > source_end and source_row < length_cells - 1:
			source_row += 1
			source_end += row_lengths[source_row]
		for column in width_cells:
			var src := index(source_row, column)
			var out := new_row * width_cells + column
			new_thickness[out] = source_thickness[src]
			new_moisture[out] = moisture[src]
			new_laminated[out] = laminated[src]
			new_kneading[out] = kneading[src]
			resampled_volume += source_thickness[src]
	_stretch_damage(row_lengths, total_length, rows)
	new_cell_length = source_volume / (resampled_volume * cell_width)
	length_cells = rows
	cell_length = new_cell_length
	thickness = new_thickness
	moisture = new_moisture
	laminated = new_laminated
	kneading = new_kneading
	_refresh_broken()


func _record_break(i: int) -> void:
	broken[i] = 1
	var row := i / width_cells
	_damage[i % width_cells].append(Vector2(row, row + 1))


func _stretch_damage(row_lengths: PackedFloat32Array, total_length: float, rows: int) -> void:
	var ends := PackedFloat64Array([0.0])
	for size in row_lengths:
		ends.append(ends[-1] + size)
	for column in width_cells:
		for i in _damage[column].size():
			var span := _damage[column][i]
			for endpoint in 2:
				var row := clampi(floori(span[endpoint]), 0, length_cells - 1)
				var fraction := clampf(span[endpoint] - row, 0.0, 1.0)
				span[endpoint] = (ends[row] + fraction * row_lengths[row]) * rows / total_length
			_damage[column][i] = span


func _fold_damage(at_row: int, rows: int) -> void:
	for column in width_cells:
		for i in _damage[column].size():
			var span := _damage[column][i]
			var a := rows - absf(span.x - at_row)
			var b := rows - absf(span.y - at_row)
			var end := float(rows) if span.x <= at_row and span.y >= at_row else maxf(a, b)
			_damage[column][i] = Vector2(minf(a, b), end)


## Merge exact intervals, then rasterize once for readers. The mask is never
## input to another geometric transform, so edge rounding cannot accumulate.
func _refresh_broken() -> void:
	broken.resize(width_cells * length_cells)
	broken.fill(0)
	for column in width_cells:
		var spans: Array[Vector2] = []
		for span in _damage[column]:
			spans.append(span)
		spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var merged := PackedVector2Array()
		for span in spans:
			if not merged.is_empty() and span.x <= merged[-1].y:
				merged[-1] = Vector2(merged[-1].x, maxf(merged[-1].y, span.y))
			else:
				merged.append(span)
		_damage[column] = merged
		for span in merged:
			var first := clampi(floori(span.x), 0, length_cells)
			var end := clampi(ceili(span.y), 0, length_cells)
			for row in range(first, end):
				broken[index(row, column)] = 1
