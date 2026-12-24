class_name WorldInput
extends Control
## Turns pointer input over the world into world actions (GDD §14.1):
## drag rotates, wheel/pinch zooms, a short tap on the central body is a click.

signal tapped(screen_pos: Vector2)
signal rotated

const TAP_MAX_MOVE: float = 12.0
const TAP_MAX_SEC: float = 0.45

var world: WorldView

var _pressed: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _press_time: float = 0.0
var _dragging: bool = false
var _touches: Dictionary = {} ## index -> position
var _pinch_distance: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_pressed = true
					_dragging = false
					_press_pos = mb.position
					_press_time = Time.get_ticks_msec() / 1000.0
				elif _pressed:
					_pressed = false
					var quick := Time.get_ticks_msec() / 1000.0 - _press_time <= TAP_MAX_SEC
					if not _dragging and quick and _touches.size() < 2 and world.hit_test(mb.position):
						tapped.emit(mb.position)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					world.zoom_by(0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					world.zoom_by(1.1)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _pressed and _touches.size() < 2:
			if not _dragging and mm.position.distance_to(_press_pos) > TAP_MAX_MOVE:
				_dragging = true
			if _dragging:
				world.rotate_by(mm.relative)
				rotated.emit()
		accept_event()
	elif event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event
		world.zoom_by(1.0 / maxf(mg.factor, 0.01))
		accept_event()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		_pinch_distance = _current_pinch()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var d := _current_pinch()
			if _pinch_distance > 0.0 and d > 0.0:
				world.zoom_by(_pinch_distance / d)
			_pinch_distance = d
			_dragging = true


func _current_pinch() -> float:
	if _touches.size() < 2:
		return 0.0
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)
