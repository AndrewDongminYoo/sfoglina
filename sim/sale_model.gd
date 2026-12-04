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


class PieceProfile:
	extends RefCounted

	var area: float
	var coverage: float
	var length: float
	var mean_thickness: float
	var width: float

	func _init(sheet: SheetModel) -> void:
		var cells := 0
		var thickness := 0.0
		for index in sheet.present.size():
			if sheet.present[index] != 0:
				cells += 1
				thickness += sheet.thickness[index]
		var bounds := SaleModel.footprint(sheet).size
		var across := bounds.x * sheet.cell_width
		var along := bounds.y * sheet.cell_length
		area = cells * sheet.cell_width * sheet.cell_length
		coverage = float(cells) / float(bounds.x * bounds.y)
		length = maxf(across, along)
		mean_thickness = thickness / cells
		width = minf(across, along)


class NamedProduct:
	extends RefCounted

	var name: String
	var reference: PieceProfile

	func _init(product_name: String, profile: PieceProfile) -> void:
		name = product_name
		reference = profile


class FreeSale:
	extends RefCounted

	enum BagKind { FIRST, ANONYMOUS, REORDER }

	const BAG_PRICE := 5
	const DOUGH_COST := 1
	## At 1.00 g/cm³, a cubic meter of dough weighs one million grams.
	const GRAMS_PER_CUBIC_METER := 1_000_000.0
	const MINIMUM_GRAMS := 80.0
	const MINIMUM_NAMED_AREA := 0.0005  # 5 cm² in square meters.
	const COVERAGE_TOLERANCE := 0.10
	const DIMENSION_TOLERANCE := 0.20

	static var _edge_whitespace := RegEx.create_from_string(
		"\\A\\p{White_Space}+|\\p{White_Space}+\\z"
	)

	var expenses := 0
	var delivered := false
	var packed_grams := 0.0
	var product: NamedProduct
	var revenue := 0
	var _bag_can_be_named := true
	var _bag_kind := BagKind.FIRST
	var _reference: PieceProfile

	static func grams(sheet: SheetModel) -> float:
		return sheet.volume() * GRAMS_PER_CUBIC_METER

	static func normalized_name(value: String) -> String:
		return _edge_whitespace.sub(value, "", true)

	func buy_dough() -> bool:
		if delivered:
			return false
		expenses += DOUGH_COST
		return true

	func pack_reason(sheet: SheetModel, product_name: String = "") -> String:
		var reason := _sale_piece_reason(sheet)
		if reason != "" or not _requires_named_piece(product_name):
			return reason
		if not _bag_can_be_named:
			return "mixed_bag"
		return _named_piece_reason(PieceProfile.new(sheet))

	func pack(sheet: SheetModel, product_name: String = "") -> bool:
		if _sale_piece_reason(sheet) != "":
			return false
		var named := _requires_named_piece(product_name)
		if named and not _bag_can_be_named:
			return false
		if _bag_kind != BagKind.ANONYMOUS and _bag_can_be_named:
			var profile := PieceProfile.new(sheet)
			var reason := _named_piece_reason(profile)
			if named and reason != "":
				return false
			_bag_can_be_named = reason == ""
			if _bag_can_be_named and _reference == null:
				_reference = profile
		packed_grams += grams(sheet)
		return true

	func can_name_bag() -> bool:
		return _bag_can_be_named

	func is_first_bag() -> bool:
		return _bag_kind == BagKind.FIRST

	func is_reorder() -> bool:
		return _bag_kind == BagKind.REORDER

	func has_next_customer() -> bool:
		return delivered and product != null and not is_reorder()

	func next_customer() -> bool:
		if not has_next_customer():
			return false
		_bag_kind = BagKind.ANONYMOUS if is_first_bag() else BagKind.REORDER
		delivered = false
		packed_grams = 0.0
		_bag_can_be_named = true
		_reference = product.reference if is_reorder() else null
		return true

	func can_deliver(product_name: String = "") -> bool:
		# Cell thickness is stored with single precision.
		return (
			not delivered
			and packed_grams >= MINIMUM_GRAMS - 0.00001
			and (not _requires_named_piece(product_name) or _bag_can_be_named)
		)

	func deliver(product_name: String = "") -> bool:
		if not can_deliver(product_name):
			return false
		var name := normalized_name(product_name) if is_first_bag() else ""
		if not name.is_empty():
			product = NamedProduct.new(name, _reference)
		delivered = true
		revenue += BAG_PRICE
		return true

	func _requires_named_piece(product_name: String) -> bool:
		return is_reorder() or (is_first_bag() and not normalized_name(product_name).is_empty())

	func _sale_piece_reason(sheet: SheetModel) -> String:
		if delivered:
			return "closed"
		var reason := SaleModel._quality_reason(sheet)
		if reason != "":
			return reason
		var weight := grams(sheet)
		return "" if is_finite(weight) and weight > 0.0 else "empty"

	func _named_piece_reason(profile: PieceProfile) -> String:
		if profile.area < MINIMUM_NAMED_AREA - 1e-12:
			return "piece_area"
		if _reference == null:
			return ""
		if not (
			_within_dimension(profile.width, _reference.width)
			and _within_dimension(profile.length, _reference.length)
			and _within_dimension(profile.mean_thickness, _reference.mean_thickness)
			and absf(profile.coverage - _reference.coverage) <= COVERAGE_TOLERANCE + 1e-9
		):
			return "different_shape"
		return ""

	static func _within_dimension(value: float, expected: float) -> bool:
		# Allow roundoff from cell dimensions and single-precision thickness.
		return absf(value - expected) <= expected * DIMENSION_TOLERANCE + 1e-9
