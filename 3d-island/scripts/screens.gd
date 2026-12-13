class_name ScreenStack
extends CanvasLayer
## Full-screen menus (main menu, pause, settings, stage clear, game over).
## Built from containers so it adapts to every aspect ratio and avoids the
## hard-coded pixel positions the old overlay used.

signal start_pressed
signal resume_pressed
signal restart_pressed
signal menu_pressed
signal next_pressed
signal retry_pressed
signal language_toggled
signal settings_changed_key(key: String)

var root: Control
var safe: MarginContainer
var current := ""
var _settings_return := "menu"
var dim: ColorRect
var panel_holder: CenterContainer

var _tween: Tween = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

	root = Control.new()
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)

	dim = ColorRect.new()
	dim.color = Color(0.02, 0.07, 0.13, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	safe = MarginContainer.new()
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_safe()
	root.add_child(safe)

	panel_holder = CenterContainer.new()
	panel_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(panel_holder)


func _apply_safe() -> void:
	var area := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	var vp := get_viewport().get_visible_rect().size
	var pad := 40
	if win.x > 0 and win.y > 0:
		var sx := vp.x / float(win.x)
		var sy := vp.y / float(win.y)
		pad = maxi(pad, int(maxf(area.position.x * sx, area.position.y * sy)) + 20)
	safe.add_theme_constant_override("margin_left", pad)
	safe.add_theme_constant_override("margin_right", pad)
	safe.add_theme_constant_override("margin_top", pad)
	safe.add_theme_constant_override("margin_bottom", pad)


# ------------------------------------------------------------------ helpers
func _clear_panel() -> void:
	for c in panel_holder.get_children():
		c.queue_free()


func _begin(title_key: String, subtitle := "", narrow := false) -> VBoxContainer:
	root.visible = true
	_clear_panel()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel", UITheme.panel_box(Color(0.03, 0.12, 0.20, 0.94), 34, 36)
	)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size = Vector2(
		minf(880.0 if narrow else 980.0, get_viewport().get_visible_rect().size.x * 0.92), 0
	)
	panel_holder.add_child(card)

	# Scrollable body: on a 16:9 phone in landscape the settings screen and the
	# longer result cards used to overflow the safe area, which pushed the
	# "continue"/"retry" buttons off-screen. A ScrollContainer keeps every
	# action reachable with a thumb swipe; it only scrolls when it has to.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	card.add_child(scroll)

	var col := UITheme.column(16)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	# A ScrollContainer reports a tiny minimum height of its own, which would
	# collapse the card to an empty bar; fit it to the content once the caller
	# has filled the column (deferred, so it runs after every row is added).
	_fit_card.call_deferred(card, scroll, col)

	var title := UITheme.label(tr(title_key), 56, UITheme.C_SUN, 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	if subtitle != "":
		var sub := UITheme.label(subtitle, 26, UITheme.C_MUTED, 4)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(sub)
	col.add_child(_hairline())

	# entrance animation
	card.pivot_offset = Vector2(490, 10)
	card.scale = Vector2(0.94, 0.94)
	card.modulate.a = 0.0
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(card, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	_tween.tween_property(card, "modulate:a", 1.0, 0.16)
	return col


## Thin divider used between card sections.
func _hairline() -> Control:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.12)
	line.custom_minimum_size = Vector2(0, 2)
	return line


func hide_all() -> void:
	current = ""
	root.visible = false
	_clear_panel()


# ------------------------------------------------------------------ screens
func show_menu() -> void:
	current = "menu"
	var col := _begin("MENU_TITLE", tr("MENU_SUBTITLE"))

	var stats := UITheme.row(40)
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(stats)
	stats.add_child(
		UITheme.label("%s: %d" % [tr("MENU_BEST"), GameSettings.best_score], 26, UITheme.C_MUTED, 5)
	)
	stats.add_child(
		UITheme.label(
			"%s: %d" % [tr("MENU_STAGE_UNLOCKED"), GameSettings.best_stage], 26, UITheme.C_MUTED, 5
		)
	)

	var play := UITheme.button(tr("MENU_PLAY"), UITheme.C_OK, Vector2(520, 116), 42)
	play.name = "PlayButton"
	play.pressed.connect(func() -> void: start_pressed.emit())
	_wrap(col, play)

	var row := UITheme.row(24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	var settings := UITheme.button(tr("MENU_SETTINGS"), UITheme.C_DASH, Vector2(300, 84), 30)
	settings.name = "SettingsButton"
	settings.pressed.connect(show_settings)
	row.add_child(settings)
	var quit := UITheme.button(tr("MENU_QUIT"), UITheme.C_PAUSE, Vector2(220, 84), 30)
	quit.pressed.connect(func() -> void: get_tree().quit())
	row.add_child(quit)

	_credit(col)


func show_pause() -> void:
	current = "pause"
	var col := _begin("PAUSE_TITLE")
	var resume := UITheme.button(tr("PAUSE_RESUME"), UITheme.C_OK, Vector2(460, 104), 38)
	resume.name = "ResumeButton"
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	_wrap(col, resume)
	var restart := UITheme.button(tr("PAUSE_RESTART"), UITheme.C_DASH, Vector2(460, 88), 30)
	restart.pressed.connect(func() -> void: restart_pressed.emit())
	_wrap(col, restart)
	var settings := UITheme.button(tr("PAUSE_SETTINGS"), UITheme.C_PAUSE, Vector2(460, 88), 30)
	settings.pressed.connect(show_settings)
	_wrap(col, settings)
	var menu := UITheme.button(tr("PAUSE_MENU"), Color(0.45, 0.3, 0.35), Vector2(460, 88), 30)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	_wrap(col, menu)


func show_settings() -> void:
	current = "settings"
	root.visible = true
	_clear_panel()

	var vp_size := get_viewport().get_visible_rect().size
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel", UITheme.panel_box(Color(0.03, 0.12, 0.20, 0.94), 34, 28)
	)
	card.custom_minimum_size = Vector2(minf(960.0, vp_size.x * 0.9), minf(880.0, vp_size.y * 0.92))
	card.layout_direction = Control.LAYOUT_DIRECTION_LTR
	panel_holder.add_child(card)

	var outer := UITheme.column(12)
	card.add_child(outer)

	var title := UITheme.label(tr("SET_TITLE"), 52, UITheme.C_SUN, 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(title)
	outer.add_child(_hairline())

	# only the rows scroll; title and the back button stay put on small phones
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.layout_direction = Control.LAYOUT_DIRECTION_LTR
	outer.add_child(scroll)

	var col := UITheme.column(14)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)

	col.add_child(_section(tr("SET_AUDIO")))
	col.add_child(
		_slider_row(
			tr("SET_MASTER"),
			GameSettings.master_volume,
			func(v: float) -> void: GameSettings.set_volume("master", v)
		)
	)
	col.add_child(
		_slider_row(
			tr("SET_MUSIC"),
			GameSettings.music_volume,
			func(v: float) -> void: GameSettings.set_volume("music", v)
		)
	)
	col.add_child(
		_slider_row(
			tr("SET_SFX"),
			GameSettings.sfx_volume,
			func(v: float) -> void: GameSettings.set_volume("sfx", v)
		)
	)

	col.add_child(_section(tr("SET_VIDEO")))
	var quality_row := UITheme.row(18)
	col.add_child(quality_row)
	quality_row.add_child(UITheme.label(tr("SET_QUALITY"), 28, UITheme.C_WHITE, 5))
	var qspacer := Control.new()
	qspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quality_row.add_child(qspacer)
	var qbox := OptionButton.new()
	qbox.add_theme_font_override("font", UITheme.font())
	qbox.add_theme_font_size_override("font_size", 26)
	qbox.add_item(tr("QUALITY_LOW"), 0)
	qbox.add_item(tr("QUALITY_MEDIUM"), 1)
	qbox.add_item(tr("QUALITY_HIGH"), 2)
	qbox.selected = GameSettings.quality
	qbox.item_selected.connect(func(idx: int) -> void: GameSettings.set_quality(idx))
	qbox.custom_minimum_size = Vector2(300, 58)
	quality_row.add_child(qbox)

	col.add_child(_section(tr("SET_CONTROLS")))
	var haptics := UITheme.check(tr("SET_HAPTICS"), GameSettings.haptics)
	haptics.toggled.connect(func(on: bool) -> void: GameSettings.set_haptics(on))
	col.add_child(haptics)
	var invert := UITheme.check(tr("SET_INVERT"), GameSettings.invert_camera)
	invert.toggled.connect(func(on: bool) -> void: GameSettings.set_invert_camera(on))
	col.add_child(invert)
	col.add_child(
		_slider_row(
			tr("SET_SIZE"),
			GameSettings.control_scale,
			func(v: float) -> void: GameSettings.set_control_scale(v),
			0.8,
			1.35
		)
	)

	col.add_child(_section(tr("SET_LANG")))
	var lang_row := UITheme.row(18)
	col.add_child(lang_row)
	var ar := UITheme.button("العربية", Color(0.25, 0.6, 0.45), Vector2(240, 70), 28)
	ar.pressed.connect(
		func() -> void:
			GameSettings.set_language("ar")
			language_toggled.emit()
			show_settings()
	)
	lang_row.add_child(ar)
	var en := UITheme.button("English", Color(0.25, 0.45, 0.7), Vector2(240, 70), 28)
	en.pressed.connect(
		func() -> void:
			GameSettings.set_language("en")
			language_toggled.emit()
			show_settings()
	)
	lang_row.add_child(en)

	var about := UITheme.label("Island Hopper 3D • v3d-island-1.1.0", 22, UITheme.C_MUTED, 4)
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(about)

	outer.add_child(_hairline())
	var back := UITheme.button(tr("SET_BACK"), UITheme.C_PAUSE, Vector2(360, 84), 32)
	back.name = "BackButton"
	back.pressed.connect(
		func() -> void:
			if current == "settings":
				if _settings_return == "menu":
					show_menu()
				else:
					show_pause()
	)
	_wrap(outer, back)


func show_settings_from(where: String) -> void:
	_settings_return = where
	show_settings()


## Generic, apology-free result screen used for both "stage clear" and
## "time up". `title_key` is a locale key, so nothing is English-only.
func show_result(
	title_key: String, stage_name: String, score: int, time_left: float, is_last: bool
) -> void:
	current = "clear"
	var col := _begin(title_key, stage_name)
	# one stat per line: a single mixed Arabic/Latin string re-orders confusingly
	var info := UITheme.label("%s: %d" % [tr("HUD_SCORE"), score], 30, UITheme.C_MUTED, 6)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(info)
	var time_line := UITheme.label(
		"%s: %d" % [tr("MSG_STAGE_TIME"), int(time_left)], 26, UITheme.C_MUTED, 4
	)
	time_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(time_line)
	var b := UITheme.button(
		tr("CLEAR_NEXT") if not is_last else tr("FINISH_TITLE"), UITheme.C_OK, Vector2(520, 108), 38
	)
	b.name = "NextButton"
	b.pressed.connect(func() -> void: next_pressed.emit())
	_wrap(col, b)


func show_finish(score: int, record: bool) -> void:
	current = "finish"
	var col := _begin("FINISH_TITLE")
	if record:
		var rec := UITheme.label(tr("MSG_RECORD"), 32, UITheme.C_SUN, 6)
		rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(rec)
	var s := UITheme.label("%s: %d" % [tr("FINISH_SCORE"), score], 40, UITheme.C_WHITE, 8)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(s)
	var b := UITheme.button(tr("GAMEOVER_MENU"), UITheme.C_OK, Vector2(420, 100), 34)
	b.pressed.connect(func() -> void: menu_pressed.emit())
	_wrap(col, b)


func show_game_over(reason_key: String, score: int, record: bool) -> void:
	current = "over"
	var col := _begin("GAMEOVER_TITLE", tr(reason_key))
	if record:
		var rec := UITheme.label(tr("MSG_RECORD"), 30, UITheme.C_SUN, 6)
		rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(rec)
	var s := UITheme.label("%s: %d" % [tr("HUD_SCORE"), score], 38, UITheme.C_WHITE, 8)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(s)
	var retry := UITheme.button(tr("GAMEOVER_RETRY"), UITheme.C_OK, Vector2(460, 104), 36)
	retry.name = "RetryButton"
	retry.pressed.connect(func() -> void: retry_pressed.emit())
	_wrap(col, retry)
	var menu := UITheme.button(tr("GAMEOVER_MENU"), UITheme.C_PAUSE, Vector2(340, 84), 30)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	_wrap(col, menu)


## Sizes the scroll body to its content, capped to the safe viewport. Content
## shorter than the screen renders at natural size (no scrollbar); taller
## content scrolls instead of pushing buttons off-screen.
func _fit_card(card: Control, scroll: ScrollContainer, col: Control) -> void:
	if not is_instance_valid(card) or not is_instance_valid(scroll) or not is_instance_valid(col):
		return
	var content := col.get_combined_minimum_size().y
	var cap := get_viewport().get_visible_rect().size.y * 0.80
	scroll.custom_minimum_size.y = minf(content, cap)


# ------------------------------------------------------------------ widgets
func _wrap(col: VBoxContainer, c: Control) -> void:
	var centre := CenterContainer.new()
	centre.add_child(c)
	col.add_child(centre)


func _section(text: String) -> Control:
	var l := UITheme.label(text, 30, UITheme.C_SUN, 5)
	var box := VBoxContainer.new()
	box.add_child(HSeparator.new())
	box.add_child(l)
	return box


func _slider_row(
	text: String, value: float, on_change: Callable, min_v := 0.0, max_v := 1.0
) -> Control:
	var row := UITheme.row(20)
	var l := UITheme.label(text, 28, UITheme.C_WHITE, 5)
	l.custom_minimum_size = Vector2(300, 0)
	row.add_child(l)
	var s := UITheme.slider(min_v, max_v, value)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(360, 44)
	row.add_child(s)
	var val := UITheme.label(
		"%d%%" % int(round(value * 100.0 if max_v <= 1.5 else value * 100.0)),
		24,
		UITheme.C_MUTED,
		4
	)
	val.custom_minimum_size = Vector2(90, 0)
	row.add_child(val)
	s.value_changed.connect(
		func(v: float) -> void:
			on_change.call(v)
			val.text = "%d%%" % int(round(v * 100.0 if max_v <= 1.5 else v * 100.0))
	)
	return row


func _credit(col: VBoxContainer) -> void:
	var c := UITheme.label("أصول Fab — استخدام شخصي  •  Godot 4.8", 20, Color(1, 1, 1, 0.45), 4)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(c)


func _input(event: InputEvent) -> void:
	if not root.visible:
		return
	if event.is_action_pressed("pause"):
		if current == "pause":
			resume_pressed.emit()
		get_viewport().set_input_as_handled()
