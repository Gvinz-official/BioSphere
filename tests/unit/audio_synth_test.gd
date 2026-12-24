extends TestCase
## Procedural sound (GDD §13.3): every effect renders, stays in range and is
## deterministic; the music never clips, keeps sounding and changes mood.


func test_every_effect_renders_in_range() -> void:
	for id in SoundSynth.SFX_IDS:
		var samples := SoundSynth.render_samples(id)
		check(samples.size() > 0, "%s has samples" % id)
		var peak := 0.0
		for x in samples:
			peak = maxf(peak, absf(x))
		check(peak > 0.02, "%s is audible (peak %.3f)" % [id, peak])
		check(peak <= 1.0, "%s does not clip (peak %.3f)" % [id, peak])


func test_effects_are_deterministic() -> void:
	check_eq(SoundSynth.render_samples("prestige"), SoundSynth.render_samples("prestige"), "same id, same samples")
	check(SoundSynth.render_samples("nope").is_empty(), "unknown ids render nothing")


func test_wav_stream() -> void:
	var wav := SoundSynth.render("purchase")
	check_eq(wav.mix_rate, SoundSynth.MIX_RATE)
	check_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS)
	check_eq(wav.data.size(), SoundSynth.render_samples("purchase").size() * 2, "16-bit mono data")


func test_music_sounds_and_stays_in_range() -> void:
	for mood: String in MusicSynth.MOODS:
		var m := MusicSynth.new(11025, 7)
		m.set_mood(mood)
		var peak := 0.0
		var energy := 0.0
		# 20 s in blocks like a real audio buffer: covers chord changes.
		for block in 200:
			for f in m.render(1102):
				peak = maxf(peak, absf(f.x))
				energy += f.x * f.x
		check(peak < 1.0, "%s does not clip (peak %.3f)" % [mood, peak])
		check(energy > 1.0, "%s is not silent" % mood)
		check(m.voice_count() > 0 and m.voice_count() < 20, "%s keeps a bounded voice count: %d" % [mood, m.voice_count()])


func test_music_is_deterministic_and_changes_mood() -> void:
	var a := MusicSynth.new(11025, 3)
	var b := MusicSynth.new(11025, 3)
	check_eq(a.render(4000), b.render(4000), "same seed, same music")
	a.set_mood("stellar")
	check_eq(a.mood, "stellar")
	a.set_mood("no_such_mood")
	check_eq(a.mood, "stellar", "unknown moods are ignored")
	check_eq(MusicSynth.midi_to_hz(69), 440.0)
