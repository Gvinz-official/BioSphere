class_name SafeArea
extends RefCounted
## Screen insets for notches, rounded corners and system bars on phones and
## tablets (GDD §14.2), in the viewport's own units. Zero on desktop, where
## the "safe area" is the desktop minus the taskbar and does not apply to a
## window.


## Insets as (left, top, right, bottom).
static func insets(viewport: Viewport) -> Vector4:
	if not OS.has_feature("mobile") or viewport == null:
		return Vector4.ZERO
	var screen := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var window := Vector2(DisplayServer.window_get_size())
	if screen.x <= 0.0 or window.x <= 0.0 or safe.size.x <= 0.0:
		return Vector4.ZERO
	var to_canvas := viewport.get_visible_rect().size.x / window.x
	return Vector4(
		maxf(safe.position.x, 0.0) * to_canvas,
		maxf(safe.position.y, 0.0) * to_canvas,
		maxf(screen.x - safe.end.x, 0.0) * to_canvas,
		maxf(screen.y - safe.end.y, 0.0) * to_canvas)


## Sets [param container]'s margins to [param base] plus the insets.
static func apply_margins(container: MarginContainer, base: float) -> void:
	var i := insets(container.get_viewport())
	container.add_theme_constant_override("margin_left", roundi(base + i.x))
	container.add_theme_constant_override("margin_top", roundi(base + i.y))
	container.add_theme_constant_override("margin_right", roundi(base + i.z))
	container.add_theme_constant_override("margin_bottom", roundi(base + i.w))
