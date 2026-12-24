class_name SaleModel
extends RefCounted

const LASAGNA_THICKNESS_LIMIT := 0.001
const LASAGNA_SHORT_MIN := 0.054
const LASAGNA_SHORT_MAX := 0.081
const LASAGNA_LONG_MIN := 0.189
const LASAGNA_LONG_MAX := 0.241
const RIBBON_THICKNESS_LIMIT := 0.0012
const FARFALLE_LONG_MIN := 0.040
const FARFALLE_LONG_MAX := 0.050
const FARFALLE_SHORT_MIN := 0.020
const FARFALLE_SHORT_MAX := 0.025
## The form that a basic form becomes when both of its long sides are wavy.
const WAVY_FORMS := {"lasagna": "lasagne_ricce", "tagliatelle": "reginette"}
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
	var shape := _named_form(sheet, "lasagna" if form_reason == "" else _basic_form(sheet))
	return {
		"accepted": quality == "" and order == "",
		"order": order,
		"quality": quality,
		"shape": shape
	}


## Recognize a familiar cut pasta form from its size, outline, thickness, and wavy long sides.
## Any other wavy side leaves the basic form as it is.
static func recognize_pasta(sheet: SheetModel) -> String:
	return _named_form(sheet, _basic_form(sheet))


## The name of `sheet`, which has the size of the basic form `form`.
static func _named_form(sheet: SheetModel, form: String) -> String:
	if sheet != null and sheet.pinched:
		return "farfalle" if _is_farfalle(sheet) else ""
	if WAVY_FORMS.has(form) and PieceProfile.new(sheet).wavy_long == 2:
		return WAVY_FORMS[form]
	return form


static func _is_farfalle(sheet: SheetModel) -> bool:
	var bounds := footprint(sheet)
	if not _is_filled_rectangle(sheet, bounds) or sheet.thickest() >= RIBBON_THICKNESS_LIMIT:
		return false
	var profile := PieceProfile.new(sheet)
	if not (
		profile.length >= FARFALLE_LONG_MIN - 1e-9
		and profile.length <= FARFALLE_LONG_MAX + 1e-9
		and profile.width >= FARFALLE_SHORT_MIN - 1e-9
		and profile.width <= FARFALLE_SHORT_MAX + 1e-9
		and profile.wavy_long == 0
		and profile.wavy_short == 2
	):
		return false
	var along_rows := bounds.size.y * sheet.cell_length >= bounds.size.x * sheet.cell_width
	var first_side := SheetModel.Border.FIRST_ROW if along_rows else SheetModel.Border.FIRST_COLUMN
	var start := (
		sheet.cut_from.x + bounds.position.x * sheet.cell_width
		if along_rows
		else sheet.cut_from.y + bounds.position.y * sheet.cell_length
	)
	# Cut spans store meters in Vector2. Allow rounding at a shared boundary.
	for side in [first_side, first_side + 1]:
		var span := sheet.cut_span[side]
		if span.x > start + 1e-7 or span.y < start + profile.width - 1e-7:
			return false
	return true


## The form that the occupied bounds, outline, and thickness give, whatever the edges are.
static func _basic_form(sheet: SheetModel) -> String:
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
	# trunk-ignore(gdlint/max-returns): each return names one form.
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
	if sheet.pinched or not _is_filled_rectangle(sheet, bounds):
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


static func _quality_reason(
	sheet: SheetModel, layers: DoughLayers = null, at := Vector2.ZERO
) -> String:
	if sheet == null or sheet.present.is_empty() or not sheet.present.has(1):
		return "empty"
	if sheet.folded:
		return "layers"
	var corner := at - Vector2(sheet.width(), sheet.length()) * 0.5
	var size := Vector2(sheet.cell_width, sheet.cell_length)
	for i in sheet.present.size():
		if sheet.present[i] == 0:
			continue
		if layers != null:
			var col := i % sheet.width_cells
			var row := i / sheet.width_cells
			if not layers.dough_in_rect(Rect2(corner + Vector2(col, row) * size, size)):
				continue
		if not is_finite(sheet.thickness[i]) or sheet.thickness[i] <= 0.0:
			return "thickness"
		if not is_finite(sheet.kneading[i]) or sheet.kneading[i] < 1.0:
			return "mixing"
		if sheet.broken[i] != 0:
			return "broken"
		if sheet.laminated[i] != 0:
			return "layers"
	# trunk-ignore(gdlint/max-returns): each return names one reason.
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
	var pinched := false
	## How many of the two long sides and of the two short sides are wavy.
	var wavy_long := 0
	var wavy_short := 0
	var width: float

	## A null sheet leaves the defaults so that a restore can set the fields.
	func _init(sheet: SheetModel = null) -> void:
		if sheet == null:
			return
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
		pinched = sheet.pinched
		var rows := sheet.wavy[SheetModel.Border.FIRST_ROW] + sheet.wavy[SheetModel.Border.LAST_ROW]
		var columns := (
			sheet.wavy[SheetModel.Border.FIRST_COLUMN] + sheet.wavy[SheetModel.Border.LAST_COLUMN]
		)
		# The sides made of columns run along the sheet, so they are the long ones when it is
		# longer than wide. Turning the piece does not change the counts.
		wavy_long = columns if along >= across else rows
		wavy_short = rows if along >= across else columns
		width = minf(across, along)


class BundleProfile:
	extends RefCounted

	var die: int
	var length: float

	func _init(bundle: ExtruderModel.ExtrudedBundle = null) -> void:
		if bundle == null:
			return
		die = bundle.die
		length = bundle.length


class NamedProduct:
	extends RefCounted

	## The portrait of the customer who bought it; that customer comes back for it.
	var buyer := 0
	## The sale sequence number of its latest delivery: the named sale, a reorder, or a return.
	var last_sold := 0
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


# trunk-ignore(gdlint/max-public-methods): it is the whole sale state of the shop.
class FreeSale:
	extends RefCounted

	## REORDER is the product just named; RETURNING is an earlier product asked for again.
	enum BagKind { FIRST, ANONYMOUS, REORDER, RETURNING }

	## Saved names of BagKind, indexed by its values.
	const BAG_KIND_KEYS := ["first", "anonymous", "reorder", "returning"]
	## The number of customer portraits; customers rotate through them.
	const CUSTOMER_COUNT := 3
	## The portrait of the first free-sale customer.
	const FIRST_CUSTOMER := 2
	## The chance that a customer asks for an earlier product in place of a nameable bag.
	const RETURN_CHANCE := 0.3

	const FARFALLE_MINIMUM_GRAMS := 10.0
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

	## The portrait of the customer at the counter.
	var customer := FIRST_CUSTOMER
	var expenses := 0
	var extruder_cost := 0
	var extruder_owned := false
	var delivered := false
	var last_delivered_named := false
	var last_sale_price := 0
	var packed_grams := 0.0
	## True when the bag holds filled pasta, which shares no bag with other pasta.
	var packed_filled := false
	## True when the bag holds a piece with a wavy side.
	var packed_wavy := false
	var product: NamedProduct
	## Every registered product in registration order; product is the latest one.
	var products: Array[NamedProduct] = []
	var recognized_shape := ""
	## The product that the current reorder or returning bag asks for.
	var requested: NamedProduct
	var return_chance := RETURN_CHANCE
	## True when a customer came back for an earlier product.
	var returning: bool:
		get:
			return _bag_kind == BagKind.RETURNING
	var revenue := 0
	## Decides returning visits. Without it no earlier product is asked for again.
	var rng: RandomNumberGenerator
	var _bag_can_be_named := true
	var _bag_kind := BagKind.FIRST
	var _bundle_reference: BundleProfile
	var _packed_count := 0
	var _pending_reorder := false
	var _reference: PieceProfile
	## Counts deliveries, so the last sale of each product can be compared.
	var _sale_sequence := 0

	## source decides returning visits; without one no customer comes back.
	func _init(source: RandomNumberGenerator = null) -> void:
		rng = source

	static func grams(sheet: SheetModel) -> float:
		return sheet.volume() * GRAMS_PER_CUBIC_METER

	static func normalized_name(value: String) -> String:
		return _edge_whitespace.sub(value, "", true)

	## A randomized source for returning visits.
	static func random_source() -> RandomNumberGenerator:
		var source := RandomNumberGenerator.new()
		source.randomize()
		return source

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

	func minimum_bag_grams() -> float:
		return FARFALLE_MINIMUM_GRAMS if recognized_shape == "farfalle" else MINIMUM_GRAMS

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
		if _is_reserved(product_name):
			return "reserved_name"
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
		if _is_reserved(product_name):
			return "reserved_name"
		var reason := _sale_bundle_reason(bundle)
		if reason != "" or not _requires_named_piece(product_name):
			return reason
		if not _bag_can_be_named:
			return "mixed_bag"
		if _reference != null:
			return "different_kind"
		return _named_bundle_reason(BundleProfile.new(bundle))

	func pack(sheet: SheetModel, product_name: String = "") -> bool:
		if _is_reserved(product_name) or _sale_piece_reason(sheet) != "":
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
		packed_wavy = packed_wavy or sheet.wavy.has(1)
		return true

	func pack_bundle(bundle: ExtruderModel.ExtrudedBundle, product_name: String = "") -> bool:
		if _is_reserved(product_name) or _sale_bundle_reason(bundle) != "":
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

	## Why the bag does not take `layers`, as a key of LINES in filled_copy.gd.
	func pack_filled_reason(layers: DoughLayers, product_name: String = "") -> String:
		if is_reorder():
			return "pack_reorder"
		if _requires_named_piece(product_name):
			return "pack_named"
		if _packed_count > 0 and not packed_filled:
			return "pack_mixed"
		var reason := layers.pack_reason()
		if reason == "":
			var quality := SaleModel._quality_reason(layers.lower, layers, layers.lower_at)
			if quality == "":
				quality = SaleModel._quality_reason(layers.cover, layers, layers.cover_at)
			if quality != "":
				reason = "pack_" + quality
		return reason

	func pack_filled(layers: DoughLayers, product_name: String = "") -> bool:
		if delivered or pack_filled_reason(layers, product_name) != "":
			return false
		packed_filled = true
		if layers is FilledSheet and (layers.lower.wavy.has(1) or layers.cover.wavy.has(1)):
			packed_wavy = true
		_bag_can_be_named = false
		_packed_count += 1
		packed_grams += layers.grams()
		return true

	func can_name_bag() -> bool:
		return _bag_can_be_named

	func is_first_bag() -> bool:
		return _bag_kind == BagKind.FIRST

	## True for both a reorder of the product just named and a returning visit.
	func is_reorder() -> bool:
		return _bag_kind == BagKind.REORDER or _bag_kind == BagKind.RETURNING

	func has_next_customer() -> bool:
		return delivered

	func next_customer() -> bool:
		if not has_next_customer():
			return false
		requested = null
		if is_first_bag() and _pending_reorder:
			_bag_kind = BagKind.ANONYMOUS
			customer = _rotated_customer(product.buyer)
		elif _bag_kind == BagKind.ANONYMOUS and _pending_reorder:
			_bag_kind = BagKind.REORDER
			_pending_reorder = false
			requested = product
			customer = product.buyer
		else:
			var earlier := _returning_product()
			if earlier != null:
				_bag_kind = BagKind.RETURNING
				requested = earlier
				customer = earlier.buyer
			else:
				_bag_kind = BagKind.FIRST
				customer = _rotated_customer()
		_start_bag()
		return true

	## The next portrait after the current customer, skipping the current one and avoid.
	func _rotated_customer(avoid := -1) -> int:
		for step in range(1, CUSTOMER_COUNT + 1):
			var candidate := (customer + step) % CUSTOMER_COUNT
			if candidate != customer and candidate != avoid:
				return candidate
		return customer

	## The earlier product a customer asks for, or null when a nameable bag comes instead.
	## A name registered again counts once, with its latest measurements. The product sold
	## longest ago comes first; a product whose buyer is at the counter now is skipped.
	func _returning_product() -> NamedProduct:
		if rng == null or products.is_empty() or rng.randf() >= return_chance:
			return null
		var choice: NamedProduct = null
		var choice_sold := 0
		for item in _latest_products():
			var sold := _last_sold_by_name(item.name)
			if item.buyer == customer:
				continue
			if choice == null or sold < choice_sold:
				choice = item
				choice_sold = sold
		return choice

	## The latest product of each name, in order of first registration.
	func _latest_products() -> Array[NamedProduct]:
		var names: Array[String] = []
		var latest := {}
		for item in products:
			if not latest.has(item.name):
				names.append(item.name)
			latest[item.name] = item
		var result: Array[NamedProduct] = []
		for item_name in names:
			result.append(latest[item_name])
		return result

	func _last_sold_by_name(product_name: String) -> int:
		var sold := 0
		for item in products:
			if item.name == product_name:
				sold = maxi(sold, item.last_sold)
		return sold

	## Open an empty bag of the current kind; a reorder compares with the requested product.
	func _start_bag() -> void:
		delivered = false
		last_delivered_named = false
		last_sale_price = 0
		packed_filled = false
		packed_grams = 0.0
		packed_wavy = false
		recognized_shape = ""
		_packed_count = 0
		_bag_can_be_named = true
		var asked := requested if is_reorder() else null
		_reference = asked.reference if asked != null else null
		_bundle_reference = asked.bundle_reference if asked != null else null

	func can_deliver(product_name: String = "") -> bool:
		# Cell thickness is stored with single precision.
		return (
			not delivered
			and not _is_reserved(product_name)
			and packed_grams >= minimum_bag_grams() - 0.00001
			and (not _requires_named_piece(product_name) or _bag_can_be_named)
		)

	func deliver(product_name: String = "") -> bool:
		if not can_deliver(product_name):
			return false
		var name := normalized_name(product_name) if is_first_bag() else ""
		_sale_sequence += 1
		last_delivered_named = not name.is_empty()
		if last_delivered_named:
			product = NamedProduct.new(name, _reference, _bundle_reference)
			product.buyer = customer
			product.last_sold = _sale_sequence
			products.append(product)
			_pending_reorder = true
		elif is_reorder() and requested != null:
			requested.last_sold = _sale_sequence
		delivered = true
		last_sale_price = current_bag_price()
		revenue += last_sale_price
		return true

	## The ledger, the products, and the customer cycle; the open bag's contents are not saved.
	func to_save() -> Dictionary:
		var saved_products := []
		for item in products:
			var entry := {"buyer": item.buyer, "last_sold": item.last_sold, "name": item.name}
			if item.is_extruded():
				entry["bundle"] = {
					"die": item.bundle_reference.die, "length": item.bundle_reference.length
				}
			else:
				var ref := item.reference
				entry["piece"] = {
					"area": ref.area,
					"coverage": ref.coverage,
					"length": ref.length,
					"mean_thickness": ref.mean_thickness,
					"pinched": ref.pinched,
					"wavy_long": ref.wavy_long,
					"wavy_short": ref.wavy_short,
					"width": ref.width,
				}
			saved_products.append(entry)
		return {
			"bag_kind": BAG_KIND_KEYS[_bag_kind],
			"customer": customer,
			"delivered": delivered,
			"expenses": expenses,
			"extruder_cost": extruder_cost,
			"extruder_owned": extruder_owned,
			"pending_reorder": _pending_reorder,
			"products": saved_products,
			"requested": products.find(requested) if requested != null else -1,
			"revenue": revenue,
			"sale_sequence": _sale_sequence,
		}

	## Restore saved values with an empty bag; a delivered bag moves on to the next customer.
	## Invalid data changes nothing. This accepts what to_save() writes and refuses data that
	## breaks a type, range, or product rule; it is not a check against a hand-edited save.
	## legacy reads the first save layout, which has no customers, sale order, or requested
	## product; those take the values the game showed then.
	func restore(data: Dictionary, legacy := false) -> bool:
		var money := []
		for key in ["revenue", "expenses", "extruder_cost"]:
			# The ledger only adds sales and costs, so a negative amount is never valid.
			if not _is_whole(data.get(key)) or data[key] < 0:
				return false
			money.append(int(data[key]))
		for key in ["extruder_owned", "delivered", "pending_reorder"]:
			if not data.get(key) is bool:
				return false
		var kind: Variant = data.get("bag_kind")
		var saved_products: Variant = data.get("products")
		if not (kind is String and BAG_KIND_KEYS.has(kind) and saved_products is Array):
			return false
		var restored: Array[NamedProduct] = []
		for entry: Variant in saved_products:
			var item := _restore_product(entry)
			if item == null:
				return false
			restored.append(item)
		var restored_kind: BagKind = BAG_KIND_KEYS.find(kind)
		# Only an owned extruder makes bundles, so a bundle product without it is not a real save.
		var unowned_bundle: bool = (
			not data["extruder_owned"]
			and restored.any(func(p: NamedProduct): return p.is_extruded())
		)
		var orphan_reorder: bool = (
			restored.is_empty()
			and (restored_kind in [BagKind.REORDER, BagKind.RETURNING] or data["pending_reorder"])
		)
		var cycle := {}
		if unowned_bundle or orphan_reorder:
			pass
		elif legacy:
			cycle = _legacy_cycle(restored, restored_kind)
		else:
			cycle = _saved_cycle(data, saved_products, restored, restored_kind)
		if cycle.is_empty():
			return false
		revenue = money[0]
		expenses = money[1]
		extruder_cost = money[2]
		extruder_owned = data["extruder_owned"]
		products = restored
		product = null if restored.is_empty() else restored.back()
		_bag_kind = restored_kind
		_pending_reorder = data["pending_reorder"]
		customer = cycle.customer
		requested = null if cycle.requested < 0 else restored[cycle.requested]
		_sale_sequence = cycle.sale_sequence
		_start_bag()
		if data["delivered"]:
			delivered = true
			next_customer()
		return true

	## The first layout: every named bag was sold to the first free-sale portrait, the anonymous
	## customer had portrait 1, products sold in registration order, and a reorder asked for
	## the latest product. Sets buyer and last_sold on the restored products.
	static func _legacy_cycle(restored: Array[NamedProduct], kind: BagKind) -> Dictionary:
		if kind == BagKind.RETURNING:
			return {}
		for index in restored.size():
			restored[index].buyer = FIRST_CUSTOMER
			restored[index].last_sold = index + 1
		return {
			"customer": 1 if kind == BagKind.ANONYMOUS else FIRST_CUSTOMER,
			"requested": restored.size() - 1 if kind == BagKind.REORDER else -1,
			"sale_sequence": restored.size(),
		}

	## The saved customer, sale order, and requested product, or an empty Dictionary when they
	## break a range or cycle rule. Sets buyer and last_sold on the restored products.
	static func _saved_cycle(
		data: Dictionary, saved_products: Array, restored: Array[NamedProduct], kind: BagKind
	) -> Dictionary:
		var saved_customer: Variant = data.get("customer")
		var saved_requested: Variant = data.get("requested")
		var sequence: Variant = data.get("sale_sequence")
		if not (
			_is_portrait(saved_customer)
			and _is_whole(saved_requested)
			and saved_requested >= -1
			and saved_requested < restored.size()
			and _is_whole(sequence)
			and sequence >= restored.size()
		):
			return {}
		for index in restored.size():
			var entry: Dictionary = saved_products[index]
			var buyer: Variant = entry.get("buyer")
			var sold: Variant = entry.get("last_sold")
			if not (_is_portrait(buyer) and _is_whole(sold) and sold >= 1 and sold <= sequence):
				return {}
			restored[index].buyer = int(buyer)
			restored[index].last_sold = int(sold)
		var asks := kind == BagKind.REORDER or kind == BagKind.RETURNING
		if asks != (saved_requested >= 0):
			return {}
		if asks and restored[int(saved_requested)].buyer != int(saved_customer):
			return {}
		# A reorder asks for the product just named; no returning visit comes before it.
		if kind == BagKind.REORDER and int(saved_requested) != restored.size() - 1:
			return {}
		if kind == BagKind.RETURNING and data["pending_reorder"]:
			return {}
		# The anonymous customer before a reorder is never the buyer who comes next.
		if (
			kind == BagKind.ANONYMOUS
			and data["pending_reorder"]
			and restored.back().buyer == int(saved_customer)
		):
			return {}
		# trunk-ignore(gdlint/max-returns): each guard refuses one kind of bad save data.
		return {
			"customer": int(saved_customer),
			"requested": int(saved_requested),
			"sale_sequence": int(sequence),
		}

	static func _is_portrait(value: Variant) -> bool:
		return _is_whole(value) and value >= 0 and value < CUSTOMER_COUNT

	static func _restore_product(entry: Variant) -> NamedProduct:
		if not entry is Dictionary:
			return null
		var saved_name: Variant = entry.get("name")
		if not saved_name is String or normalized_name(saved_name).is_empty():
			return null
		# Chapter 2 names were free before version 3, so a product can already have one. A save
		# of any version can hold such a product, because write() reads its output back here.
		if PastaBook.is_reserved_name(saved_name, PastaBook.CHAPTER_ONE):
			return null
		var piece: Variant = entry.get("piece")
		var bundle: Variant = entry.get("bundle")
		if piece is Dictionary and bundle == null:
			var profile := PieceProfile.new()
			for key in ["area", "coverage", "length", "mean_thickness", "width"]:
				var value: Variant = piece.get(key)
				if not ((value is float or value is int) and is_finite(value) and value > 0.0):
					return null
				profile.set(key, float(value))
			if profile.coverage > 1.0:
				return null
			if not piece.get("pinched") is bool:
				return null
			profile.pinched = piece["pinched"]
			for key in ["wavy_long", "wavy_short"]:
				var count: Variant = piece.get(key)
				if not (_is_whole(count) and count >= 0 and count <= 2):
					return null
				profile.set(key, int(count))
			return NamedProduct.new(saved_name, profile)
		if bundle is Dictionary and piece == null:
			var die: Variant = bundle.get("die")
			var length: Variant = bundle.get("length")
			if not (
				_is_whole(die)
				and ExtruderModel.Die.values().has(int(die))
				and (length is float or length is int)
				and is_finite(length)
				and length > 0.0
			):
				return null
			var reference := BundleProfile.new()
			reference.die = int(die)
			reference.length = float(length)
			return NamedProduct.new(saved_name, null, reference)
		# trunk-ignore(gdlint/max-returns): each guard refuses one kind of bad save data.
		return null

	## JSON reads numbers as floats, and a float above 2^53 is not one exact whole number.
	## The bound also keeps int() inside the int range.
	static func _is_whole(value: Variant) -> bool:
		if value is int:
			return true
		return (
			value is float
			and is_finite(value)
			and value == floorf(value)
			and absf(value) <= 9007199254740992.0
		)

	## Only a first bag takes a typed name, so a reorder bag is never refused for one.
	func _is_reserved(product_name: String) -> bool:
		return is_first_bag() and PastaBook.is_reserved_name(product_name)

	func _requires_named_piece(product_name: String) -> bool:
		return is_reorder() or (is_first_bag() and not normalized_name(product_name).is_empty())

	func _sale_piece_reason(sheet: SheetModel) -> String:
		if delivered:
			return "closed"
		if packed_filled:
			return "filled_bag"
		var reason := SaleModel._quality_reason(sheet)
		if reason != "":
			return reason
		var weight := grams(sheet)
		return "" if is_finite(weight) and weight > 0.0 else "empty"

	func _sale_bundle_reason(bundle: ExtruderModel.ExtrudedBundle) -> String:
		if delivered:
			return "closed"
		if packed_filled:
			return "filled_bag"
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
		return _finish_reason(profile, _reference)

	static func _finish_reason(profile: PieceProfile, reference: PieceProfile) -> String:
		if profile.pinched != reference.pinched:
			return "needs_pinch" if reference.pinched else "needs_flat"
		return _edge_reason(profile, reference)

	## Why the wavy sides differ from the reference: the sides that differ and how many of
	## them the reference has wavy, as "wavy_long_2". Empty when they match.
	##
	## Long sides compare with long sides. Within the size tolerance a copy of a nearly square
	## piece can come out longer on its other side. So when the sizes also match with the piece
	## turned, the sides may match that way too.
	static func _edge_reason(profile: PieceProfile, reference: PieceProfile) -> String:
		if profile.wavy_long == reference.wavy_long and profile.wavy_short == reference.wavy_short:
			return ""
		if (
			_dimension_mismatch(profile.length, reference.width) == 0
			and _dimension_mismatch(profile.width, reference.length) == 0
			and profile.wavy_long == reference.wavy_short
			and profile.wavy_short == reference.wavy_long
		):
			return ""
		if profile.wavy_long != reference.wavy_long:
			return "wavy_long_%d" % reference.wavy_long
		return "wavy_short_%d" % reference.wavy_short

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
			and _finish_reason(profile, reference) == ""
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
