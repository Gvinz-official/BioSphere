class_name UiTheme
extends RefCounted
## Builds the interface theme. Each era gets its own palette (GDD §13.1)
## while keeping text contrast readable (GDD §14.3).

const PALETTES: Dictionary = {
	"matter": {
		"bg": Color(0.02, 0.02, 0.04),
		"panel": Color(0.06, 0.08, 0.13, 0.92),
		"panel_border": Color(0.22, 0.55, 0.75, 0.6),
		"accent": Color(0.37, 0.83, 1.0),
		"accent_alt": Color(0.62, 1.0, 0.69),
		"text": Color(0.92, 0.95, 1.0),
		"text_dim": Color(0.62, 0.68, 0.78),
	},
	"planetogenesis": {
		"bg": Color(0.035, 0.02, 0.02),
		"panel": Color(0.12, 0.07, 0.05, 0.92),
		"panel_border": Color(0.78, 0.42, 0.2, 0.6),
		"accent": Color(1.0, 0.64, 0.3),
		"accent_alt": Color(1.0, 0.86, 0.5),
		"text": Color(1.0, 0.95, 0.9),
		"text_dim": Color(0.78, 0.68, 0.6),
	},
	"abiogenesis": {
		"bg": Color(0.01, 0.03, 0.035),
		"panel": Color(0.04, 0.11, 0.12, 0.92),
		"panel_border": Color(0.2, 0.68, 0.62, 0.6),
		"accent": Color(0.38, 0.95, 0.82),
		"accent_alt": Color(0.72, 1.0, 0.55),
		"text": Color(0.9, 1.0, 0.97),
		"text_dim": Color(0.6, 0.76, 0.74),
	},
	"space_age": {
		"bg": Color(0.01, 0.01, 0.03),
		"panel": Color(0.05, 0.06, 0.12, 0.92),
		"panel_border": Color(0.55, 0.6, 0.85, 0.6),
		"accent": Color(0.72, 0.78, 1.0),
		"accent_alt": Color(1.0, 0.85, 0.55),
		"text": Color(0.94, 0.95, 1.0),
		"text_dim": Color(0.64, 0.67, 0.8),
	},
	"colonization": {
		"bg": Color(0.015, 0.02, 0.03),
		"panel": Color(0.05, 0.09, 0.11, 0.92),
		"panel_border": Color(0.45, 0.75, 0.7, 0.6),
		"accent": Color(0.55, 0.95, 0.85),
		"accent_alt": Color(1.0, 0.75, 0.45),
		"text": Color(0.92, 1.0, 0.98),
		"text_dim": Color(0.62, 0.75, 0.74),
	},
	"galactic": {
		"bg": Color(0.02, 0.01, 0.035),
		"panel": Color(0.09, 0.05, 0.14, 0.92),
		"panel_border": Color(0.7, 0.45, 0.95, 0.6),
		"accent": Color(0.85, 0.6, 1.0),
		"accent_alt": Color(1.0, 0.8, 0.95),
		"text": Color(0.97, 0.94, 1.0),
		"text_dim": Color(0.72, 0.64, 0.8),
	},
	"superstructures": {
		"bg": Color(0.03, 0.02, 0.01),
		"panel": Color(0.13, 0.09, 0.04, 0.92),
		"panel_border": Color(0.95, 0.72, 0.35, 0.6),
		"accent": Color(1.0, 0.78, 0.4),
		"accent_alt": Color(0.6, 0.9, 1.0),
		"text": Color(1.0, 0.97, 0.9),
		"text_dim": Color(0.8, 0.72, 0.6),
	},
}
const DEFAULT_PALETTE: String = "matter"


static func palette(name: String) -> Dictionary:
	return PALETTES.get(name, PALETTES[DEFAULT_PALETTE])


static func build(palette_name: String = DEFAULT_PALETTE) -> Theme:
	var p := palette(palette_name)
	var theme := Theme.new()
	theme.default_font_size = 20

	theme.set_color("font_color", "Label", p["text"])
	theme.set_color("font_color", "Button", p["text"])
	theme.set_color("font_hover_color", "Button", p["accent"])
	theme.set_color("font_pressed_color", "Button", p["accent_alt"])
	theme.set_color("font_disabled_color", "Button", p["text_dim"])
	theme.set_color("font_color", "CheckButton", p["text"])
	theme.set_color("font_color", "OptionButton", p["text"])
	theme.set_stylebox("background", "ProgressBar", _box(Color(0, 0, 0, 0.35), Color(p["panel_border"], 0.4), 4, 0))
	theme.set_stylebox("fill", "ProgressBar", _box(Color(p["accent"], 0.7), Color(0, 0, 0, 0), 4, 0))

	theme.set_stylebox("panel", "PanelContainer", _box(p["panel"], p["panel_border"], 12, 18))
	theme.set_stylebox("normal", "Button", _box(Color(p["panel"], 0.7), p["panel_border"], 8, 10))
	theme.set_stylebox("hover", "Button", _box(Color(p["accent"], 0.12), p["accent"], 8, 10))
	theme.set_stylebox("pressed", "Button", _box(Color(p["accent"], 0.22), p["accent_alt"], 8, 10))
	theme.set_stylebox("disabled", "Button", _box(Color(p["panel"], 0.4), Color(p["panel_border"], 0.3), 8, 10))
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), p["accent_alt"], 8, 10))

	theme.set_type_variation("TitleLabel", "Label")
	theme.set_font_size("font_size", "TitleLabel", 64)
	theme.set_color("font_color", "TitleLabel", p["accent"])
	theme.set_type_variation("SubtitleLabel", "Label")
	theme.set_font_size("font_size", "SubtitleLabel", 22)
	theme.set_color("font_color", "SubtitleLabel", p["text_dim"])
	theme.set_type_variation("DimLabel", "Label")
	theme.set_color("font_color", "DimLabel", p["text_dim"])
	theme.set_font_size("font_size", "DimLabel", 16)
	theme.set_type_variation("ValueLabel", "Label")
	theme.set_font_size("font_size", "ValueLabel", 30)
	theme.set_color("font_color", "ValueLabel", p["accent_alt"])
	return theme


static func _box(bg: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1 if border.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = padding
	sb.content_margin_right = padding
	sb.content_margin_top = padding * 0.6
	sb.content_margin_bottom = padding * 0.6
	return sb
