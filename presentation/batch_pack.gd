extends RefCounted

## Selects matching sheets or extruded bundles for one-click batch packing in free sale.

const PackFlight := preload("res://presentation/pack_flight.gd")


static func candidates(
	free_sale: SaleModel.FreeSale,
	cutting: CuttingPlace,
	extruder_rig: ExtruderRig,
	product_name: String
) -> Array[Node3D]:
	if free_sale.is_reorder():
		return _for_reorder(free_sale, cutting, extruder_rig, product_name)
	var selected_sheet := cutting.selected
	if is_instance_valid(selected_sheet) and cutting.pieces.has(selected_sheet):
		return _matching_sheet(free_sale, cutting, selected_sheet, product_name)
	var selected_bundle := extruder_rig.selected_bundle
	if is_instance_valid(selected_bundle) and extruder_rig.bundles.has(selected_bundle):
		return _matching_bundle(free_sale, extruder_rig, selected_bundle, product_name)
	return _unselected(free_sale, cutting, extruder_rig, product_name)


## The pieces that a bag can take: not the ones with filling.
static func _plain_pieces(cutting: CuttingPlace) -> Array[SheetMesh]:
	return cutting.pieces.filter(func(piece: SheetMesh) -> bool: return piece.filled == null)


static func _for_reorder(
	free_sale: SaleModel.FreeSale,
	cutting: CuttingPlace,
	extruder_rig: ExtruderRig,
	product_name: String
) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for piece in _plain_pieces(cutting):
		if free_sale.pack_reason(piece.sheet, product_name) == "":
			result.append(piece)
	for node in extruder_rig.bundles:
		var data := extruder_rig.bundle_data(node)
		if data != null and free_sale.pack_bundle_reason(data, product_name) == "":
			result.append(node)
	return result


static func _matching_sheet(
	free_sale: SaleModel.FreeSale, cutting: CuttingPlace, selected: SheetMesh, product_name: String
) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if selected.filled != null or free_sale.pack_reason(selected.sheet, product_name) != "":
		return result
	result.append(selected)
	var ref := SaleModel.PieceProfile.new(selected.sheet)
	for piece in _plain_pieces(cutting):
		if piece != selected and free_sale.pack_reason(piece.sheet, product_name) == "":
			if SaleModel.FreeSale.matches_profile(piece.sheet, ref):
				result.append(piece)
	return result


static func _matching_bundle(
	free_sale: SaleModel.FreeSale, extruder_rig: ExtruderRig, selected: Node3D, product_name: String
) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var selected_data := extruder_rig.bundle_data(selected)
	if selected_data == null or free_sale.pack_bundle_reason(selected_data, product_name) != "":
		return result
	result.append(selected)
	var ref := SaleModel.BundleProfile.new(selected_data)
	for node in extruder_rig.bundles:
		if node == selected:
			continue
		var data := extruder_rig.bundle_data(node)
		if data != null and free_sale.pack_bundle_reason(data, product_name) == "":
			if SaleModel.FreeSale.matches_bundle_profile(data, ref):
				result.append(node)
	return result


static func _unselected(
	free_sale: SaleModel.FreeSale,
	cutting: CuttingPlace,
	extruder_rig: ExtruderRig,
	product_name: String
) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var named := (
		free_sale.is_first_bag() and not SaleModel.FreeSale.normalized_name(product_name).is_empty()
	)
	if not named:
		for piece in _plain_pieces(cutting):
			if free_sale.pack_reason(piece.sheet, "") == "":
				result.append(piece)
		for node in extruder_rig.bundles:
			var data := extruder_rig.bundle_data(node)
			if data != null and free_sale.pack_bundle_reason(data, "") == "":
				result.append(node)
		return result
	var seed_sheet: SaleModel.PieceProfile = null
	for piece in _plain_pieces(cutting):
		if free_sale.pack_reason(piece.sheet, product_name) != "":
			continue
		if seed_sheet == null:
			seed_sheet = SaleModel.PieceProfile.new(piece.sheet)
			result.append(piece)
		elif SaleModel.FreeSale.matches_profile(piece.sheet, seed_sheet):
			result.append(piece)
	if not result.is_empty():
		return result
	var seed_bundle: SaleModel.BundleProfile = null
	for node in extruder_rig.bundles:
		var data := extruder_rig.bundle_data(node)
		if data == null or free_sale.pack_bundle_reason(data, product_name) != "":
			continue
		if seed_bundle == null:
			seed_bundle = SaleModel.BundleProfile.new(data)
			result.append(node)
		elif SaleModel.FreeSale.matches_bundle_profile(data, seed_bundle):
			result.append(node)
	return result


## Pack one candidate and start its flight; a refused item stays where it was.
static func pack_item(
	owner: Node3D,
	flights: PackFlight,
	free_sale: SaleModel.FreeSale,
	cutting: CuttingPlace,
	extruder_rig: ExtruderRig,
	item: Node3D,
	product_name: String,
	delay: int
) -> bool:
	if item is SheetMesh:
		var piece := item as SheetMesh
		if (
			piece.filled != null
			or free_sale.pack_reason(piece.sheet, product_name) != ""
			or not cutting.take_piece(piece)
		):
			return false
		if not free_sale.pack(piece.sheet, product_name):
			cutting.add_child(piece)
			cutting.pieces.append(piece)
			return false
		flights.start(owner, piece, delay)
		return true
	var data := extruder_rig.bundle_data(item)
	if (
		data == null
		or free_sale.pack_bundle_reason(data, product_name) != ""
		or not extruder_rig.take_bundle(item)
	):
		return false
	if not free_sale.pack_bundle(data, product_name):
		owner.add_child(item)
		extruder_rig.bundles.append(item)
		return false
	flights.start(owner, item, delay)
	return true
