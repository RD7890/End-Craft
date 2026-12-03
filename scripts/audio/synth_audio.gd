class_name SynthAudio
extends Node

## Procedurally synthesizes crisp PCM AudioStreamWAV sound effects at startup
## so mining, crystal chimes, grapple, sonar, and warp work with zero external files.

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0


func _ready() -> void:
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)

	_streams["mine"] = _gen_tone(0.07, 240.0, 140.0, 0.35, true)
	_streams["break"] = _gen_tone(0.16, 480.0, 110.0, 0.50, true)
	_streams["place"] = _gen_tone(0.09, 170.0, 220.0, 0.40, false)
	_streams["pickup"] = _gen_tone(0.11, 660.0, 1180.0, 0.35, false)
	_streams["chime"] = _gen_chord(0.38, [523.25, 659.25, 783.99, 1046.5])
	_streams["sonar"] = _gen_tone(0.55, 420.0, 880.0, 0.42, false)
	_streams["grapple"] = _gen_tone(0.24, 300.0, 960.0, 0.45, true)
	_streams["jump_pad"] = _gen_tone(0.32, 220.0, 880.0, 0.48, false)
	_streams["warp"] = _gen_chord(0.45, [392.0, 587.33, 783.99])
	_streams["step"] = _gen_tone(0.06, 140.0, 90.0, 0.22, false)


func _play(key: String, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(key):
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[key]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func play_mine() -> void: _play("mine", 0.14)
func play_break() -> void: _play("break", 0.12)
func play_place() -> void: _play("place", 0.08)
func play_pickup() -> void: _play("pickup", 0.06)
func play_chime() -> void: _play("chime", 0.02)
func play_sonar() -> void: _play("sonar", 0.02)
func play_grapple() -> void: _play("grapple", 0.06)
func play_jump_pad() -> void: _play("jump_pad", 0.05)
func play_warp() -> void: _play("warp", 0.02)
func play_step() -> void: _play("step", 0.10)


func _gen_tone(duration: float, freq_start: float, freq_end: float, amp: float, add_noise: bool) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := lerpf(freq_start, freq_end, t)
		phase += (TAU * freq) / float(SAMPLE_RATE)
		var env := (1.0 - t) * (1.0 - t)
		var sample := sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
		if add_noise:
			sample = lerpf(sample, randf_range(-1.0, 1.0), 0.38)
		var val := clampi(int(sample * env * amp * 32767.0), -32768, 32767)
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = data
	return wav


func _gen_chord(duration: float, freqs: Array) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(count)
		var time_s := float(i) / float(SAMPLE_RATE)
		var env := pow(1.0 - t, 1.5)
		var sum := 0.0
		for f in freqs:
			sum += sin(TAU * f * time_s)
		sum /= float(freqs.size())
		var val := clampi(int(sum * env * 0.45 * 32767.0), -32768, 32767)
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = data
	return wav
