class_name MusicSynth
extends RefCounted
## Endless procedural ambient music (GDD §13.3): slow pad chords that cross-
## fade into each other, with sparse bell notes on top. Each mood has its own
## progression, timbre and density; the palette changes with the eras
## (data: `music` field of each era). Changing the mood cross-fades into the
## new progression at the next chord. Deterministic for a given seed.

## mood -> {chords: [[midi, ...], ...], chord_sec, bright, sparkle (notes/s),
##          scale: [midi, ...], tremolo (Hz), level}.
const MOODS: Dictionary = {
	# Matter and planet formation: sparse, mysterious.
	"cosmos": {
		"chords": [[45, 52, 59, 64], [41, 48, 57, 64], [48, 55, 59, 64], [43, 50, 57, 62]],
		"chord_sec": 8.0, "bright": 0.12, "sparkle": 0.22, "tremolo": 0.12, "level": 1.0,
		"scale": [69, 72, 76, 79, 81, 84],
	},
	# First life and early ecosystems: warm and watery.
	"primordial": {
		"chords": [[50, 57, 62, 65, 69], [46, 53, 58, 62, 69], [48, 55, 60, 64, 67], [45, 52, 57, 60, 64]],
		"chord_sec": 7.0, "bright": 0.22, "sparkle": 0.32, "tremolo": 0.16, "level": 0.95,
		"scale": [74, 77, 79, 81, 84, 86],
	},
	# Land, complex life and minds: hopeful.
	"life": {
		"chords": [[48, 55, 60, 64, 67], [45, 52, 57, 60, 64], [41, 48, 57, 60, 65], [43, 50, 55, 59, 62]],
		"chord_sec": 6.5, "bright": 0.28, "sparkle": 0.45, "tremolo": 0.2, "level": 0.95,
		"scale": [72, 74, 76, 79, 81, 84],
	},
	# Civilization and planetary maturity: fuller and more driven.
	"civilization": {
		"chords": [[38, 45, 50, 54, 57], [43, 50, 55, 59, 62], [47, 54, 59, 62, 66], [45, 52, 57, 61, 64]],
		"chord_sec": 6.0, "bright": 0.38, "sparkle": 0.55, "tremolo": 0.25, "level": 0.9,
		"scale": [74, 76, 78, 81, 83, 86],
	},
	# Space, colonies, the galaxy and superstructures: vast and epic.
	"stellar": {
		"chords": [[40, 47, 52, 55, 59], [36, 43, 48, 55, 62], [43, 50, 55, 59, 62], [38, 45, 50, 57, 62]],
		"chord_sec": 7.5, "bright": 0.34, "sparkle": 0.42, "tremolo": 0.14, "level": 0.95,
		"scale": [76, 79, 81, 83, 86, 88],
	},
}
const DEFAULT_MOOD: String = "cosmos"
const CROSSFADE_SEC: float = 3.0
const VOICE_LEVEL: float = 0.07
const SPARKLE_LEVEL: float = 0.05
const SPARKLE_DECAY_SEC: float = 1.8
const SPARKLE_DECAY_PER_SEC: float = 5.0 / SPARKLE_DECAY_SEC
const DETUNE: float = 1.0035
const MASTER: float = 0.8

var mix_rate: int = 22050
var mood: String = DEFAULT_MOOD

var _rng := RandomNumberGenerator.new()
var _chord_index: int = 0
var _chord_left: float = 0.0
## Pad voices: parallel arrays (faster than dictionaries per sample).
var _v_w1 := PackedFloat32Array()
var _v_w2 := PackedFloat32Array()
var _v_p1 := PackedFloat32Array()
var _v_p2 := PackedFloat32Array()
var _v_amp := PackedFloat32Array()
var _v_target := PackedFloat32Array()
var _v_bright := PackedFloat32Array()
var _v_trem := PackedFloat32Array() ## tremolo phase offset
## Sparkle (bell) voices.
var _s_w := PackedFloat32Array()
var _s_p := PackedFloat32Array()
var _s_amp := PackedFloat32Array()
var _time: float = 0.0


func _init(p_mix_rate: int = 22050, seed_value: int = 1) -> void:
	mix_rate = p_mix_rate
	_rng.seed = seed_value
	_start_chord()


static func has_mood(id: String) -> bool:
	return MOODS.has(id)


## Switches to [param id]; the current chord fades into the new progression.
func set_mood(id: String) -> void:
	if not MOODS.has(id) or id == mood:
		return
	mood = id
	_chord_index = 0
	_start_chord()


## Renders the next [param frames] stereo frames (mono pad, same on both sides).
func render(frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	if frames <= 0:
		return out
	var block_sec := float(frames) / mix_rate
	var def: Dictionary = MOODS[mood]
	var level := float(def["level"]) * MASTER
	var trem_rate := float(def["tremolo"])

	# Per block: where each voice's amplitude ends (fade + slow tremolo).
	var voices := _v_w1.size()
	var amp_start := _v_amp.duplicate()
	var amp_end := PackedFloat32Array()
	amp_end.resize(voices)
	var fade_step := block_sec / CROSSFADE_SEC * VOICE_LEVEL * 1.6
	for v in voices:
		var a := _v_amp[v]
		var target := _v_target[v]
		a = minf(a + fade_step, target) if a < target else maxf(a - fade_step, target)
		_v_amp[v] = a
		var trem := 1.0 + 0.18 * sin(TAU * trem_rate * (_time + block_sec) + _v_trem[v])
		amp_end[v] = a * trem
		amp_start[v] *= 1.0 + 0.18 * sin(TAU * trem_rate * _time + _v_trem[v])

	_maybe_spawn_sparkles(block_sec, def)
	var sparkles := _s_w.size()
	var decay := exp(-SPARKLE_DECAY_PER_SEC / mix_rate)
	var inv := 1.0 / frames
	for i in frames:
		var k := i * inv
		var s := 0.0
		for v in voices:
			var p1 := _v_p1[v] + _v_w1[v]
			var p2 := _v_p2[v] + _v_w2[v]
			_v_p1[v] = p1
			_v_p2[v] = p2
			var a := lerpf(amp_start[v], amp_end[v], k)
			s += a * (sin(p1) + sin(p2) + _v_bright[v] * sin(2.0 * p1))
		for j in sparkles:
			var p := _s_p[j] + _s_w[j]
			_s_p[j] = p
			var sa := _s_amp[j]
			_s_amp[j] = sa * decay
			s += sa * (sin(p) + 0.3 * sin(2.0 * p))
		s *= level
		s = s / (1.0 + absf(s))
		out[i] = Vector2(s, s)

	# Keep phases small for float precision.
	for v in voices:
		_v_p1[v] = fmod(_v_p1[v], TAU)
		_v_p2[v] = fmod(_v_p2[v], TAU)
	for j in sparkles:
		_s_p[j] = fmod(_s_p[j], TAU)
	_drop_silent()

	_time += block_sec
	_chord_left -= block_sec
	if _chord_left <= 0.0:
		var chords: Array = def["chords"]
		_chord_index = (_chord_index + 1) % chords.size()
		_start_chord()
	return out


## Number of pad and bell voices sounding now (for tests and profiling).
func voice_count() -> int:
	return _v_w1.size() + _s_w.size()


static func midi_to_hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _start_chord() -> void:
	var def: Dictionary = MOODS[mood]
	var chords: Array = def["chords"]
	_chord_left = float(def["chord_sec"])
	# The current voices fade out while the new chord fades in.
	for v in _v_target.size():
		_v_target[v] = 0.0
	var chord: Array = chords[_chord_index % chords.size()]
	for n in chord.size():
		var hz := midi_to_hz(float(chord[n]))
		# The root is a little louder and darker; upper notes a little brighter.
		var level := VOICE_LEVEL * (1.25 if n == 0 else 1.0)
		_add_voice(hz, level, float(def["bright"]) * (0.5 if n == 0 else 1.0))


func _add_voice(hz: float, level: float, bright: float) -> void:
	_v_w1.append(TAU * hz / mix_rate)
	_v_w2.append(TAU * hz * DETUNE / mix_rate)
	_v_p1.append(_rng.randf() * TAU)
	_v_p2.append(_rng.randf() * TAU)
	_v_amp.append(0.0)
	_v_target.append(level)
	_v_bright.append(bright)
	_v_trem.append(_rng.randf() * TAU)


func _maybe_spawn_sparkles(block_sec: float, def: Dictionary) -> void:
	var expected := float(def["sparkle"]) * block_sec
	if _rng.randf() >= expected:
		return
	var scale: Array = def["scale"]
	var hz := midi_to_hz(float(scale[_rng.randi_range(0, scale.size() - 1)]))
	_s_w.append(TAU * hz / mix_rate)
	_s_p.append(0.0)
	_s_amp.append(SPARKLE_LEVEL * _rng.randf_range(0.6, 1.0))


func _drop_silent() -> void:
	var v := _v_w1.size() - 1
	while v >= 0:
		if _v_target[v] <= 0.0 and _v_amp[v] <= 0.0:
			_v_w1.remove_at(v)
			_v_w2.remove_at(v)
			_v_p1.remove_at(v)
			_v_p2.remove_at(v)
			_v_amp.remove_at(v)
			_v_target.remove_at(v)
			_v_bright.remove_at(v)
			_v_trem.remove_at(v)
		v -= 1
	var j := _s_w.size() - 1
	while j >= 0:
		if _s_amp[j] < 0.0005:
			_s_w.remove_at(j)
			_s_p.remove_at(j)
			_s_amp.remove_at(j)
		j -= 1
