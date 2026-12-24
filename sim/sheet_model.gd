# trunk-ignore-all(gdlint/max-public-methods): it is the only owner of the dough state.
class_name SheetModel
extends RefCounted

## The only owner of dough sheet state. Renderers, the sag grid and fold animations
## read this model; they never keep their own copy of thickness or moisture.
##
## The grid is `width_cells` columns across and `length_cells` rows along the sheet.
## Index of a cell: row * width_cells + column. Units are meters and seconds.
## Moisture is 1.0 for fresh dough and 0.0 for fully dry dough.
## `present` is the outline: a cell with 0 has no dough. Its thickness is 0, it has
## no volume, the rollers do not press it, it does not break, and it is not drawn.
## Its other values have no meaning, and readers that average them skip it.

## The four sides of the grid, as indices of `wavy`.
enum Border { FIRST_ROW, LAST_ROW, FIRST_COLUMN, LAST_COLUMN }

const WHOLE_SIDE := Vector2(-INF, INF)
## A side where less of a pinked cut than this, in meters, is left beside the original edge
## is straight. A cut across moves
## the cells against the line by a part of a cell, so a trace of the cut can be an error.
const MIN_WAVY_LENGTH := 0.001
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
## Cell size across the sheet. Only turn() changes it, by swapping it with
## cell_length.
var cell_width: float
## Cell size along the sheet. Rolling rounds the row count, so this stays near
## cell_width but is not exactly equal to it.
var cell_length: float
## 1 where the cell holds dough, 0 outside the outline.
var present: PackedByteArray
var thickness: PackedFloat32Array
var moisture: PackedFloat32Array
## 1 where layers did not bond in a fold, 0 elsewhere.
var laminated: PackedByteArray
## 0 for dough that hand kneading did not finish, 1 for fully kneaded dough.
var kneading: PackedFloat32Array
## True from a fold until the rollers press the sheet: it is still several layers,
## and several layers are not cut at once.
var folded := false
## 1 for each Border that the pinking wheel cut. The original edge of the sheet and a
## straight cut are both 0.
var wavy := PackedByteArray([0, 0, 0, 0])
## A finished pinch stays on the piece.
var pinched := false:
	set(value):
		if value and can_pinch:
			pinched = true
var can_pinch: bool:
	get:
		return not pinched and present.has(1) and mean_moisture() >= BRITTLE_MOISTURE
## For each wavy Border, the dough that lay beside the cut line on its narrower side, in
## meters. Both pieces of a cut have the same value, so that a renderer can draw the same
## teeth on both. INF is no limit.
var teeth_room := PackedFloat64Array([INF, INF, INF, INF])
## For each wavy Border, where along it the cut parted dough from dough, as (from, to) in
## the meters of `cut_from`. Past it the outline is the original edge, which is straight: the
## cut line runs on beside the round end of a sheet. Infinite where the cut ran to the end.
var cut_span := PackedVector2Array([WHOLE_SIDE, WHOLE_SIDE, WHOLE_SIDE, WHOLE_SIDE])
## Where the corner at row 0 and column 0 lay, in meters across and along, in the
## sheet that this piece was cut from. The teeth of a wavy side are measured from
## there, so a later cut does not move them, also one that changes cell_length.
var cut_from := Vector2.ZERO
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
	sheet.present.resize(count)
	sheet.present.fill(1)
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
## The hand presses the lump into a round disc: an ellipse inside the grid. A cell
## holds dough when its center is inside the ellipse.
static func create_hand_made(
	columns: int, rows: int, cell_size: float, start_thickness: float, start_moisture: float
) -> SheetModel:
	var sheet := create(columns, rows, cell_size, start_thickness, start_moisture, HAND_KNEADED)
	var inside := 0
	for row in rows:
		for column in columns:
			var across := (column + 0.5) / columns * 2.0 - 1.0
			var along := (row + 0.5) / rows * 2.0 - 1.0
			if across * across + along * along > 1.0:
				sheet.clear_cell(sheet.index(row, column))
			else:
				inside += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = POCKET_SEED
	var pockets := maxi(1, roundi(inside * POCKET_SHARE))
	var placed := 0
	while placed < pockets:
		var i := sheet.index(rng.randi_range(1, rows - 2), rng.randi_range(1, columns - 2))
		if sheet.present[i] == 1 and sheet.kneading[i] > POCKET_KNEADED:
			sheet.kneading[i] = POCKET_KNEADED
			placed += 1
	return sheet


## Take the dough out of cell `i`: it is then outside the outline. Damage over the
## cell goes too, so a later fold cannot mirror it onto dough.
func clear_cell(i: int) -> void:
	present[i] = 0
	thickness[i] = 0.0
	broken[i] = 0
	var row := i / width_cells
	var column := i % width_cells
	var kept := PackedVector2Array()
	for span in _damage[column]:
		if span.x < row:
			kept.append(Vector2(span.x, minf(span.y, row)))
		if span.y > row + 1:
			kept.append(Vector2(maxf(span.x, row + 1), span.y))
	_damage[column] = kept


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
## An empty cell has no material.
func _breaks(i: int) -> bool:
	if present[i] == 0 or moisture[i] >= BRITTLE_MOISTURE:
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


## Mean over the cells with dough; empty cells have no moisture. 1.0 with no dough.
func mean_moisture() -> float:
	var total := 0.0
	var count := 0
	for i in moisture.size():
		if present[i] == 1:
			total += moisture[i]
			count += 1
	return total / count if count > 0 else 1.0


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
		folded = false
		_clear_span_along()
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
	var new_present := PackedByteArray()
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_present.resize(rows * width_cells)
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
			var a := index(base_row, column) if distance < base_rows else -1
			var b := index(flap_row, column) if distance < flap_rows else -1
			# An empty layer adds nothing, so the other layer lies there alone.
			if a >= 0 and present[a] == 0:
				a = -1 if b >= 0 else a
			if b >= 0 and present[b] == 0:
				b = -1 if a >= 0 else b
			if a >= 0 and b >= 0:
				var total := thickness[a] + thickness[b]
				var bonded := minf(moisture[a], moisture[b]) >= BOND_MOISTURE
				new_present[out] = 1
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
				var only := a if a >= 0 else b
				new_present[out] = present[only]
				new_thickness[out] = thickness[only]
				new_moisture[out] = moisture[only]
				new_laminated[out] = laminated[only]
				new_kneading[out] = kneading[only]
	_fold_damage(at_row, rows)
	# The crease is straight. The other end is the end of the longer layer; where
	# both layers end there, one wavy end shows.
	var far_end := wavy[Border.FIRST_ROW] if base_rows >= flap_rows else 0
	if flap_rows >= base_rows:
		if far_end == 0:
			cut_span[Border.FIRST_ROW] = cut_span[Border.LAST_ROW]
		far_end = maxi(far_end, wavy[Border.LAST_ROW])
	wavy[Border.FIRST_ROW] = far_end
	wavy[Border.LAST_ROW] = 0
	# No other piece fits against folded dough.
	teeth_room[Border.FIRST_ROW] = INF
	teeth_room[Border.LAST_ROW] = INF
	cut_span[Border.LAST_ROW] = WHOLE_SIDE
	_clear_span_along()
	length_cells = rows
	present = new_present
	thickness = new_thickness
	moisture = new_moisture
	laminated = new_laminated
	kneading = new_kneading
	folded = true
	_refresh_broken()


## Turn the sheet end for end on the bench: the last row becomes row 0. fold()
## leaves the crease in the last row, and the folded edge goes into the machine
## first, so the fold control turns the sheet around after folding. Every cell keeps
## its state, and damage intervals are mirrored with it.
func reverse_rows() -> void:
	var new_present := PackedByteArray()
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_present.resize(present.size())
	new_thickness.resize(thickness.size())
	new_moisture.resize(moisture.size())
	new_laminated.resize(laminated.size())
	new_kneading.resize(kneading.size())
	for row in length_cells:
		for column in width_cells:
			var from := index(length_cells - 1 - row, column)
			var to := index(row, column)
			new_present[to] = present[from]
			new_thickness[to] = thickness[from]
			new_moisture[to] = moisture[from]
			new_laminated[to] = laminated[from]
			new_kneading[to] = kneading[from]
	present = new_present
	thickness = new_thickness
	moisture = new_moisture
	laminated = new_laminated
	kneading = new_kneading
	var first_end := wavy[Border.FIRST_ROW]
	wavy[Border.FIRST_ROW] = wavy[Border.LAST_ROW]
	wavy[Border.LAST_ROW] = first_end
	var first_room := teeth_room[Border.FIRST_ROW]
	teeth_room[Border.FIRST_ROW] = teeth_room[Border.LAST_ROW]
	teeth_room[Border.LAST_ROW] = first_room
	var first_span := cut_span[Border.FIRST_ROW]
	cut_span[Border.FIRST_ROW] = cut_span[Border.LAST_ROW]
	cut_span[Border.LAST_ROW] = first_span
	var ends := cut_from.y * 2.0 + length()
	for side: int in [Border.FIRST_COLUMN, Border.LAST_COLUMN]:
		cut_span[side] = Vector2(ends - cut_span[side].y, ends - cut_span[side].x)
	for column in width_cells:
		for i in _damage[column].size():
			var span := _damage[column][i]
			_damage[column][i] = Vector2(length_cells - span.y, length_cells - span.x)
	_refresh_broken()


## The letter fold that squares the sheet: both ends fold to the middle, so the
## sheet lies in three layers a third as long. The round ends go inside, and the
## two fold lines are the new ends. Rows that do not divide by three stay in the
## middle part. It is two half folds, so layers merge, bond, and break along the
## creases as in fold(). Row 0 and the last row are both creases, so either end
## goes into the machine first. Returns false for a sheet under three rows.
##
## The second crease bends every layer that lies on it, so its brittle cells break
## before the first fold merges them. After the merge, a brittle layer under a moist
## one has a mean moisture that is not brittle, and the second fold misses it.
func letter_fold() -> bool:
	if length_cells < 3:
		return false
	var flap := length_cells / 3
	var rows := length_cells - flap
	for new_row in [flap - 1, flap]:
		var distance: int = rows - 1 - new_row
		var layers := [flap + distance]
		if distance < flap:
			layers.append(flap - 1 - distance)
		for row in layers:
			for column in width_cells:
				if _breaks(index(row, column)):
					_record_break(index(row, column))
	fold(flap)
	fold(flap)
	return true


## Turn the sheet 90 degrees on the bench: the first column becomes row 0 and the
## last row becomes the first column. Its length becomes its width. Returns false
## and changes nothing when the new width is more than `max_width`, so a turned
## sheet always fits between the rollers.
##
## Damage intervals run along rows, so after the turn each damaged span covers the
## whole cells it touched across the sheet, rasterized as _refresh_broken does.
## A break of whole cells keeps its exact size.
func turn(max_width: float = RollerModel.ROLLER_WIDTH) -> bool:
	if length() > max_width * (1.0 + 1e-6):
		return false
	var old_width := width_cells
	var old_length := length_cells
	var new_present := PackedByteArray()
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_present.resize(present.size())
	new_thickness.resize(thickness.size())
	new_moisture.resize(moisture.size())
	new_laminated.resize(laminated.size())
	new_kneading.resize(kneading.size())
	for row in old_length:
		for column in old_width:
			var from := index(row, column)
			var to := column * old_length + (old_length - 1 - row)
			new_present[to] = present[from]
			new_thickness[to] = thickness[from]
			new_moisture[to] = moisture[from]
			new_laminated[to] = laminated[from]
			new_kneading[to] = kneading[from]
	var new_damage: Array[PackedVector2Array] = []
	for column in old_length:
		new_damage.append(PackedVector2Array())
	for column in old_width:
		for span in _damage[column]:
			var first := clampi(floori(old_length - span.y), 0, old_length)
			var end := clampi(ceili(old_length - span.x), 0, old_length)
			for new_column in range(first, end):
				new_damage[new_column].append(Vector2(column, column + 1))
	_damage = new_damage
	var old_wavy := wavy.duplicate()
	wavy[Border.FIRST_ROW] = old_wavy[Border.FIRST_COLUMN]
	wavy[Border.LAST_ROW] = old_wavy[Border.LAST_COLUMN]
	wavy[Border.FIRST_COLUMN] = old_wavy[Border.LAST_ROW]
	wavy[Border.LAST_COLUMN] = old_wavy[Border.FIRST_ROW]
	var old_room := teeth_room.duplicate()
	teeth_room[Border.FIRST_ROW] = old_room[Border.FIRST_COLUMN]
	teeth_room[Border.LAST_ROW] = old_room[Border.LAST_COLUMN]
	teeth_room[Border.FIRST_COLUMN] = old_room[Border.LAST_ROW]
	teeth_room[Border.LAST_COLUMN] = old_room[Border.FIRST_ROW]
	var old_span := cut_span.duplicate()
	var across := cut_from.x + cut_from.y + length()
	var along := Vector2.ONE * (cut_from.y - cut_from.x)
	for pair: Array in [
		[Border.FIRST_ROW, Border.FIRST_COLUMN], [Border.LAST_ROW, Border.LAST_COLUMN]
	]:
		var span := old_span[pair[1]]
		cut_span[pair[0]] = Vector2(across - span.y, across - span.x)
	cut_span[Border.FIRST_COLUMN] = old_span[Border.LAST_ROW] + along
	cut_span[Border.LAST_COLUMN] = old_span[Border.FIRST_ROW] + along
	width_cells = old_length
	length_cells = old_width
	var old_cell_width := cell_width
	cell_width = cell_length
	cell_length = old_cell_width
	present = new_present
	thickness = new_thickness
	moisture = new_moisture
	laminated = new_laminated
	kneading = new_kneading
	_refresh_broken()
	return true


## Cut across the sheet `at` meters from the edge of row 0. Returns the piece on the
## row 0 side and the piece past the line, or none when the line misses the dough.
##
## Whole rows keep their cells. The row that the line crosses goes whole to the
## piece whose ends then land nearer where they were. Each piece takes its cell
## length from its exact share of the volume, so the pieces hold the volume of the
## sheet. Where all rows hold the same dough, a piece ends exactly at the line;
## where the crossed row holds more or less dough than the rows of its piece (a
## round end), the length can be off by up to half a row.
##
## `pinked` marks the new side of both pieces as wavy. The pinking wheel takes no
## dough, so cells and sizes are those of a straight cut.
func cut_across(at: float, pinked: bool = false) -> Array[SheetModel]:
	var pieces: Array[SheetModel] = []
	if pinched or at <= 0.0 or at >= length() or length_cells < 2:
		return pieces
	var row := mini(floori(at / cell_length), length_cells - 1)
	var share := at / cell_length - row
	var sums := _row_sums()
	var before := 0.0
	for r in row:
		before += sums[r]
	var after := 0.0
	for r in range(row + 1, length_cells):
		after += sums[r]
	# Volumes in units of cell_width * cell_length.
	var first_volume := before + share * sums[row]
	var rest_volume := after + (1.0 - share) * sums[row]
	if first_volume <= 0.0 or rest_volume <= 0.0:
		return pieces
	var best := -1
	var best_error := INF
	for split: int in [row, row + 1]:
		if split < 1 or split >= length_cells:
			continue
		var first_sum := before + (sums[row] if split > row else 0.0)
		var rest_sum := after + (sums[row] if split == row else 0.0)
		if first_sum <= 0.0 or rest_sum <= 0.0:
			continue
		var first_length := split * cell_length * first_volume / first_sum
		var rest_length := (length_cells - split) * cell_length * rest_volume / rest_sum
		var error := absf(first_length - at) + absf(rest_length - (length() - at))
		if error < best_error:
			best = split
			best_error = error
	if best < 0:
		return pieces
	var first := _rows_piece(0, best)
	var rest := _rows_piece(best, length_cells - best)
	first.cell_length = cell_length * first_volume / (before + (sums[row] if best > row else 0.0))
	rest.cell_length = cell_length * rest_volume / (after + (sums[row] if best == row else 0.0))
	# Both pieces end at the line, also when their lengths do not add up to the old one.
	first.cut_from.y += at - first.length()
	rest.cut_from.y += at
	# The line parts the dough of the row it crosses, and on a boundary that of both rows.
	var above := row - 1 if share < 1e-3 and row > 0 else row
	var below := row + 1 if share > 1.0 - 1e-3 and row < length_cells - 1 else row
	var span := _parted_span(
		index(above, 0), index(below, 0), 1, width_cells, cut_from.x, cell_width
	)
	first._set_cut_side(Border.LAST_ROW, pinked, span)
	rest._set_cut_side(Border.FIRST_ROW, pinked, span)
	var room := minf(
		first.length() + first._room_at(Border.FIRST_ROW),
		rest.length() + rest._room_at(Border.LAST_ROW)
	)
	first.teeth_room[Border.LAST_ROW] = room if pinked else INF
	rest.teeth_room[Border.FIRST_ROW] = room if pinked else INF
	pieces.append(first)
	pieces.append(rest)
	return pieces


## Cut along the sheet on the boundary before column `at_column`. Returns the piece
## with column 0 and the piece past the line, or none when the line misses the
## dough. Every cell keeps its state and size. `pinked` is as in cut_across().
func cut_along(at_column: int, pinked: bool = false) -> Array[SheetModel]:
	var pieces: Array[SheetModel] = []
	if pinched or at_column < 1 or at_column >= width_cells:
		return pieces
	var first := _columns_piece(0, at_column)
	var rest := _columns_piece(at_column, width_cells - at_column)
	if first.volume() <= 0.0 or rest.volume() <= 0.0:
		return pieces
	var span := _parted_span(
		at_column - 1, at_column, width_cells, length_cells, cut_from.y, cell_length
	)
	first._set_cut_side(Border.LAST_COLUMN, pinked, span)
	rest._set_cut_side(Border.FIRST_COLUMN, pinked, span)
	var room := minf(
		first.width() + first._room_at(Border.FIRST_COLUMN),
		rest.width() + rest._room_at(Border.LAST_COLUMN)
	)
	first.teeth_room[Border.LAST_COLUMN] = room if pinked else INF
	rest.teeth_room[Border.FIRST_COLUMN] = room if pinked else INF
	pieces.append(first)
	pieces.append(rest)
	return pieces


## Set the kind of the side that a cut just made and its cut_span. The other sides keep
## their kinds, but a side where the cut left no dough that a pinked cut parted is not wavy.
func _set_cut_side(side: Border, pinked: bool, span: Vector2) -> void:
	wavy[side] = 1 if pinked else 0
	cut_span[side] = span if pinked else WHOLE_SIDE
	for other: Border in Border.values():
		if wavy[other] == 1 and not _side_has_dough(other):
			wavy[other] = 0


## The cut_span of a cut between two lines of `count` cells. The lines start at cells `a`
## and `b` and go on by `step`; a place is parted where both have dough. `start` is the
## place of the first cell, and `size` is the length of a cell.
func _parted_span(a: int, b: int, step: int, count: int, start: float, size: float) -> Vector2:
	var first := count
	var last := -1
	for k in count:
		if present[a + k * step] == 1 and present[b + k * step] == 1:
			first = mini(first, k)
			last = k
	return Vector2(
		-INF if first == 0 else start + first * size,
		INF if last == count - 1 else start + (last + 1) * size
	)


## The two sides along the rows no longer have the places that their cuts had.
func _clear_span_along() -> void:
	cut_span[Border.FIRST_COLUMN] = WHOLE_SIDE
	cut_span[Border.LAST_COLUMN] = WHOLE_SIDE


## How far the far side of a piece gives way to the teeth of a new cut: a wavy side moves
## with them as far as its own teeth go, and a straight one does not.
func _room_at(side: Border) -> float:
	return teeth_room[side] if wavy[side] == 1 else 0.0


## True when `side` still has dough in its cut_span, more than a trace (MIN_WAVY_LENGTH).
func _side_has_dough(side: Border) -> bool:
	var along_rows := side == Border.FIRST_COLUMN or side == Border.LAST_COLUMN
	var start := cut_from.y if along_rows else cut_from.x
	var size := cell_length if along_rows else cell_width
	var parted := 0.0
	for k in length_cells if along_rows else width_cells:
		var i: int
		match side:
			Border.FIRST_ROW:
				i = index(0, k)
			Border.LAST_ROW:
				i = index(length_cells - 1, k)
			Border.FIRST_COLUMN:
				i = index(k, 0)
			_:
				i = index(k, width_cells - 1)
		if present[i] == 1:
			var from := maxf(start + k * size, cut_span[side].x)
			parted += maxf(0.0, minf(start + (k + 1) * size, cut_span[side].y) - from)
	return parted > (0.0 if cut_span[side] == WHOLE_SIDE else MIN_WAVY_LENGTH)


## Sum of the cell thicknesses in each row.
func _row_sums() -> PackedFloat64Array:
	var sums := PackedFloat64Array()
	sums.resize(length_cells)
	for row in length_cells:
		for column in width_cells:
			sums[row] += thickness[index(row, column)]
	return sums


## A new sheet of `rows` rows from `first_row` on, with their cells and damage.
func _rows_piece(first_row: int, rows: int) -> SheetModel:
	var piece := _empty_like(width_cells, rows)
	var from := first_row * width_cells
	var to := (first_row + rows) * width_cells
	piece.present = present.slice(from, to)
	piece.thickness = thickness.slice(from, to)
	piece.moisture = moisture.slice(from, to)
	piece.laminated = laminated.slice(from, to)
	piece.kneading = kneading.slice(from, to)
	for column in width_cells:
		var spans := PackedVector2Array()
		for span in _damage[column]:
			var low := maxf(span.x, first_row) - first_row
			var high := minf(span.y, first_row + rows) - first_row
			if high > low:
				spans.append(Vector2(low, high))
		piece._damage.append(spans)
	piece._refresh_broken()
	return piece


## A new sheet of `columns` columns from `first_column` on, with their cells and
## damage.
func _columns_piece(first_column: int, columns: int) -> SheetModel:
	var piece := _empty_like(columns, length_cells)
	piece.cut_from.x += first_column * cell_width
	for row in length_cells:
		for column in range(first_column, first_column + columns):
			var i := index(row, column)
			piece.present.append(present[i])
			piece.thickness.append(thickness[i])
			piece.moisture.append(moisture[i])
			piece.laminated.append(laminated[i])
			piece.kneading.append(kneading[i])
	for column in range(first_column, first_column + columns):
		piece._damage.append(_damage[column].duplicate())
	piece._refresh_broken()
	return piece


## A new sheet of the cells in `columns` and `rows`, each from the first to past the last.
## Its border is not a side of this sheet, so no side is wavy.
func patch(columns: Vector2i, rows: Vector2i) -> SheetModel:
	var piece := _rows_piece(rows.x, rows.y - rows.x)._columns_piece(
		columns.x, columns.y - columns.x
	)
	piece.cut_from.y += rows.x * cell_length
	for side: Border in Border.values():
		piece._set_cut_side(side, false, WHOLE_SIDE)
		piece.teeth_room[side] = INF
	return piece


func _empty_like(columns: int, rows: int) -> SheetModel:
	var piece := SheetModel.new()
	piece.width_cells = columns
	piece.length_cells = rows
	piece.cell_width = cell_width
	piece.cell_length = cell_length
	piece.wavy = wavy.duplicate()
	piece.teeth_room = teeth_room.duplicate()
	piece.cut_span = cut_span.duplicate()
	piece.cut_from = cut_from
	return piece


## Width of the sheet in meters, from grid border to grid border.
func width() -> float:
	return width_cells * cell_width


## Cells with dough in each row.
func row_widths() -> PackedInt32Array:
	var widths := PackedInt32Array()
	widths.resize(length_cells)
	for row in length_cells:
		var count := 0
		for column in width_cells:
			count += present[index(row, column)]
		widths[row] = count
	return widths


## How straight the ends are: the narrower of the first and last rows with dough,
## as a share of the widest row. 1 for straight ends; a round end is well below 1.
func end_fill() -> float:
	var widths := _occupied_widths()
	if widths.is_empty():
		return 0.0
	return minf(widths[0], widths[-1]) / float(_widest(widths))


## How uneven the width is along the length: the narrowest row with dough is this
## share narrower than the widest. 0 for an even width.
func width_spread() -> float:
	var widths := _occupied_widths()
	if widths.is_empty():
		return 0.0
	var narrowest := widths[0]
	for value in widths:
		narrowest = mini(narrowest, value)
	return 1.0 - float(narrowest) / _widest(widths)


func _occupied_widths() -> PackedInt32Array:
	var widths := PackedInt32Array()
	for value in row_widths():
		if value > 0:
			widths.append(value)
	return widths


static func _widest(widths: PackedInt32Array) -> int:
	var result := 0
	for value in widths:
		result = maxi(result, value)
	return result


## A cell on the outline: on the grid border, or next to an empty cell.
func _is_edge(row: int, column: int) -> bool:
	if row == 0 or row == length_cells - 1 or column == 0 or column == width_cells - 1:
		return true
	for step in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		if present[index(row + step.x, column + step.y)] == 0:
			return true
	return false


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
	var new_present := PackedByteArray()
	var new_thickness := PackedFloat32Array()
	var new_moisture := PackedFloat32Array()
	var new_laminated := PackedByteArray()
	var new_kneading := PackedFloat32Array()
	new_present.resize(rows * width_cells)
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
			new_present[out] = present[src]
			new_thickness[out] = source_thickness[src]
			new_moisture[out] = moisture[src]
			new_laminated[out] = laminated[src]
			new_kneading[out] = kneading[src]
			resampled_volume += source_thickness[src]
	_stretch_damage(row_lengths, total_length, rows)
	new_cell_length = source_volume / (resampled_volume * cell_width)
	length_cells = rows
	cell_length = new_cell_length
	present = new_present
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
		# Empty cells hold no dough to break, so a span keeps only its parts over
		# dough. Otherwise a later fold or turn would carry it onto dough.
		var kept := PackedVector2Array()
		for span in merged:
			var first := clampi(floori(span.x), 0, length_cells)
			var end := clampi(ceili(span.y), 0, length_cells)
			for row in range(first, end):
				if present[index(row, column)] != 1:
					continue
				var part := Vector2(maxf(span.x, row), minf(span.y, row + 1))
				if part.y <= part.x:
					continue
				broken[index(row, column)] = 1
				if not kept.is_empty() and part.x <= kept[-1].y:
					kept[-1] = Vector2(kept[-1].x, maxf(kept[-1].y, part.y))
				else:
					kept.append(part)
		_damage[column] = kept
