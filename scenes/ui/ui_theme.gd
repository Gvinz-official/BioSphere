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
	"early_ecosystems": {
		"bg": Color(0.01, 0.03, 0.03),
		"panel": Color(0.04, 0.1, 0.1, 0.92),
		"panel_border": Color(0.25, 0.7, 0.55, 0.6),
		"accent": Color(0.45, 0.95, 0.7),
		"accent_alt": Color(0.85, 1.0, 0.6),
		"text": Color(0.92, 1.0, 0.96),
		"text_dim": Color(0.62, 0.76, 0.72),
	},
	"land_colonization": {
		"bg": Color(0.02, 0.03, 0.015),
		"panel": Color(0.07, 0.11, 0.06, 0.92),
		"panel_border": Color(0.5, 0.75, 0.35, 0.6),
		"accent": Color(0.68, 0.95, 0.45),
		"accent_alt": Color(1.0, 0.88, 0.55),
		"text": Color(0.96, 1.0, 0.92),
		"text_dim": Color(0.7, 0.76, 0.62),
	},
	"complex_life": {
		"bg": Color(0.025, 0.03, 0.015),
		"panel": Color(0.09, 0.11, 0.05, 0.92),
		"panel_border": Color(0.75, 0.75, 0.3, 0.6),
		"accent": Color(0.95, 0.9, 0.4),
		"accent_alt": Color(0.55, 0.95, 0.6),
		"text": Color(1.0, 1.0, 0.92),
		"text_dim": Color(0.78, 0.76, 0.6),
	},
	"intelligence": {
		"bg": Color(0.02, 0.015, 0.04),
		"panel": Color(0.08, 0.06, 0.14, 0.92),
		"panel_border": Color(0.55, 0.5, 0.95, 0.6),
		"accent": Color(0.7, 0.65, 1.0),
		"accent_alt": Color(0.5, 0.95, 1.0),
		"text": Color(0.95, 0.94, 1.0),
		"text_dim": Color(0.68, 0.66, 0.8),
	},
	"civilization": {
		"bg": Color(0.03, 0.025, 0.015),
		"panel": Color(0.11, 0.09, 0.06, 0.92),
		"panel_border": Color(0.85, 0.65, 0.35, 0.6),
		"accent": Color(1.0, 0.8, 0.45),
		"accent_alt": Color(0.55, 0.85, 1.0),
		"text": Color(1.0, 0.97, 0.92),
		"text_dim": Color(0.8, 0.74, 0.64),
	},
	"planetary_maturity": {
		"bg": Color(0.01, 0.02, 0.035),
		"panel": Color(0.05, 0.08, 0.13, 0.92),
		"panel_border": Color(0.45, 0.7, 0.95, 0.6),
		"accent": Color(0.55, 0.82, 1.0),
		"accent_alt": Color(0.75, 1.0, 0.8),
		"text": Color(0.94, 0.97, 1.0),
		"text_dim": Color(0.64, 0.7, 0.8),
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
	"clusters": {
		"bg": Color(0.01, 0.015, 0.045),
		"panel": Color(0.05, 0.07, 0.17, 0.92),
		"panel_border": Color(0.42, 0.55, 1.0, 0.6),
		"accent": Color(0.6, 0.72, 1.0),
		"accent_alt": Color(1.0, 0.7, 0.85),
		"text": Color(0.94, 0.96, 1.0),
		"text_dim": Color(0.66, 0.7, 0.86),
	},
	"multiverse": {
		"bg": Color(0.03, 0.01, 0.03),
		"panel": Color(0.13, 0.05, 0.12, 0.92),
		"panel_border": Color(1.0, 0.55, 0.8, 0.6),
		"accent": Color(1.0, 0.66, 0.86),
		"accent_alt": Color(0.6, 1.0, 0.9),
		"text": Color(1.0, 0.95, 0.99),
		"text_dim": Color(0.82, 0.68, 0.78),
	},
}
const DEFAULT_PALETTE: String = "matter"


## The era's palette; with the high-contrast setting, panels are opaque and
## text and borders are brighter (GDD §14.3).
static func palette(name: String) -> Dictionary:
	var p: Dictionary = PALETTES.get(name, PALETTES[DEFAULT_PALETTE])
	if not SettingsManager.high_contrast:
		return p
	var hc := p.duplicate()
	var bg: Color = p["bg"]
	var panel: Color = p["panel"]
	hc["bg"] = bg.darkened(0.6)
	hc["panel"] = Color(panel.darkened(0.55), 1.0)
	hc["panel_border"] = Color((p["accent"] as Color).lightened(0.2), 1.0)
	hc["accent"] = (p["accent"] as Color).lightened(0.25)
	hc["accent_alt"] = (p["accent_alt"] as Color).lightened(0.25)
	hc["text"] = Color(1, 1, 1)
	hc["text_dim"] = Color(0.88, 0.9, 0.94)
	return hc


## A font size in pixels scaled by the text-size setting.
static func font(px: int) -> int:
	return roundi(px * SettingsManager.text_scale)


static func build(palette_name: String = DEFAULT_PALETTE) -> Theme:
	var p := palette(palette_name)
	var accent: Color = p["accent"]
	var border: Color = p["panel_border"]
	var theme := Theme.new()
	theme.default_font_size = font(18)
	var border_w := 2 if SettingsManager.high_contrast else 1

	theme.set_color("font_color", "Label", p["text"])
	for type: String in ["Button", "CheckButton", "OptionButton"]:
		theme.set_color("font_color", type, p["text"])
		theme.set_color("font_hover_color", type, accent)
		theme.set_color("font_pressed_color", type, p["accent_alt"])
		theme.set_color("font_disabled_color", type, Color(p["text_dim"], 0.6))
		theme.set_color("font_focus_color", type, p["text"])
	# Toggles keep the normal frame when on; the switch itself shows the state.
	theme.set_color("font_pressed_color", "CheckButton", p["text"])
	theme.set_color("font_hover_pressed_color", "CheckButton", accent)
	theme.set_stylebox("background", "ProgressBar", _box(Color(0, 0, 0, 0.4), Color(0, 0, 0, 0), 6, 0))
	theme.set_stylebox("fill", "ProgressBar", _box(Color(accent, 0.85), Color(0, 0, 0, 0), 6, 0))

	var panel := _box(p["panel"], Color(border, 1.0 if SettingsManager.high_contrast else 0.45), 18, 20, border_w)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 18
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "TooltipPanel", _box(p["panel"], Color(border, 0.6), 10, 10))
	theme.set_color("font_color", "TooltipLabel", p["text"])

	theme.set_stylebox("normal", "Button", _box(Color(p["panel"], 0.95 if SettingsManager.high_contrast else 0.55),
			Color(border, 0.9 if SettingsManager.high_contrast else 0.4), 12, 14, border_w))
	theme.set_stylebox("hover", "Button", _box(Color(accent, 0.14), Color(accent, 0.85), 12, 14))
	theme.set_stylebox("pressed", "Button", _box(Color(accent, 0.24), p["accent_alt"], 12, 14))
	theme.set_stylebox("disabled", "Button", _box(Color(p["panel"], 0.3), Color(border, 0.2), 12, 14))
	theme.set_stylebox("pressed", "CheckButton", theme.get_stylebox("normal", "Button"))
	theme.set_stylebox("hover_pressed", "CheckButton", theme.get_stylebox("hover", "Button"))
	# A clear focus ring for keyboard navigation.
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), Color(p["accent_alt"], 0.95), 12, 14, 2))

	# Round icon buttons (IconButton): a glassy disc with a soft glow.
	theme.set_type_variation("RoundButton", "Button")
	var round_normal := _box(Color(p["panel"], 0.8), Color(accent, 0.55), 64, 0)
	round_normal.set_border_width_all(2)
	round_normal.shadow_color = Color(accent, 0.22)
	round_normal.shadow_size = 12
	var round_hover := _box(Color(accent, 0.2), accent, 64, 0)
	round_hover.set_border_width_all(2)
	round_hover.shadow_color = Color(accent, 0.4)
	round_hover.shadow_size = 16
	var round_pressed := _box(Color(accent, 0.32), p["accent_alt"], 64, 0)
	round_pressed.set_border_width_all(2)
	theme.set_stylebox("normal", "RoundButton", round_normal)
	theme.set_stylebox("hover", "RoundButton", round_hover)
	theme.set_stylebox("pressed", "RoundButton", round_pressed)
	var round_focus := _box(Color(0, 0, 0, 0), Color(p["accent_alt"], 0.95), 64, 0, 2)
	theme.set_stylebox("focus", "RoundButton", round_focus)

	theme.set_stylebox("normal", "LineEdit", _box(Color(0, 0, 0, 0.35), Color(border, 0.5), 10, 12))
	theme.set_stylebox("focus", "LineEdit", _box(Color(0, 0, 0, 0.35), accent, 10, 12))
	theme.set_color("font_color", "LineEdit", p["text"])
	var sep := StyleBoxLine.new()
	sep.color = Color(border, 0.3)
	sep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	theme.set_constant("separation", "HSeparator", 10)

	theme.set_type_variation("TitleLabel", "Label")
	theme.set_font_size("font_size", "TitleLabel", font(64))
	theme.set_color("font_color", "TitleLabel", accent)
	theme.set_type_variation("HeroTitle", "Label")
	theme.set_font_size("font_size", "HeroTitle", font(92))
	theme.set_color("font_color", "HeroTitle", Color(1, 1, 1))
	theme.set_color("font_shadow_color", "HeroTitle", Color(accent, 0.28))
	theme.set_constant("shadow_offset_x", "HeroTitle", 0)
	theme.set_constant("shadow_offset_y", "HeroTitle", 0)
	theme.set_constant("shadow_outline_size", "HeroTitle", 28)
	theme.set_type_variation("SubtitleLabel", "Label")
	theme.set_font_size("font_size", "SubtitleLabel", font(22))
	theme.set_color("font_color", "SubtitleLabel", p["text_dim"])
	theme.set_type_variation("DimLabel", "Label")
	theme.set_color("font_color", "DimLabel", p["text_dim"])
	theme.set_font_size("font_size", "DimLabel", font(15))
	theme.set_type_variation("ValueLabel", "Label")
	theme.set_font_size("font_size", "ValueLabel", font(28))
	theme.set_color("font_color", "ValueLabel", p["accent_alt"])
	return theme


static func _box(bg: Color, border: Color, radius: int, padding: int, width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width if border.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	sb.content_margin_left = padding
	sb.content_margin_right = padding
	sb.content_margin_top = padding * 0.6
	sb.content_margin_bottom = padding * 0.6
	return sb
