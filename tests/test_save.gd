extends "res://tests/harness.gd"

## Every test writes under its own user:// path and removes it, so a real save is never touched.


func run(_tree: SceneTree) -> void:
	_round_trip()
	_round_trip_is_stable()
	_restores_undelivered_reorder()
	_restores_delivered_bag()
	_restores_undelivered_return()
	_legacy_save_loads()
	_older_versions_upgrade()
	_bad_cycles()
	_delivered_save_rolls_on_load()
	_missing_file()
	_backup_recovers()
	_backup_read_in_place()
	_windows_failed_move_restores_save()
	_windows_failed_restore_reads_backup()
	_windows_write_after_failed_restore()
	_failed_write_keeps_save()
	_invalid_write_keeps_save()
	_damaged_file()
	_unmovable_damaged_file()
	_failed_write_after_retry_keeps_guard()
	_write_after_failed_retry_succeeds()
	_failed_open_is_not_empty_text()
	_unopenable_file_is_judged_later()
	_restored_save_is_not_moved_aside()
	_primary_save_after_blocked_backup_is_kept()
	_save_put_back_during_write_is_kept()
	_newer_schema_is_kept()
	_bad_types()


func _path(label: String) -> String:
	return "user://test_save_%d_%s.json" % [Time.get_ticks_usec(), label]


func _remove(path: String) -> void:
	for suffix in ["", ".bak", ".tmp", ".unreadable", ".unreadable.1", ".unreadable.2"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _piece() -> SheetModel:
	return SheetModel.create(20, 40, 0.005, 0.001, 1.0, 1.0)


func _fill(sale: SaleModel.FreeSale, product_name: String = "") -> bool:
	return sale.pack(_piece(), product_name) and sale.deliver(product_name)


func _fill_bundles(sale: SaleModel.FreeSale, product_name: String) -> bool:
	var bundle := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.LINGUINE, 0.22, 5.0)
	for _i in 4:
		if not sale.pack_bundle(bundle, product_name):
			return false
	return sale.deliver(product_name)


## A sale with a piece product and a later bundle product, now at the anonymous customer
## before the bundle product's reorder.
func _busy_sale() -> SaleModel.FreeSale:
	var sale := SaleModel.FreeSale.new()
	sale.buy_dough()
	sale.buy_dough()
	var ok := _fill(sale, "일요일 리본") and sale.next_customer()
	ok = ok and _fill(sale) and sale.next_customer() and _fill(sale) and sale.next_customer()
	ok = ok and sale.buy_extruder() and _fill_bundles(sale, "가는 면") and sale.next_customer()
	expect(ok, "fixture reaches the anonymous customer after a bundle product")
	return sale


## What the game writes, it reads back as the same values after a JSON round trip.
## A delivered bag moves on to the next customer when restored, so its second save is compared.
func _round_trip_is_stable() -> void:
	var named := SaleModel.FreeSale.new()
	expect(_fill(named, "일요일 리본"), "fixture delivers a named bag")
	var reorder := _busy_sale()
	expect(
		_fill(reorder) and reorder.next_customer() and reorder.is_reorder(),
		"fixture reaches the reorder"
	)
	for sale in [SaleModel.FreeSale.new(), named, _busy_sale(), reorder]:
		var first := _through_json(sale.to_save())
		var copy := SaleModel.FreeSale.new()
		expect(copy.restore(first), "a written save restores")
		var second := _through_json(copy.to_save())
		var again := SaleModel.FreeSale.new()
		expect(again.restore(second), "a restored save restores again")
		# JSON keeps about 15 significant digits, so the first load can round a profile number
		# far below the 20% reorder tolerance. After that load the save is a fixed point.
		expect(_text(again.to_save()) == _text(copy.to_save()), "a restored save keeps every value")
		if not sale.delivered:
			expect(
				_text(copy.to_save()).length() > 0 and copy.is_reorder() == sale.is_reorder(),
				"an open bag restores its customer"
			)


func _text(data: Dictionary) -> String:
	return JSON.stringify(data, "", true, true)


func _through_json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(_text(data))


func _round_trip() -> void:
	var path := _path("round_trip")
	var sale := _busy_sale()
	var book := PastaBook.new()
	book.record("pappardelle")
	var store := ShopSave.new(path)
	expect(store.write(true, book, sale), "the shop is written")
	expect(not FileAccess.file_exists(path + ".tmp"), "the temporary file is gone")
	var loaded_book := PastaBook.new()
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(loaded_book, loaded)
	expect(result.status == "ok" and result.first_play_done == true, "the save reads back")
	expect(
		(
			loaded.revenue == sale.revenue
			and loaded.expenses == sale.expenses
			and loaded.extruder_cost == sale.extruder_cost
			and loaded.extruder_owned
		),
		"the ledger and the extruder survive"
	)
	expect(loaded.products.size() == 2, "both products survive")
	if loaded.products.size() == 2:
		var piece := loaded.products[0]
		var original := sale.products[0].reference
		expect(piece.name == "일요일 리본" and not piece.is_extruded(), "piece product name")
		expect(
			(
				is_equal_approx(piece.reference.area, original.area)
				and is_equal_approx(piece.reference.coverage, original.coverage)
				and is_equal_approx(piece.reference.length, original.length)
				and is_equal_approx(piece.reference.mean_thickness, original.mean_thickness)
				and is_equal_approx(piece.reference.width, original.width)
			),
			"piece profile numbers survive"
		)
		var bundle := loaded.products[1]
		expect(
			(
				bundle.name == "가는 면"
				and bundle.is_extruded()
				and bundle.bundle_reference.die == ExtruderModel.Die.LINGUINE
				and is_equal_approx(bundle.bundle_reference.length, 0.22)
			),
			"bundle product survives"
		)
		expect(loaded.product == bundle, "the latest product is current")
	expect(
		not loaded.is_first_bag() and not loaded.is_reorder() and not loaded.delivered,
		"the anonymous customer comes back"
	)
	expect(_fill(loaded) and loaded.next_customer(), "the restored cycle goes on")
	expect(loaded.is_reorder(), "the pending reorder survives")
	expect(loaded_book.recorded_forms() == ["pappardelle"], "the book survives")
	loaded.revenue += 40
	expect(store.write(false, loaded_book, loaded), "a second write replaces the save")
	var replaced: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(
		(
			replaced is Dictionary
			and replaced.get("first_play_done") == false
			and replaced["shop"]["revenue"] == float(loaded.revenue)
		),
		"the second content is in place"
	)
	expect(
		not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"),
		"replacing leaves no temporary or backup file"
	)
	_remove(path)


func _restores_undelivered_reorder() -> void:
	var path := _path("reorder")
	var sale := SaleModel.FreeSale.new()
	var ok := _fill(sale, "리본") and sale.next_customer() and _fill(sale) and sale.next_customer()
	expect(ok and sale.is_reorder() and sale.pack(_piece()), "fixture fills part of a reorder")
	ShopSave.new(path).write(true, PastaBook.new(), sale)
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.is_reorder(), "the returning customer asks again")
	expect(loaded.packed_grams == 0.0 and not loaded.delivered, "with an empty bag")
	expect(loaded.pack_reason(_piece()) == "", "a matching piece is accepted")
	var narrow := SheetModel.create(10, 40, 0.005, 0.001, 1.0, 1.0)
	expect(loaded.pack_reason(narrow) == "too_narrow", "the saved product is the reference")
	_remove(path)


func _restores_delivered_bag() -> void:
	var path := _path("delivered")
	var sale := SaleModel.FreeSale.new()
	expect(_fill(sale, "리본") and sale.delivered, "fixture sells a named bag")
	ShopSave.new(path).write(true, PastaBook.new(), sale)
	var loaded := SaleModel.FreeSale.new()
	ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(
		not loaded.is_first_bag() and not loaded.is_reorder() and not loaded.delivered,
		"a delivered bag moves on to the anonymous customer"
	)
	_remove(path)


## A sale whose customer came back for the earlier of two products and has not been served.
func _returning_fixture() -> SaleModel.FreeSale:
	var sale := SaleModel.FreeSale.new()
	var ok := _fill(sale, "A") and sale.next_customer() and _fill(sale) and sale.next_customer()
	ok = ok and _fill(sale) and sale.next_customer() and _fill(sale, "B") and sale.next_customer()
	ok = ok and _fill(sale) and sale.next_customer() and _fill(sale)
	sale.rng = RandomNumberGenerator.new()
	sale.return_chance = 1.0
	ok = ok and sale.next_customer() and sale.returning
	expect(ok and sale.requested == sale.products[0], "fixture reaches a return for A")
	return sale


func _restores_undelivered_return() -> void:
	var path := _path("return")
	var sale := _returning_fixture()
	expect(sale.pack(_piece()), "fixture fills part of the returning bag")
	ShopSave.new(path).write(true, PastaBook.new(), sale)
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.returning, "the returning customer comes back")
	expect(
		loaded.requested == loaded.products[0] and loaded.customer == sale.customer,
		"the same customer asks for the same product"
	)
	expect(loaded.packed_grams == 0.0 and not loaded.delivered, "with an empty bag")
	for index in sale.products.size():
		expect(
			(
				loaded.products[index].buyer == sale.products[index].buyer
				and loaded.products[index].last_sold == sale.products[index].last_sold
			),
			"product %d keeps its buyer and last sale" % index
		)
	var copy := SaleModel.FreeSale.new()
	expect(
		copy.restore(loaded.to_save()) and _text(copy.to_save()) == _text(loaded.to_save()),
		"a returning save restores to the same values"
	)
	_remove(path)


## A version 1 save loads with the customers the game showed then.
func _legacy_save_loads() -> void:
	var path := _path("legacy")
	var sale := SaleModel.FreeSale.new()
	var ok := _fill(sale, "A") and sale.next_customer() and _fill(sale) and sale.next_customer()
	ok = ok and _fill(sale) and sale.next_customer() and _fill(sale, "B") and sale.next_customer()
	ok = ok and _fill(sale) and sale.next_customer()
	expect(ok and sale.is_reorder(), "fixture reaches the reorder of B")
	var shop := sale.to_save()
	for key in ["customer", "requested", "sale_sequence"]:
		shop.erase(key)
	for entry: Dictionary in shop["products"]:
		entry.erase("buyer")
		entry.erase("last_sold")
	var legacy := {"schema_version": 1, "first_play_done": true, "book": [], "shop": shop}
	_write_text(path, JSON.stringify(legacy))
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.is_reorder(), "a version 1 save loads")
	expect(
		(
			loaded.requested == loaded.products[1]
			and loaded.customer == SaleModel.FreeSale.FIRST_CUSTOMER
			and loaded.products[0].buyer == SaleModel.FreeSale.FIRST_CUSTOMER
			and loaded.products[0].last_sold < loaded.products[1].last_sold
		),
		"the reorder asks for the latest product, and products sold in registration order"
	)
	var text := FileAccess.get_file_as_string(path)
	expect(text == JSON.stringify(legacy), "loading does not rewrite the file")
	shop["bag_kind"] = "returning"
	var refused := SaleModel.FreeSale.new()
	expect(not refused.restore(shop, true), "a version 1 save has no returning customer")
	_remove(path)


## Literal version numbers keep these files what an older build wrote. 레지네테 was a free name then.
func _older_versions_upgrade() -> void:
	for version: int in [1, 2, 3]:
		var path := _path("version_%d" % version)
		var sale := SaleModel.FreeSale.new()
		sale.buy_dough()
		expect(_fill(sale, "리본") and sale.next_customer(), "fixture names a product")
		var shop := sale.to_save()
		var entry: Dictionary = shop["products"][0]
		entry["name"] = "레지네테"
		var kept := _through_json(shop)
		if version == 1:
			kept["customer"] = 1.0  # The portrait a version 1 build showed for this customer.
			for key in ["customer", "requested", "sale_sequence"]:
				shop.erase(key)
			entry.erase("buyer")
			entry.erase("last_sold")
		for key in ["wavy_long", "wavy_short"]:
			entry["piece"].erase(key)
		entry["piece"].erase("pinched")
		var forms := ["lasagna", "tagliatelle", "pappardelle"]
		var old := {"schema_version": version, "first_play_done": true, "book": forms, "shop": shop}
		_write_text(path, JSON.stringify(old, "", true, true))
		# The second pass loads the version 5 file that the first pass wrote.
		for step in ["version %d" % version, "version %d written again" % version]:
			var book := PastaBook.new()
			var loaded := SaleModel.FreeSale.new()
			var store := ShopSave.new(path)
			var status: String = store.read_into(book, loaded).status
			expect(status == "ok", "%s loads" % step)
			if status != "ok":
				break
			expect(book.recorded_forms() == forms, "%s keeps the book" % step)
			expect(book.multi_wheel_cutter_open(), "%s opens the cutter" % step)
			expect(not book.pinking_wheel_open(), "%s keeps the pinking wheel closed" % step)
			expect(_through_json(loaded.to_save()) == kept, "%s keeps the shop" % step)
			expect(store.write(true, book, loaded), "%s can be written" % step)
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			expect(data["schema_version"] == 5.0, "%s becomes version 5" % step)
			expect(data["shop"]["products"][0]["name"] == "레지네테", "%s keeps the name" % step)
		_remove(path)


## A save made right after a delivery picks the next customer on load with the game's roll,
## the same as pressing 다음 손님 would.
func _delivered_save_rolls_on_load() -> void:
	var path := _path("delivered_roll")
	var sale := SaleModel.FreeSale.new()
	var ok := _fill(sale, "A") and sale.next_customer() and _fill(sale) and sale.next_customer()
	ok = ok and _fill(sale) and sale.next_customer() and _fill(sale)
	expect(ok and sale.is_first_bag() and sale.delivered, "fixture sells an unnamed bag")
	ShopSave.new(path).write(true, PastaBook.new(), sale)
	var loaded := SaleModel.FreeSale.new(RandomNumberGenerator.new())
	loaded.return_chance = 1.0
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(
		result.status == "ok" and loaded.returning and loaded.requested == loaded.products[0],
		"the next customer after a load can come back for an earlier product"
	)
	_remove(path)


func _bad_cycles() -> void:
	var good := _returning_fixture().to_save()
	var cases := {
		"a returning bag without a product": {"requested": -1},
		"a customer who is not the buyer": {"customer": (int(good["customer"]) + 1) % 3},
		"a customer outside the portraits": {"customer": 3},
		"a requested index past the products": {"requested": 2},
		"a sale order behind the products": {"sale_sequence": 1},
		"a return before a pending reorder": {"pending_reorder": true},
	}
	var reorder := good.duplicate(true)
	reorder["bag_kind"] = "reorder"
	var late := good.duplicate(true)
	late["products"][0]["last_sold"] = int(good["sale_sequence"]) + 1
	var buyer := good.duplicate(true)
	buyer["products"][1]["buyer"] = -1
	var waiting := SaleModel.FreeSale.new()
	expect(
		_fill(waiting, "A") and waiting.next_customer(), "fixture reaches the anonymous customer"
	)
	var anonymous := waiting.to_save()
	expect(SaleModel.FreeSale.new().restore(anonymous), "the anonymous customer restores")
	anonymous["customer"] = waiting.product.buyer
	var broken := {
		"an anonymous customer who is the pending buyer": anonymous,
		"a reorder of a product other than the latest": reorder,
		"a last sale after the sale order": late,
		"a buyer outside the portraits": buyer,
	}
	for label: String in cases:
		var data := good.duplicate(true)
		data.merge(cases[label], true)
		broken[label] = data
	for label: String in broken:
		var sale := SaleModel.FreeSale.new()
		sale.revenue = 300
		expect(not sale.restore(broken[label]) and sale.revenue == 300, "%s fails" % label)
	expect(SaleModel.FreeSale.new().restore(good), "the unchanged save restores")


func _missing_file() -> void:
	var path := _path("missing")
	var result := ShopSave.new(path).read_into(PastaBook.new(), SaleModel.FreeSale.new())
	expect(result.status == "none" and result.first_play_done == false, "no save reads as none")
	expect(not FileAccess.file_exists(path), "reading creates no file")
	expect(not FileAccess.file_exists(path + ".unreadable"), "and moves nothing")


## A write that stopped after the copy and before the new file took the primary's place.
func _backup_recovers() -> void:
	var path := _path("backup")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 120
	var book := PastaBook.new()
	book.record("tagliatelle")
	expect(ShopSave.new(path).write(true, book, sale), "fixture writes a save")
	expect(DirAccess.rename_absolute(path, path + ".bak") == OK, "fixture leaves only the copy")
	var loaded_book := PastaBook.new()
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(loaded_book, loaded)
	expect(
		result.status == "ok" and result.first_play_done == true and loaded.revenue == 120,
		"the copy of the old save is read when the primary file is missing"
	)
	expect(loaded_book.recorded_forms() == ["tagliatelle"], "the book comes back from the copy")
	expect(
		FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"),
		"the copy becomes the primary file again"
	)
	_remove(path)


## The copy is read in place when it cannot be moved back to the primary path.
func _backup_read_in_place() -> void:
	var path := _path("backup_in_place")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 80
	expect(ShopSave.new(path).write(true, PastaBook.new(), sale), "fixture writes a save")
	expect(DirAccess.rename_absolute(path, path + ".bak") == OK, "fixture leaves only the copy")
	# A directory at the primary path makes the move back fail.
	expect(DirAccess.make_dir_absolute(path) == OK, "fixture blocks the primary path")
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(
		result.status == "ok" and result.first_play_done == true and loaded.revenue == 80,
		"the copy is read where it is"
	)
	expect(FileAccess.file_exists(path + ".bak"), "the copy stays")
	DirAccess.remove_absolute(path)
	_remove(path)


## On Windows the failed move removed the primary file first. The copy is moved back.
func _windows_failed_move_restores_save() -> void:
	var path := _path("windows_move")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 50
	var store := WindowsRenameSave.new(path)
	expect(store.write(true, PastaBook.new(), sale), "fixture writes a save")
	var before := FileAccess.get_file_as_string(path)
	store.failed_moves = 1
	sale.revenue = 90
	expect(not store.write(true, PastaBook.new(), sale), "the failed move fails the write")
	expect(store.saving_off, "a failed move turns saving off")
	expect(FileAccess.get_file_as_string(path) == before, "the old save is the primary file again")
	expect(not FileAccess.file_exists(path + ".bak"), "the copy was moved back")
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.revenue == 50, "the next launch loads the old save")
	_remove(path)


## On Windows the move and the move of the copy back both failed. The next launch reads .bak.
func _windows_failed_restore_reads_backup() -> void:
	var path := _path("windows_restore")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 50
	var store := WindowsRenameSave.new(path)
	expect(store.write(true, PastaBook.new(), sale), "fixture writes a save")
	var before := FileAccess.get_file_as_string(path)
	store.failed_moves = 2
	sale.revenue = 90
	expect(not store.write(true, PastaBook.new(), sale), "the failed move fails the write")
	expect(not FileAccess.file_exists(path), "no primary file stays")
	expect(FileAccess.get_file_as_string(path + ".bak") == before, "the copy holds the old save")
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.revenue == 50, "the next launch loads the old save")
	expect(
		FileAccess.get_file_as_string(path) == before and not FileAccess.file_exists(path + ".bak"),
		"the copy becomes the primary file again"
	)
	_remove(path)


## After both moves failed, a later write in the same session puts the new save in place. The
## old copy at .bak is not read while a primary file exists, and the next write removes it.
func _windows_write_after_failed_restore() -> void:
	var path := _path("windows_later")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 50
	var store := WindowsRenameSave.new(path)
	expect(store.write(true, PastaBook.new(), sale), "fixture writes a save")
	store.failed_moves = 2
	sale.revenue = 90
	expect(not store.write(true, PastaBook.new(), sale), "the failed move fails the write")
	sale.revenue = 120
	expect(store.write(true, PastaBook.new(), sale), "the next write works")
	expect(not store.saving_off, "saving is on again")
	var loaded := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.revenue == 120, "the next launch loads the new save")
	sale.revenue = 130
	expect(store.write(true, PastaBook.new(), sale), "a write over the new save works")
	expect(not FileAccess.file_exists(path + ".bak"), "the old copy is gone")
	loaded = SaleModel.FreeSale.new()
	result = ShopSave.new(path).read_into(PastaBook.new(), loaded)
	expect(result.status == "ok" and loaded.revenue == 130, "the latest save loads")
	_remove(path)


func _failed_write_keeps_save() -> void:
	var path := _path("failed_write")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 50
	var store := ShopSave.new(path)
	expect(store.write(true, PastaBook.new(), sale), "fixture writes a save")
	var before := FileAccess.get_file_as_string(path)
	# A directory at the temporary path makes the next write fail before any rename.
	expect(DirAccess.make_dir_absolute(path + ".tmp") == OK, "fixture blocks the temporary file")
	sale.revenue = 90
	expect(not store.write(true, PastaBook.new(), sale), "the blocked write fails")
	expect(store.saving_off, "a failed write turns saving off")
	expect(FileAccess.get_file_as_string(path) == before, "the previous primary file stays")
	DirAccess.remove_absolute(path + ".tmp")
	expect(
		store.write(true, PastaBook.new(), sale) and not store.saving_off, "the next write works"
	)
	_remove(path)


## A state that read_into() would refuse is never written over a good save.
func _invalid_write_keeps_save() -> void:
	var path := _path("invalid_write")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 50
	var store := ShopSave.new(path)
	expect(store.write(true, PastaBook.new(), sale), "fixture writes a save")
	var before := FileAccess.get_file_as_string(path)
	sale.expenses = -10
	expect(not store.write(true, PastaBook.new(), sale), "a write that would not load fails")
	expect(FileAccess.get_file_as_string(path) == before, "the previous primary file stays")
	expect(
		not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"),
		"the refused write leaves no temporary or backup file"
	)
	_remove(path)


func _damaged_file() -> void:
	var path := _path("damaged")
	_write_text(path, "{not json")
	var store := ShopSave.new(path)
	var result := store.read_into(PastaBook.new(), SaleModel.FreeSale.new())
	expect(result.status == "unreadable", "a damaged save is unreadable")
	expect(not FileAccess.file_exists(path), "the damaged file is moved away")
	expect(
		FileAccess.get_file_as_string(path + ".unreadable") == "{not json",
		"the damaged file is kept as it was"
	)
	_write_text(path, "{still not json")
	expect(
		store.read_into(PastaBook.new(), SaleModel.FreeSale.new()).status == "unreadable", "again"
	)
	expect(
		(
			FileAccess.get_file_as_string(path + ".unreadable") == "{not json"
			and FileAccess.get_file_as_string(path + ".unreadable.1") == "{still not json"
		),
		"a second damaged file does not overwrite the first"
	)
	_remove(path)


## A damaged file that cannot be moved aside blocks writes until a later retry moves it.
func _unmovable_damaged_file() -> void:
	var path := _path("unmovable")
	_write_text(path, "{not json")
	# A directory at the first aside name makes the move fail.
	expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
	var store := ShopSave.new(path)
	var sale := SaleModel.FreeSale.new()
	var result := store.read_into(PastaBook.new(), sale)
	expect(result.status == "unreadable" and store.saving_off, "saving is off after the read")
	expect(not store.write(true, PastaBook.new(), sale), "a write while blocked fails")
	expect(store.saving_off, "saving stays off")
	expect(
		FileAccess.get_file_as_string(path) == "{not json", "the damaged file is not overwritten"
	)
	DirAccess.remove_absolute(path + ".unreadable")
	sale.revenue = 30
	expect(store.write(true, PastaBook.new(), sale), "the write after the cause is gone succeeds")
	expect(not store.saving_off, "saving is on again")
	expect(
		FileAccess.get_file_as_string(path + ".unreadable") == "{not json",
		"the retry moved the damaged file aside"
	)
	var loaded := SaleModel.FreeSale.new()
	expect(
		(
			ShopSave.new(path).read_into(PastaBook.new(), loaded).status == "ok"
			and loaded.revenue == 30
		),
		"the new save is in place"
	)
	_remove(path)


## A retry that moves the damaged file aside but then fails to write keeps the guard, so a
## save put back at the path before the next write is not overwritten.
func _failed_write_after_retry_keeps_guard() -> void:
	var newer := SaleModel.FreeSale.new()
	newer.revenue = 700
	var newer_text := JSON.stringify(
		{
			"schema_version": ShopSave.SCHEMA_VERSION + 1,
			"first_play_done": true,
			"book": [],
			"shop": newer.to_save()
		}
	)
	var path := _path("retry_fails")
	_write_text(path, "{not json")
	expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
	var store := ShopSave.new(path)
	var sale := SaleModel.FreeSale.new()
	store.read_into(PastaBook.new(), sale)
	DirAccess.remove_absolute(path + ".unreadable")
	expect(DirAccess.make_dir_absolute(path + ".tmp") == OK, "fixture blocks the temporary file")
	expect(not store.write(true, PastaBook.new(), sale), "the write after the move fails")
	expect(
		FileAccess.get_file_as_string(path + ".unreadable") == "{not json",
		"the retry moved the damaged file aside"
	)
	expect(store.saving_off, "saving stays off")
	DirAccess.remove_absolute(path + ".tmp")
	_write_text(path, newer_text)
	expect(not store.write(true, PastaBook.new(), sale), "the write does not replace it")
	expect(store.saving_off, "saving stays off")
	expect(FileAccess.get_file_as_string(path) == newer_text, "the newer save stays")
	expect(not FileAccess.file_exists(path + ".bak"), "no copy of the newer save is made")
	_remove(path)


## A retry that moves the damaged file aside but then fails to write lets a later write go on
## when nothing was put back at the path.
func _write_after_failed_retry_succeeds() -> void:
	var path := _path("retry_recovers")
	_write_text(path, "{not json")
	expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
	var store := ShopSave.new(path)
	var sale := SaleModel.FreeSale.new()
	store.read_into(PastaBook.new(), sale)
	DirAccess.remove_absolute(path + ".unreadable")
	expect(DirAccess.make_dir_absolute(path + ".tmp") == OK, "fixture blocks the temporary file")
	expect(not store.write(true, PastaBook.new(), sale), "the write after the move fails")
	expect(not FileAccess.file_exists(path), "the damaged file is gone from the path")
	DirAccess.remove_absolute(path + ".tmp")
	sale.revenue = 40
	expect(store.write(true, PastaBook.new(), sale), "the next write succeeds")
	expect(not store.saving_off, "saving is on again")
	var loaded := SaleModel.FreeSale.new()
	expect(
		(
			ShopSave.new(path).read_into(PastaBook.new(), loaded).status == "ok"
			and loaded.revenue == 40
		),
		"the new save is in place"
	)
	_remove(path)


## A failed open is told from an empty file, although Godot returns "" for both.
func _failed_open_is_not_empty_text() -> void:
	var path := _path("open")
	var store := ShopSave.new(path)
	expect(not store._read_file(path) is String, "a file that cannot be opened gives no text")
	_write_text(path, "")
	var empty: Variant = store._read_file(path)
	expect(empty is String and empty == "", "an empty file gives empty text")
	_remove(path)


## A file that cannot be opened or moved at the read is judged when it can be opened again: a
## damaged file is then moved aside and the write succeeds, and a usable save is kept.
func _unopenable_file_is_judged_later() -> void:
	var good := SaleModel.FreeSale.new()
	good.revenue = 70
	for usable: bool in [false, true]:
		var path := _path("unopenable")
		var expected := "{not json"
		if usable:
			expect(ShopSave.new(path).write(true, PastaBook.new(), good), "fixture saves")
			expected = FileAccess.get_file_as_string(path)
		else:
			_write_text(path, expected)
		expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
		var store := UnopenableSave.new(path)
		var sale := SaleModel.FreeSale.new()
		var result := store.read_into(PastaBook.new(), sale)
		expect(result.status == "unreadable" and store.saving_off, "saving is off after the read")
		expect(not store.write(true, PastaBook.new(), sale), "a write while it cannot open fails")
		expect(FileAccess.get_file_as_string(path) == expected, "the file is not overwritten")
		store.closed = false
		DirAccess.remove_absolute(path + ".unreadable")
		sale.revenue = 40
		if usable:
			expect(not store.write(true, PastaBook.new(), sale), "the usable save is not replaced")
			expect(store.saving_off, "saving stays off")
			expect(FileAccess.get_file_as_string(path) == expected, "the usable save stays")
			expect(not FileAccess.file_exists(path + ".unreadable"), "nothing was moved aside")
		else:
			expect(
				store.write(true, PastaBook.new(), sale), "the write after access returns succeeds"
			)
			expect(not store.saving_off, "saving is on again")
			expect(
				FileAccess.get_file_as_string(path + ".unreadable") == expected,
				"the retry moved the damaged file aside"
			)
		_remove(path)


## A good save or a newer-schema save put back at the blocked path is neither moved aside
## nor overwritten.
func _restored_save_is_not_moved_aside() -> void:
	var newer := SaleModel.FreeSale.new()
	newer.revenue = 700
	var newer_text := JSON.stringify(
		{
			"schema_version": ShopSave.SCHEMA_VERSION + 1,
			"first_play_done": true,
			"book": [],
			"shop": newer.to_save()
		}
	)
	for restored_text: String in ["", newer_text]:
		var path := _path("restored")
		_write_text(path, "{not json")
		expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
		var store := ShopSave.new(path)
		var sale := SaleModel.FreeSale.new()
		store.read_into(PastaBook.new(), sale)
		expect(store.saving_off, "saving is off after the read")
		var expected := restored_text
		if restored_text.is_empty():
			var good := SaleModel.FreeSale.new()
			good.revenue = 70
			expect(ShopSave.new(path).write(true, PastaBook.new(), good), "fixture restores a save")
			expected = FileAccess.get_file_as_string(path)
		else:
			_write_text(path, restored_text)
		# With the block gone, a move would now succeed, so only the content check stops it.
		DirAccess.remove_absolute(path + ".unreadable")
		sale.revenue = 40
		expect(not store.write(true, PastaBook.new(), sale), "the write does not replace it")
		expect(store.saving_off, "saving stays off")
		expect(FileAccess.get_file_as_string(path) == expected, "the restored save stays")
		expect(not FileAccess.file_exists(path + ".unreadable"), "nothing was moved aside")
		_remove(path)


## When the blocked file is the copy at .bak, a save put back at the primary path is kept.
func _primary_save_after_blocked_backup_is_kept() -> void:
	var newer := SaleModel.FreeSale.new()
	newer.revenue = 700
	var newer_text := JSON.stringify(
		{
			"schema_version": ShopSave.SCHEMA_VERSION + 1,
			"first_play_done": true,
			"book": [],
			"shop": newer.to_save()
		}
	)
	for primary_text: String in ["", newer_text]:
		var path := _path("primary_after_backup")
		_write_text(path + ".bak", "{not json")
		# A directory at the primary path makes the recovery of the copy fail, so the read
		# uses the copy where it is. A directory at the aside name makes its move fail.
		expect(DirAccess.make_dir_absolute(path) == OK, "fixture blocks the recovery")
		expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
		var store := ShopSave.new(path)
		var sale := SaleModel.FreeSale.new()
		store.read_into(PastaBook.new(), sale)
		expect(store.saving_off, "saving is off after the read")
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".unreadable")
		var expected := primary_text
		if primary_text.is_empty():
			var good := SaleModel.FreeSale.new()
			good.revenue = 70
			expect(ShopSave.new(path).write(true, PastaBook.new(), good), "fixture saves")
			expected = FileAccess.get_file_as_string(path)
		else:
			_write_text(path, primary_text)
		sale.revenue = 40
		expect(not store.write(true, PastaBook.new(), sale), "the write does not replace it")
		expect(store.saving_off, "saving stays off")
		expect(FileAccess.get_file_as_string(path) == expected, "the primary save stays")
		expect(
			FileAccess.get_file_as_string(path + ".bak") == "{not json", "the copy is not deleted"
		)
		expect(not FileAccess.file_exists(path + ".unreadable"), "nothing was moved aside")
		_remove(path)


func _newer_schema_is_kept() -> void:
	var path := _path("newer")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 700
	var text := JSON.stringify(
		{
			"schema_version": ShopSave.SCHEMA_VERSION + 1,
			"first_play_done": true,
			"book": [],
			"shop": sale.to_save()
		}
	)
	_write_text(path, text)
	var store := ShopSave.new(path)
	var loaded := SaleModel.FreeSale.new()
	var result := store.read_into(PastaBook.new(), loaded)
	expect(result.status == "unreadable" and loaded.revenue == 0, "a newer save is not loaded")
	expect(FileAccess.get_file_as_string(path + ".unreadable") == text, "the newer save is kept")
	expect(store.write(false, PastaBook.new(), loaded), "the next write succeeds")
	var fresh: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(
		fresh is Dictionary and fresh.get("schema_version") == float(ShopSave.SCHEMA_VERSION),
		"the next write creates a file of the current version"
	)
	expect(FileAccess.get_file_as_string(path + ".unreadable") == text, "the kept file is intact")
	_remove(path)


func _bad_types() -> void:
	var path := _path("bad_types")
	var source := SaleModel.FreeSale.new()
	var shop := source.to_save()
	shop["revenue"] = "lots"
	_write_text(
		path,
		JSON.stringify({"schema_version": 1, "first_play_done": true, "book": [], "shop": shop})
	)
	var sale := SaleModel.FreeSale.new()
	sale.revenue = 300
	var book := PastaBook.new()
	book.record("lasagna")
	var result := ShopSave.new(path).read_into(book, sale)
	expect(result.status == "unreadable", "a wrong type is unreadable")
	expect(
		sale.revenue == 300 and book.recorded_forms() == ["lasagna"],
		"the passed state is unchanged"
	)
	for key in ["revenue", "expenses", "extruder_cost"]:
		var negative := source.to_save()
		negative[key] = -1
		expect(not sale.restore(negative) and sale.revenue == 300, "a negative %s fails" % key)
		var huge := source.to_save()
		huge[key] = 1e20
		expect(not sale.restore(huge) and sale.revenue == 300, "a %s outside int fails" % key)
	var orphan := source.to_save()
	orphan["bag_kind"] = "reorder"
	expect(not sale.restore(orphan) and sale.revenue == 300, "a reorder without a product fails")
	var reserved := source.to_save()
	reserved["products"] = [
		{"buyer": 2, "last_sold": 1, "name": " Lasagna", "bundle": {"die": 1, "length": 0.2}}
	]
	reserved["extruder_owned"] = true
	reserved["sale_sequence"] = 1
	expect(not sale.restore(reserved) and sale.revenue == 300, "a book name as product fails")
	var odd := source.to_save()
	odd["sale_sequence"] = 1
	odd["products"] = [
		{"buyer": 2, "last_sold": 1, "name": "x", "bundle": {"die": 7, "length": 0.2}}
	]
	expect(not sale.restore(odd), "an unknown die fails")
	odd["products"] = [{"buyer": 2, "last_sold": 1, "name": "x", "piece": {"area": 1.0}}]
	expect(not sale.restore(odd), "a partial profile fails")
	var piece := {"area": 0.001, "coverage": 1.0, "length": 0.05, "mean_thickness": 0.001}
	piece.merge({"pinched": false, "wavy_long": 0, "wavy_short": 0})
	for width: float in [0.0, -0.02]:
		piece["width"] = width
		odd["products"] = [{"buyer": 2, "last_sold": 1, "name": "x", "piece": piece.duplicate()}]
		expect(not sale.restore(odd), "a piece width of %s fails" % width)
	piece["width"] = 0.02
	piece["coverage"] = 1.5
	odd["products"] = [{"buyer": 2, "last_sold": 1, "name": "x", "piece": piece.duplicate()}]
	expect(not sale.restore(odd), "a coverage above 1 fails")
	odd["products"] = [
		{"buyer": 2, "last_sold": 1, "name": "x", "bundle": {"die": 0, "length": 0.0}}
	]
	expect(not sale.restore(odd), "a zero bundle length fails")
	var unowned := source.to_save()
	unowned["products"] = [
		{"buyer": 2, "last_sold": 1, "name": "x", "bundle": {"die": 0, "length": 0.2}}
	]
	unowned["pending_reorder"] = true
	unowned["sale_sequence"] = 1
	expect(
		not sale.restore(unowned) and sale.revenue == 300,
		"a bundle product without the extruder fails"
	)
	unowned["extruder_owned"] = true
	unowned["extruder_cost"] = SaleModel.FreeSale.EXTRUDER_PRICE
	expect(sale.restore(unowned), "a bundle product with the extruder restores")
	sale.revenue = 300
	piece["coverage"] = 1.0
	odd["products"] = [{"buyer": 2, "last_sold": 1, "name": "x", "piece": piece}]
	odd["sale_sequence"] = 1
	expect(sale.restore(odd), "a positive profile restores")
	_remove(path)


## A save put at the primary path after the retry moved the damaged file aside, and before
## the new file replaces it, is not overwritten.
func _save_put_back_during_write_is_kept() -> void:
	var newer := SaleModel.FreeSale.new()
	newer.revenue = 700
	var newer_text := JSON.stringify(
		{
			"schema_version": ShopSave.SCHEMA_VERSION + 1,
			"first_play_done": true,
			"book": [],
			"shop": newer.to_save()
		}
	)
	var path := _path("racing")
	_write_text(path, "{not json")
	expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
	var store := RacingSave.new(path)
	var sale := SaleModel.FreeSale.new()
	store.read_into(PastaBook.new(), sale)
	expect(store.saving_off, "saving is off after the read")
	DirAccess.remove_absolute(path + ".unreadable")
	store.put_back = newer_text
	sale.revenue = 40
	expect(not store.write(true, PastaBook.new(), sale), "the write does not replace it")
	expect(store.saving_off, "saving stays off")
	expect(
		FileAccess.get_file_as_string(path + ".unreadable") == "{not json",
		"the retry moved the damaged file aside"
	)
	expect(FileAccess.get_file_as_string(path) == newer_text, "the newer save stays")
	expect(not FileAccess.file_exists(path + ".bak"), "no copy of the newer save is made")
	expect(not FileAccess.file_exists(path + ".tmp"), "the temporary file is removed")
	_remove(path)


## Puts a save at the primary path right after the retry moves the damaged file aside, as
## another game instance or a sync tool could.
class RacingSave:
	extends ShopSave

	var put_back := ""

	func _unblock() -> bool:
		var unblocked := super._unblock()
		if unblocked and not put_back.is_empty():
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(put_back)
			file.close()
		return unblocked


## Fails to open the save while closed is true, as a file without read permission does. Godot
## returns "" for such a read.
class UnopenableSave:
	extends ShopSave

	var closed := true

	func _read_file(source: String) -> Variant:
		if closed:
			return null
		return super._read_file(source)


## Renames in the order Godot uses on Windows (drivers/windows/dir_access_windows.cpp at
## ed1daf0bf): a file at the target is removed first, then the file is moved. While
## failed_moves is above 0, each move fails after the removal, as MoveFileW can.
class WindowsRenameSave:
	extends ShopSave

	var failed_moves := 0

	func _rename_file(source: String, target: String) -> Error:
		if FileAccess.file_exists(target) and DirAccess.remove_absolute(target) != OK:
			return FAILED
		if failed_moves > 0:
			failed_moves -= 1
			return FAILED
		return DirAccess.rename_absolute(source, target)
