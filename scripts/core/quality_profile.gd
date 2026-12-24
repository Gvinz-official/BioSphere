class_name QualityProfile
extends RefCounted
## Rendering quality profiles (GDD §16.7): low, medium, high and automatic.
##
## Profiles change only the 3D world (resolution, antialiasing, glow, number
## of small details); the interface is always drawn at full resolution, so
## its readability never depends on the profile (GDD §22.4).

const AUTO: String = "auto"
const LOW: String = "low"
const MEDIUM: String = "medium"
const HIGH: String = "high"
## Values of the setting, in display order.
const CHOICES: PackedStringArray = [AUTO, LOW, MEDIUM, HIGH]
## Real profiles from cheapest to best.
const LEVELS: PackedStringArray = [LOW, MEDIUM, HIGH]

const PROFILES: Dictionary = {
	LOW: {"render_scale": 0.7, "msaa": Viewport.MSAA_DISABLED, "glow": false, "detail": 0.4, "mobile_fps": 30},
	MEDIUM: {"render_scale": 0.85, "msaa": Viewport.MSAA_2X, "glow": true, "detail": 0.7, "mobile_fps": 60},
	HIGH: {"render_scale": 1.0, "msaa": Viewport.MSAA_4X, "glow": true, "detail": 1.0, "mobile_fps": 60},
}


static func is_level(level: String) -> bool:
	return PROFILES.has(level)


static func params(level: String) -> Dictionary:
	return PROFILES.get(level, PROFILES[MEDIUM])


static func lower(level: String) -> String:
	return LEVELS[maxi(LEVELS.find(level) - 1, 0)]


## Where automatic quality starts before anything has been measured.
static func initial_level(adapter_type: RenderingDevice.DeviceType, mobile: bool) -> String:
	if adapter_type == RenderingDevice.DEVICE_TYPE_CPU:
		return LOW
	if mobile:
		return MEDIUM
	return MEDIUM if adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else HIGH


## Watches frame times and tells when the current profile is too heavy.
## It only ever asks to go down: a frame rate held by vsync says nothing
## about spare power, and trying higher profiles would cause stutter.
class Monitor:
	const WARMUP_SEC: float = 4.0
	const WINDOW_SEC: float = 4.0
	## Frames longer than this are loading or a system hitch, not rendering.
	const HITCH_SEC: float = 0.25
	const SLOW_FACTOR: float = 0.75
	## Slow windows in a row needed before quality drops.
	const SLOW_WINDOWS: int = 2

	var _warmup: float = WARMUP_SEC
	var _time: float = 0.0
	var _frames: int = 0
	var _slow: int = 0

	func restart() -> void:
		_warmup = WARMUP_SEC
		_time = 0.0
		_frames = 0
		_slow = 0

	## Feeds one frame; true when the profile should be lowered.
	func add_frame(delta: float, target_fps: float) -> bool:
		if delta <= 0.0 or delta > HITCH_SEC:
			return false
		if _warmup > 0.0:
			_warmup -= delta
			return false
		_time += delta
		_frames += 1
		if _time < WINDOW_SEC:
			return false
		var fps := _frames / _time
		_time = 0.0
		_frames = 0
		_slow = _slow + 1 if fps < target_fps * SLOW_FACTOR else 0
		if _slow < SLOW_WINDOWS:
			return false
		restart()
		return true
