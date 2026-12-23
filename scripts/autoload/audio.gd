extends Node
## All music and sound effects are synthesized at startup (no external audio files).
## Music: a looping medieval dance in D dorian, like an estampie: short parts that come back
## with an open and a closed ending. Played by a lute (Karplus-Strong plucked strings), a
## wooden flute, the drone of a hurdy-gurdy, a hand drum and finger cymbals.

const SR := 22050

var _music_player: AudioStreamPlayer
var _sfx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _thread: Thread
var _headless := false


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	if _headless:
		return
	_music_player = AudioStreamPlayer.new()
	add_child(_music_player)
	for k in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_make_sfx()
	Settings.changed.connect(_apply_volume)
	_apply_volume()
	_thread = Thread.new()
	_thread.start(_render_music)


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


func _apply_volume() -> void:
	if _music_player:
		_music_player.volume_db = linear_to_db(maxf(Settings.music_volume, 0.0001)) - 4.0
		_music_player.stream_paused = Settings.music_volume <= 0.001


func play(name: String, pitch_var: float = 0.08) -> void:
	if _headless or not _sfx.has(name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _sfx[name]
			p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
			p.volume_db = linear_to_db(maxf(Settings.sfx_volume, 0.0001))
			p.play()
			return


func play_at(name: String, pos: Vector3, parent: Node) -> void:
	if _headless or not _sfx.has(name) or parent == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _sfx[name]
	p.pitch_scale = 1.0 + randf_range(-0.1, 0.1)
	p.volume_db = linear_to_db(maxf(Settings.sfx_volume, 0.0001))
	p.unit_size = 6.0
	p.max_distance = 40.0
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


# ------------------------------------------------------------------ synthesis helpers

static func _to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


static func _env(t: float, dur: float, attack: float = 0.005) -> float:
	if t < attack:
		return t / attack
	return maxf(0.0, 1.0 - (t - attack) / maxf(dur - attack, 0.0001)) ** 2


const SFX_LEN := {
	"chop": 0.18, "mine": 0.3, "hit": 0.14, "pickup": 0.12, "craft": 0.3, "place": 0.3,
	"break": 0.35, "click": 0.05, "fall": 0.6, "eat": 0.3, "sizzle": 0.7, "moo": 0.9, "cluck": 0.25, "hurt": 0.25, "growl": 0.8,
	"door": 0.4, "cannon": 0.6, "roar": 1.0, "rumble": 0.8, "whip": 0.4, "hiss": 0.7, "catapult": 0.5, "boulder": 0.8,
}


func _make_sfx() -> void:
	for k in SFX_LEN:
		_sfx[k] = _synth(k, SFX_LEN[k])


static func _sample(name: String, t: float, n: float) -> float:
	match name:
		"chop":
			return (sin(TAU * 110.0 * t) * 0.7 + n * 0.6) * _env(t, 0.18)
		"mine":
			return (sin(TAU * 1250.0 * t) * 0.4 + sin(TAU * 1870.0 * t) * 0.3 + n * 0.3 * _env(t, 0.05)) * _env(t, 0.3)
		"hit":
			return (sin(TAU * 170.0 * t) * 0.8 + n * 0.4) * _env(t, 0.14)
		"pickup":
			return sin(TAU * (600.0 + 3500.0 * t) * t) * 0.5 * _env(t, 0.12)
		"craft":
			var f := 523.0 if t < 0.15 else 784.0
			return sin(TAU * f * t) * 0.45 * _env(fmod(t, 0.15), 0.15)
		"place":
			return (sin(TAU * 80.0 * t) * 0.9 + n * 0.3 * _env(t, 0.06)) * _env(t, 0.3)
		"break":
			return n * 0.7 * _env(t, 0.35) + sin(TAU * 300.0 * t) * 0.2 * _env(t, 0.1)
		"click":
			return (sin(TAU * 900.0 * t) * 0.4 + n * 0.2) * _env(t, 0.05)
		"fall":
			return (sin(TAU * 60.0 * t) * 0.8 + n * 0.5) * _env(t, 0.6, 0.05)
		"eat":
			return n * 0.5 * _env(fmod(t, 0.1), 0.08)
		"sizzle":
			return n * 0.35 * _env(t, 0.7, 0.05)
		"moo":
			var f := 105.0 + sin(t * 6.0) * 6.0 - t * 15.0
			var ph := fmod(f * t, 1.0)
			return (ph * 2.0 - 1.0) * 0.35 * _env(t, 0.9, 0.15)
		"cluck":
			var on := fmod(t, 0.12) < 0.05
			return (signf(sin(TAU * 750.0 * t)) * 0.18 * _env(fmod(t, 0.12), 0.06)) if on else 0.0
		"hurt":
			return (sin(TAU * (220.0 - 300.0 * t) * t) * 0.6 + n * 0.5) * _env(t, 0.25)
		"door":
			# creak, then a thud
			var ph := fmod((130.0 + sin(t * 40.0) * 25.0) * t, 1.0)
			return (ph * 2.0 - 1.0) * 0.12 * _env(t, 0.3, 0.05) + (sin(TAU * 90.0 * t) * 0.6 * _env(t - 0.25, 0.15) if t > 0.25 else 0.0)
		"cannon":
			return (sin(TAU * (75.0 - 40.0 * t) * t) * 0.9 + n * 0.8 * _env(t, 0.2)) * _env(t, 0.6)
		"roar":
			var f := 78.0 + sin(t * 4.0) * 14.0
			var ph := fmod(f * t, 1.0)
			return ((ph * 2.0 - 1.0) * 0.45 + n * 0.45) * _env(t, 1.0, 0.12) * (0.7 + 0.3 * sin(t * 70.0))
		"rumble":
			# stone grinding on stone
			return (n * 0.9 * absf(sin(t * 21.0)) + sin(TAU * 48.0 * t) * 0.5) * _env(t, 0.8, 0.1)
		"whip":
			# rising swish, then the crack
			if t < 0.16:
				return n * 0.35 * pow(t / 0.16, 2.0)
			return (n * 1.1 + sin(TAU * 900.0 * t) * 0.3) * _env(t - 0.16, 0.12, 0.001)
		"catapult":
			# creak of the wood, then the arm hits its stop
			if t < 0.14:
				return (fmod(140.0 * t, 1.0) - 0.5) * 0.5 + n * 0.2
			return (sin(TAU * 85.0 * t) * 0.8 + n * 0.3) * _env(t - 0.14, 0.3)
		"boulder":
			return (sin(TAU * (62.0 - 25.0 * t) * t) * 0.8 + n * 0.7 * _env(t, 0.45)) * _env(t, 0.8)
		"hiss":
			return n * 0.35 * _env(t, 0.7, 0.15) * (0.75 + 0.25 * sin(t * 38.0))
		"growl":
			var f := 55.0 + sin(t * 30.0) * 8.0
			var ph := fmod(f * t, 1.0)
			return ((ph * 2.0 - 1.0) * 0.3 + n * 0.25) * _env(t, 0.8, 0.2) * (0.6 + 0.4 * sin(t * 47.0))
	return 0.0


func _synth(name: String, dur: float) -> AudioStreamWAV:
	var n := int(dur * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var noise := randf() * 2.0 - 1.0
		lp = lp * 0.6 + noise * 0.4
		s[i] = _sample(name, float(i) / SR, lp)
	return _to_wav(s)


# ------------------------------------------------------------------ music

const STEP := 0.215 # seconds per eighth note, six of them are a bar
const BARS := 8 # per part
# [midi note, eighths]
const PART_A := [
	[69, 2], [67, 1], [69, 2], [71, 1], [72, 2], [71, 1], [69, 3],
	[67, 2], [65, 1], [67, 2], [69, 1], [64, 3], [64, 2], [60, 1],
	[62, 2], [64, 1], [65, 2], [67, 1], [69, 2], [67, 1], [65, 1], [64, 1], [62, 1],
	[64, 2], [62, 1], [60, 2], [64, 1],
]
const PART_B := [
	[74, 3], [74, 2], [72, 1], [71, 2], [72, 1], [69, 3],
	[72, 2], [71, 1], [69, 2], [67, 1], [69, 6],
	[74, 2], [76, 1], [77, 2], [76, 1], [74, 1], [72, 1], [71, 1], [69, 3],
	[67, 2], [69, 1], [65, 2], [64, 1], [62, 6],
]
const PART_C := [
	[62, 3], [69, 3], [67, 2], [65, 1], [64, 3],
	[65, 2], [67, 1], [69, 2], [65, 1], [64, 6],
	[60, 2], [62, 1], [64, 2], [65, 1], [67, 1], [65, 1], [64, 1], [65, 3],
	[64, 2], [62, 1], [60, 2], [57, 1], [62, 6],
]
const OPEN := [[64, 6]]
const CLOSED := [[62, 6]]
# lowest note of every bar
const BASS_A := [38, 38, 36, 36, 38, 38, 36]
const BASS_B := [38, 43, 36, 45, 38, 43, 36, 38]
const BASS_C := [38, 36, 41, 36, 36, 41, 45, 38]


## The whole piece: [melody, bass, lute, flute (loudness), flute octave, drum, cymbals].
static func _parts() -> Array:
	var a_open := PART_A + OPEN
	var a_closed := PART_A + CLOSED
	var bass_open := BASS_A + [45]
	var bass_closed := BASS_A + [38]
	return [
		[a_open, bass_open, 0.3, 0.0, 12, 0.5, 0.0],
		[a_closed, bass_closed, 0.28, 0.09, 12, 0.8, 0.0],
		[PART_B, BASS_B, 0.26, 0.13, 0, 1.0, 0.6],
		[PART_B, BASS_B, 0.28, 0.13, 0, 1.0, 1.0],
		[PART_C, BASS_C, 0.0, 0.13, 12, 0.0, 0.0],
		[PART_C, BASS_C, 0.28, 0.08, 12, 0.6, 0.0],
		[a_open, bass_open, 0.28, 0.1, 12, 1.0, 0.6],
		[a_closed, bass_closed, 0.28, 0.1, 12, 1.0, 1.0],
	]


func _render_music() -> void:
	call_deferred("_start_music", _to_wav(compose(), true))


static func compose() -> PackedFloat32Array:
	var parts := _parts()
	var bar := 6 * STEP
	var mix := PackedFloat32Array()
	mix.resize(int(parts.size() * BARS * bar * SR))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_drone(mix)
	for k in parts.size():
		var part: Array = parts[k]
		var start := k * BARS * bar
		var t := start
		for note in part[0]:
			var length: float = note[1] * STEP
			if part[2] > 0.0:
				_pluck(mix, int(t * SR), _midi(note[0]), 1.3, part[2], rng)
			if part[3] > 0.0:
				_flute(mix, int(t * SR), _midi(note[0] + part[4]), length, part[3], rng)
			t += length
		for b in BARS:
			var at := start + b * bar
			var root: int = part[1][b]
			_pluck(mix, int(at * SR), _midi(root), 1.8, 0.26, rng)
			_pluck(mix, int((at + 2 * STEP) * SR), _midi(root + 7), 0.9, 0.12, rng)
			_pluck(mix, int((at + 3 * STEP) * SR), _midi(root + 12), 1.0, 0.16, rng)
			_pluck(mix, int((at + 5 * STEP) * SR), _midi(root + 7), 0.7, 0.1, rng)
			if part[5] > 0.0:
				_drum(mix, int(at * SR), 0.3 * part[5], 72.0, rng)
				_drum(mix, int((at + 2 * STEP) * SR), 0.09 * part[5], 170.0, rng)
				_drum(mix, int((at + 3 * STEP) * SR), 0.2 * part[5], 88.0, rng)
				_drum(mix, int((at + 5 * STEP) * SR), 0.12 * part[5], 170.0, rng)
				if b % 4 == 3:
					_drum(mix, int((at + 4 * STEP) * SR), 0.12 * part[5], 150.0, rng)
			if part[6] > 0.0:
				_cymbal(mix, int((at + 3 * STEP) * SR), 0.035 * part[6])
	# a little echo like in a stone hall, then as loud as possible without clipping
	var n := mix.size()
	for delay in [int(0.061 * SR), int(0.137 * SR)]:
		for i in n:
			mix[i] += mix[i - delay] * 0.2 # a negative index is the end of the loop
	var peak := 0.01
	for v in mix:
		peak = maxf(peak, absf(v))
	var gain := 0.85 / peak
	for i in n:
		mix[i] *= gain
	return mix


func _start_music(wav: AudioStreamWAV) -> void:
	_music_player.stream = wav
	_music_player.play()
	_apply_volume()


static func _midi(m: int) -> float:
	return 440.0 * pow(2.0, (m - 69) / 12.0)


## A plucked string. The delay line is read between two samples, so high notes are in tune.
## Everything that is longer than the piece goes on at its beginning: the loop has no gap.
static func _pluck(mix: PackedFloat32Array, start: int, freq: float, dur: float, amp: float, rng: RandomNumberGenerator) -> void:
	var delay := SR / freq - 0.5
	var period := int(delay)
	var part := delay - period
	var w0 := 0.4985 * (1.0 - part)
	var w1 := 0.4985
	var w2 := 0.4985 * part
	var size := period + 2
	var buf := PackedFloat32Array()
	buf.resize(size)
	for i in size:
		buf[i] = rng.randf_range(-1.0, 1.0)
	var n := int(dur * SR)
	var total := mix.size()
	var fade := int(0.05 * SR)
	var idx := 0 # oldest sample, period + 2 ago
	for i in n:
		var i1 := idx + 1
		if i1 == size:
			i1 = 0
		var i2 := i1 + 1
		if i2 == size:
			i2 = 0
		var v := buf[i2] * w0 + buf[i1] * w1 + buf[idx] * w2
		buf[idx] = v
		idx = i1
		mix[(start + i) % total] += v * amp * minf(1.0, float(n - i) / fade)


## A wooden flute: few overtones, some breath, and vibrato on long notes.
static func _flute(mix: PackedFloat32Array, start: int, freq: float, dur: float, amp: float, rng: RandomNumberGenerator) -> void:
	var n := int(dur * 0.96 * SR)
	var total := mix.size()
	var phase := 0.0
	var breath := 0.0
	for i in n:
		var t := float(i) / SR
		var env := minf(1.0, t / 0.035) * minf(1.0, float(n - i) / (0.05 * SR))
		phase += TAU * freq / SR * (1.0 + 0.005 * sin(TAU * 5.2 * t) * clampf((t - 0.25) * 4.0, 0.0, 1.0))
		breath = breath * 0.7 + rng.randf_range(-0.3, 0.3)
		mix[(start + i) % total] += (sin(phase) + 0.22 * sin(phase * 2.0) + 0.1 * sin(phase * 3.0) + breath * 0.09) * env * amp


## The drone strings of a hurdy-gurdy (D and A) under the whole piece. The turns of the wheel
## make it swell once a bar, so it also fits together at the ends of the loop.
static func _drone(mix: PackedFloat32Array) -> void:
	var n := mix.size()
	var seconds := float(n) / SR
	# whole numbers of waves in the loop
	var low := TAU * roundf(_midi(50) * seconds) / n
	var high := TAU * roundf(_midi(57) * seconds) / n
	var wheel := TAU * _parts().size() * BARS / n
	for i in n:
		var a := low * i
		var b := high * i
		var v := sin(a) + 0.5 * sin(a * 2.0) + 0.3 * sin(a * 3.0) + 0.15 * sin(a * 5.0) + 0.7 * sin(b) + 0.3 * sin(b * 2.0) + 0.15 * sin(b * 3.0)
		mix[i] += v * 0.022 * (1.0 + 0.3 * cos(wheel * i))


static func _drum(mix: PackedFloat32Array, start: int, amp: float, freq: float, rng: RandomNumberGenerator) -> void:
	var n := int(0.25 * SR)
	for i in n:
		var t := float(i) / SR
		mix[(start + i) % mix.size()] += (sin(TAU * freq * t) * 0.8 + rng.randf_range(-1, 1) * 0.15) * amp * (1.0 - t / 0.25) ** 3


static func _cymbal(mix: PackedFloat32Array, start: int, amp: float) -> void:
	var n := int(0.5 * SR)
	for i in n:
		var t := float(i) / SR
		mix[(start + i) % mix.size()] += (sin(TAU * 3140.0 * t) + 0.6 * sin(TAU * 4710.0 * t) + 0.4 * sin(TAU * 6890.0 * t)) * amp * exp(-t * 9.0)
