class_name SoundSynth
extends RefCounted
## Procedural sound effects (GDD §13.3). Every effect is synthesised from a
## short recipe of notes, so the game ships no audio files and no third-party
## licences. Rendering is deterministic: the same id always gives the same
## samples.

const MIX_RATE: int = 22050
## Every effect the game plays. AudioManager renders each once, on first use.
const SFX_IDS: PackedStringArray = [
	"tap", "ui_click", "ui_open", "ui_close", "purchase", "discovery", "era",
	"prestige", "achievement", "entry", "territory", "colony", "error",
]
## Decay constant of a note: the envelope falls to e^-DECAY at the note's end.
const DECAY: float = 5.0

## id -> {"length": seconds, "notes": [note, ...]}. A note is
## {f: Hz, f2: Hz at the end (glide, optional), t: start s, d: length s,
##  a: amplitude, w: "sine" | "soft" | "tri" | "noise", atk: attack s}.
const RECIPES: Dictionary = {
	"tap": {"length": 0.16, "notes": [
		{"f": 660.0, "f2": 520.0, "t": 0.0, "d": 0.14, "a": 0.42, "w": "sine", "atk": 0.004},
		{"f": 1320.0, "f2": 1040.0, "t": 0.0, "d": 0.08, "a": 0.1, "w": "sine", "atk": 0.002},
	]},
	"ui_click": {"length": 0.06, "notes": [
		{"f": 1250.0, "f2": 1100.0, "t": 0.0, "d": 0.05, "a": 0.18, "w": "tri", "atk": 0.002},
	]},
	"ui_open": {"length": 0.16, "notes": [
		{"f": 520.0, "f2": 780.0, "t": 0.0, "d": 0.14, "a": 0.22, "w": "soft", "atk": 0.01},
	]},
	"ui_close": {"length": 0.16, "notes": [
		{"f": 780.0, "f2": 520.0, "t": 0.0, "d": 0.14, "a": 0.2, "w": "soft", "atk": 0.01},
	]},
	"purchase": {"length": 0.6, "notes": [
		{"f": 784.0, "t": 0.0, "d": 0.4, "a": 0.3, "w": "soft", "atk": 0.005},
		{"f": 1175.0, "t": 0.07, "d": 0.5, "a": 0.26, "w": "soft", "atk": 0.005},
	]},
	"discovery": {"length": 1.0, "notes": [
		{"f": 523.0, "t": 0.0, "d": 0.7, "a": 0.24, "w": "soft", "atk": 0.006},
		{"f": 659.0, "t": 0.08, "d": 0.7, "a": 0.24, "w": "soft", "atk": 0.006},
		{"f": 784.0, "t": 0.16, "d": 0.7, "a": 0.24, "w": "soft", "atk": 0.006},
		{"f": 1047.0, "t": 0.24, "d": 0.75, "a": 0.24, "w": "soft", "atk": 0.006},
	]},
	"era": {"length": 2.8, "notes": [
		{"f": 131.0, "t": 0.0, "d": 2.6, "a": 0.2, "w": "sine", "atk": 0.35},
		{"f": 262.0, "t": 0.0, "d": 2.5, "a": 0.15, "w": "soft", "atk": 0.4},
		{"f": 392.0, "t": 0.05, "d": 2.5, "a": 0.14, "w": "soft", "atk": 0.4},
		{"f": 523.0, "t": 0.1, "d": 2.4, "a": 0.13, "w": "soft", "atk": 0.4},
		{"f": 659.0, "t": 0.15, "d": 2.4, "a": 0.12, "w": "soft", "atk": 0.45},
		{"f": 1568.0, "t": 0.5, "d": 1.8, "a": 0.06, "w": "sine", "atk": 0.2},
	]},
	"prestige": {"length": 3.2, "notes": [
		{"f": 0.0, "t": 0.0, "d": 2.0, "a": 0.2, "w": "noise", "atk": 0.7},
		{"f": 110.0, "t": 0.2, "d": 2.8, "a": 0.2, "w": "sine", "atk": 0.5},
		{"f": 220.0, "t": 0.3, "d": 2.8, "a": 0.13, "w": "soft", "atk": 0.6},
		{"f": 330.0, "t": 0.35, "d": 2.7, "a": 0.12, "w": "soft", "atk": 0.6},
		{"f": 440.0, "t": 0.4, "d": 2.7, "a": 0.11, "w": "soft", "atk": 0.6},
		{"f": 554.0, "t": 0.45, "d": 2.6, "a": 0.1, "w": "soft", "atk": 0.6},
	]},
	"achievement": {"length": 1.1, "notes": [
		{"f": 784.0, "t": 0.0, "d": 0.55, "a": 0.2, "w": "soft", "atk": 0.004},
		{"f": 988.0, "t": 0.06, "d": 0.55, "a": 0.2, "w": "soft", "atk": 0.004},
		{"f": 1175.0, "t": 0.12, "d": 0.55, "a": 0.2, "w": "soft", "atk": 0.004},
		{"f": 1568.0, "t": 0.18, "d": 0.6, "a": 0.2, "w": "soft", "atk": 0.004},
		{"f": 2093.0, "t": 0.3, "d": 0.7, "a": 0.1, "w": "sine", "atk": 0.004},
	]},
	"entry": {"length": 0.6, "notes": [
		{"f": 1047.0, "t": 0.0, "d": 0.5, "a": 0.2, "w": "soft", "atk": 0.004},
		{"f": 1568.0, "t": 0.05, "d": 0.4, "a": 0.08, "w": "sine", "atk": 0.004},
	]},
	"territory": {"length": 0.8, "notes": [
		{"f": 392.0, "t": 0.0, "d": 0.6, "a": 0.24, "w": "soft", "atk": 0.01},
		{"f": 587.0, "t": 0.1, "d": 0.65, "a": 0.22, "w": "soft", "atk": 0.01},
	]},
	"colony": {"length": 0.9, "notes": [
		{"f": 440.0, "t": 0.0, "d": 0.7, "a": 0.2, "w": "soft", "atk": 0.01},
		{"f": 554.0, "t": 0.08, "d": 0.7, "a": 0.2, "w": "soft", "atk": 0.01},
		{"f": 659.0, "t": 0.16, "d": 0.7, "a": 0.2, "w": "soft", "atk": 0.01},
	]},
	"error": {"length": 0.22, "notes": [
		{"f": 180.0, "f2": 140.0, "t": 0.0, "d": 0.2, "a": 0.3, "w": "tri", "atk": 0.004},
	]},
}


static func has_sfx(id: String) -> bool:
	return RECIPES.has(id)


## Raw samples of effect [param id] in -1..1 at [constant MIX_RATE].
static func render_samples(id: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not RECIPES.has(id):
		return out
	var recipe: Dictionary = RECIPES[id]
	out.resize(ceili(float(recipe["length"]) * MIX_RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for note: Dictionary in recipe["notes"]:
		_add_note(out, note, rng)
	# Soft limiter keeps stacked notes from clipping.
	for i in out.size():
		var x := out[i]
		out[i] = x / (1.0 + absf(x) * 0.5)
	return out


## Effect [param id] as a 16-bit mono stream.
static func render(id: String) -> AudioStreamWAV:
	return to_wav(render_samples(id), MIX_RATE)


static func to_wav(samples: PackedFloat32Array, mix_rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


static func _add_note(out: PackedFloat32Array, note: Dictionary, rng: RandomNumberGenerator) -> void:
	var start := int(float(note["t"]) * MIX_RATE)
	var count := int(float(note["d"]) * MIX_RATE)
	var atk := maxf(float(note.get("atk", 0.005)), 0.0005)
	var f1 := float(note["f"])
	var f2 := float(note.get("f2", f1))
	var amp := float(note["a"])
	var wave := str(note.get("w", "sine"))
	var dur := float(note["d"])
	var phase := 0.0
	var lp := 0.0
	for i in count:
		var idx := start + i
		if idx >= out.size():
			break
		var t := float(i) / MIX_RATE
		var env := minf(t / atk, 1.0) * exp(-DECAY * maxf(t - atk, 0.0) / dur)
		var f := lerpf(f1, f2, t / dur)
		phase += TAU * f / MIX_RATE
		var s := 0.0
		match wave:
			"sine":
				s = sin(phase)
			"soft":
				s = (sin(phase) + 0.25 * sin(2.0 * phase) + 0.1 * sin(3.0 * phase)) / 1.35
			"tri":
				s = 2.0 * absf(2.0 * (phase / TAU - floorf(phase / TAU + 0.5))) - 1.0
			"noise":
				# One-pole low-pass noise: a soft whoosh rather than hiss.
				lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.08
				s = lp * 3.0
		out[idx] += amp * env * s
