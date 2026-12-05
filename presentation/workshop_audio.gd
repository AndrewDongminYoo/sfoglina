class_name WorkshopAudio
extends Node

## Lightweight procedural workshop sound cues for rolling, cutting, bagging, and delivery.
## Synthesized in memory as 16-bit mono PCM WAV streams so headless tests and CI run
## without external audio assets while preserving a clean swap seam for recorded cues.

const SAMPLE_RATE := 22050
const CRANK_STEP_RADIANS := 0.55
const EXTRUDER_STEP_METERS := 0.025

var _crank_player := AudioStreamPlayer.new()
var _sfx_player := AudioStreamPlayer.new()
var _chime_player := AudioStreamPlayer.new()
var _crank_stream: AudioStreamWAV
var _dial_stream: AudioStreamWAV
var _cut_stream: AudioStreamWAV
var _pack_stream: AudioStreamWAV
var _deliver_stream: AudioStreamWAV
var _motor_stream: AudioStreamWAV
var _snip_stream: AudioStreamWAV
var _fold_stream: AudioStreamWAV
var _turn_stream: AudioStreamWAV
var _lay_out_stream: AudioStreamWAV
var _discard_stream: AudioStreamWAV
var _crank_accumulated := 0.0
var _extruder_accumulated := 0.0


func _init() -> void:
	_crank_stream = _make_crank_tick()
	_dial_stream = _make_dial_click()
	_cut_stream = _make_cut_sound()
	_pack_stream = _make_pack_sound()
	_deliver_stream = _make_deliver_chime()
	_motor_stream = _make_motor_hum()
	_snip_stream = _make_snip_sound()
	_fold_stream = _make_fold_sound()
	_turn_stream = _make_turn_sound()
	_lay_out_stream = _make_lay_out_sound()
	_discard_stream = _make_discard_sound()
	add_child(_crank_player)
	add_child(_sfx_player)
	add_child(_chime_player)


func _exit_tree() -> void:
	for player in [_crank_player, _sfx_player, _chime_player]:
		player.stop()
		player.stream = null


func reset_crank() -> void:
	_crank_accumulated = 0.0


func on_crank_turned(delta_radians: float, load: float, slipping: bool) -> void:
	if delta_radians <= 0.0:
		return
	_crank_accumulated += delta_radians
	if _crank_accumulated < CRANK_STEP_RADIANS:
		return
	_crank_accumulated = fmod(_crank_accumulated, CRANK_STEP_RADIANS)
	_crank_player.stream = _crank_stream
	if slipping:
		_crank_player.pitch_scale = 1.45
		_crank_player.volume_db = -14.0
	else:
		_crank_player.pitch_scale = lerpf(1.12, 0.72, clampf(load, 0.0, 1.0))
		_crank_player.volume_db = lerpf(-13.0, -7.0, clampf(load, 0.0, 1.0))
	if DisplayServer.get_name() == "headless":
		return
	_crank_player.play()


func play_dial() -> void:
	_play(_sfx_player, _dial_stream, -12.0, 1.0)


func play_cut() -> void:
	_play(_sfx_player, _cut_stream, -8.0, 1.0)


func play_pack() -> void:
	_play(_sfx_player, _pack_stream, -9.0, 1.0)


func play_deliver() -> void:
	_play(_chime_player, _deliver_stream, -8.0, 1.0)


func on_extruder_tick(delta_meters: float) -> void:
	if delta_meters <= 0.0:
		return
	_extruder_accumulated += delta_meters
	if _extruder_accumulated < EXTRUDER_STEP_METERS:
		return
	_extruder_accumulated = fmod(_extruder_accumulated, EXTRUDER_STEP_METERS)
	_play(_crank_player, _motor_stream, -15.0, 1.0)


func play_snip() -> void:
	_play(_sfx_player, _snip_stream, -9.0, 1.0)


func play_fold() -> void:
	_play(_sfx_player, _fold_stream, -9.0, 1.0)


func play_turn() -> void:
	_play(_sfx_player, _turn_stream, -11.0, 1.0)


func play_lay_out() -> void:
	_play(_sfx_player, _lay_out_stream, -9.0, 1.0)


func play_discard() -> void:
	_play(_sfx_player, _discard_stream, -9.0, 1.0)


func _play(
	player: AudioStreamPlayer, stream: AudioStreamWAV, volume_db: float, pitch: float
) -> void:
	if stream == null:
		return
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	if DisplayServer.get_name() == "headless":
		return
	player.play()


static func _make_crank_tick() -> AudioStreamWAV:
	var duration := 0.055
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4101
	var lp := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 48.0)
		var metal := sin(TAU * 290.0 * t) * 0.45 + sin(TAU * 620.0 * t) * 0.25
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.28)
		samples[i] = clampf((metal + lp * 0.4) * env * 0.7, -1.0, 1.0)
	return _to_wav(samples)


static func _make_dial_click() -> AudioStreamWAV:
	var duration := 0.03
	var samples := _build_samples(duration)
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 110.0)
		var tone := sin(TAU * 920.0 * t) * 0.6 + sin(TAU * 1480.0 * t) * 0.3
		samples[i] = clampf(tone * env * 0.65, -1.0, 1.0)
	return _to_wav(samples)


static func _make_cut_sound() -> AudioStreamWAV:
	var duration := 0.09
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4102
	var lp := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var thud_env := exp(-t * 36.0)
		var slice_env := exp(-t * 60.0)
		var wood := sin(TAU * 155.0 * t) * 0.55 + sin(TAU * 310.0 * t) * 0.25
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.45)
		samples[i] = clampf((wood * thud_env + lp * 0.55 * slice_env) * 0.75, -1.0, 1.0)
	return _to_wav(samples)


static func _make_pack_sound() -> AudioStreamWAV:
	var duration := 0.14
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4103
	var lp := 0.0
	var prev := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var attack := minf(1.0, t / 0.02)
		var env := attack * exp(-t * 18.0)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.35)
		var band := lp - prev * 0.65
		prev = lp
		samples[i] = clampf(band * env * 0.9, -1.0, 1.0)
	return _to_wav(samples)


static func _make_deliver_chime() -> AudioStreamWAV:
	var duration := 0.42
	var samples := _build_samples(duration)
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var note1 := (sin(TAU * 523.25 * t) + 0.25 * sin(TAU * 1046.5 * t)) * exp(-t * 9.0)
		var note2 := 0.0
		if t >= 0.095:
			var t2 := t - 0.095
			note2 = (sin(TAU * 659.25 * t2) + 0.22 * sin(TAU * 1318.5 * t2)) * exp(-t2 * 7.5)
		samples[i] = clampf(note1 * 0.42 + note2 * 0.48, -1.0, 1.0)
	return _to_wav(samples)


static func _make_motor_hum() -> AudioStreamWAV:
	var duration := 0.08
	var samples := _build_samples(duration)
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var env := sin(PI * t / duration)
		var hum := sin(TAU * 110.0 * t) * 0.55 + sin(TAU * 220.0 * t) * 0.25
		samples[i] = clampf(hum * env * 0.5, -1.0, 1.0)
	return _to_wav(samples)


static func _make_snip_sound() -> AudioStreamWAV:
	var duration := 0.075
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4104
	var lp := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var attack := minf(1.0, t / 0.008)
		var thud := sin(TAU * lerpf(210.0, 120.0, t / duration) * t) * exp(-t * 42.0) * 0.55
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.32)
		var slice := lp * exp(-t * 55.0) * 0.45
		samples[i] = clampf((thud + slice) * attack * 0.78, -1.0, 1.0)
	return _to_wav(samples)


static func _make_fold_sound() -> AudioStreamWAV:
	var duration := 0.11
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4105
	var lp := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var attack := minf(1.0, t / 0.012)
		var env := attack * exp(-t * 26.0)
		var thump := sin(TAU * lerpf(130.0, 75.0, t / duration) * t) * 0.65
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		samples[i] = clampf((thump + lp * 0.45) * env * 0.78, -1.0, 1.0)
	return _to_wav(samples)


static func _make_turn_sound() -> AudioStreamWAV:
	var duration := 0.10
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4106
	var lp := 0.0
	var prev := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var env := sin(PI * t / duration)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.25)
		var brush := lp - prev * 0.55
		prev = lp
		samples[i] = clampf(brush * env * 0.85, -1.0, 1.0)
	return _to_wav(samples)


static func _make_lay_out_sound() -> AudioStreamWAV:
	var duration := 0.18
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4107
	var lp := 0.0
	var prev := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var glide_env := sin(PI * minf(1.0, t / 0.13))
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		var glide := (lp - prev * 0.5) * glide_env * 0.55
		prev = lp
		var settle := 0.0
		if t >= 0.09:
			var ts := t - 0.09
			settle = sin(TAU * 115.0 * ts) * exp(-ts * 32.0) * 0.5
		samples[i] = clampf(glide + settle, -1.0, 1.0)
	return _to_wav(samples)


static func _make_discard_sound() -> AudioStreamWAV:
	var duration := 0.14
	var samples := _build_samples(duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4108
	var lp := 0.0
	for i in samples.size():
		var t := float(i) / SAMPLE_RATE
		var drop := sin(TAU * lerpf(190.0, 70.0, t / duration) * t) * exp(-t * 22.0) * 0.55
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.2)
		var thud := 0.0
		if t >= 0.05:
			var td := t - 0.05
			thud = (sin(TAU * 95.0 * td) * 0.5 + lp * 0.4) * exp(-td * 34.0)
		samples[i] = clampf(drop + thud, -1.0, 1.0)
	return _to_wav(samples)


static func _build_samples(duration: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(maxi(1, roundi(duration * SAMPLE_RATE)))
	return samples


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var value := clampi(roundi(samples[i] * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
