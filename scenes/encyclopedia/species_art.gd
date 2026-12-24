class_name SpeciesArt
extends Control
## Encyclopedia illustration drawn by code (no image files). An entry's "art"
## record names a shape, two colors and optional features; a planetary form
## ([SpeciesVariants]) recolors it and adds its traits. The vocabulary is
## [constant Species.ART_SHAPES] and [constant Species.ART_FEATURES]: every
## shape has a method "_shape_<name>" here.
##
## Shapes are drawn in a unit space: x -1..1, y -0.7..0.7, y down, facing right.

const HALF := Vector2(1.0, 0.72)

var art: Dictionary = {}
var form: Dictionary = {} ## result of SpeciesVariants.form(), or empty
var silhouette: bool = false
var framed: bool = true

var _a: Color
var _b: Color
var _unit: float = 1.0
var _origin: Vector2
var _features: Array = []


func _init(p_art: Dictionary = {}, p_form: Dictionary = {}, p_silhouette: bool = false) -> void:
	art = p_art
	form = p_form
	silhouette = p_silhouette
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func show_art(p_art: Dictionary, p_form: Dictionary, p_silhouette: bool) -> void:
	art = p_art
	form = p_form
	silhouette = p_silhouette
	queue_redraw()


func _draw() -> void:
	var shape := str(art.get("shape", ""))
	if not Species.ART_SHAPES.has(shape):
		return
	var colors := SpeciesVariants.colors(art, form)
	_a = _readable(colors[0])
	_b = _readable(colors[1])
	_features = (art.get("features", []) as Array).duplicate()
	var traits: Array = form.get("traits", [])
	for t: String in ["spots", "stripes"]:
		if traits.has(t) and not _features.has(t):
			_features.append(t)
	if framed:
		var frame := StyleBoxFlat.new()
		frame.bg_color = _a.darkened(0.78) if not silhouette else Color(0.05, 0.07, 0.11)
		frame.set_corner_radius_all(12)
		draw_style_box(frame, Rect2(Vector2.ZERO, size))
	_origin = size * 0.5
	_unit = minf(size.x / HALF.x, size.y / HALF.y) * 0.5 * 0.86
	if framed and not silhouette:
		for i in 5:
			draw_circle(_origin, _unit * (0.95 - i * 0.14), Color(_a.lightened(0.2), 0.05), true, -1.0, true)
	if traits.has("glow") and not silhouette:
		for i in 6:
			draw_circle(_origin, _unit * (0.85 - i * 0.11), Color(_b.lightened(0.4), 0.09), true, -1.0, true)
	if traits.has("small"):
		_unit *= 0.74
	elif not traits.has("large"):
		_unit *= 0.9
	call("_shape_" + shape)
	if traits.has("glow"):
		for i in 7:
			var at := Vector2.from_angle(i * 2.4) * (0.35 + 0.07 * i) * Vector2(1.0, 0.7)
			_c(at, 0.025, _b.lightened(0.6))


# --- Drawing helpers (unit space) -------------------------------------------

func _has(feature: String) -> bool:
	return _features.has(feature)


## Black animals still have to stand out from the dark panel.
func _readable(c: Color) -> Color:
	return Color.from_hsv(c.h, c.s, maxf(c.v, 0.32))


func _col(c: Color) -> Color:
	return Color(0.24, 0.29, 0.38) if silhouette else c


func _at(v: Vector2) -> Vector2:
	return _origin + v * _unit


func _c(at: Vector2, r: float, color: Color) -> void:
	draw_circle(_at(at), r * _unit, _col(color), true, -1.0, true)


## Filled polygon with a smooth edge.
func _p(points: PackedVector2Array, color: Color) -> void:
	var out := PackedVector2Array()
	for v in points:
		out.append(_at(v))
	draw_colored_polygon(out, _col(color))
	out.append(out[0])
	draw_polyline(out, _col(color), 1.0, true)


func _e(at: Vector2, r: Vector2, color: Color, rot: float = 0.0) -> void:
	var points := PackedVector2Array()
	for i in 32:
		points.append(at + (Vector2.from_angle(TAU * i / 32.0) * r).rotated(rot))
	_p(points, color)


func _tri(x: Vector2, y: Vector2, z: Vector2, color: Color) -> void:
	_p(PackedVector2Array([x, y, z]), color)


## Smooth tapered stroke through [param points]; w0 and w1 are the radii at its ends.
func _s(points: Array[Vector2], w0: float, w1: float, color: Color) -> void:
	# One triangle strip per stroke: the encyclopedia shows dozens of pictures.
	var along := _path(points)
	var n := along.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var before := along[maxi(i - 1, 0)]
		var after := along[mini(i + 1, n - 1)]
		var side := Vector2(after.x - before.x, after.y - before.y).normalized().orthogonal() * lerpf(w0, w1, along[i].z)
		var at := Vector2(along[i].x, along[i].y)
		left.append(_at(at + side))
		right.append(_at(at - side))
	var strip := left.duplicate()
	strip.append_array(right)
	var indices := PackedInt32Array()
	for i in n - 1:
		indices.append_array([i, i + 1, n + i, i + 1, n + i + 1, n + i])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, strip, PackedColorArray([_col(color)]))
	draw_polyline(left, _col(color), 1.0, true)
	draw_polyline(right, _col(color), 1.0, true)
	_c(points[0], w0, color)
	_c(points[points.size() - 1], w1, color)


## Catmull-Rom samples: x, y and the position along the path (0..1).
func _path(points: Array[Vector2]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := points.size() - 1
	var steps := maxi(5, 16 / maxi(n, 1))
	for i in n:
		var p0 := points[maxi(i - 1, 0)]
		var p3 := points[mini(i + 2, n)]
		for k in steps + (1 if i == n - 1 else 0):
			var t := float(k) / steps
			var v := points[i].cubic_interpolate(points[i + 1], p0, p3, t)
			out.append(Vector3(v.x, v.y, (i + t) / n))
	return out


func _eye(at: Vector2, r: float = 0.028) -> void:
	if silhouette:
		return
	_c(at, r, Color(0.06, 0.06, 0.09))
	_c(at + Vector2(r * 0.3, -r * 0.35), r * 0.35, Color.WHITE)


## Spots and stripes inside a body ellipse.
func _marks(at: Vector2, r: Vector2, rot: float = 0.0) -> void:
	if silhouette:
		return
	if _has("stripes"):
		for i in 5:
			var x := -0.66 + i * 0.33
			var h := sqrt(1.0 - x * x) * 0.86
			_s([at + (Vector2(x, -h) * r).rotated(rot), at + (Vector2(x + 0.08, 0.0) * r).rotated(rot),
				at + (Vector2(x, h * 0.55) * r).rotated(rot)], minf(r.x, r.y) * 0.13, minf(r.x, r.y) * 0.04, _b)
	if _has("spots"):
		for i in 9:
			var v := Vector2.from_angle(i * 2.399) * sqrt((i + 0.5) / 9.0) * 0.76
			_c(at + (v * r).rotated(rot), minf(r.x, r.y) * (0.13 + 0.04 * (i % 3)), _b)


func _back_spines(from: Vector2, to: Vector2, bulge: float, count: int, height: float, color: Color) -> void:
	for i in count:
		var t := (i + 0.5) / count
		var base := from.lerp(to, t) + Vector2(0, -sin(t * PI) * bulge)
		var w := absf(to.x - from.x) / count * 0.6
		_tri(base + Vector2(-w, 0.03), base + Vector2(w, 0.03), base + Vector2(-w * 0.4, -height), color)


func _legs(xs: Array[float], top: float, bottom: float, w: float, color: Color) -> void:
	for x in xs:
		_s([Vector2(x, top), Vector2(x + 0.01, bottom)], w, w * 0.72, color)


# --- Animals ------------------------------------------------------------------

func _shape_quadruped() -> void:
	var heavy := _has("heavy")
	var small := _has("small")
	var dark := _a.darkened(0.22)
	var body := Vector2(-0.08, 0.06)
	var r := Vector2(0.45, 0.27) if heavy else Vector2(0.38, 0.2)
	var foot := 0.4 if small else 0.58
	var w := 0.075 if heavy else (0.04 if small else 0.045)
	var head := Vector2(0.48, -0.2)
	if _has("long_neck"):
		body = Vector2(-0.12, 0.12)
		r = Vector2(0.32, 0.18)
		head = Vector2(0.46, -0.58)
	elif small:
		head = Vector2(0.42, -0.08)
	if _has("bushy"):
		_s([body + Vector2(-r.x * 0.8, 0), body + Vector2(-r.x - 0.2, -0.12), body + Vector2(-r.x - 0.26, -0.34)], 0.06, 0.12, dark)
		_c(body + Vector2(-r.x - 0.26, -0.38), 0.08, _b)
	else:
		_s([body + Vector2(-r.x * 0.9, -0.05), body + Vector2(-r.x - 0.12, 0.05), body + Vector2(-r.x - 0.13, 0.24)], 0.022, 0.014, dark)
	_legs([body.x - r.x * 0.5, body.x + r.x * 0.78], body.y, foot - 0.02, w, dark)
	if _has("spines"):
		for i in 13:
			var ang := PI + PI * (i + 0.5) / 13.0
			var dir := Vector2(cos(ang), sin(ang))
			var side := dir.orthogonal() * 0.045
			var base := body + dir * r * 0.9
			_tri(base + side, base - side, base + dir * 0.17 + Vector2(-0.05, 0), _b if i % 2 == 0 else dark)
	if _has("hump"):
		_e(body + Vector2(-0.04, -r.y * 0.95), Vector2(0.17, 0.17), _a)
	_s([body + Vector2(r.x * 0.62, -0.04), head], r.y * 0.62, 0.085, _a)
	_e(body, r, _a)
	if _has("woolly"):
		for i in 14:
			_c(body + Vector2.from_angle(TAU * i / 14.0) * r, 0.085, _a.lightened(0.06 if i % 2 == 0 else 0.0))
	_marks(body, r)
	_legs([body.x - r.x * 0.72, body.x + r.x * 0.55], body.y + 0.05, foot, w, _a)
	var skull := Vector2(0.15, 0.13) if heavy else Vector2(0.12, 0.1)
	if _has("mane"):
		for i in 11:
			_c(head + Vector2(-0.05, 0.03) + Vector2.from_angle(TAU * i / 11.0) * 0.15, 0.075, _b)
	if _has("antlers"):
		for s: float in [-0.05, 0.05]:
			var root := head + Vector2(s, -0.07)
			_s([root, root + Vector2(s - 0.06, -0.17), root + Vector2(s * 2.0, -0.32)], 0.018, 0.01, _b)
			_s([root + Vector2(s - 0.06, -0.17), root + Vector2(s - 0.17, -0.24)], 0.014, 0.008, _b)
			_s([root + Vector2(s - 0.04, -0.2), root + Vector2(s + 0.1, -0.27)], 0.014, 0.008, _b)
	if _has("horns"):
		var up := 0.3 if not heavy else 0.17
		_s([head + Vector2(-0.02, -0.07), head + Vector2(-0.05, -up), head + Vector2(-0.19, -up - 0.02)], 0.032, 0.008, _b)
		if heavy:
			_s([head + Vector2(0.16, -0.02), head + Vector2(0.23, -0.1), head + Vector2(0.23, -0.2)], 0.035, 0.008, _b)
	if _has("long_ears"):
		_e(head + Vector2(-0.08, -0.22), Vector2(0.04, 0.17), dark, -0.25)
		_e(head + Vector2(0.0, -0.23), Vector2(0.045, 0.17), _a, 0.05)
		_e(head + Vector2(0.0, -0.22), Vector2(0.022, 0.12), _b, 0.05)
	elif _has("trunk"):
		_e(head + Vector2(-0.12, 0.02), Vector2(0.13, 0.17), dark)
	elif _has("ears") and heavy:
		_c(head + Vector2(-0.09, -0.12), 0.05, dark)
		_c(head + Vector2(0.05, -0.13), 0.05, _a)
	else:
		var tall := 0.15 if _has("ears") else 0.08
		_tri(head + Vector2(-0.11, -0.04), head + Vector2(-0.02, -0.08), head + Vector2(-0.09, -0.08 - tall), dark)
		_tri(head + Vector2(-0.03, -0.07), head + Vector2(0.06, -0.06), head + Vector2(0.01, -0.09 - tall), _a)
	_e(head, skull, _a)
	if _has("trunk"):
		_s([head + Vector2(0.09, 0.0), head + Vector2(0.2, 0.2), head + Vector2(0.17, 0.46), head + Vector2(0.27, 0.52)], 0.065, 0.028, _a)
	else:
		_e(head + Vector2(0.12, 0.04), Vector2(0.09, 0.06), _a.lerp(_b, 0.45))
		_c(head + Vector2(0.2, 0.02), 0.022, Color(0.1, 0.08, 0.08))
	if _has("tusks"):
		_s([head + Vector2(0.07, 0.1), head + Vector2(0.17, 0.26), head + Vector2(0.33, 0.22)], 0.028, 0.01, _b)
	_eye(head + Vector2(0.045, -0.025))


func _shape_ape() -> void:
	var dark := _a.darkened(0.2)
	_s([Vector2(-0.18, -0.12), Vector2(-0.42, 0.15), Vector2(-0.36, 0.5)], 0.075, 0.055, dark)
	_legs([-0.17, 0.17], 0.25, 0.52, 0.09, dark)
	_e(Vector2(0, 0.1), Vector2(0.27, 0.33), _a)
	_e(Vector2(0.02, 0.16), Vector2(0.16, 0.22), _a.lerp(_b, 0.5))
	_marks(Vector2(0, 0.1), Vector2(0.27, 0.33))
	_s([Vector2(0.18, -0.12), Vector2(0.42, 0.15), Vector2(0.38, 0.5)], 0.075, 0.055, _a)
	for s: float in [-1.0, 1.0]:
		_c(Vector2(s * 0.2, -0.36), 0.06, _b)
	_e(Vector2(0, -0.37), Vector2(0.2, 0.2), _a)
	_e(Vector2(0, -0.33), Vector2(0.14, 0.14), _b)
	_eye(Vector2(-0.055, -0.38))
	_eye(Vector2(0.055, -0.38))
	_s([Vector2(-0.05, -0.27), Vector2(0.0, -0.255), Vector2(0.05, -0.27)], 0.01, 0.01, dark)


## Upright on two legs: a raptor, a kangaroo.
func _shape_biped() -> void:
	var dark := _a.darkened(0.2)
	_s([Vector2(-0.1, 0.1), Vector2(-0.5, 0.12), Vector2(-0.88, -0.08)], 0.14, 0.02, _a)
	_s([Vector2(0.02, 0.15), Vector2(0.14, 0.34), Vector2(0.02, 0.56), Vector2(0.14, 0.58)], 0.09, 0.03, dark)
	_e(Vector2(0.02, 0.03), Vector2(0.3, 0.2), _a, -0.5)
	_e(Vector2(0.08, 0.1), Vector2(0.2, 0.1), _a.lerp(_b, 0.45), -0.5)
	_marks(Vector2(0.02, 0.03), Vector2(0.28, 0.18), -0.5)
	_s([Vector2(-0.1, 0.18), Vector2(0.04, 0.36), Vector2(-0.1, 0.56), Vector2(0.04, 0.6)], 0.1, 0.035, _a)
	_s([Vector2(0.18, -0.12), Vector2(0.3, -0.28), Vector2(0.42, -0.42)], 0.12, 0.08, _a)
	_s([Vector2(0.22, 0.0), Vector2(0.36, 0.08), Vector2(0.42, 0.0)], 0.035, 0.018, dark)
	_e(Vector2(0.5, -0.44), Vector2(0.19, 0.1), _a, 0.08)
	_e(Vector2(0.55, -0.4), Vector2(0.13, 0.04), _b, 0.08)
	_eye(Vector2(0.45, -0.48))


## Long neck and tail; "plates" adds a row along the back.
func _shape_dino() -> void:
	var plates := _has("plates")
	var head := Vector2(0.72, 0.06) if plates else Vector2(0.72, -0.5)
	_s([Vector2(-0.2, 0.08), Vector2(-0.6, 0.18), Vector2(-0.94, 0.1)], 0.18, 0.015, _a)
	_legs([-0.2, 0.26], 0.15, 0.54, 0.08, _a.darkened(0.2))
	if plates:
		_back_spines(Vector2(-0.52, 0.08), Vector2(0.45, 0.02), 0.2, 8, 0.26, _b)
	_s([Vector2(0.2, 0.0), Vector2(0.45, head.y * 0.45), head], 0.18, 0.06, _a)
	_e(Vector2(0, 0.06), Vector2(0.4, 0.24), _a)
	_e(Vector2(0, 0.18), Vector2(0.28, 0.1), _a.lerp(_b, 0.4))
	_marks(Vector2(0, 0.06), Vector2(0.4, 0.24))
	_legs([-0.3, 0.17], 0.18, 0.57, 0.085, _a)
	_e(head + Vector2(0.05, 0), Vector2(0.12, 0.075), _a)
	_eye(head + Vector2(0.05, -0.02))


func _shape_bird() -> void:
	var dark := _a.darkened(0.25)
	_tri(Vector2(-0.28, 0.0), Vector2(-0.82, 0.08), Vector2(-0.72, 0.28), dark)
	_legs([-0.02, 0.1], 0.25, 0.55, 0.018, Color(0.8, 0.55, 0.2))
	_e(Vector2(0, 0.06), Vector2(0.38, 0.25), _a, -0.25)
	_e(Vector2(0.09, 0.15), Vector2(0.23, 0.14), _a.lerp(_b, 0.7), -0.35)
	_marks(Vector2(0, 0.06), Vector2(0.36, 0.23), -0.25)
	if _has("crest"):
		for i in 3:
			_e(Vector2(0.24 - i * 0.07, -0.46 + i * 0.03), Vector2(0.035, 0.13), _b, -0.25 - i * 0.35)
	if _has("ears"):
		for s: float in [0.0, 0.16]:
			_tri(Vector2(0.22 + s, -0.32), Vector2(0.32 + s, -0.32), Vector2(0.24 + s, -0.5), _a)
	_c(Vector2(0.32, -0.24), 0.17, _a)
	_tri(Vector2(0.46, -0.3), Vector2(0.46, -0.16), Vector2(0.7, -0.2), Color(0.93, 0.66, 0.22))
	_p(PackedVector2Array([Vector2(0.14, -0.08), Vector2(0.05, 0.12), Vector2(-0.2, 0.22), Vector2(-0.52, 0.22), Vector2(-0.3, 0.02), Vector2(-0.12, -0.12)]), dark)
	_s([Vector2(-0.02, 0.05), Vector2(-0.2, 0.14), Vector2(-0.38, 0.18)], 0.02, 0.01, _b)
	_eye(Vector2(0.37, -0.28), 0.035)


## Crane, ostrich, flamingo.
func _shape_tall_bird() -> void:
	_legs([-0.12, 0.04], 0.1, 0.62, 0.018, _b.darkened(0.15))
	_tri(Vector2(-0.3, -0.05), Vector2(-0.68, 0.12), Vector2(-0.3, 0.18), _a.darkened(0.25))
	_s([Vector2(0.15, 0.0), Vector2(0.38, -0.12), Vector2(0.24, -0.36), Vector2(0.36, -0.56)], 0.08, 0.04, _a)
	_e(Vector2(-0.06, 0.05), Vector2(0.34, 0.18), _a, -0.12)
	_marks(Vector2(-0.06, 0.05), Vector2(0.32, 0.17), -0.12)
	_e(Vector2(-0.14, 0.04), Vector2(0.24, 0.1), _a.darkened(0.16), 0.12)
	_tri(Vector2(0.44, -0.61), Vector2(0.44, -0.53), Vector2(0.68, -0.52), _b)
	_c(Vector2(0.38, -0.57), 0.075, _a)
	_eye(Vector2(0.4, -0.59))


func _shape_bat() -> void:
	for s: float in [-1.0, 1.0]:
		_p(PackedVector2Array([Vector2(s * 0.06, -0.08), Vector2(s * 0.4, -0.42), Vector2(s * 0.94, -0.18), Vector2(s * 0.72, 0.08),
			Vector2(s * 0.52, 0.02), Vector2(s * 0.36, 0.22), Vector2(s * 0.2, 0.1), Vector2(s * 0.06, 0.22)]), _a.darkened(0.12))
		_s([Vector2(s * 0.06, -0.06), Vector2(s * 0.4, -0.4), Vector2(s * 0.92, -0.18)], 0.025, 0.012, _b)
		_tri(Vector2(s * 0.02, -0.28), Vector2(s * 0.14, -0.24), Vector2(s * 0.13, -0.46), _b)
	_e(Vector2(0, 0.06), Vector2(0.13, 0.25), _a)
	_marks(Vector2(0, 0.08), Vector2(0.12, 0.2))
	_c(Vector2(0, -0.2), 0.13, _a.lightened(0.08))
	_eye(Vector2(-0.05, -0.22))
	_eye(Vector2(0.05, -0.22))


func _shape_fish() -> void:
	var shark := _has("shark")
	var r := Vector2(0.56, 0.2) if shark else Vector2(0.46, 0.27)
	_p(PackedVector2Array([Vector2(-0.38, 0.0), Vector2(-0.86, -0.32), Vector2(-0.7, 0.0), Vector2(-0.86, 0.26)]), _a.darkened(0.15))
	if shark:
		_tri(Vector2(-0.12, -0.14), Vector2(0.16, -0.16), Vector2(-0.12, -0.46), _a.darkened(0.1))
		_tri(Vector2(0.08, 0.1), Vector2(0.3, 0.1), Vector2(0.0, 0.42), _a.darkened(0.15))
	else:
		_e(Vector2(-0.02, -0.24), Vector2(0.26, 0.13), _b, 0.15)
		_e(Vector2(0.0, 0.26), Vector2(0.14, 0.09), _b, -0.3)
	if _has("spines"):
		_back_spines(Vector2(-0.32, -0.16), Vector2(0.3, -0.16), 0.08, 7, 0.17, _b)
	_e(Vector2(0.04, 0), r, _a)
	_e(Vector2(0.06, r.y * 0.52), Vector2(r.x * 0.72, r.y * 0.38), _a.lerp(_b, 0.65))
	_marks(Vector2(0.0, 0), r * 0.96)
	_e(Vector2(0.1, 0.07), Vector2(0.12, 0.055), _a.darkened(0.22), 0.45)
	_s([Vector2(0.4, 0.08), Vector2(0.46, 0.09), Vector2(0.53, 0.05)], 0.01, 0.008, _a.darkened(0.5))
	if _has("lantern"):
		_s([Vector2(0.24, -0.22), Vector2(0.44, -0.5), Vector2(0.68, -0.32)], 0.018, 0.012, _a)
		for i in 4:
			_c(Vector2(0.69, -0.29), 0.13 - i * 0.025, Color(_b.lightened(0.3), 0.3 + i * 0.2))
	_eye(Vector2(0.36, -0.06), 0.045)


func _shape_whale() -> void:
	_s([Vector2(-0.3, 0.08), Vector2(-0.62, 0.0), Vector2(-0.8, -0.18)], 0.16, 0.05, _a)
	_e(Vector2(-0.72, -0.28), Vector2(0.15, 0.055), _a, 0.5)
	_e(Vector2(-0.92, -0.26), Vector2(0.13, 0.055), _a, -0.6)
	_e(Vector2(0.1, 0.06), Vector2(0.56, 0.27), _a)
	_e(Vector2(0.2, 0.2), Vector2(0.42, 0.13), _b)
	_marks(Vector2(0.05, 0.0), Vector2(0.5, 0.2))
	_e(Vector2(0.06, 0.31), Vector2(0.2, 0.07), _a.darkened(0.2), 0.5)
	if _has("horn"):
		_s([Vector2(0.62, 0.0), Vector2(0.96, -0.2)], 0.028, 0.006, _b.lightened(0.2))
	if _has("tusks"):
		for x: float in [0.5, 0.58]:
			_s([Vector2(x, 0.12), Vector2(x + 0.01, 0.42)], 0.026, 0.01, Color(0.96, 0.94, 0.86))
	_eye(Vector2(0.46, 0.02))


func _shape_ray() -> void:
	_s([Vector2(0, 0.2), Vector2(0.06, 0.45), Vector2(-0.04, 0.68)], 0.03, 0.008, _a.darkened(0.2))
	_p(PackedVector2Array([Vector2(0, -0.32), Vector2(0.3, -0.24), Vector2(0.92, 0.04), Vector2(0.36, 0.12), Vector2(0, 0.32),
		Vector2(-0.36, 0.12), Vector2(-0.92, 0.04), Vector2(-0.3, -0.24)]), _a)
	_e(Vector2(0, 0), Vector2(0.17, 0.24), _a.lerp(_b, 0.35))
	_marks(Vector2(0, 0.0), Vector2(0.45, 0.17))
	for s: float in [-1.0, 1.0]:
		_s([Vector2(s * 0.12, -0.27), Vector2(s * 0.14, -0.44)], 0.04, 0.02, _a)
		_eye(Vector2(s * 0.18, -0.23))


func _shape_seahorse() -> void:
	if _has("spines"):
		for v: Vector2 in [Vector2(-0.14, -0.46), Vector2(-0.24, -0.14), Vector2(-0.22, 0.12), Vector2(0.3, 0.1), Vector2(-0.06, 0.42)]:
			_e(v, Vector2(0.15, 0.055), _b, -0.5 + v.y)
	_e(Vector2(-0.2, 0.02), Vector2(0.1, 0.14), _b)
	_s([Vector2(0.02, -0.4), Vector2(-0.06, -0.18), Vector2(0.08, 0.08), Vector2(-0.02, 0.36), Vector2(0.14, 0.56), Vector2(0.24, 0.42), Vector2(0.14, 0.38)], 0.12, 0.025, _a)
	_e(Vector2(0.06, 0.02), Vector2(0.15, 0.2), _a)
	_marks(Vector2(0.05, 0.0), Vector2(0.14, 0.22))
	for i in 4:
		_s([Vector2(-0.02, -0.08 + i * 0.08), Vector2(0.18, -0.06 + i * 0.08)], 0.01, 0.01, _b)
	_s([Vector2(0.06, -0.42), Vector2(0.34, -0.34)], 0.06, 0.04, _a)
	_c(Vector2(0.03, -0.44), 0.13, _a)
	_back_spines(Vector2(-0.1, -0.52), Vector2(0.12, -0.54), 0.03, 3, 0.1, _b)
	_eye(Vector2(0.08, -0.46))


func _shape_frog() -> void:
	var dark := _a.darkened(0.18)
	_s([Vector2(-0.24, 0.14), Vector2(-0.52, 0.1), Vector2(-0.38, 0.38), Vector2(-0.6, 0.46)], 0.12, 0.05, dark)
	_s([Vector2(0.24, 0.14), Vector2(0.52, 0.1), Vector2(0.38, 0.38), Vector2(0.6, 0.46)], 0.12, 0.05, dark)
	_e(Vector2(0, 0.08), Vector2(0.38, 0.3), _a)
	_e(Vector2(0, 0.2), Vector2(0.25, 0.16), _a.lerp(_b, 0.5))
	_marks(Vector2(0, 0.0), Vector2(0.34, 0.2))
	for s: float in [-1.0, 1.0]:
		_s([Vector2(s * 0.2, 0.26), Vector2(s * 0.24, 0.46)], 0.05, 0.04, _a)
		_c(Vector2(s * 0.19, -0.2), 0.12, _a)
		_c(Vector2(s * 0.19, -0.21), 0.075, Color(0.98, 0.9, 0.55))
		_eye(Vector2(s * 0.19, -0.21), 0.045)
	_s([Vector2(-0.18, 0.02), Vector2(0, 0.07), Vector2(0.18, 0.02)], 0.012, 0.012, _a.darkened(0.5))


func _shape_lizard() -> void:
	var dark := _a.darkened(0.2)
	_s([Vector2(-0.2, 0.12), Vector2(-0.55, 0.24), Vector2(-0.92, 0.04)], 0.13, 0.015, _a)
	_s([Vector2(-0.18, 0.16), Vector2(-0.3, 0.34), Vector2(-0.18, 0.44)], 0.05, 0.03, dark)
	_s([Vector2(0.24, 0.14), Vector2(0.38, 0.32), Vector2(0.28, 0.44)], 0.05, 0.03, dark)
	if _has("spines"):
		_back_spines(Vector2(-0.45, 0.12), Vector2(0.42, 0.02), 0.12, 10, 0.14, _b)
	_e(Vector2(0.05, 0.1), Vector2(0.38, 0.16), _a)
	_e(Vector2(0.05, 0.18), Vector2(0.3, 0.07), _a.lerp(_b, 0.5))
	_marks(Vector2(0.05, 0.1), Vector2(0.36, 0.15))
	_s([Vector2(-0.12, 0.2), Vector2(-0.02, 0.36), Vector2(-0.12, 0.48)], 0.05, 0.03, _a)
	_e(Vector2(0.54, 0.0), Vector2(0.2, 0.11), _a, -0.05)
	_eye(Vector2(0.56, -0.05))


func _shape_snake() -> void:
	var body: Array[Vector2] = [Vector2(-0.9, 0.3), Vector2(-0.6, 0.1), Vector2(-0.3, 0.34), Vector2(0.0, 0.08), Vector2(0.3, 0.26), Vector2(0.46, -0.08), Vector2(0.56, -0.3)]
	_s(body, 0.03, 0.1, _a)
	if not silhouette:
		var along := _path(body)
		for i in range(3, along.size() - 4, 3 if _has("stripes") or _has("spots") else 6):
			_c(Vector2(along[i].x, along[i].y), 0.022 + along[i].z * 0.035, _b)
	_e(Vector2(0.62, -0.34), Vector2(0.17, 0.105), _a)
	_s([Vector2(0.78, -0.32), Vector2(0.92, -0.28)], 0.01, 0.006, Color(0.85, 0.2, 0.25))
	_eye(Vector2(0.65, -0.38))


func _shape_turtle() -> void:
	for x: float in [-0.34, 0.3]:
		_e(Vector2(x, 0.34), Vector2(0.17, 0.08), _a.darkened(0.15), 0.4 if x > 0.0 else -0.4)
	_s([Vector2(0.38, 0.1), Vector2(0.66, 0.0)], 0.09, 0.09, _a)
	_c(Vector2(0.68, 0.0), 0.12, _a)
	_tri(Vector2(-0.48, 0.16), Vector2(-0.48, 0.28), Vector2(-0.7, 0.28), _a)
	var shell := PackedVector2Array()
	for i in 25:
		shell.append(Vector2(0, 0.24) + Vector2.from_angle(PI + PI * i / 24.0) * Vector2(0.52, 0.54))
	_p(shell, _b)
	_e(Vector2(0, 0.24), Vector2(0.54, 0.07), _b.darkened(0.2))
	for v: Vector2 in [Vector2(0, -0.1), Vector2(-0.24, 0.0), Vector2(0.24, 0.0), Vector2(0, 0.12)]:
		_e(v, Vector2(0.11, 0.085), _b.lightened(0.16))
	_marks(Vector2(0, 0.04), Vector2(0.36, 0.16))
	_eye(Vector2(0.72, -0.03))


func _shape_octopus() -> void:
	for i in 6:
		var x := -0.35 + i * 0.14
		var sway := 0.1 if i % 2 == 0 else -0.08
		_s([Vector2(x * 0.7, 0.08), Vector2(x * 1.5, 0.3), Vector2(x * 1.7 + sway, 0.46), Vector2(x * 2.2, 0.56)], 0.07, 0.015, _a.darkened(0.12 * (i % 2)))
	_e(Vector2(0, -0.2), Vector2(0.28, 0.35), _a)
	_marks(Vector2(0, -0.28), Vector2(0.25, 0.24))
	for s: float in [-1.0, 1.0]:
		_c(Vector2(s * 0.13, 0.0), 0.07, _b)
		_eye(Vector2(s * 0.13, 0.0), 0.04)


func _shape_jelly() -> void:
	for i in 7:
		var x := -0.3 + i * 0.1
		var sway := 0.06 if i % 2 == 0 else -0.06
		_s([Vector2(x, 0.0), Vector2(x + sway, 0.2), Vector2(x - sway, 0.4), Vector2(x + sway, 0.62)], 0.022, 0.006, _b)
	var bell := PackedVector2Array()
	for i in 25:
		bell.append(Vector2(0, 0.02) + Vector2.from_angle(PI + PI * i / 24.0) * Vector2(0.42, 0.52))
	_p(bell, _a)
	_marks(Vector2(0, -0.2), Vector2(0.32, 0.2))
	_e(Vector2(0, 0.02), Vector2(0.42, 0.07), _a.darkened(0.15))
	_e(Vector2(-0.12, -0.28), Vector2(0.1, 0.06), _a.lightened(0.4), -0.6)


func _shape_starfish() -> void:
	for i in 5:
		var dir := Vector2.from_angle(-PI / 2 + TAU * i / 5.0)
		_s([Vector2.ZERO, dir * 0.3, dir * 0.6], 0.2, 0.05, _a)
	for i in 5:
		var dir := Vector2.from_angle(-PI / 2 + TAU * i / 5.0)
		for k in 4:
			_c(dir * (0.12 + k * 0.13), 0.035 - k * 0.005, _b)
	_c(Vector2.ZERO, 0.05, _b)


func _shape_crab() -> void:
	var dark := _a.darkened(0.2)
	for s: float in [-1.0, 1.0]:
		for i in 3:
			_s([Vector2(s * 0.28, 0.12 + i * 0.05), Vector2(s * (0.58 - i * 0.06), 0.1 + i * 0.12), Vector2(s * (0.66 - i * 0.1), 0.34 + i * 0.1)], 0.035, 0.012, dark)
		_s([Vector2(s * 0.3, 0.0), Vector2(s * 0.58, -0.08), Vector2(s * 0.6, -0.3)], 0.05, 0.05, _a)
		_e(Vector2(s * 0.54, -0.42), Vector2(0.07, 0.17), _a, -s * 0.35)
		_e(Vector2(s * 0.7, -0.4), Vector2(0.045, 0.13), _b, s * 0.35)
		_s([Vector2(s * 0.1, -0.08), Vector2(s * 0.12, -0.26)], 0.018, 0.018, _a)
		_eye(Vector2(s * 0.12, -0.28), 0.04)
	_e(Vector2(0, 0.08), Vector2(0.4, 0.24), _a)
	_e(Vector2(0, 0.0), Vector2(0.27, 0.09), _a.lightened(0.18))
	_marks(Vector2(0, 0.08), Vector2(0.36, 0.2))


func _shape_spider() -> void:
	for s: float in [-1.0, 1.0]:
		for i in 4:
			var y := -0.3 + i * 0.2
			_s([Vector2(s * 0.08, -0.04), Vector2(s * (0.42 + 0.05 * (i % 2)), y - 0.14), Vector2(s * (0.7 - absf(i - 1.5) * 0.06), y + 0.16)], 0.025, 0.01, _a.darkened(0.15))
	_e(Vector2(0, 0.2), Vector2(0.21, 0.26), _a)
	_marks(Vector2(0, 0.2), Vector2(0.18, 0.23))
	_e(Vector2(0, 0.17), Vector2(0.055, 0.12), _b)
	_e(Vector2(0, -0.12), Vector2(0.15, 0.14), _a.lightened(0.08))
	for x: float in [-0.08, -0.028, 0.028, 0.08]:
		_eye(Vector2(x, -0.18), 0.02)


func _shape_bug() -> void:
	var dark := _a.darkened(0.3)
	for i in 3:
		var x := -0.22 + i * 0.2
		_s([Vector2(x, 0.08), Vector2(x - 0.03, 0.3), Vector2(x - 0.13 + i * 0.13, 0.48)], 0.028, 0.012, dark)
	if _has("horns"):
		_s([Vector2(0.52, -0.02), Vector2(0.76, -0.2), Vector2(0.88, -0.02)], 0.035, 0.012, dark)
		_s([Vector2(0.52, 0.04), Vector2(0.74, 0.14), Vector2(0.88, 0.04)], 0.035, 0.012, dark)
	if _has("antennae") or not _has("horns"):
		_s([Vector2(0.5, -0.08), Vector2(0.62, -0.32), Vector2(0.8, -0.4)], 0.014, 0.008, dark)
		_s([Vector2(0.45, -0.1), Vector2(0.5, -0.36), Vector2(0.64, -0.5)], 0.014, 0.008, dark)
	_e(Vector2(-0.24, 0.04), Vector2(0.36, 0.21), _a)
	_marks(Vector2(-0.24, 0.04), Vector2(0.34, 0.2))
	_e(Vector2(0.18, 0.02), Vector2(0.16, 0.15), _a.darkened(0.12))
	_c(Vector2(0.42, 0.0), 0.14, _a.darkened(0.2))
	if _has("wings"):
		_e(Vector2(-0.18, -0.28), Vector2(0.34, 0.12), Color(0.85, 0.95, 1.0, 0.75), 0.45)
		_e(Vector2(0.02, -0.32), Vector2(0.32, 0.11), Color(0.92, 0.98, 1.0, 0.75), 0.85)
	elif not _has("stripes"):
		_s([Vector2(-0.56, 0.0), Vector2(-0.24, -0.08), Vector2(0.06, 0.0)], 0.01, 0.01, _b)
	_eye(Vector2(0.47, -0.03), 0.04)


## Butterflies and moths; "narrow" gives the long wings of a dragonfly.
func _shape_butterfly() -> void:
	var narrow := _has("narrow")
	for s: float in [-1.0, 1.0]:
		if narrow:
			_e(Vector2(s * 0.46, -0.2), Vector2(0.44, 0.075), Color(_a.lightened(0.5), 0.75), -s * 0.18)
			_e(Vector2(s * 0.42, 0.0), Vector2(0.4, 0.075), Color(_a.lightened(0.4), 0.75), s * 0.14)
			_c(Vector2(s * 0.8, -0.27), 0.025, _b)
		else:
			_e(Vector2(s * 0.33, 0.24), Vector2(0.28, 0.2), _a.darkened(0.12), s * 0.6)
			_e(Vector2(s * 0.42, -0.2), Vector2(0.42, 0.25), _a, -s * 0.55)
			_e(Vector2(s * 0.56, -0.28), Vector2(0.15, 0.1), _b, -s * 0.55)
			_marks(Vector2(s * 0.36, -0.12), Vector2(0.24, 0.16), -s * 0.55)
			_c(Vector2(s * 0.36, 0.26), 0.07, _b)
		_s([Vector2(s * 0.02, -0.3), Vector2(s * 0.1, -0.48), Vector2(s * 0.2, -0.56)], 0.012, 0.012, _b.darkened(0.2))
	if narrow:
		_s([Vector2(0, -0.1), Vector2(0, 0.6)], 0.05, 0.03, _a)
		_marks(Vector2(0, 0.25), Vector2(0.04, 0.3))
	_e(Vector2(0, -0.06), Vector2(0.06, 0.26), _a.darkened(0.45) if not narrow else _a)
	_c(Vector2(0, -0.3), 0.08, _a.darkened(0.45) if not narrow else _b)


func _shape_worm() -> void:
	var legs := _has("legs")
	var body: Array[Vector2] = [Vector2(-0.82, 0.18), Vector2(-0.45, -0.06), Vector2(-0.05, 0.16), Vector2(0.35, -0.04), Vector2(0.7, -0.14)]
	var along := _path(body)
	if legs:
		for i in range(1, along.size() - 1, 2):
			var at := Vector2(along[i].x, along[i].y)
			_s([at, at + Vector2(-0.03, 0.28)], 0.025, 0.012, _b)
	_s(body, 0.1, 0.14, _a)
	if not silhouette:
		for i in range(2, along.size() - 2, 2):
			_c(Vector2(along[i].x, along[i].y - 0.02), 0.05, _a.lerp(_b, 0.45))
	_eye(Vector2(0.76, -0.17))


func _shape_shell() -> void:
	if _has("foot"):
		_s([Vector2(-0.6, 0.42), Vector2(0.1, 0.4), Vector2(0.55, 0.32), Vector2(0.7, 0.06)], 0.05, 0.08, _b)
		_s([Vector2(0.7, 0.04), Vector2(0.78, -0.16)], 0.018, 0.018, _b)
		_eye(Vector2(0.78, -0.17), 0.03)
	_c(Vector2(-0.05, 0.0), 0.46, _a)
	_marks(Vector2(-0.05, 0.0), Vector2(0.42, 0.42))
	var spiral: Array[Vector2] = []
	for i in 15:
		spiral.append(Vector2(-0.05, 0.0) + Vector2.from_angle(i * 0.9 + 0.6) * (0.44 - i * 0.03))
	_s(spiral, 0.035, 0.015, _a.lerp(_b, 0.75) if not silhouette else _a)


func _shape_clam() -> void:
	var base := Vector2(0, 0.38)
	for half: float in [1.0, 0.6]:
		var fan := PackedVector2Array([base])
		for i in 21:
			var ang := PI + PI * i / 20.0
			fan.append(base + Vector2.from_angle(ang) * (0.7 + 0.04 * sin(i * PI / 2.0)) * Vector2(1.0, half))
		_p(fan, _a if half == 1.0 else _b)
	for i in 6:
		var dir := Vector2.from_angle(PI + PI * (i + 0.5) / 6.0)
		_s([base, base + dir * 0.4], 0.01, 0.018, _a.darkened(0.25))


# --- Plants and fungi ---------------------------------------------------------

func _shape_tree() -> void:
	var w := 0.16 if _has("thick") else 0.07
	_s([Vector2(0, 0.62), Vector2(0.01, 0.1)], w, w * 0.7, _b)
	_s([Vector2(0, 0.2), Vector2(-0.22, -0.05)], 0.04, 0.02, _b)
	_s([Vector2(0, 0.16), Vector2(0.22, -0.08)], 0.04, 0.02, _b)
	var i := 0
	for v: Vector3 in [Vector3(-0.32, -0.08, 0.2), Vector3(0.32, -0.1, 0.2), Vector3(-0.17, -0.3, 0.23), Vector3(0.18, -0.32, 0.22), Vector3(0, -0.14, 0.26)]:
		_c(Vector2(v.x, v.y), v.z, _a.lightened(0.05 * i) if i > 1 else _a.darkened(0.12))
		i += 1
	_marks(Vector2(0, -0.2), Vector2(0.4, 0.26))


func _shape_conifer() -> void:
	_s([Vector2(0, 0.62), Vector2(0, 0.3)], 0.06, 0.05, _b)
	for i in 4:
		var y := 0.42 - i * 0.24
		var w := 0.42 - i * 0.085
		_tri(Vector2(-w, y), Vector2(w, y), Vector2(0, y - 0.36), _a.darkened(0.18 - i * 0.06))
	_marks(Vector2(0, 0.12), Vector2(0.2, 0.32))


func _shape_palm() -> void:
	_s([Vector2(-0.06, 0.62), Vector2(0.03, 0.2), Vector2(0.0, -0.2)], 0.07, 0.05, _b)
	for i in 7:
		var ang := PI + PI * i / 6.0
		var dir := Vector2.from_angle(ang)
		_s([Vector2(0, -0.22), dir * 0.34 + Vector2(0, -0.3), dir * 0.62 + Vector2(0, -0.06)], 0.05, 0.012, _a.darkened(0.14 * (i % 2)))
	_marks(Vector2(0, -0.3), Vector2(0.22, 0.1))


func _shape_fern() -> void:
	for i in 5:
		var lean := -0.72 + i * 0.36
		var tip := Vector2(lean, -0.42 + absf(lean) * 0.55)
		var stem: Array[Vector2] = [Vector2(0, 0.58), Vector2(lean * 0.45, 0.06), tip]
		var color := _a.darkened(0.12 * (i % 2))
		_s(stem, 0.02, 0.01, _b)
		var along := _path(stem)
		for k in range(3, along.size() - 1, 2):
			var at := Vector2(along[k].x, along[k].y)
			var dir := (Vector2(along[k + 1].x, along[k + 1].y) - at).normalized()
			var leaf := 0.14 * (1.15 - along[k].z)
			for s: float in [-1.0, 1.0]:
				var out := dir.rotated(s * 1.0)
				_e(at + out * leaf, Vector2(leaf, 0.026), color, out.angle())


func _shape_grass() -> void:
	for i in 9:
		var lean := -0.6 + i * 0.15
		_s([Vector2(lean * 0.25, 0.6), Vector2(lean * 0.5, 0.15), Vector2(lean, -0.28 - 0.16 * (i % 3))], 0.03, 0.008, _a.darkened(0.12 * (i % 2)))
		if i % 2 == 0:
			for k in 4:
				_e(Vector2(lean - 0.01 * k * signf(lean), -0.3 - 0.16 * (i % 3) + k * 0.075), Vector2(0.032, 0.05), _b)


func _shape_moss() -> void:
	for i in 9:
		var x := -0.6 + i * 0.15
		var top := -0.12 - 0.16 * ((i * 2) % 3)
		_s([Vector2(x, 0.4), Vector2(x + 0.02, top)], 0.012, 0.01, _a.darkened(0.25))
		_e(Vector2(x + 0.03, top - 0.03), Vector2(0.035, 0.055), _b, 0.4)
	for i in 8:
		var x := -0.62 + i * 0.177
		_c(Vector2(x, 0.42), 0.15 + 0.03 * (i % 3), _a.darkened(0.08 * (i % 2)))
	_marks(Vector2(0, 0.42), Vector2(0.6, 0.12))


func _shape_seaweed() -> void:
	for i in 5:
		var x := -0.4 + i * 0.2
		var s := 1.0 if i % 2 == 0 else -1.0
		_s([Vector2(x * 0.6, 0.62), Vector2(x + s * 0.1, 0.26), Vector2(x - s * 0.1, -0.06), Vector2(x * 1.3 + s * 0.08, -0.42 + 0.1 * (i % 3))], 0.055, 0.025, _a.darkened(0.12 * (i % 2)))
		_c(Vector2(x + s * 0.07, 0.18), 0.04, _b)
		_c(Vector2(x - s * 0.07, -0.1), 0.035, _b)


func _shape_flower() -> void:
	var green := Color(0.35, 0.58, 0.3)
	_s([Vector2(0.02, 0.64), Vector2(-0.03, 0.3), Vector2(0, -0.1)], 0.025, 0.02, green)
	_e(Vector2(0.17, 0.36), Vector2(0.17, 0.06), green, -0.45)
	_e(Vector2(-0.18, 0.42), Vector2(0.16, 0.06), green.darkened(0.1), 0.45)
	for ring in 2:
		for i in 8:
			var ang := TAU * (i + 0.5 * ring) / 8.0
			var reach := 0.25 - ring * 0.07
			_e(Vector2(0, -0.16) + Vector2.from_angle(ang) * reach, Vector2(0.17 - ring * 0.04, 0.075), _a.darkened(0.14 * (1 - ring)), ang)
	if _has("spots") and not silhouette:
		for i in 8:
			_c(Vector2(0, -0.16) + Vector2.from_angle(TAU * i / 8.0) * 0.27, 0.025, _b)
	_c(Vector2(0, -0.16), 0.105, _b)
	_c(Vector2(0, -0.16), 0.055, _b.darkened(0.2))


func _shape_cactus() -> void:
	for s: float in [-1.0, 1.0]:
		var y := 0.12 if s < 0.0 else 0.0
		_s([Vector2(0, y + 0.08), Vector2(s * 0.3, y + 0.06), Vector2(s * 0.34, y - 0.24)], 0.08, 0.075, _a.darkened(0.12))
	_s([Vector2(0, 0.6), Vector2(0, -0.42)], 0.15, 0.13, _a)
	for x: float in [-0.07, 0.0, 0.07]:
		_s([Vector2(x, 0.58), Vector2(x, -0.46)], 0.008, 0.008, _a.darkened(0.3))
	_marks(Vector2(0, 0.1), Vector2(0.12, 0.45))
	for i in 5:
		_c(Vector2(0, -0.56) + Vector2.from_angle(PI + PI * i / 4.0) * 0.07, 0.045, _b)


func _shape_mushroom() -> void:
	for v: Vector3 in [Vector3(0.36, 0.2, 0.5), Vector3(-0.08, 0.0, 1.0)]:
		var at := Vector2(v.x, 0.02 if v.z == 1.0 else 0.28)
		_s([Vector2(at.x, 0.58), at], 0.1 * v.z, 0.075 * v.z, _b)
		var cap := PackedVector2Array()
		for i in 25:
			cap.append(at + Vector2.from_angle(PI + PI * i / 24.0) * Vector2(0.44, 0.48) * v.z)
		_p(cap, _a)
		_e(at, Vector2(0.44, 0.075) * v.z, _a.darkened(0.25))
		_marks(at + Vector2(0, -0.2) * v.z, Vector2(0.3, 0.2) * v.z)


func _shape_coral() -> void:
	for i in 5:
		var lean := -0.62 + i * 0.31
		var tip := Vector2(lean, -0.4 + 0.14 * (i % 2))
		_s([Vector2(lean * 0.15, 0.58), Vector2(lean * 0.6, 0.12), tip], 0.085, 0.05, _a.darkened(0.12 * (i % 2)))
		_s([Vector2(lean * 0.6, 0.12), Vector2(lean * 0.6 + 0.16, -0.12)], 0.05, 0.035, _a)
		_c(tip, 0.06, _b)
		_c(Vector2(lean * 0.6 + 0.16, -0.13), 0.045, _b)


# --- Microorganisms and colonies ------------------------------------------------

func _shape_rod() -> void:
	for v: Vector3 in [Vector3(-0.42, -0.28, 0.5), Vector3(0.44, 0.3, -0.6), Vector3(0.04, 0.0, 0.2)]:
		var big := 1.0 if v.y == 0.0 else 0.55
		var dir := Vector2.from_angle(v.z) * 0.32 * big
		var at := Vector2(v.x, v.y)
		var side := dir.normalized().orthogonal() * 0.08 * big
		_s([at - dir, at - dir * 1.7 + side, at - dir * 2.3 - side], 0.014, 0.008, _b)
		_s([at - dir, at + dir], 0.17 * big, 0.17 * big, _a.darkened(0.2))
		_s([at - dir, at + dir], 0.14 * big, 0.14 * big, _a)
		for k in 3:
			_c(at + dir * (-0.7 + k * 0.7), 0.045 * big, _b)
	_marks(Vector2(0.04, 0.0), Vector2(0.36, 0.1), 0.2)


func _shape_cell() -> void:
	var points := PackedVector2Array()
	for i in 40:
		var ang := TAU * i / 40.0
		points.append(Vector2.from_angle(ang) * (0.5 + 0.05 * sin(ang * 3.0 + 1.0) + 0.03 * sin(ang * 5.0)) * Vector2(1.15, 0.95))
	for i in 18:
		var dir := Vector2.from_angle(TAU * i / 18.0) * Vector2(1.15, 0.95)
		_s([dir * 0.5, dir * 0.62], 0.012, 0.006, _a)
	_p(points, _a.darkened(0.15))
	_e(Vector2.ZERO, Vector2(0.5, 0.41), _a)
	_marks(Vector2.ZERO, Vector2(0.46, 0.38))
	_c(Vector2(0.1, -0.02), 0.17, _b)
	_c(Vector2(0.13, -0.04), 0.07, _b.darkened(0.3))
	for v: Vector2 in [Vector2(-0.28, -0.14), Vector2(-0.2, 0.18), Vector2(-0.36, 0.06), Vector2(0.32, 0.18)]:
		_c(v, 0.045, _a.lightened(0.35))


## Radially symmetric shells: diatoms, radiolarians, urchins.
func _shape_star_cell() -> void:
	for i in 16:
		var dir := Vector2.from_angle(TAU * i / 16.0)
		_s([dir * 0.3, dir * (0.62 if i % 2 == 0 else 0.5)], 0.022, 0.006, _b)
	_c(Vector2.ZERO, 0.4, _a.darkened(0.12))
	_c(Vector2.ZERO, 0.35, _a)
	_marks(Vector2.ZERO, Vector2(0.32, 0.32))
	for ring in 2:
		for i in 8:
			_c(Vector2.from_angle(TAU * (i + 0.5 * ring) / 8.0) * (0.25 - ring * 0.11), 0.035, _b)
	_c(Vector2.ZERO, 0.05, _b)


func _shape_colony() -> void:
	for i in 19:
		var at := Vector2.from_angle(i * 2.399) * sqrt(i / 19.0) * Vector2(0.56, 0.46)
		_c(at, 0.135, _a.darkened(0.06 * (i % 4)))
	for i in 19:
		var at := Vector2.from_angle(i * 2.399) * sqrt(i / 19.0) * Vector2(0.56, 0.46)
		_c(at + Vector2(-0.02, -0.02), 0.045, _b)
