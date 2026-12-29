class_name VehicleAudio
extends Node3D
## Procedural real-time vehicle audio synthesizer for MILESTONE 87 (Android-friendly, zero external copyrighted files).
## Generates:
## - Distinct Car 4-cylinder engine hum vs high-revving Motorcycle engine purr (idle + RPM sweep)
## - Road/tire rolling noise proportional to speed
## - Braking screech when braking hard at speed
## - Dual-tone Car Horn / Crisp Scooter Beep
## - Low-frequency collision impact thud

var is_motorcycle: bool = false
var _player: AudioStreamPlayer3D
var _playback: AudioStreamGeneratorPlayback
var _active: bool = false

var _rpm_phase: float = 0.0
var _sub_phase: float = 0.0
var _horn_phase_a: float = 0.0
var _horn_phase_b: float = 0.0
var _horn_timer: float = 0.0
var _impact_timer: float = 0.0
var _speed_ratio: float = 0.0
var _throttle: float = 0.0
var _braking_hard: bool = false

const MIX_RATE := 22050.0

func _ready() -> void:
	_player = AudioStreamPlayer3D.new()
	_player.name = "VehicleAudio3D"
	_player.max_distance = 42.0
	_player.unit_size = 6.0
	_player.volume_db = -8.0
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.12
	_player.stream = gen
	add_child(_player)

func set_engine_active(active: bool) -> void:
	_active = active
	if active and _player and not _player.playing:
		_player.play()
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	elif not active and _player and _player.playing:
		_player.stop()
		_playback = null

func update_state(speed_ratio: float, throttle: float, braking_hard: bool) -> void:
	_speed_ratio = clampf(speed_ratio, 0.0, 1.2)
	_throttle = clampf(absf(throttle), 0.0, 1.0)
	_braking_hard = braking_hard

func trigger_horn(duration: float = 0.36) -> void:
	_horn_timer = maxf(_horn_timer, duration)
	if not _active:
		set_engine_active(true)

func trigger_collision(intensity: float = 0.7) -> void:
	_impact_timer = clampf(intensity * 0.25, 0.08, 0.28)
	if not _active:
		set_engine_active(true)

func _process(delta: float) -> void:
	if _horn_timer > 0.0:
		_horn_timer = maxf(0.0, _horn_timer - delta)
	if _impact_timer > 0.0:
		_impact_timer = maxf(0.0, _impact_timer - delta)
	if not _active or _playback == null:
		return

	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	frames = mini(frames, 1024)

	# Engine fundamental frequency: cars idle ~52Hz -> 165Hz; motorcycles ~78Hz -> 275Hz
	var base_hz := (78.0 + _speed_ratio * 165.0 + _throttle * 34.0) if is_motorcycle else (52.0 + _speed_ratio * 102.0 + _throttle * 22.0)
	var step_rpm := base_hz / MIX_RATE
	var step_sub := (base_hz * 0.5) / MIX_RATE
	var horn_hz_a := 620.0 if is_motorcycle else 415.0
	var horn_hz_b := 780.0 if is_motorcycle else 520.0
	var engine_gain := 0.14 + _throttle * 0.10 + _speed_ratio * 0.08
	var tire_gain := _speed_ratio * 0.06
	var brake_gain := 0.14 if (_braking_hard and _speed_ratio > 0.28) else 0.0

	for _i in range(frames):
		_rpm_phase = fmod(_rpm_phase + step_rpm, 1.0)
		_sub_phase = fmod(_sub_phase + step_sub, 1.0)

		# Saw/sine blended engine harmonic wave
		var eng := sin(_rpm_phase * TAU) * 0.60 + sin(_sub_phase * TAU) * 0.40
		var grit := (_rpm_phase * 2.0 - 1.0) * (0.28 if is_motorcycle else 0.16)
		var sample := (eng + grit) * engine_gain

		# Subtle road/tire noise
		var rnd := randf_range(-1.0, 1.0)
		sample += rnd * tire_gain

		# Tire brake squeal
		if brake_gain > 0.0:
			sample += sin(_rpm_phase * TAU * 7.5) * brake_gain * (0.6 + 0.4 * rnd)

		# Dual-tone horn
		if _horn_timer > 0.0:
			_horn_phase_a = fmod(_horn_phase_a + horn_hz_a / MIX_RATE, 1.0)
			_horn_phase_b = fmod(_horn_phase_b + horn_hz_b / MIX_RATE, 1.0)
			var h_sig := (sin(_horn_phase_a * TAU) + sin(_horn_phase_b * TAU)) * 0.22
			sample += h_sig

		# Collision thud
		if _impact_timer > 0.0:
			sample += (sin(_sub_phase * TAU * 1.4) * 0.5 + rnd * 0.5) * 0.45

		sample = clampf(sample, -0.85, 0.85)
		_playback.push_frame(Vector2(sample, sample))
