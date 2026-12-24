class_name IconButton
extends Button
## A round button with a vector icon drawn in code (no image assets):
## "tree" (research tree), "menu" (three bars), "close" (a cross).
## The icon takes the theme's font colours, so it follows the era palette.

const ICONS: PackedStringArray = ["tree", "menu", "close"]

var icon_kind: String = "tree"
var diameter: float = 64.0
var _pulse: float = 0.0
var _highlight: bool = false


func _init(kind: String = "tree", p_diameter: float = 64.0) -> void:
	icon_kind = kind
	diameter = p_diameter
	custom_minimum_size = Vector2(diameter, diameter)
	focus_mode = Control.FOCUS_NONE
	theme_type_variation = "RoundButton"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


## A soft pulsing ring that draws the eye (e.g. something new to research).
func set_highlight(on: bool) -> void:
	if on != _highlight:
		_highlight = on
		queue_redraw()


func _process(delta: float) -> void:
	if _highlight:
		_pulse = fmod(_pulse + delta * 1.6, TAU)
		queue_redraw()


func _icon_color() -> Color:
	if is_pressed() or button_pressed:
		return get_theme_color("font_pressed_color", "Button")
	if is_hovered():
		return get_theme_color("font_hover_color", "Button")
	return get_theme_color("font_color", "Button")


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	var col := _icon_color()
	if _highlight:
		var glow := get_theme_color("font_hover_color", "Button")
		var t := (sin(_pulse) + 1.0) / 2.0
		draw_arc(c, r + 3.0 + t * 5.0, 0.0, TAU, 48, Color(glow, 0.55 * (1.0 - t)), 2.0, true)
	match icon_kind:
		"tree":
			_draw_tree(c, r * 0.62, col)
		"menu":
			var w := r * 0.42
			for i in 3:
				var y := c.y + (i - 1) * r * 0.26
				draw_line(Vector2(c.x - w, y), Vector2(c.x + w, y), col, maxf(2.0, r * 0.07), true)
		"close":
			var d := r * 0.32
			draw_line(c + Vector2(-d, -d), c + Vector2(d, d), col, maxf(2.0, r * 0.07), true)
			draw_line(c + Vector2(-d, d), c + Vector2(d, -d), col, maxf(2.0, r * 0.07), true)


## An upgrade tree: a root node branching down to three nodes, the middle
## one branching again — the shape of the research screen.
func _draw_tree(c: Vector2, s: float, col: Color) -> void:
	var w := maxf(1.6, s * 0.11)
	var line_col := Color(col, 0.8)
	var root := c + Vector2(0, -s * 0.85)
	var bar_y := c.y - s * 0.2
	var kids := [c + Vector2(-s * 0.85, s * 0.25), c + Vector2(0, s * 0.25), c + Vector2(s * 0.85, s * 0.25)]
	var leaf := c + Vector2(0, s * 0.95)
	draw_line(root, Vector2(root.x, bar_y), line_col, w, true)
	draw_line(Vector2(kids[0].x, bar_y), Vector2(kids[2].x, bar_y), line_col, w, true)
	for k: Vector2 in kids:
		draw_line(Vector2(k.x, bar_y), k, line_col, w, true)
	draw_line(kids[1], leaf, line_col, w, true)
	draw_circle(root, s * 0.26, col)
	for k: Vector2 in kids:
		draw_circle(k, s * 0.2, col)
	draw_circle(leaf, s * 0.17, col)
