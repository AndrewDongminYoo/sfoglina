extends "res://tests/harness.gd"

## Step 1 placeholder. Step 2 replaces it with SheetModel checks.


func run(_tree: SceneTree) -> void:
	expect(Engine.get_version_info().major == 4, "engine major version is 4")
