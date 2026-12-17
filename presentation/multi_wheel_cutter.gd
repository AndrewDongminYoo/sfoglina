class_name MultiWheelCutter
extends Node3D

## The multi-wheel cutter in the hand: smooth discs on one axle that roll along local Z,
## in a frame with a wooden handle. The origin is where the middle wheel touches the bench.
## While it cuts, a thin track behind each wheel shows the line that the wheel cuts.

const WHEELS := 5
const RADIUS := 0.016
const THICKNESS := 0.001
const HANDLE_LENGTH := 0.09
const HANDLE_RADIUS := 0.008
## How far the frame and the handle lean back from the vertical, toward +Z.
const LEAN := 0.95
## The axle reaches this far past the outer wheels.
const AXLE_END := 0.006
const ARM_LENGTH := 0.032
const TRACK_SIZE := Vector2(0.0008, 0.0004)

var _discs: Array[MeshInstance3D] = []
var _tracks: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _axle: MeshInstance3D
var _bar: MeshInstance3D


func _init() -> void:
	var steel := PinkingWheel.material(Color(0.8, 0.81, 0.83), 0.75, 0.28)
	var brass := PinkingWheel.material(Color(0.84, 0.69, 0.24), 0.4, 0.38)
	var wood := PinkingWheel.material(Color(0.5, 0.2, 0.1), 0.0, 0.5)
	var ink := PinkingWheel.material(Color(0.2, 0.16, 0.13), 0.0, 0.9)
	var lean := Vector3(0.0, cos(LEAN), sin(LEAN))
	var hub := Vector3(0.0, RADIUS, 0.0)
	for wheel in WHEELS:
		var disc := _part("Disc%d" % wheel, PinkingWheel.rod(RADIUS, THICKNESS), steel)
		disc.rotation.z = PI * 0.5
		_discs.append(disc)
		var track := _part("Track%d" % wheel, BoxMesh.new(), ink)
		track.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tracks.append(track)
	_axle = _part("Axle", PinkingWheel.rod(0.0025, 1.0), brass)
	_axle.position = hub
	_axle.rotation.z = PI * 0.5
	for side in 2:
		var arm := _part("Arm%d" % side, PinkingWheel.rod(0.002, ARM_LENGTH), brass)
		arm.rotation.x = LEAN
		_arms.append(arm)
	_bar = _part("Bar", PinkingWheel.rod(0.003, 1.0), brass)
	_bar.position = hub + lean * ARM_LENGTH
	_bar.rotation.z = PI * 0.5
	var handle := _part("Handle", PinkingWheel.rod(HANDLE_RADIUS, HANDLE_LENGTH), wood)
	handle.position = hub + lean * (ARM_LENGTH + HANDLE_LENGTH * 0.5)
	handle.rotation.x = LEAN
	set_gap(0.01)
	set_track(0.0)


## Where wheel `wheel` stands from the middle one, in meters along local X.
static func offset(wheel: int, gap: float) -> float:
	return (wheel - (WHEELS - 1) * 0.5) * gap


## Set the wheels `gap` meters apart, with the frame around them.
func set_gap(gap: float) -> void:
	var places := PackedFloat64Array()
	for wheel in WHEELS:
		places.append(offset(wheel, gap))
	set_wheels(places)


## Set each wheel at its own place on local X, with the frame around them. The places differ
## from an even gap where the wheels lie over sheets whose cells do not line up.
func set_wheels(places: PackedFloat64Array) -> void:
	for wheel in WHEELS:
		_discs[wheel].position = Vector3(places[wheel], RADIUS, 0.0)
		_tracks[wheel].position.x = places[wheel]
	var reach := maxf(-places[0], places[WHEELS - 1]) + AXLE_END
	# The rods stand along their own Y and are 1 m long before the scale.
	_axle.scale = Vector3(1.0, reach * 2.0, 1.0)
	_bar.scale = Vector3(1.0, reach * 2.0, 1.0)
	var middle := Vector3(0.0, cos(LEAN), sin(LEAN)) * ARM_LENGTH * 0.5
	for side in 2:
		_arms[side].position = Vector3(reach * (side * 2 - 1), RADIUS, 0.0) + middle


## Show the tracks from the wheels to `from` on local Z, where the press was; 0 hides them.
## They lie `height` above the origin, on top of the dough.
func set_track(from: float, height: float = 0.0) -> void:
	for track in _tracks:
		track.visible = not is_zero_approx(from)
		(track.mesh as BoxMesh).size = Vector3(TRACK_SIZE.x, TRACK_SIZE.y, absf(from))
		track.position.y = height + TRACK_SIZE.y * 0.5
		track.position.z = from * 0.5


func _part(part_name: String, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = surface
	add_child(part)
	return part
