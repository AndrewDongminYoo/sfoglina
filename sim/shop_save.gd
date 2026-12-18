class_name ShopSave
extends RefCounted

## One versioned JSON document that keeps the book and the shop between launches.

## Version 2 adds customers, the sale order, and the requested product. Version 3 adds the
## chapter 2 forms to the book. Version 4 adds wavy sides and version 5 adds the pinch to
## piece products. Versions 1 to 4 still load. Only version 1 uses the legacy sale layout.
const SCHEMA_VERSION := 5
const LEGACY_SCHEMA_VERSION := 1
## The first version that stores the wavy sides of a piece product.
const EDGES_SCHEMA_VERSION := 4
const PINCH_SCHEMA_VERSION := 5
## JSON reads numbers as floats.
const READABLE_VERSIONS: Array[float] = [1.0, 2.0, 3.0, 4.0, 5.0]
const UNREADABLE_LINE := "저장된 기록을 읽지 못해 새로 시작해요."

var path: String
## True while the latest save attempt failed, or an unreadable file could not be moved aside.
var saving_off := false
## The unreadable file that could not be moved aside. Writes wait until it is moved.
var _blocked_source := ""
## The text of the blocked file when the move failed.
var _blocked_text := ""
## False when the blocked file could not be opened, so its content was never judged.
var _blocked_text_known := true


func _init(save_path: String) -> void:
	path = save_path


## Write a temporary file, read it back, then replace the save. A failure keeps the old save at
## the primary path or, on Windows, possibly only at .bak, which read_into() uses.
func write(first_play_done: bool, book: PastaBook, sale: SaleModel.FreeSale) -> bool:
	var text := (
		JSON
		. stringify(
			{
				"book": book.recorded_forms(),
				"first_play_done": first_play_done,
				"schema_version": SCHEMA_VERSION,
				"shop": sale.to_save(),
			},
			"",
			true,
			true
		)
	)
	saving_off = not _write(text)
	return not saving_off


func _write(text: String) -> bool:
	if not _unblock():
		return false
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_warning("Cannot write %s: %s" % [temporary, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	file.close()
	# The read-back uses the same rules as read_into(), so a save that would not load never
	# replaces a good one.
	var written := FileAccess.get_file_as_string(temporary)
	if written != text or _parse(written).is_empty():
		push_warning("Cannot read back %s" % temporary)
		DirAccess.remove_absolute(temporary)
		return false
	return _replace(temporary)


## Put the checked temporary file at the primary path.
func _replace(temporary: String) -> bool:
	# While the guard is on, _unblock() left no file at the primary path. A file there now was put
	# there during this write, by another game instance or a sync tool, and this session did not
	# load it, so it is not replaced.
	if not _blocked_source.is_empty() and FileAccess.file_exists(path):
		push_warning("Not writing %s: a save this session did not load is there" % path)
		DirAccess.remove_absolute(temporary)
		return false
	# A copy of the old save stays at .bak until the new file is in place. On macOS and Linux
	# the move replaces the primary file in one step. On Windows, Godot removes the primary
	# file before the move, so a failed move leaves no primary file: the copy is moved back,
	# and read_into() uses the copy if that also fails or the game stops between the steps.
	var backup := path + ".bak"
	var had_save := FileAccess.file_exists(path)
	if had_save:
		var copied := DirAccess.copy_absolute(path, backup)
		if copied != OK:
			push_warning("Cannot copy %s to %s: %s" % [path, backup, error_string(copied)])
			return false
	var renamed := _rename_file(temporary, path)
	if renamed != OK:
		push_warning("Cannot move %s to %s: %s" % [temporary, path, error_string(renamed)])
		if had_save and not FileAccess.file_exists(path):
			_rename_file(backup, path)
		return false
	if had_save:
		DirAccess.remove_absolute(backup)
	# The guard stays until a new save is in place, so a file put at the path after the move
	# and before a successful write is still checked.
	_blocked_source = ""
	_blocked_text = ""
	_blocked_text_known = true
	return true


## True when no unreadable file blocks the write, after a retry to move it aside. A moved file
## keeps the guard until _write() puts a new save in place.
func _unblock() -> bool:
	if _blocked_source.is_empty():
		return true
	# When the read found only the copy at .bak, the primary file was missing. A file that is
	# at the primary path now was not loaded by this session. It can be a usable save or a save
	# from a newer schema_version, so it is neither moved nor overwritten.
	if _blocked_source != path and FileAccess.file_exists(path):
		push_warning("Not writing %s: a save this session did not load is there" % path)
		return false
	# The blocked file can be replaced while the game runs. Only the file that this session
	# found unreadable is moved aside. Any other file put there, such as a usable save or a
	# save from a newer schema_version, was not loaded by this session, so it is neither
	# moved nor overwritten.
	if not _blocked_file_unchanged():
		return false
	if not _keep_unreadable(_blocked_source, _blocked_text):
		push_warning("Not writing %s: an unreadable save is still there" % path)
		return false
	return true


## True when the blocked file is gone or still holds the content judged unreadable.
func _blocked_file_unchanged() -> bool:
	if not FileAccess.file_exists(_blocked_source):
		return true
	var current: Variant = _read_file(_blocked_source)
	if not current is String:
		push_warning("Not writing %s: the blocked save still cannot be opened" % path)
		return false
	# A file that could not be opened at the read is judged now, as read_into() would.
	if not _blocked_text_known and _loadable(current).is_empty():
		_blocked_text = current
		_blocked_text_known = true
	if not _blocked_text_known or current != _blocked_text:
		push_warning("Not writing %s: a save this session did not load is there" % path)
		return false
	return true


## Restore the book and the sale. An unreadable file is renamed and leaves both unchanged.
func read_into(book: PastaBook, sale: SaleModel.FreeSale) -> Dictionary:
	# A write stopped while it replaced the primary file leaves only the copy of the old save.
	var backup := path + ".bak"
	var source := path
	if not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
		var recovered := _rename_file(backup, path)
		if recovered != OK:
			# The copy is read where it is, so a failed move does not lose the save.
			push_warning("Cannot move %s to %s: %s" % [backup, path, error_string(recovered)])
			source = backup
	if not FileAccess.file_exists(source):
		return {"status": "none", "first_play_done": false}
	var text: Variant = _read_file(source)
	if not text is String:
		# The content is not known, so a failed move leaves it to _unblock() to judge later.
		_keep_unreadable(source, "", false)
		return {"status": "unreadable", "first_play_done": false}
	var parsed := _loadable(text)
	if parsed.is_empty():
		_keep_unreadable(source, text)
		return {"status": "unreadable", "first_play_done": false}
	# The saved shop, not the checked copy: the copy has no source of returning visits, so a
	# delivered bag would already have moved on to a customer chosen without the roll.
	sale.restore(parsed.shop, parsed.legacy)
	book.restore(parsed.book.recorded_forms())
	return {"status": "ok", "first_play_done": parsed.first_play_done}


## The file's text, or null when it cannot be opened. FileAccess.get_file_as_string() returns
## "" for a failed open, the same as for an empty file.
func _read_file(source: String) -> Variant:
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		push_warning("Cannot open %s: %s" % [source, error_string(FileAccess.get_open_error())])
		return null
	return file.get_as_text()


## Every rename in this class. Tests override it to simulate the order Godot uses on Windows.
func _rename_file(source: String, target: String) -> Error:
	return DirAccess.rename_absolute(source, target)


## The parsed save when read_into() would load the text, or an empty Dictionary.
static func _loadable(text: String) -> Dictionary:
	var parsed := _parse(text)
	# The copies passed _parse(); one that does not restore again is not used.
	if parsed.is_empty() or not SaleModel.FreeSale.new().restore(parsed.sale.to_save()):
		return {}
	return parsed


## The restored book, sale, and flag with the saved shop data, or an empty Dictionary when the
## text is not a valid save.
static func _parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	var data: Variant = json.data
	var restored_book := PastaBook.new()
	var restored_sale := SaleModel.FreeSale.new()
	_upgrade_piece_products(data)
	if not (
		data is Dictionary
		and data.get("schema_version") is float
		and READABLE_VERSIONS.has(data["schema_version"])
		and data.get("first_play_done") is bool
		and data.get("book") is Array
		and data.get("shop") is Dictionary
		and restored_book.restore(data["book"])
		and restored_sale.restore(data["shop"], data["schema_version"] == LEGACY_SCHEMA_VERSION)
	):
		return {}
	return {
		"book": restored_book,
		"first_play_done": data["first_play_done"],
		"legacy": data["schema_version"] == LEGACY_SCHEMA_VERSION,
		"sale": restored_sale,
		"shop": data["shop"],
	}


## Give older piece products the shape attributes available when they were saved.
static func _upgrade_piece_products(data: Variant) -> void:
	if not (
		data is Dictionary
		and data.get("schema_version") is float
		and data["schema_version"] < PINCH_SCHEMA_VERSION
		and data.get("shop") is Dictionary
		and data["shop"].get("products") is Array
	):
		return
	for entry: Variant in data["shop"]["products"]:
		if entry is Dictionary and entry.get("piece") is Dictionary:
			if data["schema_version"] < EDGES_SCHEMA_VERSION:
				entry["piece"]["wavy_long"] = 0
				entry["piece"]["wavy_short"] = 0
			entry["piece"]["pinched"] = false


## Move the file aside without overwriting an earlier unreadable file. A file that is gone
## needs no move. text is the content that was judged unreadable; a failed move keeps it, so
## _unblock() later moves only that file. text_known is false when the file could not be opened.
func _keep_unreadable(source: String, text: String, text_known := true) -> bool:
	if not FileAccess.file_exists(source):
		return true
	var target := path + ".unreadable"
	var number := 0
	while FileAccess.file_exists(target):
		number += 1
		target = "%s.unreadable.%d" % [path, number]
	var renamed := _rename_file(source, target)
	if renamed != OK:
		_blocked_source = source
		_blocked_text = text
		_blocked_text_known = text_known
		saving_off = true
		push_warning("Cannot move %s to %s: %s" % [source, target, error_string(renamed)])
		return false
	return true
