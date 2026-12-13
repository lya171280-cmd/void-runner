class_name UITheme
extends RefCounted
## Shared look-and-feel for Island Hopper: one place for the Arabic font,
## colours, rounded panels and button skins. Anything visual that more than
## one screen uses lives here so the game never drifts out of style.

const FONT_PATH := "res://assets/fonts/Cairo-Regular.ttf"

const C_SUN := Color(1.0, 0.84, 0.36)
const C_SAND := Color(1.0, 0.93, 0.78)
const C_INK := Color(0.05, 0.12, 0.19)
const C_CARD := Color(0.04, 0.16, 0.26, 0.82)
const C_CARD_SOFT := Color(0.04, 0.16, 0.26, 0.55)
const C_JUMP := Color(0.24, 0.78, 0.45)
const C_DASH := Color(0.34, 0.56, 0.96)
const C_PAUSE := Color(0.32, 0.38, 0.52)
const C_DANGER := Color(0.94, 0.36, 0.33)
const C_OK := Color(0.98, 0.62, 0.18)
const C_WHITE := Color(1, 1, 1)
const C_MUTED := Color(0.78, 0.88, 1.0)

static var _font: Font = null


## Cached Arabic-capable font (Cairo ships with the project).
static func font() -> Font:
	if _font != null:
		return _font
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	if _font == null:
		# Fallback: a system font that has Arabic coverage, then the built-in.
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(
			["Cairo", "Noto Sans Arabic", "DejaVu Sans", "sans-serif"]
		)
		_font = sf
	return _font


static func font_size(base: int) -> int:
	return maxi(10, int(round(base * 1.0)))


## LabelSettings with the Arabic font, an outline for readability on sand/sea.
static func label_settings(size: int, color := C_WHITE, outline := 6) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = font()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = outline
	ls.outline_color = Color(0.02, 0.06, 0.1, 0.85)
	return ls


static func label(text: String, size: int, color := C_WHITE, outline := 6) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = label_settings(size, color, outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_force_rtl(l)
	return l


## Arabic-first text direction. Godot auto-detects the script from the string,
## which handles RTL correctly for mixed Arabic + digits; forcing a direction
## would misplace Latin numbers, so we deliberately leave it on AUTO.
static func _force_rtl(_c: Control) -> void:
	pass


static func _rtl() -> bool:
	return TranslationServer.get_locale().begins_with("ar")


static func panel(color := C_CARD, radius := 22, border := 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", card(color, radius, border))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## PanelContainer stylebox with explicit inner padding.
static func panel_box(color := C_CARD, radius := 22, pad := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1, 1, 1, 0.16)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	return sb


static func card(color := C_CARD, radius := 22, border := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(14)
	if border > 0:
		sb.set_border_width_all(border)
		sb.border_color = Color(1, 1, 1, 0.22)
	return sb


## Big rounded button used across menus.
static func button(text: String, accent := C_OK, size := Vector2(360, 96), font_px := 34) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", font_px)
	b.add_theme_color_override("font_color", C_WHITE)
	b.add_theme_color_override("font_hover_color", C_WHITE)
	b.add_theme_color_override("font_pressed_color", C_WHITE)
	b.add_theme_stylebox_override("normal", _btn_style(accent, 1.0))
	b.add_theme_stylebox_override("hover", _btn_style(accent.lightened(0.12), 1.0))
	b.add_theme_stylebox_override("pressed", _btn_style(accent.darkened(0.16), 1.0))
	b.add_theme_stylebox_override("focus", _btn_style(accent.lightened(0.25), 1.0, 4))
	b.add_theme_stylebox_override("disabled", _btn_style(accent.darkened(0.4), 0.6))
	# tactile press: the button shrinks slightly while held
	b.button_down.connect(
		func() -> void:
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector2(0.96, 0.96), 0.06)
	)
	b.button_up.connect(
		func() -> void:
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector2.ONE, 0.12)
	)
	b.pivot_offset = size * 0.5
	return b


static func _btn_style(accent: Color, alpha: float, border := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, alpha)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(26)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6
	sb.set_content_margin_all(12)
	return sb


static func slider(min_v: float, max_v: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = 0.01
	s.value = value
	s.custom_minimum_size = Vector2(0, 44)
	return s


static func check(text: String, on: bool) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_override("font", font())
	c.add_theme_font_size_override("font_size", 28)
	c.add_theme_color_override("font_color", C_WHITE)
	c.add_theme_color_override("font_pressed_color", C_WHITE)
	c.add_theme_color_override("font_hover_color", C_WHITE)
	return c


## Horizontal row that flips for RTL: call after adding children.
static func row(separation := 18) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h


static func column(separation := 14) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v
