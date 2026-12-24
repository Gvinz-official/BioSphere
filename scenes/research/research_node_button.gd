class_name ResearchNodeButton
extends Button
## One node of the research tree. Appearance reflects its state; key nodes get
## a gold border (GDD §6.2). Pure view: state is pushed in by the tree.

enum Look { LOCKED, UNAFFORDABLE, AFFORDABLE, DONE, EXCLUDED }

const SIZE: Vector2 = Vector2(185, 70)


## Node size at the current text size, so labels never get cut off.
static func node_size() -> Vector2:
	return (SIZE * SettingsManager.text_scale).round()
const KEY_COLOR: Color = Color(1.0, 0.8, 0.3)

var node_id: String = ""
var is_key: bool = false
var _look: int = -1
var _selected: bool = false
var _palette: Dictionary = {}


func setup(p_node_id: String, p_is_key: bool, palette: Dictionary) -> void:
	node_id = p_node_id
	is_key = p_is_key
	_palette = palette
	custom_minimum_size = node_size()
	size = node_size()
	clip_text = true
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	focus_mode = Control.FOCUS_ALL
	add_theme_font_size_override("font_size", UiTheme.font(16))


func update_view(title: String, subtitle: String, look: Look, selected: bool) -> void:
	text = title if subtitle.is_empty() else title + "\n" + subtitle
	if look == _look and selected == _selected:
		return
	_look = look
	_selected = selected
	var bg: Color = _palette["panel"]
	var border: Color = _palette["panel_border"]
	var font: Color = _palette["text"]
	match look:
		Look.EXCLUDED:
			bg = Color(bg, 0.35)
			border = Color(0.3, 0.3, 0.32, 0.4)
			font = Color(_palette["text_dim"], 0.5)
		Look.LOCKED:
			bg = Color(bg, 0.55)
			border = Color(0.35, 0.37, 0.42, 0.6)
			font = _palette["text_dim"]
		Look.UNAFFORDABLE:
			border = Color(_palette["accent"], 0.45)
		Look.AFFORDABLE:
			bg = Color(_palette["accent"], 0.16).blend(Color(bg, 0.9))
			border = _palette["accent"]
		Look.DONE:
			bg = Color(_palette["accent_alt"], 0.14).blend(Color(bg, 0.9))
			border = Color(_palette["accent_alt"], 0.8)
	if is_key and look != Look.LOCKED and look != Look.EXCLUDED:
		border = KEY_COLOR
	var width := 3 if selected else (2 if is_key else 1)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.08) if state == "hover" else bg
		sb.border_color = border.lightened(0.25) if (selected or state == "hover") else border
		sb.set_border_width_all(width)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		if state == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
		add_theme_stylebox_override(state, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(c, font)
