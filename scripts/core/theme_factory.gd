extends RefCounted
## Dark sci-fi workshop palette and StyleBoxFlat builders for STARFORGE.

const BG_ROOT := Color("#090d16")
const BG_PANEL := Color("#111827")
const BG_ELEVATED := Color("#182235")
const BG_CARD := Color("#1d2940")
const BG_INPUT := Color("#0d1320")
const BORDER := Color("#2a3a57")
const BORDER_BRIGHT := Color("#3f5985")
const ACCENT := Color("#00e5ff")
const ACCENT_SOFT := Color(0.0, 0.898, 1.0, 0.16)
const ACCENT_WARM := Color("#ff6b4a")
const SUCCESS := Color("#34d399")
const WARN := Color("#fbbf24")
const DANGER := Color("#f43f5e")
const TEXT_MAIN := Color("#e6f0ff")
const TEXT_DIM := Color("#8ea4c8")
const TEXT_MUTED := Color("#5c7094")

const TOUCH_MIN := 44.0

static func make_box(
	bg: Color,
	border: Color = BORDER,
	radius: int = 8,
	border_w: int = 1,
	pad_h: int = 8,
	pad_v: int = 6
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb

static func style_button(
	btn: Button,
	active: bool = false,
	accent_color: Color = ACCENT,
	font_size: int = 15,
	pad_h: int = 10,
	pad_v: int = 6,
	radius: int = 8
) -> void:
	# Activate on touch-down instead of waiting for finger release.
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	var bg_n: Color = Color(accent_color.r, accent_color.g, accent_color.b, 0.20) if active else BG_ELEVATED
	var bg_h: Color = Color(accent_color.r, accent_color.g, accent_color.b, 0.28) if active else BG_CARD
	var bg_p: Color = Color(accent_color.r, accent_color.g, accent_color.b, 0.36) if active else Color("#243452")
	var bd: Color = accent_color if active else BORDER
	btn.add_theme_stylebox_override("normal", make_box(bg_n, bd, radius, 1, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", make_box(bg_h, accent_color if active else BORDER_BRIGHT, radius, 1, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", make_box(bg_p, accent_color, radius, 2, pad_h, pad_v))
	btn.add_theme_stylebox_override("disabled", make_box(Color("#0f1522"), Color("#1e293b"), radius, 1, pad_h, pad_v))
	btn.add_theme_stylebox_override("focus", make_box(Color.TRANSPARENT, Color.TRANSPARENT, radius, 0, pad_h, pad_v))
	btn.add_theme_color_override("font_color", TEXT_MAIN if not active else accent_color.lightened(0.35))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE

static func style_danger_button(btn: Button, confirming: bool = false, font_size: int = 14) -> void:
	# Keep destructive confirmation taps responsive like every other editor button.
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	var bg: Color = DANGER if confirming else Color(0.957, 0.247, 0.369, 0.14)
	var bd: Color = DANGER.lightened(0.2) if confirming else Color(0.957, 0.247, 0.369, 0.55)
	btn.add_theme_stylebox_override("normal", make_box(bg, bd, 8, 1, 10, 6))
	btn.add_theme_stylebox_override("hover", make_box(bg.lightened(0.08), DANGER, 8, 1, 10, 6))
	btn.add_theme_stylebox_override("pressed", make_box(DANGER, Color.WHITE, 8, 1, 10, 6))
	btn.add_theme_color_override("font_color", Color.WHITE if confirming else DANGER.lightened(0.3))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE

static func style_panel(panel: PanelContainer, bg: Color = BG_PANEL, border: Color = BORDER, radius: int = 10, pad_h: int = 8, pad_v: int = 8) -> void:
	panel.add_theme_stylebox_override("panel", make_box(bg, border, radius, 1, pad_h, pad_v))

static func style_input(ctrl: Control, font_size: int = 15) -> void:
	ctrl.add_theme_stylebox_override("normal", make_box(BG_INPUT, BORDER, 8, 1, 10, 6))
	ctrl.add_theme_stylebox_override("focus", make_box(BG_INPUT, ACCENT, 8, 1, 10, 6))
	ctrl.add_theme_color_override("font_color", TEXT_MAIN)
	ctrl.add_theme_color_override("font_placeholder_color", TEXT_MUTED)
	ctrl.add_theme_font_size_override("font_size", font_size)

static func make_label(text: String, font_size: int = 14, color: Color = TEXT_MAIN) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl

static func make_app_theme() -> Theme:
	var t: Theme = Theme.new()
	t.set_color("font_color", "Label", TEXT_MAIN)
	t.set_font_size("font_size", "Label", 14)
	t.set_stylebox("panel", "PanelContainer", make_box(BG_PANEL, BORDER, 8, 1, 6, 6))
	t.set_color("font_color", "Button", TEXT_MAIN)
	t.set_stylebox("normal", "Button", make_box(BG_ELEVATED, BORDER, 8, 1, 8, 6))
	t.set_stylebox("hover", "Button", make_box(BG_CARD, BORDER_BRIGHT, 8, 1, 8, 6))
	t.set_stylebox("pressed", "Button", make_box(Color("#243452"), ACCENT, 8, 1, 8, 6))
	t.set_stylebox("grabber", "HSlider", make_box(ACCENT, Color.WHITE, 6, 1, 6, 6))
	t.set_stylebox("slider", "HSlider", make_box(BG_INPUT, BORDER, 4, 1, 2, 4))
	return t
