extends Node

# 外部音声ファイル不要のプロシージャル効果音マネージャー（Web HTML5 でも確実に動作）
const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _muted: bool = false

func _ready() -> void:
	for i in range(8):
		var player := AudioStreamPlayer.new()
		player.volume_db = -8.0
		add_child(player)
		_players.append(player)

	_streams["spawn"] = _make_tone(520.0, 880.0, 0.11, "sine", 0.35)
	_streams["hit"] = _make_tone(210.0, 90.0, 0.08, "square", 0.25)
	_streams["magic"] = _make_tone(780.0, 1320.0, 0.18, "triangle", 0.30)
	_streams["upgrade"] = _make_tone(440.0, 1040.0, 0.20, "triangle", 0.35)
	_streams["cannon"] = _make_tone(180.0, 55.0, 0.45, "saw", 0.42)
	_streams["boss"] = _make_tone(140.0, 70.0, 0.55, "saw", 0.45)
	_streams["victory"] = _make_chord([523.25, 659.25, 783.99, 1046.5], 0.55, 0.30)
	_streams["defeat"] = _make_chord([311.13, 277.18, 220.0], 0.55, 0.30)

func play(sfx_name: String) -> void:
	if _muted or not _streams.has(sfx_name):
		return
	for player in _players:
		if not player.playing:
			player.stream = _streams[sfx_name]
			player.play()
			return
	_players[0].stream = _streams[sfx_name]
	_players[0].play()

func set_muted(muted: bool) -> void:
	_muted = muted

func is_muted() -> bool:
	return _muted

func _make_tone(start_freq: float, end_freq: float, duration: float, wave: String, gain: float) -> AudioStreamWAV:
	var sample_count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase := 0.0
	for i in range(sample_count):
		var t := float(i) / float(max(sample_count, 1))
		var freq := lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := (1.0 - t) * minf(t * 25.0, 1.0)
		var s := 0.0
		match wave:
			"sine":
				s = sin(phase)
			"square":
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			"triangle":
				s = asin(sin(phase)) * (2.0 / PI)
			"saw":
				s = fmod(phase / PI, 2.0) - 1.0
		var sample_int := int(clampf(s * env * gain, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample_int & 0xFF
		data[i * 2 + 1] = (sample_int >> 8) & 0xFF

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream

func _make_chord(freqs: Array, duration: float, gain: float) -> AudioStreamWAV:
	var sample_count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / float(max(sample_count, 1))
		var env := (1.0 - t) * minf(t * 18.0, 1.0)
		var acc := 0.0
		for f in freqs:
			acc += sin(TAU * float(f) * (float(i) / float(SAMPLE_RATE)))
		acc /= float(max(freqs.size(), 1))
		var sample_int := int(clampf(acc * env * gain, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample_int & 0xFF
		data[i * 2 + 1] = (sample_int >> 8) & 0xFF

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
