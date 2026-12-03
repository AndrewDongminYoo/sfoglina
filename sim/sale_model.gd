class_name SaleModel
extends RefCounted

const LASAGNA_THICKNESS_LIMIT := 0.001

var bag: SheetModel = null
var sales := 0


## Return quality and lasagna order refusal reasons alongside the recognized form.
static func assess(sheet: SheetModel) -> Dictionary:
	var quality := _quality_reason(sheet)
	if quality == "empty":
		return {"accepted": false, "order": "empty", "quality": "empty", "shape": ""}
	var form_reason := _lasagna_form_reason(sheet)
	var order := "thickness" if sheet.thickest() >= LASAGNA_THICKNESS_LIMIT else form_reason
	var shape := "lasagna" if form_reason == "" else ""
	return {
		"accepted": quality == "" and order == "",
		"order": order,
		"quality": quality,
		"shape": shape
	}


static func _lasagna_form_reason(sheet: SheetModel) -> String:
	var bounds := footprint(sheet)
	var width := bounds.size.x * sheet.cell_width
	var length := bounds.size.y * sheet.cell_length
	var short_side := minf(width, length)
	var long_side := maxf(width, length)
	# A nanometer covers arithmetic roundoff, not an extra physical tolerance.
	if not (
		is_finite(short_side)
		and is_finite(long_side)
		and short_side >= 0.054 - 1e-9
		and short_side <= 0.081 + 1e-9
		and long_side >= 0.239 - 1e-9
		and long_side <= 0.251 + 1e-9
	):
		return "size"
	for row in range(bounds.position.y, bounds.end.y):
		for column in range(bounds.position.x, bounds.end.x):
			if sheet.present[sheet.index(row, column)] == 0:
				return "rectangle"
	return ""


## Occupied cell bounds; empty padding outside the dough is not part of its size.
static func footprint(sheet: SheetModel) -> Rect2i:
	var low := Vector2i(sheet.width_cells, sheet.length_cells)
	var high := Vector2i(-1, -1)
	for row in sheet.length_cells:
		for column in sheet.width_cells:
			if sheet.present[sheet.index(row, column)] != 0:
				low = low.min(Vector2i(column, row))
				high = high.max(Vector2i(column, row))
	if high.x < 0:
		return Rect2i()
	return Rect2i(low, high - low + Vector2i.ONE)


static func _quality_reason(sheet: SheetModel) -> String:
	if sheet == null or sheet.present.is_empty() or not sheet.present.has(1):
		return "empty"
	if sheet.folded:
		return "layers"
	for i in sheet.present.size():
		if sheet.present[i] == 0:
			continue
		if not is_finite(sheet.thickness[i]) or sheet.thickness[i] <= 0.0:
			return "thickness"
		if not is_finite(sheet.kneading[i]) or sheet.kneading[i] < 1.0:
			return "mixing"
		if sheet.broken[i] != 0:
			return "broken"
		if sheet.laminated[i] != 0:
			return "layers"
	return ""


func pack(sheet: SheetModel) -> bool:
	if bag != null or sales != 0 or not assess(sheet).accepted:
		return false
	bag = sheet
	return true


func deliver() -> bool:
	if bag == null or sales != 0:
		return false
	bag = null
	sales = 1
	return true


func reset() -> void:
	bag = null
	sales = 0


class FreeSale:
	extends RefCounted

	const BAG_PRICE := 5
	const DOUGH_COST := 1
	## At 1.00 g/cm³, a cubic meter of dough weighs one million grams.
	const GRAMS_PER_CUBIC_METER := 1_000_000.0
	const MINIMUM_GRAMS := 80.0

	var expenses := 0
	var packed_grams := 0.0
	var revenue := 0

	static func grams(sheet: SheetModel) -> float:
		return sheet.volume() * GRAMS_PER_CUBIC_METER

	func buy_dough() -> bool:
		if revenue != 0:
			return false
		expenses += DOUGH_COST
		return true

	func pack(sheet: SheetModel) -> bool:
		if revenue != 0 or SaleModel._quality_reason(sheet) != "":
			return false
		var weight := grams(sheet)
		if not is_finite(weight) or weight <= 0.0:
			return false
		packed_grams += weight
		return true

	func can_deliver() -> bool:
		# Cell thickness is stored with single precision.
		return revenue == 0 and packed_grams >= MINIMUM_GRAMS - 0.00001

	func deliver() -> bool:
		if not can_deliver():
			return false
		revenue = BAG_PRICE
		return true
