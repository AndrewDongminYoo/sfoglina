extends "res://tests/harness.gd"

## EntryFeed through SagGrid: where the part of the sheet that is not yet through
## the roller gap lies while it is fed. The straight entry path is covered by the
## feed cases in tests/test_sag.gd; this suite has the feed from a stack, which
## does not fit there (gdlint allows 1000 lines a file).

const Sag := preload("res://tests/test_sag.gd")


func run(_tree: SceneTree) -> void:
	_feed_from_a_stack_keeps_it_behind_the_machine()


## "Feed again" on a stack: the preview turns it over the machine onto the bench
## behind it, row 0 on top near the machine, and feeds it from there. Only the top
## layer is pulled up into the machine; the layers under it stay where they lie
## until the sheet that goes in reaches them. The preview once moved the whole
## stack straight onto the entry path before the crank turned.
func _feed_from_a_stack_keeps_it_behind_the_machine() -> void:
	var sheet := SheetModel.create(16, 72, Sag.CELL, Sag.THICKNESS, 1.0)
	sheet.roll(0.0006)
	var grid := SagGrid.new(sheet)
	var stack := _turned_stack(grid, [0.4, 0.8, 1.2])
	var path := PackedVector2Array(Sag.ENTRY_PATH)
	var middle := grid.columns / 2
	var last := grid.index(grid.rows - 1, middle)
	var straight := SagGrid.new(sheet)
	straight.feed(path, 0.0)
	expect(not straight.fed_from_stack, "a straight sheet is not fed from a stack")
	grid.feed(path, 0.0, stack)
	expect(grid.fed_from_stack, "a sheet fed again from a stack says so")
	var row0 := grid.position[grid.index(0, middle)]
	expect(
		Vector2(row0.z, row0.y).distance_to(Sag.ENTRY_PATH[0]) < 1e-4,
		"a stack goes in from row 0, at the gap (%s)" % row0
	)
	expect(
		grid.position[last].distance_to(stack[last]) < 1e-4,
		(
			"the bottom layer stays where it lies (%.4f m)"
			% grid.position[last].distance_to(stack[last])
		)
	)
	var kept := _nodes_in_place(grid, stack)
	expect(kept > grid.rows / 2, "most of the stack stays behind the machine (%d)" % kept)
	var before := grid.position.duplicate()
	var jump := 0.0
	var fed := 0.0
	while fed < 0.5:
		fed += Sag.FEED_PER_FRAME
		grid.feed(path, fed)
		grid.step(Sag.STEP)
		for row in grid.rows:
			var i := grid.index(row, middle)
			if before[i].z > Sag.ENTRY_PATH[-1].x:
				jump = maxf(jump, grid.position[i].distance_to(before[i]))
		before = grid.position.duplicate()
	# The sheet slides Sag.FEED_PER_FRAME (1 cm) a step; a node that leaves the stack may
	# move a layer pitch more, not a jump.
	expect(
		jump < Sag.FEED_PER_FRAME + 0.003,
		"no node behind the machine jumps while the stack is fed (%.4f m)" % jump
	)
	expect(
		grid.position[last].distance_to(stack[last]) < 1e-4,
		"after 0.5 m fed the bottom layer still lies where it was"
	)
	var still := _nodes_in_place(grid, stack)
	expect(still < kept, "the stack is taken from the top as it is fed (%d of %d)" % [still, kept])
	var high := 0.0
	for row in grid.rows:
		var p := grid.position[grid.index(row, middle)]
		if p.z > Sag.ENTRY_PATH[-1].x + 0.02:
			high = maxf(high, p.y)
	expect(high > 0.001, "behind the machine the sheet is still in layers (%.4f m)" % high)
	grid.release()
	expect(not grid.fed_from_stack, "out of the machine the sheet is not fed from a stack")


## Grid positions of a stack laid in front of the machine with folds at `folds`
## (arcs), turned over the machine the way the preview does: row 0 comes on top,
## 1 cm behind the end of the entry path.
func _turned_stack(grid: SagGrid, folds: Array) -> PackedVector3Array:
	var thickness := grid.thickness_at(grid.index(0, grid.columns / 2))
	var path := LaidPath.new(-0.03, -INF)
	for s in folds:
		path.folds.append(s)
	path.tip = grid.sheet.length()
	var top := path.extent(thickness).z
	var axis := (Sag.ENTRY_PATH[-1].x + 0.01 + path.start_z) * 0.5
	var stack := PackedVector3Array()
	var spacing := grid.sheet.length() / (grid.rows - 1)
	for row in grid.rows:
		var p := path.point(spacing * row, thickness)
		for column in grid.columns:
			var x := grid.rest[grid.index(row, column)].x
			stack.append(Vector3(x, top - p.y, 2.0 * axis - p.x))
	return stack


func _nodes_in_place(grid: SagGrid, stack: PackedVector3Array) -> int:
	var count := 0
	for row in grid.rows:
		var i := grid.index(row, grid.columns / 2)
		if grid.position[i].distance_to(stack[i]) < 1e-4:
			count += 1
	return count
