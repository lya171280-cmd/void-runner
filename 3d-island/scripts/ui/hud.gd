class_name Hud
extends CanvasLayer
## In-game HUD.
##
## Layout rules that fix the old overlap bug:
##  * everything lives inside a `SafeArea` MarginContainer that is inset by the
##    device notch (DisplayServer.get_display_safe_area);
##  * top bar is one HBoxContainer with three cells (left stats, centre toast,
##    right stats) so the pause button can never sit on top of the shell text;
##  * no manual scaling — anchors + containers + `theme_override` sizes only.

signal pause_pressed
signal jump_pressed
signal dash_pressed
signal jump_released
signal dash_released

const MIN_TOUCH := 96.0

var root: Control
var safe: MarginContainer
var top_bar: HBoxContainer
var left_col: VBoxContainer
var right_col: VBoxContainer
var score_value: Label
var shells_value: Label
var stage_value: Label
var time_value: Label
var time_bar: ProgressBar
var best_value: Label
var toast: Label
var guide: Label
var guide_label: Label
var stick: VirtualStick
var jump_btn: TouchActionButton
var dash_btn: TouchActionButton
var pause_btn: Button
var fps_label: Label

var hint_panel: PanelContainer
var hint_label: Label
var _toast_tw: Tween
var _hint_tw: Tween = null
var _scale_factor := 1.0
var _keyed: Array[Dictionary] = []
var _best_shown := 0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

	root = Control.new()
	root.name = "Root"
	# Arabic text renders right-to-left on its own; the *layout* must stay LTR
	# or the joystick would jump to the right thumb and jump to the left one.
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	safe = MarginContainer.new()
	safe.name = "SafeArea"
	safe.layout_direction = Control.LAYOUT_DIRECTION_LTR
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(safe)
	_apply_safe_area()

	_build_top_bar()
	_build_toast()
	_build_guide()
	_build_controls()
	_build_fps()

	GameSettings.changed.connect(_on_settings_changed)
	_apply_control_scale()


func _apply_safe_area() -> void:
	var d := 18
	var area := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.x > 0 and win.y > 0:
		# convert pixels to UI units (the viewport is 1920x1080 canvas_items)
		var vp := get_viewport().get_visible_rect().size
		var sx := vp.x / float(win.x)
		var sy := vp.y / float(win.y)
		var left := int(maxf(0.0, area.position.x) * sx)
		var top := int(maxf(0.0, area.position.y) * sy)
		var right := int(maxf(0.0, win.x - area.end.x) * sx)
		var bottom := int(maxf(0.0, win.y - area.end.y) * sy)
		safe.add_theme_constant_override("margin_left", maxi(d, left))
		safe.add_theme_constant_override("margin_top", maxi(d, top + 12))
		safe.add_theme_constant_override("margin_right", maxi(d, right))
		safe.add_theme_constant_override("margin_bottom", maxi(d, bottom))
	else:
		safe.add_theme_constant_override("margin_left", d)
		safe.add_theme_constant_override("margin_top", d + 8)
		safe.add_theme_constant_override("margin_right", d)
		safe.add_theme_constant_override("margin_bottom", d)


# ------------------------------------------------------------------ top bar
func _build_top_bar() -> void:
	var col := VBoxContainer.new()
	col.name = "TopStack"
	col.set_anchors_preset(Control.PRESET_TOP_WIDE)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	safe.add_child(col)

	top_bar = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.layout_direction = Control.LAYOUT_DIRECTION_LTR
	top_bar.add_theme_constant_override("separation", 18)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top_bar)

	# --- left: score + shells, stacked and right-aligned inside one card
	var left_card := UITheme.panel(UITheme.C_CARD, 20)
	left_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top_bar.add_child(left_card)
	left_col = UITheme.column(2)
	left_card.add_child(left_col)

	var score_row := UITheme.row(10)
	left_col.add_child(score_row)
	_title(score_row, "HUD_SCORE", 24, UITheme.C_SUN)
	score_value = UITheme.label("0", 40, UITheme.C_WHITE)
	score_row.add_child(score_value)

	var shells_row := UITheme.row(10)
	left_col.add_child(shells_row)
	_title(shells_row, "HUD_SHELLS", 22, Color(1.0, 0.72, 0.86))
	shells_value = UITheme.label("0/0", 28, UITheme.C_WHITE)
	shells_row.add_child(shells_value)

	# --- centre spacer keeps the two stat cards pinned to the corners
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	# --- right: stage + timer
	var right_card := UITheme.panel(UITheme.C_CARD, 20)
	right_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	top_bar.add_child(right_card)
	right_col = UITheme.column(2)
	right_card.add_child(right_col)

	var stage_row := UITheme.row(10)
	stage_row.alignment = BoxContainer.ALIGNMENT_END
	right_col.add_child(stage_row)
	_title(stage_row, "HUD_STAGE", 24, UITheme.C_MUTED)
	stage_value = UITheme.label("1/3", 40, UITheme.C_WHITE)
	stage_row.add_child(stage_value)

	var time_row := UITheme.row(10)
	time_row.alignment = BoxContainer.ALIGNMENT_END
	right_col.add_child(time_row)
	_title(time_row, "HUD_TIME", 22, UITheme.C_MUTED)
	time_value = UITheme.label("0:00", 30, UITheme.C_WHITE)
	time_row.add_child(time_value)

	time_bar = ProgressBar.new()
	time_bar.custom_minimum_size = Vector2(240, 10)
	time_bar.show_percentage = false
	time_bar.max_value = 1.0
	time_bar.value = 1.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.35)
	bg.set_corner_radius_all(5)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.85, 0.55)
	fill.set_corner_radius_all(5)
	time_bar.add_theme_stylebox_override("background", bg)
	time_bar.add_theme_stylebox_override("fill", fill)
	right_col.add_child(time_bar)

	best_value = UITheme.label("", 18, Color(1, 1, 1, 0.55))
	best_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	left_col.add_child(best_value)


# ------------------------------------------------------------------ toast
func _build_toast() -> void:
	toast = UITheme.label("", 52, UITheme.C_SUN, 10)
	toast.name = "Toast"
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.offset_left = -480
	toast.offset_right = 480
	toast.offset_top = 150
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.modulate.a = 0.0
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast)


## Objective arrow: a small ▲ that points at the target and shows metres,
## pushed to the screen edge when the target is off-camera.
func _build_guide() -> void:
	guide = UITheme.label("▲", 46, UITheme.C_SUN, 8)
	guide.layout_direction = Control.LAYOUT_DIRECTION_LTR
	guide.name = "GuideArrow"
	guide.size = Vector2(56, 56)
	guide.pivot_offset = Vector2(28, 28)
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	guide.z_index = 50
	guide.visible = false
	root.add_child(guide)

	guide_label = UITheme.label("", 20, UITheme.C_WHITE, 6)
	guide_label.name = "GuideDistance"
	guide_label.size = Vector2(130, 26)
	guide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_label.z_index = 50
	guide_label.visible = false
	root.add_child(guide_label)


# ------------------------------------------------------------------ controls
func _build_controls() -> void:
	# joystick zone: the whole bottom-left quadrant, so the thumb never has to
	# aim at a fixed circle
	stick = VirtualStick.new()
	stick.name = "Stick"
	stick.base_radius = 130.0
	stick.knob_radius = 58.0
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stick.anchor_right = 0.45
	stick.anchor_top = 0.55
	stick.offset_left = 0
	stick.offset_top = 0
	stick.offset_right = 0
	stick.offset_bottom = 0
	stick.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(stick)

	jump_btn = TouchActionButton.new()
	jump_btn.name = "JumpButton"
	jump_btn.action = "jump"
	jump_btn.glyph = "▲"
	jump_btn.caption = tr("BTN_JUMP")
	jump_btn.accent = UITheme.C_JUMP
	jump_btn.radius = 104.0
	jump_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.anchor_left = 1.0
	jump_btn.anchor_top = 1.0
	jump_btn.anchor_right = 1.0
	jump_btn.anchor_bottom = 1.0
	jump_btn.offset_left = -260
	jump_btn.offset_top = -290
	jump_btn.offset_right = -60
	jump_btn.offset_bottom = -90
	jump_btn.size = Vector2(200, 200)
	jump_btn.pressed_edge.connect(func() -> void: jump_pressed.emit())
	jump_btn.released_edge.connect(func() -> void: jump_released.emit())
	root.add_child(jump_btn)

	dash_btn = TouchActionButton.new()
	dash_btn.name = "DashButton"
	dash_btn.action = "dash"
	dash_btn.glyph = "»"
	dash_btn.caption = tr("BTN_DASH")
	dash_btn.accent = UITheme.C_DASH
	dash_btn.radius = 82.0
	dash_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dash_btn.anchor_left = 1.0
	dash_btn.anchor_top = 1.0
	dash_btn.anchor_right = 1.0
	dash_btn.anchor_bottom = 1.0
	dash_btn.offset_left = -470
	dash_btn.offset_top = -250
	dash_btn.offset_right = -306
	dash_btn.offset_bottom = -86
	dash_btn.size = Vector2(164, 164)
	dash_btn.pressed_edge.connect(func() -> void: dash_pressed.emit())
	dash_btn.released_edge.connect(func() -> void: dash_released.emit())
	root.add_child(dash_btn)

	# pause lives in the top-right corner of the safe area, away from stats
	pause_btn = UITheme.button(tr("HUD_PAUSE"), UITheme.C_PAUSE, Vector2(150, 66), 26)
	pause_btn.name = "PauseButton"
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.anchor_left = 1.0
	pause_btn.anchor_right = 1.0
	pause_btn.offset_left = -170
	pause_btn.offset_top = 200
	pause_btn.offset_right = -20
	pause_btn.offset_bottom = 266
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	root.add_child(pause_btn)


func _build_fps() -> void:
	fps_label = UITheme.label("", 18, Color(1, 1, 1, 0.5), 4)
	fps_label.name = "FPS"
	fps_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fps_label.offset_left = 20
	fps_label.offset_top = -40
	fps_label.visible = GameSettings.show_fps
	root.add_child(fps_label)


func _apply_control_scale() -> void:
	_scale_factor = GameSettings.control_scale
	for c: Control in [stick, jump_btn, dash_btn]:
		if c == null:
			continue
		c.scale = Vector2(_scale_factor, _scale_factor)
		if c is VirtualStick:
			(c as VirtualStick).base_radius = 130.0 * _scale_factor
		elif c is TouchActionButton:
			(c as TouchActionButton).radius = (104.0 if c == jump_btn else 82.0) * _scale_factor


func _on_settings_changed(section: String, _key: String) -> void:
	if section == "input":
		_apply_control_scale()
	if section in ["ui", "video"]:
		refresh_texts()


# ------------------------------------------------------------------ api


## Static label bound to a translation key, so refresh_texts() can re-translate.
func _title(parent: Container, key: String, size: int, color: Color) -> Label:
	var l := UITheme.label(tr(key), size, color)
	parent.add_child(l)
	_keyed.append({"label": l, "key": key})
	return l


func refresh_texts() -> void:
	for entry in _keyed:
		var l: Label = entry["label"]
		if is_instance_valid(l):
			l.text = tr(String(entry["key"]))
	if jump_btn:
		jump_btn.caption = tr("BTN_JUMP")
	if dash_btn:
		dash_btn.caption = tr("BTN_DASH")
	if pause_btn:
		pause_btn.text = tr("HUD_PAUSE")
	if best_value:
		best_value.text = "%s %d" % [tr("HUD_BEST"), _best_shown]


func set_stats(score: int, shells: int, total: int, stage: int, stages: int) -> void:
	score_value.text = str(score)
	shells_value.text = "%d/%d" % [shells, total]
	stage_value.text = "%d/%d" % [stage, stages]


func set_time(seconds_left: float, total: float) -> void:
	var s := maxi(0, int(ceil(seconds_left)))
	time_value.text = "%d:%02d" % [s / 60, s % 60]
	var ratio := clampf(seconds_left / maxf(total, 1.0), 0.0, 1.0)
	time_bar.value = ratio
	var fill := time_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill:
		fill.bg_color = Color(0.35, 0.85, 0.55) if ratio > 0.35 else Color(0.94, 0.42, 0.34)
	time_value.label_settings.font_color = Color(1, 0.55, 0.45) if ratio < 0.2 else UITheme.C_WHITE


func set_best(value: int) -> void:
	_best_shown = value
	best_value.text = "%s %d" % [tr("HUD_BEST"), value]


func set_dash_cooldown(ratio: float) -> void:
	if dash_btn:
		dash_btn.set_cooldown(1.0 - ratio)


func show_toast(text: String, color := UITheme.C_SUN) -> void:
	toast.text = text
	toast.label_settings.font_color = color
	toast.modulate.a = 1.0
	toast.scale = Vector2(0.9, 0.9)
	toast.pivot_offset = toast.size * 0.5
	if _toast_tw and _toast_tw.is_valid():
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.set_parallel(true)
	_toast_tw.tween_property(toast, "scale", Vector2.ONE, 0.16)
	_toast_tw.tween_interval(0.9)
	_toast_tw.tween_property(toast, "modulate:a", 0.0, 0.4)


## Multi-line story/level hint (Dialogue Manager text). Sits under the toast so
## both can be seen at once, fades out on its own.
func show_hint(text: String, hold := 4.2) -> void:
	if hint_panel == null:
		_build_hint_panel()
	hint_label.text = text
	hint_panel.visible = true
	hint_panel.modulate.a = 0.0
	if _hint_tw and _hint_tw.is_valid():
		_hint_tw.kill()
	_hint_tw = create_tween()
	_hint_tw.tween_property(hint_panel, "modulate:a", 1.0, 0.25)
	_hint_tw.tween_interval(hold)
	_hint_tw.tween_property(hint_panel, "modulate:a", 0.0, 0.5)


func _build_hint_panel() -> void:
	hint_panel = PanelContainer.new()
	hint_panel.name = "HintPanel"
	hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_panel.anchor_left = 0.5
	hint_panel.anchor_right = 0.5
	hint_panel.offset_left = -420
	hint_panel.offset_right = 420
	hint_panel.offset_top = -250
	hint_panel.offset_bottom = -190
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.13, 0.2, 0.82)
	sb.border_color = UITheme.C_SUN
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(14)
	hint_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(hint_panel)
	hint_label = UITheme.label("", 34, Color(1, 1, 1), 4)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_panel.add_child(hint_label)


func clear_toast() -> void:
	toast.modulate.a = 0.0


## Place the arrow toward `target` given the camera and viewport.
func update_guide(cam: Camera3D, target_pos: Vector3, metres: float, on_screen_ok := true) -> void:
	if guide == null or cam == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var sp := cam.unproject_position(target_pos)
	var behind := cam.is_position_behind(target_pos)
	var centre := vp * 0.5
	var dir := sp - centre
	if behind:
		dir = -dir
	if dir.length() < 0.001:
		dir = Vector2(0, 1)
	var margin := 130.0
	var inside := (
		on_screen_ok
		and not behind
		and sp.x > margin
		and sp.y > margin + 120.0
		and sp.x < vp.x - margin
		and sp.y < vp.y - margin - 120.0
	)
	var pos := sp
	if not inside:
		var radius := minf(vp.x, vp.y) * 0.34
		pos = centre + dir.normalized() * radius
	guide.visible = true
	guide_label.visible = true
	guide.position = pos - Vector2(28, 28)
	guide.rotation = dir.angle() - PI * 0.5
	guide.modulate = Color(1, 1, 1, 0.95 if inside else 0.75)
	guide_label.text = "%dم" % int(round(metres))
	guide_label.position = pos + Vector2(-65, 40)


func hide_guide() -> void:
	if guide:
		guide.visible = false
	if guide_label:
		guide_label.visible = false


func set_playing(playing: bool) -> void:
	for c: Control in [stick, jump_btn, dash_btn, pause_btn]:
		if c:
			c.visible = playing
	if not playing:
		hide_guide()
		clear_toast()
		# a level hint must not hang over the pause / settings card
		if hint_panel and is_instance_valid(hint_panel):
			if _hint_tw and _hint_tw.is_valid():
				_hint_tw.kill()
			hint_panel.visible = false


func _process(_delta: float) -> void:
	if fps_label and fps_label.visible:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
