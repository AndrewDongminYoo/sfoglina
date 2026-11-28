extends RefCounted

## Shared base for headless suites.

var checked: int = 0
var failures: int = 0


func expect(condition: bool, message: String) -> void:
	checked += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


## Suites override this; the base fails so that a suite without a body cannot pass.
func run(_tree: SceneTree) -> void:
	expect(false, "suite must override run")
