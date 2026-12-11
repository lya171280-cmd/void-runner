extends Node2D
## Main — menu / options / credits / pause / game-over flow and the touch controls.

const VW := 960.0
const VH := 540.0

enum Screen { MENU, PLAYING, PAUSED, GAMEOVER, OPTIONS, CREDITS }

var screen: int = Screen.MENU
var game: Node = null
var ui_root: Control = null
var ui_layer: CanvasLayer
var screen_layer: CanvasLayer
var backdrop: Node2D
var bgm_layer: CanvasLayer
var title_mount: Node2D
var drag_active: bool = false
var drag_pointer: int = -1


func _ready() -> void:
	randomize()
	_setup_viewport()
	backdrop = Node2D.new()
	backdrop.z_index = -200
	add_child(backdrop)
	var sf := Starfield.new()
	backdrop.add_child(sf)

	bgm_layer = CanvasLayer.new()
	bgm_layer.layer = 20
	add_child(bgm_layer)

	# menus / pause / game-over live on a higher canvas so they always cover the arena
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 30
	add_child(ui_layer)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE  # let touches/mouse reach the arena
	ui_root.theme = Assets.theme
	ui_layer.add_child(ui_root)

	# the starfield covers the whole device (any aspect), so no letterbox filler is needed
	var vp0 := get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func() -> void:
		var vps := get_viewport().get_visible_rect().size
		if backdrop and is_instance_valid(backdrop):
			backdrop.get_child(0).call("fit_to", vps)
	)
	backdrop.get_child(0).call("fit_to", vp0)

	go_menu(true)
	Sfx.master_volume = 0.85 if GameState.master_sfx_on else 0.0
	if not FileAccess.file_exists(GameState.SAVE_PATH):
		_pick_language()


func _pick_language() -> void:
	var layer := CanvasLayer.new()
	layer.name = "LangLayer"
	layer.layer = 30
	add_child(layer)
	var root := Control.new()
	root.theme = Assets.theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.88)
	dim.size = Vector2(VW, VH)
	root.add_child(dim)
	var title := _label("اختر اللغة  ·  Choose language", 34, Assets.palette["cyan"], true)
	title.position = Vector2(0, 170)
	title.size = Vector2(VW, 60)
	root.add_child(title)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	box.position = Vector2(VW * 0.5 - 270, 270)
	root.add_child(box)
	for pair in [["العربية", "ar"], ["English", "en"]]:
		var b := _button(String(pair[0]), 28)
		b.custom_minimum_size = Vector2(250, 70)
		var code := String(pair[1])
		b.pressed.connect(func() -> void:
			GameState.locale = code
			GameState.save_config()
			get_window().title = "Void Runner — " + GameState.tr2("title")
			layer.queue_free()
			go_menu()
		)
		box.add_child(b)


func _setup_viewport() -> void:
	# keep the 960x540 arena constant while filling the window
	var win := get_window()
	win.title = "Void Runner — " + GameState.tr2("title")
	if GameState.fullscreen_on:
		win.mode = Window.MODE_FULLSCREEN


var _drag_target: Vector2 = Vector2.ZERO


func _process(_delta: float) -> void:
	# touch / mouse drag steering (forwarded to the player, which resolves movement)
	if screen != Screen.PLAYING or game == null or not is_instance_valid(game):
		return
	var p = game.get("player")
	if p != null and is_instance_valid(p) and bool(p.get("alive")) == true:
		p.set("drag_active", drag_active)
		if drag_active:
			p.set("drag_target", _drag_target)


func _input(event: InputEvent) -> void:
	# Steering must be read here, not in _unhandled_input: touch events get consumed by
	# the menu/HUD Controls before they reach unhandled input.
	if screen != Screen.PLAYING:
		return
	if GameState.ios:
		return  # phones steer with the thumb-stick owned by game.gd
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			drag_active = true
			drag_pointer = st.index
			_drag_target = _clamp_player(st.position)
		elif drag_pointer == st.index:
			drag_active = false
			drag_pointer = -1
	elif event is InputEventScreenDrag:
		if drag_active:
			_drag_target = _clamp_player((event as InputEventScreenDrag).position)
	elif event is InputEventMouseMotion:
		if not GameState.ios and drag_active:
			_drag_target = _clamp_player((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		if GameState.ios:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				drag_active = true
				_drag_target = _clamp_player(mb.position)
			else:
				drag_active = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if screen == Screen.PLAYING:
			pause_game()
		elif screen == Screen.PAUSED:
			resume_game()


func _clamp_player(pos: Vector2) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	# gameplay uses the real viewport as the arena, so steering is in screen pixels there
	if GameState.ios and screen == Screen.PLAYING:
		return Vector2(clampf(pos.x, 44.0, vp.x - 44.0), clampf(pos.y - 46.0, 140.0, vp.y - 44.0))
	var scale := minf(vp.x / VW, vp.y / VH)
	if scale <= 0.0:
		scale = 1.0
	var origin := Vector2((vp.x - VW * scale) * 0.5, (vp.y - VH * scale) * 0.5)
	var p := (pos - origin) / scale
	# lift a little so the finger doesn't hide the ship
	p.y -= 52.0
	return Vector2(clampf(p.x, 34, VW - 34), clampf(p.y, 40, VH - 30))


func _root_box() -> Control:
	## A 960x540 letterbox centred on the real screen: pays off on 20:9 phones.
	var vp := get_viewport().get_visible_rect().size
	var box := Control.new()
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.position = Vector2((vp.x - VW) * 0.5, (vp.y - VH) * 0.5)
	box.size = Vector2(VW, VH)
	UIBox = box
	return box


var UIBox: Control


func _clear_ui() -> void:
	for c in ui_root.get_children():
		c.queue_free()


func _label(text: String, size: int = 18, color: Color = Color.WHITE, big: bool = true,
		align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Assets.label(text, size, color, big)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _button(text: String, size: int = 26) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(250, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func() -> void: Sfx.play("ui_click", -4.0))
	return b


# =================================================================== MENU
func go_menu(first: bool = false) -> void:
	screen = Screen.MENU
	_teardown_game()
	_clear_ui()
	_set_frame_visible(true)
	var root := _root_box()
	ui_root.add_child(root)

	# ---- title block
	var title := _label(GameState.tr2("title"), 66, Assets.palette["cyan"], true)
	title.position = Vector2(0, 40)
	title.size = Vector2(VW, 84)
	title.add_theme_color_override("font_shadow_color", Color(0.1, 0.6, 0.9, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 6)
	title.add_theme_constant_override("shadow_offset_x", 0)
	root.add_child(title)

	var sub := _label(GameState.tr2("subtitle"), 22, Assets.palette["pink"], true)
	sub.position = Vector2(0, 126)
	sub.size = Vector2(VW, 34)
	sub.add_theme_color_override("font_shadow_color", Color(0.6, 0.1, 0.4, 0.5))
	root.add_child(sub)

	# floating hero ship
	var ship_holder := Control.new()
	ship_holder.position = Vector2(VW * 0.5 - 160, 172)
	ship_holder.size = Vector2(320, 120)
	root.add_child(ship_holder)
	var ship := TextureRect.new()
	ship.texture = Assets.t("player_ship.png")
	ship.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ship.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ship.position = Vector2(120, 0)
	ship.size = Vector2(96, 76)
	ship_holder.add_child(ship)
	# escort enemies drifting by
	for i in 3:
		var en := TextureRect.new()
		en.texture = Assets.t(["enemy_scout.png", "ufo_green.png", "enemy_fighter.png"][i])
		en.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		en.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		en.size = Vector2(56, 44)
		en.position = Vector2(-60 + i * 320, 26 if i != 1 else 52)
		ship_holder.add_child(en)
		var tw := en.create_tween().set_loops()
		tw.tween_property(en, "position:y", en.position.y + 10, 1.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(en, "position:y", en.position.y, 1.6).set_trans(Tween.TRANS_SINE)
	var ftw := ship.create_tween().set_loops()
	ftw.tween_property(ship, "position:y", 12.0, 1.4).set_trans(Tween.TRANS_SINE)
	ftw.tween_property(ship, "position:y", 0.0, 1.4).set_trans(Tween.TRANS_SINE)

	# ---- buttons
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.position = Vector2(VW * 0.5 - 125, 318)
	box.size = Vector2(250, 200)
	root.add_child(box)

	var b_start := _button(GameState.tr2("start"), 30)
	b_start.pressed.connect(start_game)
	box.add_child(b_start)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var b_opt := _button(GameState.tr2("options"), 20)
	b_opt.custom_minimum_size = Vector2(120, 50)
	b_opt.pressed.connect(go_options)
	row.add_child(b_opt)
	var b_cred := _button(GameState.tr2("credits"), 20)
	b_cred.custom_minimum_size = Vector2(120, 50)
	b_cred.pressed.connect(func() -> void: Sfx.play("ui_click", -4.0); go_credits())
	row.add_child(b_cred)

	# ---- best score panel
	var best_panel := PanelContainer.new()
	best_panel.add_theme_stylebox_override("panel", Assets.panel_style(Color(0.04, 0.07, 0.18, 0.8), Assets.palette["purple"]))
	best_panel.position = Vector2(22, 22)
	root.add_child(best_panel)
	var bv := VBoxContainer.new()
	best_panel.add_child(bv)
	bv.add_child(_label(GameState.tr2("best"), 15, Assets.palette["purple"], true, HORIZONTAL_ALIGNMENT_LEFT))
	bv.add_child(_label(str(GameState.best_score), 30, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT))
	bv.add_child(_label(GameState.tr2("hardest") + ": " + str(GameState.best_wave), 14, Assets.palette["cyan"], false, HORIZONTAL_ALIGNMENT_LEFT))

	# ---- toggles (top-left, under the best-score card so they never run off a phone screen)
	var topbar := HBoxContainer.new()
	topbar.add_theme_constant_override("separation", 6)
	topbar.position = Vector2(18, 250)
	topbar.size = Vector2(280, 40)
	root.add_child(topbar)
	topbar.add_child(_mini_toggle(GameState.locale.to_upper(), func() -> void:
		GameState.toggle_locale()
		get_window().title = "Void Runner — " + GameState.tr2("title")
		go_menu()
	))
	topbar.add_child(_mini_toggle("MUS", func() -> void:
		GameState.master_music_on = not GameState.master_music_on
		GameState.save_config()
		if GameState.master_music_on:
			Sfx.play_music("music_menu", 0.3)
		else:
			Sfx.stop_music(0.2)
		go_menu()
	))
	topbar.add_child(_mini_toggle("FX", func() -> void:
		GameState.master_sfx_on = not GameState.master_sfx_on
		GameState.save_config()
		Sfx.master_volume = 0.85 if GameState.master_sfx_on else 0.0
		Sfx.play("ui_switch", -4.0)
	))
	topbar.add_child(_mini_toggle("FS", func() -> void:
		GameState.fullscreen_on = not GameState.fullscreen_on
		GameState.save_config()
		get_window().mode = Window.MODE_FULLSCREEN if GameState.fullscreen_on else Window.MODE_WINDOWED
		Sfx.play("ui_switch", -4.0)
	))

	# ---- hints footer
	var hint_text := GameState.tr2("hint_touch") if GameState.ios else (GameState.tr2("hint_move") + "   •   " + GameState.tr2("hint_bomb") + "   •   " + GameState.tr2("hint_pause"))
	var hints := _label(hint_text, 16, Assets.palette["white"].darkened(0.15), false)
	hints.position = Vector2(0, VH - 56)
	hints.size = Vector2(VW, 24)
	hints.modulate.a = 0.85
	root.add_child(hints)
	var made := _label(GameState.tr2("made_with"), 13, Color(1, 1, 1, 0.45), false)
	made.position = Vector2(0, VH - 28)
	made.size = Vector2(VW, 20)
	root.add_child(made)

	# animated title bob
	var ttw := title.create_tween().set_loops()
	ttw.tween_property(title, "modulate", Color(1.08, 1.08, 1.08, 1.0), 1.8).set_trans(Tween.TRANS_SINE)
	ttw.tween_property(title, "modulate", Color.WHITE, 1.8).set_trans(Tween.TRANS_SINE)

	if GameState.master_music_on:
		Sfx.play_music("music_menu", 0.8)
	else:
		Sfx.stop_music(0.3)
	_setup_title_swarm(root)


func _mini_toggle(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(46, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b


func _setup_title_swarm(root: Control) -> void:
	# little decorative swarm of kenney critters floating around the title
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = Vector2(0, 0)
	holder.size = Vector2(VW, VH)
	root.add_child(holder)
	var names := ["ext_ship_01.png", "ext_ship_02.png", "ext_ship_04.png", "astronaut_01.png", "astronaut_02.png",
		"rocket_01.png", "meteor_small.png", "station_03.png", "building_01.png", "simple_ship.png",
		"pu_shield.png", "badge_star.png", "ext_meteor_01.png", "ufo_yellow.png"]
	for i in names.size():
		var tr := TextureRect.new()
		tr.texture = Assets.t(names[i])
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sz := 22.0 + float(i % 4) * 8.0
		tr.size = Vector2(sz, sz)
		tr.pivot_offset = Vector2(sz, sz) * 0.5
		var left_side := i % 2 == 0
		var col := i / 2
		# keep the flock clear of the best-score card (top-left) and of the buttons in the middle
		var x := 24.0 + (col % 2) * 58.0 if left_side else VW - 44.0 - (col % 2) * 58.0
		var y := 290.0 + (col / 2) * 74.0 + (i % 3) * 10.0
		if left_side and col < 2:
			y = 262.0 + (col % 2) * 60.0 + (i % 3) * 10.0
		tr.position = Vector2(x, y)
		tr.modulate = Color(1, 1, 1, 0.34)
		holder.add_child(tr)
		var tw := tr.create_tween().set_loops()
		var t := 1.6 + (i % 4) * 0.35
		tw.tween_property(tr, "position:y", tr.position.y - 12, t).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(tr, "rotation", 0.25, t).set_trans(Tween.TRANS_SINE)
		tw.tween_property(tr, "position:y", tr.position.y, t).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(tr, "rotation", -0.25, t).set_trans(Tween.TRANS_SINE)


func _teardown_game() -> void:
	if game and is_instance_valid(game):
		game.queue_free()
	game = null


# =================================================================== GAME
func _set_frame_visible(_on: bool) -> void:
	pass


func start_game() -> void:
	_teardown_game()
	_clear_ui()
	_set_frame_visible(false)
	Sfx.play("ui_confirm", -3.0)
	Sfx.play("warp", -6.0)
	screen = Screen.PLAYING
	game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	game.game_over.connect(_on_game_over)


func _on_game_over() -> void:
	screen = Screen.GAMEOVER
	if game and is_instance_valid(game):
		var hud = game.get("hud_layer")
		if hud:
			hud.visible = false
	show_game_over()


func pause_game() -> void:
	if screen != Screen.PLAYING or game == null:
		return
	screen = Screen.PAUSED
	get_tree().paused = true
	game.process_mode = Node.PROCESS_MODE_DISABLED
	Sfx.play("ui_switch", -4.0)
	var layer := CanvasLayer.new()
	layer.name = "PauseLayer"
	layer.layer = 15
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.06, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.size = Vector2(VW, VH)
	layer.add_child(dim)
	var root := Control.new()
	root.theme = Assets.theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var title := _label(GameState.tr2("paused"), 56, Assets.palette["cyan"], true)
	title.position = Vector2(0, 120)
	title.size = Vector2(VW, 80)
	root.add_child(title)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.position = Vector2(VW * 0.5 - 125, 240)
	box.size = Vector2(250, 200)
	root.add_child(box)
	var b_resume := _button(GameState.tr2("resume"))
	b_resume.pressed.connect(resume_game)
	box.add_child(b_resume)
	var b_menu := _button(GameState.tr2("menu"), 22)
	b_menu.pressed.connect(func() -> void:
		get_tree().paused = false
		layer.queue_free()
		go_menu()
	)
	box.add_child(b_menu)


func resume_game() -> void:
	get_tree().paused = false
	screen = Screen.PLAYING
	if game and is_instance_valid(game):
		game.process_mode = Node.PROCESS_MODE_INHERIT
	var l := get_node_or_null("PauseLayer")
	if l:
		l.queue_free()
	Sfx.play("ui_select", -4.0)


func show_game_over() -> void:
	_clear_ui()
	_set_frame_visible(true)
	var root := _root_box()
	ui_root.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.08, 0.72)
	dim.position = Vector2.ZERO
	dim.size = Vector2(VW, VH)
	root.add_child(dim)

	var is_best := GameState.last_score >= GameState.best_score and GameState.last_score > 0
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.position = Vector2(VW * 0.5 - 300, 10)
	col.size = Vector2(600, VH - 20)
	root.add_child(col)

	var title := _label(GameState.tr2("game_over"), 46 if not GameState.ios else 38, Assets.palette["pink"], true)
	title.custom_minimum_size = Vector2(600, 52)
	col.add_child(title)

	if is_best:
		var nb := _label(GameState.tr2("new_best"), 21, Assets.palette["yellow"], true)
		nb.custom_minimum_size = Vector2(600, 26)
		col.add_child(nb)
		var tw := nb.create_tween().set_loops()
		tw.tween_property(nb, "modulate:a", 0.35, 0.6)
		tw.tween_property(nb, "modulate:a", 1.0, 0.6)

	# star badges
	var badge_row := HBoxContainer.new()
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_theme_constant_override("separation", 14)
	badge_row.custom_minimum_size = Vector2(600, 42)
	col.add_child(badge_row)
	var stars := GameState.stars_for_score(GameState.last_score)
	for i in 3:
		var ic := TextureRect.new()
		ic.texture = Assets.t("badge_star.png")
		ic.custom_minimum_size = Vector2(40, 40)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color(1, 1, 1, 1) if i < stars else Color(0.3, 0.35, 0.45, 0.5)
		badge_row.add_child(ic)
		if i < stars:
			ic.scale = Vector2.ZERO
			var tw2 := ic.create_tween()
			tw2.tween_property(ic, "scale", Vector2.ONE, 0.35).set_delay(0.25 + i * 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var panel := PanelContainer.new()
	var ps := Assets.panel_style(Color(0.05, 0.08, 0.2, 0.92), Assets.palette["cyan"])
	ps.content_margin_top = 8
	ps.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size = Vector2(600, 168)
	col.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 0)
	panel.add_child(grid)
	var rows := [
		[GameState.tr2("score"), str(GameState.last_score)],
		[GameState.tr2("best"), str(GameState.best_score)],
		[GameState.tr2("wave"), str(GameState.last_wave)],
		[GameState.tr2("kills"), str(GameState.kills)],
		[GameState.tr2("combo_max"), str(GameState.max_combo)],
		[GameState.tr2("powerups"), str(GameState.picked_powerups)],
	]
	for r in rows:
		var k := _label(String(r[0]), 19, Assets.palette["cyan"], false, HORIZONTAL_ALIGNMENT_LEFT)
		k.custom_minimum_size = Vector2(250, 24)
		grid.add_child(k)
		var v := _label(String(r[1]), 21, Color.WHITE, true, HORIZONTAL_ALIGNMENT_RIGHT)
		v.custom_minimum_size = Vector2(250, 24)
		grid.add_child(v)

	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size = Vector2(600, 54)
	col.add_child(box)
	var b_retry := _button(GameState.tr2("retry"), 24)
	b_retry.custom_minimum_size = Vector2(230, 52)
	b_retry.pressed.connect(start_game)
	box.add_child(b_retry)
	var b_menu := _button(GameState.tr2("menu"), 24)
	b_menu.custom_minimum_size = Vector2(230, 52)
	b_menu.pressed.connect(func() -> void: go_menu())
	box.add_child(b_menu)


# =================================================================== OPTIONS
func go_options() -> void:
	screen = Screen.OPTIONS
	_clear_ui()
	var root := _root_box()
	ui_root.add_child(root)
	var title := _label(GameState.tr2("options"), 52, Assets.palette["cyan"], true)
	title.position = Vector2(0, 46)
	title.size = Vector2(VW, 70)
	root.add_child(title)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Assets.panel_style())
	panel.position = Vector2(VW * 0.5 - 280, 118)
	panel.custom_minimum_size = Vector2(560, 280)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	v.add_child(_option_row(GameState.tr2("language"), GameState.locale.to_upper(), func() -> void:
		GameState.toggle_locale()
		go_options()
	))
	v.add_child(_option_row(GameState.tr2("music"), GameState.tr2("on") if GameState.master_music_on else GameState.tr2("off"), func() -> void:
		GameState.master_music_on = not GameState.master_music_on
		GameState.save_config()
		if GameState.master_music_on:
			Sfx.play_music("music_menu", 0.3)
		else:
			Sfx.stop_music(0.2)
		go_options()
	))
	v.add_child(_option_row(GameState.tr2("sfx"), GameState.tr2("on") if GameState.master_sfx_on else GameState.tr2("off"), func() -> void:
		GameState.master_sfx_on = not GameState.master_sfx_on
		GameState.save_config()
		Sfx.master_volume = 0.85 if GameState.master_sfx_on else 0.0
		Sfx.play("ui_switch", -4.0)
		go_options()
	))
	v.add_child(_option_row(GameState.tr2("fullscreen"), GameState.tr2("on") if GameState.fullscreen_on else GameState.tr2("off"), func() -> void:
		GameState.fullscreen_on = not GameState.fullscreen_on
		GameState.save_config()
		get_window().mode = Window.MODE_FULLSCREEN if GameState.fullscreen_on else Window.MODE_WINDOWED
		go_options()
	))
	var opt_hint := (GameState.tr2("hint_touch") + "\n" + GameState.tr2("hint_pause")) if GameState.ios else (GameState.tr2("hint_move") + "\n" + GameState.tr2("hint_bomb") + "   •   " + GameState.tr2("hint_pause"))
	var hints := _label(opt_hint, 15, Color(1, 1, 1, 0.55), false)
	hints.custom_minimum_size = Vector2(0, 46)
	v.add_child(hints)

	var back := _button(GameState.tr2("back"))
	back.custom_minimum_size = Vector2(250, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void: go_menu())
	v.add_child(back)


func _option_row(name_text: String, value_text: String, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.custom_minimum_size = Vector2(520, 46)
	var l := _label(name_text, 22, Color.WHITE, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.custom_minimum_size = Vector2(300, 40)
	row.add_child(l)
	var b := _button(value_text, 20)
	b.custom_minimum_size = Vector2(180, 44)
	b.pressed.connect(cb)
	row.add_child(b)
	return row


# =================================================================== CREDITS
func go_credits() -> void:
	screen = Screen.CREDITS
	_clear_ui()
	var root := _root_box()
	ui_root.add_child(root)
	var title := _label(GameState.tr2("credits"), 46, Assets.palette["purple"], true)
	title.position = Vector2(0, 24)
	title.size = Vector2(VW, 60)
	root.add_child(title)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Assets.panel_style(Color(0.04, 0.06, 0.16, 0.9), Assets.palette["purple"]))
	panel.position = Vector2(28, 88)
	panel.custom_minimum_size = Vector2(430, 372)
	root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 344)
	panel.add_child(scroll)
	var text := _label("", 16, Color.WHITE, false, HORIZONTAL_ALIGNMENT_LEFT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(390, 0)
	text.text = """VOID RUNNER  ·  هارب الفراغ
v1.0 — Godot 4 (GL Compatibility)

ART (CC0) — Kenney.nl
• Space Shooter Remastered
• Space Shooter Extension
• Simple Space
• Planets
• Explosion Pack
• Particle Pack
• Smoke Particles
• UI Pack
• UI Pack - Sci-Fi

SOUND (CC0) — Kenney.nl
• Sci-Fi Sounds
• Interface Sounds
• Music Jingles

FONTS
• Kenney Future / Future Narrow (CC0)
• Cairo — SIL Open Font License

All game art & audio: Creative Commons Zero
(public domain) by Kenney Vleugels.
Thanks Kenney!  kenney.nl

Code, design & Arabic localization: Arena.ai
Made with the Godot Engine."""
	scroll.add_child(text)

	# asset showcase montage (proves the full library is shipped in the project)
	var grid_mount := Control.new()
	grid_mount.position = Vector2(478, 90)
	grid_mount.size = Vector2(456, 366)
	root.add_child(grid_mount)
	var clip := Control.new()
	clip.clip_contents = true
	clip.size = Vector2(456, 366)
	grid_mount.add_child(clip)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	clip.add_child(grid)
	var showcase: Array = []
	showcase.append_array(["ext_ship_01.png", "ext_ship_02.png", "ext_ship_03.png", "ext_ship_04.png",
		"ext_ship_05.png", "enemy_scout.png", "enemy_fighter.png", "enemy_heavy.png",
		"player_ship.png", "player_ship_alt.png", "player_ship_alt2.png", "player_green.png",
		"ufo_red.png", "ufo_blue.png", "ufo_green.png", "ufo_yellow.png",
		"meteor_big.png", "meteor_med.png", "meteor_small.png", "meteor_tiny.png",
		"station_01.png", "station_02.png", "station_03.png", "station_04.png",
		"astronaut_01.png", "astronaut_02.png", "rocket_01.png", "building_01.png",
		"pu_shield.png", "pu_rapid.png", "pu_triple.png", "pu_life.png",
		"pu_blue.png", "pu_green.png", "pu_yellow.png", "pu_red.png",
		"badge_bolt.png", "badge_shield.png", "badge_star.png", "shield_ring.png",
		"laser_player.png", "laser_green.png", "laser_enemy.png", "missile_enemy.png",
		"simple_ship.png", "simple_enemy.png", "simple_station.png", "simple_meteor.png",
		"simple_star_large.png", "simple_effect_purple.png", "fx_star1.png", "fx_speed.png",
		"particles/star_01.png", "particles/spark_01.png", "particles/light_01.png", "particles/muzzle_02.png"])
	for i in range(2, 10):
		showcase.append("planets/planet_%d.png" % (i - 2))
	showcase.append_array(["explosion/reg_0.png", "explosion/reg_4.png", "explosion/reg_8.png",
		"smoke/expl_0.png", "smoke/expl_4.png", "puff/puff_00.png", "puff/puff_12.png",
		"flame/fire_00.png", "flame/fire_10.png", "ui/glassPanel.png", "ui/metalPanel_blue.png",
		"ui/bar_blue_mid.png", "ui/dotWhite.png", "ui/life.png", "ui/button_blue.png"])
	for name in showcase:
		var tr := TextureRect.new()
		tr.texture = Assets.t(name)
		tr.custom_minimum_size = Vector2(52, 52)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		grid.add_child(tr)
	var credit_hint := _label("Kenney CC0 library preview", 14, Color(1, 1, 1, 0.5), false)
	credit_hint.position = Vector2(478, 462)
	credit_hint.size = Vector2(456, 20)
	root.add_child(credit_hint)

	var back := _button(GameState.tr2("back"))
	back.position = Vector2(28, 478)
	back.custom_minimum_size = Vector2(200, 46)
	back.size = Vector2(200, 46)
	back.pressed.connect(func() -> void: go_menu())
	root.add_child(back)
