extends Node
## Assets — central loader for every sprite, sound theme and font used by VOID RUNNER.
## All art/audio comes from Kenney's CC0 packs (see CREDITS.md).

const SPR_DIR := "res://art/sprites/"
const UI_DIR := "res://art/ui/"
const DIG_DIR := "res://art/digits/"
const SFX_DIR := "res://audio/sfx/"
const FONT_DIR := "res://fonts/"

const PLAYER_SHIPS := ["player_ship.png", "player_ship_alt.png", "player_ship_alt2.png",
	"player_red.png", "player_green.png", "ext_ship_01.png", "ext_ship_02.png", "ext_ship_03.png"]
const ENEMY_SHIPS := ["enemy_scout.png", "enemy_fighter.png", "enemy_heavy.png", "enemy_darter.png",
	"ufo_red.png", "ufo_blue.png", "ufo_green.png", "ufo_yellow.png", "ext_ship_04.png", "ext_ship_05.png"]
const METEORS := ["meteor_big.png", "meteor_big_2.png", "meteor_med.png", "meteor_small.png",
	"meteor_tiny.png", "ext_meteor_01.png", "ext_meteor_02.png"]
const PLAYER_LASERS := ["laser_player.png", "laser_player_alt.png", "laser_green.png"]
const ENEMY_LASERS := ["laser_enemy.png", "laser_enemy_alt.png", "missile_enemy.png", "missile_enemy_2.png"]
const BOLTS := ["shot_player.png", "shot_enemy.png"]
const POWERUPS := ["pu_shield.png", "pu_rapid.png", "pu_triple.png", "pu_life.png",
	"pu_blue.png", "pu_green.png", "pu_yellow.png", "pu_red.png"]
const BADGES := ["badge_bolt.png", "badge_shield.png", "badge_star.png"]
const STATIONS := ["station_01.png", "station_02.png", "station_03.png", "station_04.png", "simple_station.png"]
const TINY_FX := ["simple_icon_plus.png", "simple_icon_cross.png", "simple_effect_purple.png",
	"fx_star1.png", "fx_star2.png", "fx_speed.png", "simple_meteor.png", "simple_ship.png"]
const PARTICLES := ["particles/star_01.png", "particles/star_02.png", "particles/star_03.png",
	"particles/star_04.png", "particles/circle_01.png", "particles/spark_01.png",
	"particles/spark_03.png", "particles/smoke_05.png", "particles/light_01.png",
	"particles/muzzle_02.png", "particles/flare_01.png", "particles/trace_01.png",
	"particles/trace_03.png", "puff/puff_00.png"]
const PLANETS := ["planets/planet_0.png", "planets/planet_1.png", "planets/planet_2.png",
	"planets/planet_3.png", "planets/planet_4.png", "planets/planet_5.png",
	"planets/planet_6.png", "planets/planet_7.png", "planets/planet_8.png", "planets/planet_9.png"]
const BACKGROUNDS := ["bg_blue.png", "bg_purple.png", "bg_dark.png", "bg_black.png"]

var tex: Dictionary = {}
var digits: Array = []
var font_head: FontFile
var font_body: FontFile
var theme: Theme
var placeholder: Texture2D

var palette := {
	"cyan": Color("5ff3ff"),
	"blue": Color("2f8bff"),
	"purple": Color("b06cff"),
	"pink": Color("ff4f9a"),
	"orange": Color("ffab2e"),
	"yellow": Color("ffe14f"),
	"green": Color("63ff9c"),
	"red": Color("ff5a5a"),
	"white": Color("f2f6ff"),
	"ink": Color("070a18"),
}

const POWERUP_COLORS := [Color("5ff3ff"), Color("2f8bff"), Color("b06cff"), Color("ff4f9a"),
	Color("ffab2e"), Color("ffe14f"), Color("63ff9c"), Color("ff5a5a")]


func _ready() -> void:
	_make_placeholder()
	_load_fonts()
	_load_digits()
	theme = _build_theme()


func _make_placeholder() -> void:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 0.6))
	placeholder = ImageTexture.create_from_image(img)


func _load_fonts() -> void:
	font_head = _load_font(FONT_DIR + "Kenney Future Narrow.ttf")
	font_body = _load_font(FONT_DIR + "Cairo.ttf")
	if font_head == null or font_body == null:
		push_warning("Fonts missing, UI will use the default font.")
		font_head = ThemeDB.fallback_font
		font_body = ThemeDB.fallback_font
		return
	# Arabic / full unicode fallback so translated text always renders.
	if font_head != font_body:
		font_head.fallbacks = [font_body]


func _load_font(path: String) -> FontFile:
	# Imported fonts are FontFile resources; works the same in the editor and in exports.
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is FontFile:
			return (res as FontFile).duplicate() as FontFile
	# fallback for loose files (e.g. when running from source without a cache)
	var f := FontFile.new()
	f.data = FileAccess.get_file_as_bytes(path)
	if f.data.is_empty():
		return null
	return f


func _load_digits() -> void:
	digits.clear()
	for i in 10:
		var d: Texture2D = load(DIG_DIR + str(i) + ".png")
		digits.append(d)


## Fetch a texture by short name. "ui/foo.png" -> art/ui, "particles/x.png" -> art/sprites/particles.
func t(name: String) -> Texture2D:
	if tex.has(name):
		return tex[name]
	var path := name
	if path.begins_with("ui/"):
		path = UI_DIR + path.substr(3)
	elif path.begins_with("d/"):
		path = DIG_DIR + path.substr(2) + ".png"
	else:
		path = SPR_DIR + path
	var res: Texture2D = null
	if ResourceLoader.exists(path):
		res = load(path) as Texture2D
	if res == null:
		push_warning("Missing texture: " + path)
		res = placeholder
	tex[name] = res
	return res


func pick(arr: Array) -> String:
	if arr.is_empty():
		return "player_ship.png"
	return arr[randi() % arr.size()]


func font(size: int, big: bool = false) -> Font:
	return font_head if big else font_body


## Soft radial glow texture (pure GradientTexture2D, no shader needed).
func glow(color: Color, softness: float = 1.0) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(color.r, color.g, color.b, 0.9))
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	g.add_point(clampf(0.35 * softness, 0.05, 0.9), Color(color.r, color.g, color.b, 0.35))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 128
	gt.height = 128
	return gt


func label(text: String, size: int = 18, color: Color = Color.WHITE, big: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(size, big))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func nine_slice(path: String, margin: int = 18) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = t(path)
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


func panel_style(color: Color = Color(0.06, 0.1, 0.22, 0.86), border: Color = Color("5ff3ff")) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = Color(border.r, border.g, border.b, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.shadow_color = Color(border.r, border.g, border.b, 0.18)
	sb.shadow_size = 12
	return sb


func _build_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font_body
	th.default_font_size = 18

	var normal := nine_slice("ui/classic_button_rectangle_depth_gloss.png", 22)
	normal.content_margin_left = 26
	normal.content_margin_right = 26
	normal.content_margin_top = 12
	normal.content_margin_bottom = 14
	normal.modulate_color = Color(0.72, 0.86, 1.0)

	var hover := normal.duplicate() as StyleBoxTexture
	hover.modulate_color = Color(1, 1, 1)

	var pressed := normal.duplicate() as StyleBoxTexture
	pressed.modulate_color = Color(0.55, 0.68, 0.85)

	var disabled := normal.duplicate() as StyleBoxTexture
	disabled.modulate_color = Color(0.4, 0.45, 0.55)

	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("focus", "Button", hover)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_color("font_color", "Button", Color(0.05, 0.1, 0.2))
	th.set_color("font_hover_color", "Button", Color(1, 1, 1))
	th.set_color("font_pressed_color", "Button", Color(0.8, 0.95, 1))
	th.set_color("font_focus_color", "Button", Color(1, 1, 1))
	th.set_font("font", "Button", font_head)
	th.set_font_size("font_size", "Button", 26)
	th.set_constant("outline_size", "Button", 0)

	th.set_stylebox("panel", "PanelContainer", panel_style())
	th.set_stylebox("panel", "Panel", panel_style())
	return th
