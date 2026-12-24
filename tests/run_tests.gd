extends SceneTree

const Harness := preload("res://tests/harness.gd")
## Required suites are registered here even before their script exists, so that a missing
## suite fails as "cannot load" instead of passing or looking like a typo.
const SUITES := {
	"book": "res://tests/test_book.gd",
	"cutting": "res://tests/test_cutting.gd",
	"entry": "res://tests/test_entry_feed.gd",
	"experiment": "res://tests/test_experiment.gd",
	"extruder": "res://tests/test_extruder.gd",
	"farfalle": "res://tests/test_farfalle.gd",
	"filled": "res://tests/test_filled.gd",
	"filled_bench": "res://tests/test_filled_bench.gd",
	"filled_sale": "res://tests/test_filled_sale.gd",
	"guidance": "res://tests/test_guidance.gd",
	"multi_wheel": "res://tests/test_multi_wheel.gd",
	"pinking": "res://tests/test_pinking.gd",
	"presentation": "res://tests/test_presentation.gd",
	"roller": "res://tests/test_roller.gd",
	"sag": "res://tests/test_sag.gd",
	"sale": "res://tests/test_sale.gd",
	"save": "res://tests/test_save.gd",
	"sim": "res://tests/test_sim.gd",
	"wavy_edge": "res://tests/test_wavy_edge.gd",
}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0] == "--list":
		# check.sh all and check.sh part read these lines; the suite list has no other copy.
		for suite_name: String in SUITES:
			print("SUITE: %s %s" % [suite_name, SUITES[suite_name]])
		quit(0)
		return
	if args.size() != 2 or args[0] != "--suite" or not SUITES.has(args[1]):
		printerr("FAIL: usage is --suite <%s>" % "|".join(PackedStringArray(SUITES.keys())))
		quit(1)
		return
	var suite_name: String = args[1]
	var suite_script := load(SUITES[suite_name]) as GDScript
	if suite_script == null:
		printerr("FAIL: cannot load %s suite" % suite_name)
		quit(1)
		return
	var suite: Harness = suite_script.new()
	await suite.run(self)
	if suite.checked == 0 or suite.failures > 0:
		printerr("FAIL: %s checks=%d failures=%d" % [suite_name, suite.checked, suite.failures])
		quit(1)
		return
	print("PASS: %s checks=%d failures=0" % [suite_name, suite.checked])
	quit(0)
