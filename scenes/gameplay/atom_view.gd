class_name AtomView
extends Control
## The starting atom (GDD §4.1): a nucleus with orbiting electrons.
## Placeholder 2D visual until the 3D scene arrives in Stage 1.
## Emits [signal tapped]; contains no game logic.

signal tapped

const ORBIT_COUNT: int = 3

var nucleus_color: Color = Color(0.62, 1.0, 0.69)
var orbit_color: Color = Color(0.37, 0.83, 1.0, 0.75)

var _time: float = 0.0
var _pulse: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(280, 280)


func _process(delta: float) -> void:
	if SettingsManager.effects_enabled:
		_time += delta
	_pulse = move_toward(_pulse, 0.0, delta * 3.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	# Touch arrives as emulated mouse input (input_devices/pointing/emulate_mouse_from_touch),
	# so handling mouse buttons alone avoids double taps on Android.
	if not event is InputEventMouseButton:
		return
	var mb: InputEventMouseButton = event
	if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _is_inside_atom(mb.position):
		_pulse = 1.0
		accept_event()
		tapped.emit()


func _radius() -> float:
	return minf(size.x, size.y) * 0.45


func _is_inside_atom(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= _radius()


func _draw() -> void:
	var center := size * 0.5
	var r := _radius()
	var scale_factor := 1.0 + _pulse * 0.08
	for i in ORBIT_COUNT:
		var angle := TAU * i / ORBIT_COUNT + _time * 0.15
		var points := PackedVector2Array()
		for s in 65:
			var t := TAU * s / 64.0
			var p := Vector2(cos(t) * r, sin(t) * r * 0.36).rotated(angle) * scale_factor
			points.append(center + p)
		draw_polyline(points, orbit_color, 2.0, true)
		var et := _time * (1.2 + i * 0.35) + i * 2.0
		var electron := Vector2(cos(et) * r, sin(et) * r * 0.36).rotated(angle) * scale_factor
		draw_circle(center + electron, 5.0, orbit_color.lightened(0.4))
	var glow := Color(nucleus_color, 0.18 + _pulse * 0.3)
	draw_circle(center, r * 0.22 * scale_factor, glow)
	draw_circle(center, r * 0.12 * scale_factor, nucleus_color)
