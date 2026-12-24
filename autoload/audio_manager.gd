extends Node
## Audio buses and playback (GDD §13.3).
##
## Music and effects have independent buses so their volumes are set
## separately. All sound is procedural: effects come from [SoundSynth] (each
## rendered once, on first use) and the music is an endless [MusicSynth]
## stream whose mood follows the current era. Every button in the game plays
## a soft click without the screens having to ask for it.

const MUSIC_BUS: StringName = &"Music"
const SFX_BUS: StringName = &"SFX"
const SFX_POOL_SIZE: int = 10
## The same effect is not restarted more often than this (fast tapping).
const MIN_REPEAT_SEC: float = 0.045
const MUSIC_BUFFER_SEC: float = 0.6
## Mobile devices synthesise music at a lower rate to save battery.
const MUSIC_RATE_DESKTOP: int = 22050
const MUSIC_RATE_MOBILE: int = 16000

var _music_player: AudioStreamPlayer
var _music: MusicSynth
var _music_playback: AudioStreamGeneratorPlayback
var _music_mood: String = MusicSynth.DEFAULT_MOOD
var _music_requested: bool = false
var _sfx_players: Array[AudioStreamPlayer] = []
var _next_sfx: int = 0
var _sfx_cache: Dictionary = {} ## id -> AudioStreamWAV
var _last_played: Dictionary = {} ## id -> ticks msec
## Effects played so far, by id (diagnostics and tests).
var played_counts: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus(MUSIC_BUS)
	_ensure_bus(SFX_BUS)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = MUSIC_BUS
	add_child(_music_player)
	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = SFX_BUS
		add_child(p)
		_sfx_players.append(p)
	_apply_volumes()
	SettingsManager.setting_changed.connect(_on_setting_changed)
	get_tree().node_added.connect(_on_node_added)


func _process(_delta: float) -> void:
	_feed_music()


## Releases the music stream at exit (the playback would otherwise outlive
## the player and be reported as leaked).
func _exit_tree() -> void:
	stop_music()
	_music_player.stream = null


# --- Effects -----------------------------------------------------------------------

## Plays effect [param id] (see [constant SoundSynth.SFX_IDS]). [param pitch]
## shifts it; [param jitter] adds a small random pitch variation so repeated
## sounds (taps) do not feel mechanical.
func play(id: String, pitch: float = 1.0, jitter: float = 0.0) -> void:
	if not SoundSynth.has_sfx(id):
		push_warning("Audio: unknown effect '%s'" % id)
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(id, -100000)) < int(MIN_REPEAT_SEC * 1000.0):
		return
	_last_played[id] = now
	played_counts[id] = int(played_counts.get(id, 0)) + 1
	if SettingsManager.sfx_volume <= 0.0:
		return
	var p := _sfx_players[_next_sfx]
	_next_sfx = (_next_sfx + 1) % _sfx_players.size()
	p.stream = _sfx(id)
	p.pitch_scale = maxf(pitch * (1.0 + randf_range(-jitter, jitter)), 0.05)
	p.play()


## Kept for streams that do not come from the synthesiser.
func play_sfx(stream: AudioStream) -> void:
	if stream == null:
		return
	var p := _sfx_players[_next_sfx]
	_next_sfx = (_next_sfx + 1) % _sfx_players.size()
	p.stream = stream
	p.pitch_scale = 1.0
	p.play()


func _sfx(id: String) -> AudioStreamWAV:
	if not _sfx_cache.has(id):
		_sfx_cache[id] = SoundSynth.render(id)
	return _sfx_cache[id]


# --- Music ---------------------------------------------------------------------------

## Starts the music (if needed) in [param mood]; a running piece cross-fades
## into the new mood at its next chord.
func set_music_mood(mood: String) -> void:
	if not MusicSynth.has_mood(mood):
		mood = MusicSynth.DEFAULT_MOOD
	_music_mood = mood
	_music_requested = true
	if _music:
		_music.set_mood(mood)
	_update_music_state()


func music_mood() -> String:
	return _music_mood


func is_music_playing() -> bool:
	return _music_player.playing


func stop_music() -> void:
	_music_player.stop()
	_music_playback = null


func _update_music_state() -> void:
	# Nothing to feed without an audio device (headless runs, the dummy driver).
	var wanted := SettingsManager.music_volume > 0.0 and DisplayServer.get_name() != "headless" \
			and AudioServer.get_driver_name() != "Dummy"
	if wanted and not _music_player.playing:
		_start_music()
	elif not wanted and _music_player.playing:
		stop_music()


func _start_music() -> void:
	var rate := MUSIC_RATE_MOBILE if OS.has_feature("mobile") else MUSIC_RATE_DESKTOP
	if _music == null or _music.mix_rate != rate:
		_music = MusicSynth.new(rate, int(Time.get_unix_time_from_system()))
	_music.set_mood(_music_mood)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = rate
	gen.buffer_length = MUSIC_BUFFER_SEC
	_music_player.stream = gen
	_music_player.play()
	_music_playback = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_feed_music()


func _feed_music() -> void:
	if _music_playback == null or not _music_player.playing:
		return
	var frames := _music_playback.get_frames_available()
	if frames > 0:
		_music_playback.push_buffer(_music.render(frames))


# --- Buttons -------------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button and not button.pressed.is_connected(_on_button_pressed):
		button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play("ui_click", 1.0, 0.04)


# --- Buses ---------------------------------------------------------------------------

static func set_bus_linear(bus: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


func _ensure_bus(bus: StringName) -> void:
	if AudioServer.get_bus_index(bus) != -1:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus)
	AudioServer.set_bus_send(idx, &"Master")


func _apply_volumes() -> void:
	set_bus_linear(MUSIC_BUS, SettingsManager.music_volume)
	set_bus_linear(SFX_BUS, SettingsManager.sfx_volume)


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == &"music_volume" or key == &"sfx_volume":
		_apply_volumes()
	# Silent music costs nothing: synthesis stops at zero volume.
	if key == &"music_volume" and _music_requested:
		_update_music_state()
