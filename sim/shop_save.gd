class_name ShopSave
extends RefCounted

## One versioned JSON document that keeps the book and the shop between launches.

const SCHEMA_VERSION := 1
const UNREADABLE_LINE := "저장된 기록을 읽지 못해 새로 시작해요."

var path: String
## Set when an unreadable file could not be moved aside, so it is never overwritten.
var _write_blocked := false


func _init(save_path: String) -> void:
	path = save_path


## Write a temporary file, read it back, then replace the save. A failure keeps the old file.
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
	if _write_blocked:
		push_warning("Not writing %s: an unreadable save is still there" % path)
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
	# A copy of the old save stays at .bak until the new file is in place. The primary file
	# is never moved away, and read_into() uses the copy if a crash leaves no primary file.
	var backup := path + ".bak"
	var had_save := FileAccess.file_exists(path)
	if had_save:
		var copied := DirAccess.copy_absolute(path, backup)
		if copied != OK:
			push_warning("Cannot copy %s to %s: %s" % [path, backup, error_string(copied)])
			return false
	var renamed := DirAccess.rename_absolute(temporary, path)
	if renamed != OK:
		push_warning("Cannot move %s to %s: %s" % [temporary, path, error_string(renamed)])
		if had_save and not FileAccess.file_exists(path):
			DirAccess.rename_absolute(backup, path)
		return false
	if had_save:
		DirAccess.remove_absolute(backup)
	return true


## Restore the book and the sale. An unreadable file is renamed and leaves both unchanged.
func read_into(book: PastaBook, sale: SaleModel.FreeSale) -> Dictionary:
	# A write stopped while it replaced the primary file leaves only the copy of the old save.
	var backup := path + ".bak"
	var source := path
	if not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
		var recovered := DirAccess.rename_absolute(backup, path)
		if recovered != OK:
			# The copy is read where it is, so a failed move does not lose the save.
			push_warning("Cannot move %s to %s: %s" % [backup, path, error_string(recovered)])
			source = backup
	if not FileAccess.file_exists(source):
		return {"status": "none", "first_play_done": false}
	var parsed := _parse(FileAccess.get_file_as_string(source))
	if parsed.is_empty():
		_keep_unreadable(source)
		return {"status": "unreadable", "first_play_done": false}
	# The copies passed _parse(); one that does not restore again is not used.
	if not SaleModel.FreeSale.new().restore(parsed.sale.to_save()):
		_keep_unreadable(source)
		return {"status": "unreadable", "first_play_done": false}
	sale.restore(parsed.sale.to_save())
	book.restore(parsed.book.recorded_forms())
	return {"status": "ok", "first_play_done": parsed.first_play_done}


## The restored book, sale, and flag, or an empty Dictionary when the text is not a valid save.
static func _parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	var data: Variant = json.data
	var restored_book := PastaBook.new()
	var restored_sale := SaleModel.FreeSale.new()
	if not (
		data is Dictionary
		and data.get("schema_version") is float
		and data["schema_version"] == SCHEMA_VERSION
		and data.get("first_play_done") is bool
		and data.get("book") is Array
		and data.get("shop") is Dictionary
		and restored_book.restore(data["book"])
		and restored_sale.restore(data["shop"])
	):
		return {}
	return {
		"book": restored_book, "first_play_done": data["first_play_done"], "sale": restored_sale
	}


## Move the file aside without overwriting an earlier unreadable file.
func _keep_unreadable(source: String) -> void:
	var target := path + ".unreadable"
	var number := 0
	while FileAccess.file_exists(target):
		number += 1
		target = "%s.unreadable.%d" % [path, number]
	var renamed := DirAccess.rename_absolute(source, target)
	if renamed != OK:
		_write_blocked = true
		push_warning("Cannot move %s to %s: %s" % [source, target, error_string(renamed)])
