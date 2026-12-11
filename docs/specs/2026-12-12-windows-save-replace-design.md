# Save replace on Windows: design

Status: approved by the user on 2026-12-12.
Scope: what `ShopSave` does when it replaces the save file on Windows, and how the tests show it.
Refs [issue #37](https://github.com/AndrewDongminYoo/sfoglina/issues/37).

## Intent

The first platform is Steam (PC) ([product brief](../../PRODUCT.md#7-먼저-만들어-볼-범위)), so the save must survive a failed replace on Windows.
Issue #37 asks that the next launch reads the last successful save when a replace fails on Windows, and that the code comments match what the code does.

## What Godot does on Windows

At the pinned Godot commit `ed1daf0bf`, `DirAccessWindows::rename` removes a file at the target first and then calls `MoveFileW` ([source](https://github.com/godotengine/godot/blob/ed1daf0bf/drivers/windows/dir_access_windows.cpp#L339-L346)).
If the removal fails, it returns `FAILED` and changes nothing.
If the removal succeeds and the move fails, the target is gone and the source stays.
On macOS and Linux, `rename(2)` replaces the target in one step.

GDScript has no call that replaces a file in one step on Windows.

## Finding: the current design already keeps the last save

`ShopSave._replace()` copies the primary file to `<path>.bak` before the move.
`read_into()` moves `.bak` back when no primary file exists.
We traced each failure with the Windows order.
Each failure leaves the last successful save where the next launch reads it:

1. **The move fails after the removal, and the copy is moved back.** The target is empty, so the move of `.bak` back to the primary path works. The primary file is the old save.
2. **The move fails after the removal, and the move of the copy back also fails.** No primary file exists. `.bak` holds the old save. The next launch moves `.bak` back in `read_into()`. If that move fails, it reads `.bak` in place.
3. **After case 2, a later write in the same session succeeds.** `had_save` is false. No new copy is made, and the new file goes to the empty primary path. The old `.bak` stays. `read_into()` uses `.bak` only when no primary file exists. The next write with a primary file copies over `.bak` and then removes it.
4. **The game stops between the removal and the move.** This is case 2 without the move of the copy back. The existing test `_backup_recovers` covers the state it leaves.

The other two renames in `ShopSave` move to a target that does not exist:

- `read_into()` moves `.bak` only when no primary file exists.
- `_keep_unreadable()` picks a free `.unreadable` name.

On Windows these two renames remove nothing.

Thus there are two defects:

- The comment in `_replace()` says "The primary file is never moved away". This is false on Windows.
- No test runs the branch that moves the copy back. That branch runs only when a move fails after the primary file is gone. This does not occur on macOS or Linux.

The docstring of `write()`, "A failure keeps the old file", stays true only if "old file" includes the copy at `.bak`. It changes to name both places.

## Decided by the user

1. Keep the `.bak` copy and its recovery as the Windows design. Do not add two alternating save slots.

## Builder's calls

- Route every `DirAccess.rename_absolute()` call in `ShopSave` through one instance method, `_rename_file(source: String, target: String) -> Error`. Behavior does not change. This follows the save precedent chef-al-mando, whose `persistence/file_store.gd` puts its rename behind `_replace_file(source, target)` for its tests to override.
- A test subclass overrides `_rename_file()` with the Windows order: remove a file at the target first, then fail a set number of moves. This also follows the existing test subclasses `RacingSave` and `UnopenableSave` in `tests/test_save.gd`.
- Each test checks the files on disk and a load by a new `ShopSave`, not only the return value of `write()`.
- Each new test is first made to fail by a temporary change to `ShopSave`, so a pass shows that the test checks the behavior.
- Correct the comment in `_replace()` and the docstring of `write()` to describe both platforms.
- The [pasta book design](2026-12-06-pasta-book-design.md) says "A failed write leaves the previous primary file in place." Add a dated note there that points to this design.

## Not verified here

The tests simulate the Windows order of calls; they do not run `MoveFileW`.
The project has no `export_presets.cfg` and CI runs only on Linux, so no step runs the game on Windows.
A check on a real Windows build belongs to the work that adds the Windows export.

## Out of scope

- Two alternating save slots. The `.bak` copy already keeps the last save. Two slots would also:
  - rewrite `read_into()`, `_unblock()`, and `_replace()`, whose guards the current save suite tests;
  - change the files that existing saves use;
  - need a sequence number to find the newer slot.
- Removal of the `<path>.tmp` file that a failed move leaves. The next write truncates it. `read_into()` never reads it. This is the same on every platform.
- A Windows export preset, a Windows CI runner, and file locks against other writers (already out of scope in the [pasta book design](2026-12-06-pasta-book-design.md)).
