extends Node
## All music and sound effects are synthesized at startup (no external audio files).
## Music: a looping medieval lute tune in D dorian (Karplus-Strong plucked strings).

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
	"door": 0.4, "cannon": 0.6,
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

const BEAT := 0.6
const MELODY := [
	[62, 1], [65, 1], [67, 1], [69, 2], [67, 1], [65, 1], [64, 1], [62, 1], [64, 2], [57, 1],
	[62, 1], [65, 1], [67, 1], [69, 1], [72, 1], [69, 1], [67, 1], [65, 1], [64, 1], [62, 3],
	[69, 1], [72, 1], [74, 1], [72, 2], [69, 1], [67, 1], [69, 1], [65, 1], [64, 2], [60, 1],
	[62, 1], [64, 1], [65, 1], [67, 1], [69, 1], [67, 1], [65, 1], [64, 1], [60, 1], [62, 3],
]
const BASS := [38, 38, 38, 45, 38, 41, 36, 38, 41, 41, 36, 45, 38, 36, 36, 38]


func _render_music() -> void:
	var total_beats := BASS.size() * 3
	var n := int(total_beats * BEAT * SR)
	var mix := PackedFloat32Array()
	mix.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var t := 0.0
	for note in MELODY:
		_pluck(mix, int(t * SR), _midi(note[0]), 1.6, 0.32, rng)
		t += note[1] * BEAT
	for bar in BASS.size():
		var root: int = BASS[bar]
		var start := bar * 3 * BEAT
		_pluck(mix, int(start * SR), _midi(root), 2.0, 0.3, rng)
		_pluck(mix, int((start + BEAT) * SR), _midi(root + 7), 1.2, 0.16, rng)
		_pluck(mix, int((start + 2 * BEAT) * SR), _midi(root + 12), 1.2, 0.14, rng)
		# soft tabor drum
		_drum(mix, int(start * SR), 0.3, rng)
		_drum(mix, int((start + 2 * BEAT) * SR), 0.12, rng)
	var wav := _to_wav(mix, true)
	call_deferred("_start_music", wav)


func _start_music(wav: AudioStreamWAV) -> void:
	_music_player.stream = wav
	_music_player.play()
	_apply_volume()


static func _midi(m: int) -> float:
	return 440.0 * pow(2.0, (m - 69) / 12.0)


static func _pluck(mix: PackedFloat32Array, start: int, freq: float, dur: float, amp: float, rng: RandomNumberGenerator) -> void:
	var period := int(SR / freq)
	var buf := PackedFloat32Array()
	buf.resize(period)
	for i in period:
		buf[i] = rng.randf_range(-1.0, 1.0)
	var len := int(dur * SR)
	var idx := 0
	for i in len:
		var p := start + i
		if p >= mix.size():
			p -= mix.size() # wrap around so the loop has no gap
		var nxt := (idx + 1) % period
		var v := buf[idx]
		buf[idx] = (v + buf[nxt]) * 0.4985
		idx = nxt
		mix[p] += v * amp
	return


static func _drum(mix: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var len := int(0.25 * SR)
	for i in len:
		var t := float(i) / SR
		var p := (start + i) % mix.size()
		mix[p] += (sin(TAU * 70.0 * t) * 0.8 + rng.randf_range(-1, 1) * 0.15) * amp * (1.0 - t / 0.25) ** 3
