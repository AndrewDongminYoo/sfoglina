class_name SaleModel
extends RefCounted

const LASAGNA_THICKNESS_LIMIT := 0.001
const LASAGNA_SHORT_MIN := 0.054
const LASAGNA_SHORT_MAX := 0.081
const LASAGNA_LONG_MIN := 0.189
const LASAGNA_LONG_MAX := 0.241
const RIBBON_THICKNESS_LIMIT := 0.0012
const RIBBON_LONG_MIN := 0.179
const TAGLIATELLE_SHORT_MIN := 0.0045
const TAGLIATELLE_SHORT_MAX := 0.0125
const PAPPARDELLE_SHORT_MIN := 0.0145
const PAPPARDELLE_SHORT_MAX := 0.0355
const EXTRUDED_LONG_MIN := 0.179
const EXTRUDED_LONG_MAX := 0.321

var bag: SheetModel = null
var sales := 0


## Return quality and lasagna order refusal reasons alongside the recognized form.
static func assess(sheet: SheetModel) -> Dictionary:
	var quality := _quality_reason(sheet)
	if quality == "empty":
		return {"accepted": false, "order": "empty", "quality": "empty", "shape": ""}
	var form_reason := _lasagna_form_reason(sheet)
	var order := "thickness" if sheet.thickest() >= LASAGNA_THICKNESS_LIMIT else form_reason
	var shape := "lasagna" if form_reason == "" else recognize_pasta(sheet)
	return {
		"accepted": quality == "" and order == "",
		"order": order,
		"quality": quality,
		"shape": shape
	}


## Recognize a familiar straight-cut pasta form from its occupied bounds, outline, and thickness.
static func recognize_pasta(sheet: SheetModel) -> String:
	if sheet == null or sheet.present.is_empty() or not sheet.present.has(1):
		return ""
	var bounds := footprint(sheet)
	if not _is_filled_rectangle(sheet, bounds):
		return ""
	var width := bounds.size.x * sheet.cell_width
	var length := bounds.size.y * sheet.cell_length
	var short_side := minf(width, length)
	var long_side := maxf(width, length)
	if not (is_finite(short_side) and is_finite(long_side)):
		return ""
	var thickest := sheet.thickest()
	if (
		thickest < LASAGNA_THICKNESS_LIMIT
		and short_side >= LASAGNA_SHORT_MIN - 1e-9
		and short_side <= LASAGNA_SHORT_MAX + 1e-9
		and long_side >= LASAGNA_LONG_MIN - 1e-9
		and long_side <= LASAGNA_LONG_MAX + 1e-9
	):
		return "lasagna"
	if thickest < RIBBON_THICKNESS_LIMIT and long_side >= RIBBON_LONG_MIN - 1e-9:
		if (
			short_side >= TAGLIATELLE_SHORT_MIN - 1e-9
			and short_side <= TAGLIATELLE_SHORT_MAX + 1e-9
		):
			return "tagliatelle"
		if (
			short_side >= PAPPARDELLE_SHORT_MIN - 1e-9
			and short_side <= PAPPARDELLE_SHORT_MAX + 1e-9
		):
			return "pappardelle"
	return ""


## Recognize a familiar extruded long-pasta form from its die, length, and quality.
static func recognize_bundle(bundle: ExtruderModel.ExtrudedBundle) -> String:
	if bundle == null or bundle.tangled or bundle.broken:
		return ""
	if (
		is_finite(bundle.length)
		and bundle.length >= EXTRUDED_LONG_MIN - 1e-9
		and bundle.length <= EXTRUDED_LONG_MAX + 1e-9
	):
		return ExtruderModel.die_key(bundle.die)
	return ""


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
		and short_side >= LASAGNA_SHORT_MIN - 1e-9
		and short_side <= LASAGNA_SHORT_MAX + 1e-9
		and long_side >= LASAGNA_LONG_MIN - 1e-9
		and long_side <= LASAGNA_LONG_MAX + 1e-9
	):
		return "size"
	if not _is_filled_rectangle(sheet, bounds):
		return "rectangle"
	return ""


static func _is_filled_rectangle(sheet: SheetModel, bounds: Rect2i) -> bool:
	if not bounds.has_area():
		return false
	for row in range(bounds.position.y, bounds.end.y):
		for column in range(bounds.position.x, bounds.end.x):
			if sheet.present[sheet.index(row, column)] == 0:
				return false
	return true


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


class BundleProfile:
	extends RefCounted

	var die: int
	var length: float

	func _init(bundle: ExtruderModel.ExtrudedBundle) -> void:
		die = bundle.die
		length = bundle.length


class NamedProduct:
	extends RefCounted

	var name: String
	var reference: PieceProfile
	var bundle_reference: BundleProfile

	func _init(
		product_name: String, profile: PieceProfile = null, bundle: BundleProfile = null
	) -> void:
		name = product_name
		reference = profile
		bundle_reference = bundle

	func is_extruded() -> bool:
		return bundle_reference != null


class FreeSale:
	extends RefCounted

	enum BagKind { FIRST, ANONYMOUS, REORDER }

	const BAG_PRICE := 500
	const PRICE_PER_GRAM := 25.0
	const DOUGH_COST := 100
	const EXTRUDER_PRICE := 1500
	## At 1.00 g/cm³, a cubic meter of dough weighs one million grams.
	const GRAMS_PER_CUBIC_METER := 1_000_000.0
	const MINIMUM_GRAMS := 20.0
	const MINIMUM_NAMED_AREA := 0.0005  # 5 cm² in square meters.
	const MINIMUM_NAMED_BUNDLE_LENGTH := 0.10
	const COVERAGE_TOLERANCE := 0.10
	const DIMENSION_TOLERANCE := 0.20

	static var _edge_whitespace := RegEx.create_from_string(
		"\\A\\p{White_Space}+|\\p{White_Space}+\\z"
	)

	var expenses := 0
	var extruder_cost := 0
	var extruder_owned := false
	var delivered := false
	var last_delivered_named := false
	var last_sale_price := 0
	var packed_grams := 0.0
	var product: NamedProduct
	var recognized_shape := ""
	var revenue := 0
	var _bag_can_be_named := true
	var _bag_kind := BagKind.FIRST
	var _bundle_reference: BundleProfile
	var _packed_count := 0
	var _pending_reorder := false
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

	func buy_extruder_dough() -> bool:
		if not extruder_owned:
			return false
		expenses += DOUGH_COST
		return true

	func current_bag_price() -> int:
		return roundi(packed_grams * PRICE_PER_GRAM)

	func balance() -> int:
		return revenue - expenses - extruder_cost

	func can_buy_extruder() -> bool:
		return not extruder_owned and revenue >= EXTRUDER_PRICE

	func buy_extruder() -> bool:
		if not can_buy_extruder():
			return false
		extruder_owned = true
		extruder_cost = EXTRUDER_PRICE
		return true

	func pack_reason(sheet: SheetModel, product_name: String = "") -> String:
		var reason := _sale_piece_reason(sheet)
		if reason != "" or not _requires_named_piece(product_name):
			return reason
		if not _bag_can_be_named:
			return "mixed_bag"
		if _bundle_reference != null:
			return "different_kind"
		return _named_piece_reason(PieceProfile.new(sheet))

	func pack_bundle_reason(
		bundle: ExtruderModel.ExtrudedBundle, product_name: String = ""
	) -> String:
		var reason := _sale_bundle_reason(bundle)
		if reason != "" or not _requires_named_piece(product_name):
			return reason
		if not _bag_can_be_named:
			return "mixed_bag"
		if _reference != null:
			return "different_kind"
		return _named_bundle_reason(BundleProfile.new(bundle))

	func pack(sheet: SheetModel, product_name: String = "") -> bool:
		if _sale_piece_reason(sheet) != "":
			return false
		var named := _requires_named_piece(product_name)
		if named and (not _bag_can_be_named or _bundle_reference != null):
			return false
		if _bag_kind != BagKind.ANONYMOUS and _bag_can_be_named:
			if _bundle_reference != null:
				_bag_can_be_named = false
			else:
				var profile := PieceProfile.new(sheet)
				var reason := _named_piece_reason(profile)
				if named and reason != "":
					return false
				_bag_can_be_named = reason == ""
				if _bag_can_be_named and _reference == null:
					_reference = profile
		var shape := SaleModel.recognize_pasta(sheet)
		if _packed_count == 0:
			recognized_shape = shape
		elif recognized_shape != shape:
			recognized_shape = ""
		_packed_count += 1
		packed_grams += grams(sheet)
		return true

	func pack_bundle(bundle: ExtruderModel.ExtrudedBundle, product_name: String = "") -> bool:
		if _sale_bundle_reason(bundle) != "":
			return false
		var named := _requires_named_piece(product_name)
		if named and (not _bag_can_be_named or _reference != null):
			return false
		if _bag_kind != BagKind.ANONYMOUS and _bag_can_be_named:
			if _reference != null:
				_bag_can_be_named = false
			else:
				var profile := BundleProfile.new(bundle)
				var reason := _named_bundle_reason(profile)
				if named and reason != "":
					return false
				_bag_can_be_named = reason == ""
				if _bag_can_be_named and _bundle_reference == null:
					_bundle_reference = profile
		var shape := SaleModel.recognize_bundle(bundle)
		if _packed_count == 0:
			recognized_shape = shape
		elif recognized_shape != shape:
			recognized_shape = ""
		_packed_count += 1
		packed_grams += bundle.grams
		return true

	func can_name_bag() -> bool:
		return _bag_can_be_named

	func is_first_bag() -> bool:
		return _bag_kind == BagKind.FIRST

	func is_reorder() -> bool:
		return _bag_kind == BagKind.REORDER

	func has_next_customer() -> bool:
		if extruder_owned:
			return delivered
		return delivered and not is_reorder()

	func next_customer() -> bool:
		if not has_next_customer():
			return false
		if is_first_bag() and _pending_reorder:
			_bag_kind = BagKind.ANONYMOUS
		elif _bag_kind == BagKind.ANONYMOUS and _pending_reorder:
			_bag_kind = BagKind.REORDER
			_pending_reorder = false
		else:
			_bag_kind = BagKind.FIRST
		delivered = false
		last_delivered_named = false
		last_sale_price = 0
		packed_grams = 0.0
		recognized_shape = ""
		_packed_count = 0
		_bag_can_be_named = true
		_reference = product.reference if is_reorder() and product != null else null
		_bundle_reference = product.bundle_reference if is_reorder() and product != null else null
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
		last_delivered_named = not name.is_empty()
		if last_delivered_named:
			product = NamedProduct.new(name, _reference, _bundle_reference)
			_pending_reorder = true
		delivered = true
		last_sale_price = maxi(BAG_PRICE, current_bag_price())
		revenue += last_sale_price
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

	func _sale_bundle_reason(bundle: ExtruderModel.ExtrudedBundle) -> String:
		if delivered:
			return "closed"
		if bundle == null or not is_finite(bundle.grams) or bundle.grams <= 0.0:
			return "empty"
		if bundle.tangled:
			return "tangled"
		if bundle.broken:
			return "broken"
		return ""

	func _named_piece_reason(profile: PieceProfile) -> String:
		if profile.area < MINIMUM_NAMED_AREA - 1e-12:
			return "piece_area"
		if _reference == null:
			return ""
		for axis in [
			[profile.width, _reference.width, "too_narrow", "too_wide"],
			[profile.length, _reference.length, "too_short", "too_long"],
			[profile.mean_thickness, _reference.mean_thickness, "too_thin", "too_thick"],
		]:
			var diff := _dimension_mismatch(axis[0], axis[1])
			if diff != 0:
				return axis[2] if diff < 0 else axis[3]
		if absf(profile.coverage - _reference.coverage) > COVERAGE_TOLERANCE + 1e-9:
			return "different_outline"
		return ""

	func _named_bundle_reason(profile: BundleProfile) -> String:
		if profile.length < MINIMUM_NAMED_BUNDLE_LENGTH - 1e-9:
			return "too_short_bundle"
		if _bundle_reference == null:
			return ""
		if profile.die != _bundle_reference.die:
			return "different_die"
		var diff := _dimension_mismatch(profile.length, _bundle_reference.length)
		if diff != 0:
			return "too_short" if diff < 0 else "too_long"
		return ""

	static func matches_profile(sheet: SheetModel, reference: PieceProfile) -> bool:
		if SaleModel._quality_reason(sheet) != "" or reference == null:
			return false
		var profile := PieceProfile.new(sheet)
		if profile.area < MINIMUM_NAMED_AREA - 1e-12:
			return false
		return (
			_dimension_mismatch(profile.width, reference.width) == 0
			and _dimension_mismatch(profile.length, reference.length) == 0
			and _dimension_mismatch(profile.mean_thickness, reference.mean_thickness) == 0
			and absf(profile.coverage - reference.coverage) <= COVERAGE_TOLERANCE + 1e-9
		)

	static func matches_bundle_profile(
		bundle: ExtruderModel.ExtrudedBundle, reference: BundleProfile
	) -> bool:
		if bundle == null or bundle.tangled or bundle.broken or reference == null:
			return false
		if bundle.length < MINIMUM_NAMED_BUNDLE_LENGTH - 1e-9:
			return false
		return (
			bundle.die == reference.die
			and _dimension_mismatch(bundle.length, reference.length) == 0
		)

	static func _dimension_mismatch(value: float, expected: float) -> int:
		# Allow roundoff from cell dimensions and single-precision thickness.
		var margin := expected * DIMENSION_TOLERANCE + 1e-9
		if value < expected - margin:
			return -1
		if value > expected + margin:
			return 1
		return 0
