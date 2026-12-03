class_name AudioManager
extends Node

const NUM_STEMS := 7
const BASE_BPM := 125.0
const BEAT_SEC := 60.0 / BASE_BPM
const LOOP_SAMPLES := 169344
const SFX_POOL_SIZE := 10

# Balanced target volumes (dB) so all 7 layers stacked stay punchy & never clip
const STEM_ACTIVE_DB: Array[float] = [-2.5, -4.5, -5.0, -4.0, -6.5, -6.5, -6.5]
const STEM_SILENT_DB := -60.0

# Pentatonic / Major ascending semitone offsets for combo merge dopamine
const COMBO_SEMITONES: Array[int] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]

var bgm_players: Array[AudioStreamPlayer] = []
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_streams: Dictionary = {}
var _sfx_idx: int = 0

var bgm_started: bool = false
var muted: bool = false
var target_fever_level: int = 0
var target_pitch_scale: float = 0.98
var current_pitch_scale: float = 0.98

var beat_phase: float = 0.0
var beat_pulse: float = 0.0
var stem_levels: Array[float] = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

var _resync_timer: float = 0.0


func _ready() -> void:
	# Create 6 synced BGM layer players
	for i in range(NUM_STEMS):
		var player := AudioStreamPlayer.new()
		player.name = "BGM_Stem_%d" % i
		var raw_stream: Resource = load("res://assets/audio/bgm_%d.wav" % i)
		if raw_stream is AudioStreamWAV:
			var wav: AudioStreamWAV = raw_stream.duplicate()
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = LOOP_SAMPLES
			player.stream = wav
		player.volume_db = STEM_ACTIVE_DB[i] if i == 0 else STEM_SILENT_DB
		add_child(player)
		bgm_players.append(player)

	# Preload SFX streams
	var sfx_names := [
		"slide", "merge", "big_merge", "fever_up",
		"fever_max", "fever_down", "win", "gameover"
	]
	for sname in sfx_names:
		sfx_streams[sname] = load("res://assets/audio/sfx_%s.wav" % sname)

	# Create SFX player pool
	for i in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SFX_%d" % i
		add_child(sp)
		sfx_pool.append(sp)


func ensure_bgm_started() -> void:
	if bgm_started:
		return
	bgm_started = true
	for i in range(NUM_STEMS):
		var p := bgm_players[i]
		p.pitch_scale = current_pitch_scale
		p.play(0.0)
		p.stream_paused = (i > target_fever_level)


func set_fever_state(level: int, pitch: float) -> void:
	target_fever_level = clampi(level, 0, NUM_STEMS - 1)
	target_pitch_scale = clampf(pitch, 0.95, 1.45)


func toggle_mute() -> bool:
	muted = not muted
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted)
	return muted


func get_current_bpm() -> float:
	return BASE_BPM * current_pitch_scale


func _process(delta: float) -> void:
	if not bgm_started or bgm_players.is_empty():
		return

	# Smoothly accelerate/decelerate BGM tempo & pitch across active stems in lockstep
	var pitch_changed := absf(current_pitch_scale - target_pitch_scale) > 0.0005
	if pitch_changed:
		current_pitch_scale = lerpf(current_pitch_scale, target_pitch_scale, minf(1.0, delta * 3.8))
		if absf(current_pitch_scale - target_pitch_scale) <= 0.0005:
			current_pitch_scale = target_pitch_scale

	var ref_pos := bgm_players[0].get_playback_position()

	for i in range(NUM_STEMS):
		var p := bgm_players[i]
		var active := (i <= target_fever_level)
		if active:
			if p.stream_paused:
				p.stream_paused = false
				p.pitch_scale = current_pitch_scale
				p.seek(ref_pos)
			elif pitch_changed:
				p.pitch_scale = current_pitch_scale
			var target_db: float = STEM_ACTIVE_DB[i]
			if absf(p.volume_db - target_db) > 0.05:
				p.volume_db = lerpf(p.volume_db, target_db, minf(1.0, delta * 7.0))
			stem_levels[i] = clampf((p.volume_db - STEM_SILENT_DB) / (STEM_ACTIVE_DB[i] - STEM_SILENT_DB), 0.0, 1.0)
		else:
			if not p.stream_paused:
				if pitch_changed:
					p.pitch_scale = current_pitch_scale
				p.volume_db = lerpf(p.volume_db, STEM_SILENT_DB, minf(1.0, delta * 3.5))
				if p.volume_db <= STEM_SILENT_DB + 2.0:
					p.volume_db = STEM_SILENT_DB
					p.stream_paused = true
			stem_levels[i] = clampf((p.volume_db - STEM_SILENT_DB) / (STEM_ACTIVE_DB[i] - STEM_SILENT_DB), 0.0, 1.0)

	# Compute exact beat pulse from stem 0 playback position
	beat_phase = fmod(ref_pos, BEAT_SEC) / BEAT_SEC
	beat_pulse = pow(maxf(0.0, 1.0 - beat_phase), 3.0)

	# Keep active stems phase-locked (guards against any WebAudio jitter)
	_resync_timer += delta
	if _resync_timer >= 2.5:
		_resync_timer = 0.0
		for i in range(1, NUM_STEMS):
			var p := bgm_players[i]
			if p.stream_paused:
				continue
			var diff := absf(p.get_playback_position() - ref_pos)
			if diff > 0.03 and diff < 7.0:
				p.seek(ref_pos)


func _play_sfx(sname: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if muted or not sfx_streams.has(sname):
		return
	var stream: AudioStream = sfx_streams[sname]
	if stream == null:
		return
	var p := sfx_pool[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % SFX_POOL_SIZE
	p.stream = stream
	p.pitch_scale = clampf(pitch, 0.5, 2.4)
	p.volume_db = vol_db
	p.play()


func play_slide() -> void:
	_play_sfx("slide", randf_range(0.92, 1.12), -9.0)


func play_merge(combo: int, max_val: int, fever_level: int) -> void:
	var idx := clampi(combo - 1, 0, COMBO_SEMITONES.size() - 1)
	var semi: float = float(COMBO_SEMITONES[idx])
	var pitch := pow(2.0, semi / 12.0) * (1.0 + float(fever_level) * 0.015)
	_play_sfx("merge", pitch, -1.5)
	if max_val >= 128:
		var big_pitch := 1.0 + minf(0.35, (log(float(max_val)) / log(2.0) - 7.0) * 0.06)
		_play_sfx("big_merge", big_pitch, -1.0)


func play_fever_up(new_level: int) -> void:
	if new_level >= FeverSystem.MAX_LEVEL:
		_play_sfx("fever_max", 1.0, 0.5)
	else:
		_play_sfx("fever_up", 0.94 + float(new_level) * 0.055, -0.5)


func play_fever_down() -> void:
	_play_sfx("fever_down", 1.0, -6.0)


func play_win() -> void:
	_play_sfx("win", 1.0, 0.5)


func play_gameover() -> void:
	_play_sfx("gameover", 1.0, -1.0)
