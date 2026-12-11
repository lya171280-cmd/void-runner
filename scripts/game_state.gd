extends Node
## GameState — global run data, settings, BILINGUAL text (Arabic / English) and best score.

const SAVE_PATH := "user://void_runner.cfg"

var locale: String = "ar"
var best_score: int = 0
var best_wave: int = 0
var last_score: int = 0
var last_wave: int = 0

# run data
var score: int = 0
var wave: int = 1
var kills: int = 0
var combo: int = 0
var comboTimer: float = 0.0
var max_combo: int = 0
var picked_powerups: int = 0
var enemies_killed_by_type: Dictionary = {}

var ios: bool = false
var gameplay_scale: float = 1.0
var _cfg := ConfigFile.new()

var PALETTES := {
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
	"navy": Color("0b1130"),
}

const POWERUP_COLORS := [Color("5ff3ff"), Color("2f8bff"), Color("b06cff"), Color("ff4f9a"),
	Color("ffab2e"), Color("ffe14f"), Color("63ff9c"), Color("ff5a5a")]

const STRINGS := {
	"ar": {
		"title": "هارب الفراغ",
		"subtitle": "VOID RUNNER",
		"start": "ابدأ اللعب",
		"play": "ابدأ",
		"resume": "متابعة",
		"retry": "مرة أخرى",
		"menu": "القائمة",
		"options": "الإعدادات",
		"credits": "الاعتمادات",
		"back": "رجوع",
		"quit": "خروج",
		"paused": "إيقاف مؤقت",
		"game_over": "انتهت اللعبة",
		"score": "النقاط",
		"best": "الأفضل",
		"wave": "الموجة",
		"kills": "التدمير",
		"combo": "متتالية",
		"hardest": "أصعب موجة",
		"hint_move": "حركة: WASD أو الأسهم أو السحب",
		"hint_shoot": "إطلاق: مسافة أو السحب",
		"hint_bomb": "قنبلة: X",
		"hint_pause": "إيقاف: P أو ESC",
		"hint_touch": "اسحب للحركة · إطلاق تلقائي · زر ❚❚ للإيقاف",
		"wave_clear": "موجة مكتملة!",
		"wave_bonus": "مكافأة إضافية",
		"shield": "درع",
		"rapid": "إطلاق سريع",
		"triple": "طلقات ثلاثية",
		"life": "حياة إضافية",
		"bomb": "قنبلة",
		"bomb_ready": "قنبلة جاهزة",
		"boss": "زعيم",
		"warning": "تحذير!",
		"new_best": "رقم قياسي جديد!",
		"language": "اللغة",
		"music": "الموسيقى",
		"sfx": "المؤثرات",
		"on": "مفعل",
		"off": "مغلق",
		"fullscreen": "شاشة كاملة",
		"loading": "جار التحميل",
		"press_any": "اضغط للبدء",
		"made_with": "صُنع بمحرك Godot وأصول Kenney المجانية",
		"powerups": "التقاطات التعزيز",
		"combo_max": "أعلى متتالية",
		"continue_hint": "اضغط ابدأ للمحاولة من جديد",
		"enemy": "عدو",
		"level": "المرحلة",
		"time": "الوقت",
	},
	"en": {
		"title": "VOID RUNNER",
		"subtitle": "هارب الفراغ",
		"start": "START",
		"play": "PLAY",
		"resume": "RESUME",
		"retry": "RETRY",
		"menu": "MENU",
		"options": "OPTIONS",
		"credits": "CREDITS",
		"back": "BACK",
		"quit": "QUIT",
		"paused": "PAUSED",
		"game_over": "GAME OVER",
		"score": "SCORE",
		"best": "BEST",
		"wave": "WAVE",
		"kills": "KILLS",
		"combo": "COMBO",
		"hardest": "BEST WAVE",
		"hint_move": "Move: WASD / Arrows / Drag",
		"hint_shoot": "Shoot: Space / Drag",
		"hint_bomb": "Bomb: X",
		"hint_pause": "Pause: P / ESC",
		"hint_touch": "Drag to move · auto-fire · ❚❚ to pause",
		"wave_clear": "WAVE CLEAR!",
		"wave_bonus": "BONUS",
		"shield": "SHIELD",
		"rapid": "RAPID FIRE",
		"triple": "TRIPLE SHOT",
		"life": "EXTRA LIFE",
		"bomb": "BOMB",
		"bomb_ready": "BOMB READY",
		"boss": "BOSS",
		"warning": "WARNING!",
		"new_best": "NEW HIGH SCORE!",
		"language": "Language",
		"music": "Music",
		"sfx": "SFX",
		"on": "ON",
		"off": "OFF",
		"fullscreen": "Fullscreen",
		"loading": "LOADING",
		"press_any": "PRESS TO START",
		"made_with": "Made with Godot + free Kenney CC0 assets",
		"powerups": "POWER-UPS",
		"combo_max": "MAX COMBO",
		"continue_hint": "Press START to try again",
		"enemy": "ENEMY",
		"level": "LEVEL",
		"time": "TIME",
	},
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_config()
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		ios = true
	# any real touchscreen means we show touch-first controls
	if DisplayServer.is_touchscreen_available():
		ios = true


func tr2(key: String) -> String:
	var table: Dictionary = STRINGS.get(locale, STRINGS["ar"])
	return table.get(key, key)


func toggle_locale() -> String:
	locale = "en" if locale == "ar" else "ar"
	save_config()
	return locale


func is_rtl() -> bool:
	return locale == "ar"


func reset_run() -> void:
	score = 0
	wave = 1
	kills = 0
	combo = 0
	comboTimer = 0.0
	max_combo = 0
	picked_powerups = 0
	enemies_killed_by_type.clear()


func load_config() -> void:
	_cfg = ConfigFile.new()
	var err := _cfg.load(SAVE_PATH)
	if err == OK:
		best_score = int(_cfg.get_value("scores", "best_score", 0))
		best_wave = int(_cfg.get_value("scores", "best_wave", 0))
		locale = String(_cfg.get_value("settings", "locale", "ar"))
		master_music_on = bool(_cfg.get_value("settings", "music", true))
		master_sfx_on = bool(_cfg.get_value("settings", "sfx", true))
		fullscreen_on = bool(_cfg.get_value("settings", "fullscreen", false))
	if not STRINGS.has(locale):
		locale = "ar"


var master_music_on: bool = true
var master_sfx_on: bool = true
var fullscreen_on: bool = false


func save_config() -> void:
	_cfg.set_value("scores", "best_score", best_score)
	_cfg.set_value("scores", "best_wave", best_wave)
	_cfg.set_value("settings", "locale", locale)
	_cfg.set_value("settings", "music", master_music_on)
	_cfg.set_value("settings", "sfx", master_sfx_on)
	_cfg.set_value("settings", "fullscreen", fullscreen_on)
	_cfg.save(SAVE_PATH)


func commit_run() -> bool:
	last_score = score
	last_wave = wave
	var is_best := score > best_score
	if score > best_score:
		best_score = score
	if wave > best_wave:
		best_wave = wave
	save_config()
	return is_best


func add_score(amount: int) -> void:
	score += amount


func bump_combo() -> void:
	combo += 1
	comboTimer = 2.3
	if combo > max_combo:
		max_combo = combo


func tick_combo(delta: float) -> void:
	if combo > 0:
		comboTimer -= delta
		if comboTimer <= 0.0:
			combo = 0


func combo_multiplier() -> float:
	return 1.0 + minf(combo, 30) * 0.1


func stars_for_score(s: int) -> int:
	if s >= 15000:
		return 3
	if s >= 6000:
		return 2
	if s >= 1500:
		return 1
	return 0
