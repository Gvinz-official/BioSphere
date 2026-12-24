class_name ScreenFx
extends RefCounted
## Short screen effects (GDD §13.1: "важные открытия получают короткую
## анимацию"): colour flashes, glowing particle bursts and a gentle pop-in for
## panels. Callers do not check settings: every effect respects "effects" and
## "reduce motion" itself, and flashes stay soft (no strobing).

const BURST_LIFETIME: float = 0.8

## A full-screen wash of [param color] that fades out.
static func flash(parent: Control, color: Color, strength: float = 0.3, sec: float = 0.9) -> void:
	if not SettingsManager.effects_enabled or parent == null:
		return
	var rect := ColorRect.new()
	rect.name = "ScreenFlash"
	rect.color = Color(color, clampf(strength, 0.0, 0.45))
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tw := rect.create_tween()
	tw.tween_property(rect, "color:a", 0.0, sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(rect.queue_free)


## A burst of glowing sparks at [param at] (in [param parent]'s coordinates).
static func burst(parent: Control, at: Vector2, color: Color, amount: int = 16, speed: float = 160.0) -> CPUParticles2D:
	if not SettingsManager.effects_enabled or parent == null:
		return null
	var p := CPUParticles2D.new()
	p.name = "Burst"
	p.texture = _dot_texture()
	p.material = _glow_material()
	p.amount = maxi(amount, 1)
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = BURST_LIFETIME
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.6
	p.damping_max = speed * 1.0
	p.gravity = Vector2(0, 60)
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.7
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.lightened(0.35), 1.0))
	ramp.set_color(1, Color(color, 0.0))
	p.color_ramp = ramp
	p.position = at
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Fades [param control] in with a slight zoom, or shows it at once with
## reduced motion.
static func pop_in(control: Control, sec: float = 0.2) -> void:
	if control == null or not SettingsManager.motion_enabled():
		return
	control.modulate.a = 0.0
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2.ONE * 0.97
	var tw := control.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(control, "modulate:a", 1.0, sec)
	tw.tween_property(control, "scale", Vector2.ONE, sec)


## Built per burst: tiny, and nothing static outlives the scene tree.
static func _dot_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.8))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


static func _glow_material() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m
