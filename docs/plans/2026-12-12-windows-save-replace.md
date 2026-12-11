# Save Replace on Windows Implementation Plan

> **For agentic workers:** Implement this plan task-by-task; `/pr-loop <this file>` takes it from brief to PR. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show with tests that a failed save replace on Windows keeps the last successful save for the next launch. Make the comments in `ShopSave` true on every platform ([issue #37](https://github.com/AndrewDongminYoo/sfoglina/issues/37)).

**Architecture:** `ShopSave` gets one overridable method, `_rename_file()`, that all four renames use. A test subclass in `tests/test_save.gd` overrides it with the order Godot uses on Windows. No save logic changes.

**Tech Stack:** Godot 4.7.2, GDScript, headless suites run by `scripts/check.sh`.

**Spec:** `docs/specs/2026-12-12-windows-save-replace-design.md`

## Global Constraints

- Code in `sim/` extends `RefCounted` and does not use the scene tree.
- `ShopSave` behavior does not change. Every existing test in `tests/test_save.gd` passes unchanged.
- The save file names and format do not change: `<path>`, `<path>.tmp`, `<path>.bak`, `<path>.unreadable[.N]`, `schema_version` 2.
- Each new test checks the files on disk and loads the save with a new `ShopSave`, not only the return value of `write()`.
- The result of `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all` is the test result. Run `trunk fmt` and `trunk check` before each commit.
- These tests do not run on Windows. Do not claim a Windows check in the PR.

## Review Focus

1. On Windows the move fails after Godot removed the primary file, and moving the copy back works: the primary file holds the old save and no `.bak` stays (Task 2 test `_windows_failed_move_restores_save`).
2. The same, but moving the copy back also fails: the next launch loads the old save from `.bak` (Task 2 test `_windows_failed_restore_reads_backup`).
3. After case 2, the next write in the same session succeeds: the next launch loads the new save, not the old `.bak`, and the write after that leaves no `.bak` (Task 2 test `_windows_write_after_failed_restore`).
4. Each of the three tests fails when a behavior it checks is removed from `ShopSave` (Task 2 Step 3).

---

### Task 1: One rename method in ShopSave

**Files:**

- Modify: `sim/shop_save.gd`

**Interfaces:**

- Produces: `func _rename_file(source: String, target: String) -> Error`, which returns `DirAccess.rename_absolute(source, target)`.

- [ ] **Step 1: Add the method and use it at the four call sites**

Add the method after `_read_file()`:

```gdscript
## Every rename in this class. Tests override it to simulate the order Godot uses on Windows.
func _rename_file(source: String, target: String) -> Error:
	return DirAccess.rename_absolute(source, target)
```

Replace `DirAccess.rename_absolute(` with `_rename_file(` at these four sites, and nowhere else:

- `_replace()`: the move of `temporary` to `path`
- `_replace()`: the move of `backup` back to `path`
- `read_into()`: the move of `backup` to `path`
- `_keep_unreadable()`: the move of `source` to `target`

- [ ] **Step 2: Confirm no direct rename stays**

```bash
rg -n "rename_absolute" /Users/dongminyu/Development/01_personal/sfoglina/sim/shop_save.gd
```

Expected: one line, inside `_rename_file()`.

- [ ] **Step 3: Run the save suite**

```bash
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh save
```

Expected: pass, with no test changed.

---

### Task 2: Windows rename tests

**Files:**

- Modify: `tests/test_save.gd`

**Interfaces:**

- Consumes: `ShopSave._rename_file()` from Task 1.
- Produces: inner class `WindowsRenameSave extends ShopSave` with `var failed_moves := 0`.

- [ ] **Step 1: Add the test subclass after `UnopenableSave`**

```gdscript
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
```

- [ ] **Step 2: Add the three tests and list them in `run()` after `_backup_read_in_place()`**

```gdscript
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
```

- [ ] **Step 3: Make each test fail first, then undo the change**

Make each temporary change in `sim/shop_save.gd`, run `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh save`, record which expectation fails, and undo the change before the next one:

1. Delete the line in `_replace()` that moves `backup` back to `path`. Expected: `_windows_failed_move_restores_save` fails on "the old save is the primary file again".
2. Skip the copy to `.bak` in `_replace()` (make `had_save` always false). Expected: `_windows_failed_restore_reads_backup` fails on "the copy holds the old save".
3. In `read_into()`, read `path` only and ignore `.bak`. Expected: `_windows_failed_restore_reads_backup` fails on "the next launch loads the old save".
4. In `read_into()`, read `.bak` in place whenever it exists, before the primary file. Expected: `_windows_write_after_failed_restore` fails on "the next launch loads the new save".
5. In `_replace()`, do not remove `.bak` after a successful move. Expected: `_windows_write_after_failed_restore` fails on "the old copy is gone".

If a test does not fail for its change, the test does not check that behavior: fix the test before going on.
Confirm the undo:

```bash
git -C /Users/dongminyu/Development/01_personal/sfoglina diff --stat -- sim/shop_save.gd
```

Expected: only the Task 1 change.

- [ ] **Step 4: Run the save suite**

```bash
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh save
```

Expected: pass.

---

### Task 3: True comments and dated note

**Files:**

- Modify: `sim/shop_save.gd`
- Modify: `docs/specs/2026-12-06-pasta-book-design.md`

- [ ] **Step 1: Replace the comment in `_replace()`**

Old:

```gdscript
	# A copy of the old save stays at .bak until the new file is in place. The primary file
	# is never moved away, and read_into() uses the copy if a crash leaves no primary file.
```

New:

```gdscript
	# A copy of the old save stays at .bak until the new file is in place. On macOS and Linux
	# the move replaces the primary file in one step. On Windows, Godot removes the primary
	# file before the move, so a failed move leaves no primary file: the copy is moved back,
	# and read_into() uses the copy if that also fails or the game stops between the steps.
```

- [ ] **Step 2: Replace the docstring of `write()`**

Old:

```gdscript
## Write a temporary file, read it back, then replace the save. A failure keeps the old file.
```

New:

```gdscript
## Write a temporary file, read it back, then replace the save. A failure keeps the old save at
## the primary path or, on Windows, possibly only at .bak, which read_into() uses.
```

- [ ] **Step 3: Add a dated note at the end of the pasta book design**

```markdown
## 2026-12-12 correction: save replace on Windows

"A failed write leaves the previous primary file in place" is true on macOS and Linux only.
On Windows a failed replace can leave only the copy at `<path>.bak`, which the next launch reads.
The [Windows save replace design](2026-12-12-windows-save-replace-design.md) owns this rule.
```

- [ ] **Step 4: Run every suite and the linters**

```bash
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all
trunk fmt
trunk check
```

Expected: all pass.

---

## Commits

The repository puts docs in their own commit before the code.
No save behavior changes, so no commit is a `fix`.

1. `docs(save): record the save replace on Windows` (the spec, this plan, and the Task 3 Step 3 note in the pasta book design)
2. `refactor(save): route renames through one method` (Task 1, with the Task 3 Step 1 and Step 2 comment changes)
3. `test(save): replace the save in the order Godot uses on Windows` (Task 2)

The PR title is `test(save): keep the last save when a replace fails on Windows`.
The PR body uses `Closes #37`.
