extends Node3D
## DRIFT VALLEY — open-valley drift racing. 90 s per run: score points by sliding,
## chain drifts into combos, keep the flow and beat your best.

const RUN_TIME := 90.0

var track: Node3D
var car: Node3D
var camera: Camera3D
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO

var running := false
var time_left := RUN_TIME
var score := 0
var best_score := 0
var combo := 0
var combo_timer := 0.0
var max_combo := 0
var drift_time := 0.0
var car_pos := Vector2.ZERO
var car_speed := 0.0
var car_drifting := false

var hud: CanvasLayer
var ui_base: Control
var hud_root: Control
var overlay: Control
var score_label: Label
var time_label: Label
var speed_label: Label
var combo_label: Label
var drift_label: Label
var bar: ProgressBar
var big_text: Label
var touch_gas := 0.0
var touch_steer := 0.0
var touch_drift := false
var touch_boost := false
var steering_knob: Panel

var sfx_cache := {}
var sfx_players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer


func _ready() -> void:
	randomize()
	_setup_audio()
	_build_env()
	_build_track()
	_build_car()
	_build_camera()
	_build_hud()
	show_menu()

# ------------------------------------------------------------------ audio
func _setup_audio() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -15.0
	add_child(music)
	for n in ["hit_metal", "explosion_small", "shield_on"]:
		var path: String = "res://assets/audio/" + n + ".ogg"
		if ResourceLoader.exists(path):
			sfx_cache[n] = load(path)
	if ResourceLoader.exists("res://assets/audio/pickup.wav"):
		sfx_cache["pickup"] = load("res://assets/audio/pickup.wav")


func play_music(file: String) -> void:
	var path: String = "res://assets/audio/" + file
	if ResourceLoader.exists(path):
		music.stream = load(path)
		music.play()


func play_sfx(n: String, pitch_var := 0.08) -> void:
	if not sfx_cache.has(n):
		return
	for p in sfx_players:
		if not p.playing:
			p.stream = sfx_cache[n]
			p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
			p.volume_db = -9.0
			p.play()
			return


# ------------------------------------------------------------------ world
func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.10, 0.22, 0.46)
	psm.sky_horizon_color = Color(0.70, 0.58, 0.46)
	psm.ground_horizon_color = Color(0.55, 0.55, 0.45)
	psm.ground_bottom_color = Color(0.16, 0.2, 0.16)
	psm.sun_angle_max = 20.0
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.24
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.78, 0.66)
	env.fog_density = 0.0006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.3
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.rotation_degrees = Vector3(-42, 32, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.45
	fill.light_color = Color(0.6, 0.75, 1.0)
	fill.rotation_degrees = Vector3(-18, -140, 0)
	add_child(fill)


func _build_track() -> void:
	track = Node3D.new()
	track.set_script(load("res://scripts/track.gd"))
	add_child(track)
	track.call("build")


func _build_car() -> void:
	car = Node3D.new()
	car.set_script(load("res://scripts/car.gd"))
	add_child(car)
	var start: Vector3 = track.offset_point(track.points.size() - 12, 0.0)
	var tan: Vector3 = track.tangents[track.points.size() - 12]
	car.call("setup", self, "res://assets/models/cars/ZF_Car_07_Ravelle_Tempest.fbx",
		Vector2(start.x, start.z), atan2(tan.x, tan.z) + PI)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.near = 0.4
	camera.far = 1200.0
	add_child(camera)
	cam_pos = Vector3(0, 8, 12)


# ------------------------------------------------------------------ helpers
func is_on_road(pos: Vector3) -> bool:
	var idx: int = track.nearest_index(pos)
	var p: Vector3 = track.points[idx]
	return Vector2(pos.x - p.x, pos.z - p.z).length() < 10.0


func car_updated(c: Node3D, pos: Vector2, kmh: float, drifting: bool) -> void:
	car_pos = pos
	car_speed = kmh
	car_drifting = drifting


# ------------------------------------------------------------------ run
func start_run() -> void:
	score = 0
	combo = 0
	max_combo = 0
	combo_timer = 0.0
	drift_time = 0.0
	time_left = RUN_TIME
	var start: Vector3 = track.offset_point(track.points.size() - 12, 0.0)
	var tan: Vector3 = track.tangents[track.points.size() - 12]
	car.call("reset", Vector2(start.x, start.z), atan2(tan.x, tan.z) + PI)
	var back := Vector3(tan.x, 0, tan.z) * -11.0 + Vector3(0, 6.0, 0)
	cam_pos = Vector3(start.x, 0, start.z) + back
	cam_look = Vector3(start.x, 1.0, start.z)
	overlay.visible = false
	hud_root.visible = true
	running = true
	play_music("music_game.ogg")
	_big("انطلق!")


func _physics_process(delta: float) -> void:
	if running:
		time_left -= delta
		if is_on_road(car.global_position) == false:
			var idx: int = track.nearest_index(car.global_position)
			var cp: Vector3 = track.points[idx]
			if Vector2(car.global_position.x - cp.x, car.global_position.z - cp.z).length() > 40.0:
				var tan2: Vector3 = track.tangents[idx]
				car.call("reset", Vector2(cp.x, cp.z), atan2(-tan2.x, -tan2.z))
				_big("رجعت للمسار")
		if combo > 0:
			combo_timer -= delta
			if combo_timer <= 0.0:
				# bank the combo when the drift stops
				_save_combo()
		if car_drifting:
			drift_time += delta
			combo_timer = 1.6
			combo += int(maxf(car_speed * delta * 0.22, 1.0))
		if time_left <= 0.0:
			time_left = 0.0
			_finish()
	_update_camera(delta)
	_update_hud()


func _save_combo() -> void:
	if combo > 0:
		score += combo * 10
		if combo > max_combo:
			max_combo = combo
		combo = 0
		play_sfx("pickup")


func _finish() -> void:
	_save_combo()
	if score > best_score:
		best_score = score
	running = false
	play_music("music_gameover.ogg")
	show_results()


func _update_camera(delta: float) -> void:
	if car == null:
		return
	var yaw: float = car.get("yaw")
	var speed_t := clampf(car_speed / 150.0, 0.0, 1.0)
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var target_pos: Vector3 = car.global_position + back * (7.6 + speed_t * 3.0) + Vector3(0, 4.0 + speed_t * 1.0, 0)
	cam_pos = cam_pos.lerp(target_pos, clampf(delta * 5.0, 0.0, 1.0))
	camera.global_position = cam_pos
	var look_target: Vector3 = car.global_position - back * 7.0 + Vector3(0, 1.1, 0)
	cam_look = cam_look.lerp(look_target, clampf(delta * 6.0, 0.0, 1.0))
	camera.look_at(cam_look, Vector3.UP)
	camera.fov = lerpf(camera.fov, 62.0 + speed_t * 12.0, delta * 2.5)


func _update_hud() -> void:
	score_label.text = _fmt_num(score + combo * 10)
	time_label.text = "%d" % int(ceil(time_left))
	speed_label.text = str(int(car_speed))
	bar.value = time_left / RUN_TIME * 100.0
	if combo > 1:
		combo_label.text = "x%d  كومبو" % combo
		combo_label.modulate.a = 1.0
	else:
		combo_label.modulate.a = 0.0
	drift_label.modulate.a = 1.0 if car_drifting else 0.0


func _fmt_num(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out


func _big(text: String) -> void:
	big_text.text = text
	big_text.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(big_text, "modulate:a", 0.0, 0.6)


# ------------------------------------------------------------------ HUD
func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 9
	ls.outline_color = Color(0, 0, 0, 0.8)
	l.label_settings = ls
	return l


func _big_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(290, 74)
	b.add_theme_font_size_override("font_size", 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = 18
	sb.corner_radius_top_right = 18
	sb.corner_radius_bottom_left = 18
	sb.corner_radius_bottom_right = 18
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate() as StyleBoxFlat
	hv.bg_color = color.lightened(0.2)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	return b


func _round_panel(color: Color, size: Vector2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = int(size.y / 2)
	sb.corner_radius_top_right = int(size.y / 2)
	sb.corner_radius_bottom_left = int(size.y / 2)
	sb.corner_radius_bottom_right = int(size.y / 2)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(1, 1, 1, 0.45)
	p.add_theme_stylebox_override("panel", sb)
	p.size = size
	p.custom_minimum_size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	ui_base = Control.new()
	ui_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(ui_base)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_base.add_child(hud_root)
	var root := hud_root

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_top = 16
	top.offset_right = -24
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var left := VBoxContainer.new()
	top.add_child(left)
	left.add_child(_label("النقاط", 16, Color(1.0, 0.85, 0.45)))
	score_label = _label("0", 42, Color.WHITE)
	left.add_child(score_label)
	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 8)
	left.add_child(spd_row)
	speed_label = _label("0", 30, Color(0.75, 0.95, 1.0))
	spd_row.add_child(speed_label)
	var km := _label("كم/سا", 15, Color(0.6, 0.8, 0.95))
	spd_row.add_child(km)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var right := VBoxContainer.new()
	top.add_child(right)
	var tl := _label("الوقت", 16, Color(0.7, 0.95, 1.0))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(tl)
	time_label = _label("90", 42, Color.WHITE)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(time_label)

	bar = ProgressBar.new()
	bar.max_value = 100
	bar.value = 100
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 24
	bar.offset_top = 92
	bar.offset_right = -24
	bar.offset_bottom = 104
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.55, 0.15)
	fill.corner_radius_top_left = 5
	fill.corner_radius_top_right = 5
	fill.corner_radius_bottom_left = 5
	fill.corner_radius_bottom_right = 5
	bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.12, 0.16, 0.6)
	bg.corner_radius_top_left = 5
	bg.corner_radius_top_right = 5
	bg.corner_radius_bottom_left = 5
	bg.corner_radius_bottom_right = 5
	bar.add_theme_stylebox_override("background", bg)
	root.add_child(bar)

	combo_label = _label("", 34, Color(1.0, 0.6, 0.2))
	combo_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	combo_label.position = Vector2(0, 130)
	combo_label.size = Vector2(960, 50)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(combo_label)
	drift_label = _label("دريفت!", 40, Color(0.55, 0.95, 1.0))
	drift_label.set_anchors_preset(Control.PRESET_CENTER)
	drift_label.position = Vector2(0, 40)
	drift_label.size = Vector2(960, 60)
	drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drift_label.modulate.a = 0.0
	root.add_child(drift_label)
	big_text = _label("", 72, Color(1, 0.9, 0.5))
	big_text.set_anchors_preset(Control.PRESET_CENTER_TOP)
	big_text.position = Vector2(0, 170)
	big_text.size = Vector2(960, 90)
	big_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_text.modulate.a = 0.0
	root.add_child(big_text)

	# on-screen controls: steer pad left, pedals right
	var steer_pad := _round_panel(Color(0.2, 0.5, 0.85, 0.22), Vector2(300, 150))
	steer_pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	steer_pad.offset_left = 24
	steer_pad.offset_top = -190
	steer_pad.offset_right = 324
	steer_pad.offset_bottom = -40
	root.add_child(steer_pad)
	steering_knob = _round_panel(Color(0.9, 1, 1, 0.8), Vector2(96, 96))
	steering_knob.position = Vector2(126, 27)
	steer_pad.add_child(steering_knob)

	var gas := _hold_button("بنزين", Color(0.2, 0.8, 0.35))
	gas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gas.offset_left = -196
	gas.offset_top = -250
	gas.offset_right = -28
	gas.offset_bottom = -160
	root.add_child(gas)
	gas.button_down.connect(func(): touch_gas = 1.0)
	gas.button_up.connect(func(): touch_gas = 0.0)

	var drift := _hold_button("دريفت", Color(0.9, 0.55, 0.15))
	drift.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drift.offset_left = -196
	drift.offset_top = -150
	drift.offset_right = -28
	drift.offset_bottom = -70
	root.add_child(drift)
	drift.button_down.connect(func(): touch_drift = true)
	drift.button_up.connect(func(): touch_drift = false)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	ui_base.add_child(overlay)


func _hold_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.55)
	sb.corner_radius_top_left = 22
	sb.corner_radius_top_right = 22
	sb.corner_radius_bottom_left = 22
	sb.corner_radius_bottom_right = 22
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(1, 1, 1, 0.5)
	b.add_theme_stylebox_override("normal", sb)
	var pr := sb.duplicate() as StyleBoxFlat
	pr.bg_color = Color(color.r, color.g, color.b, 0.95)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("hover", pr)
	return b


func _center_column(sep: int) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(cc)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", sep)
	cc.add_child(box)
	return box


func _shrink(box: VBoxContainer) -> void:
	for c in box.get_children():
		(c as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _clear() -> void:
	for c in overlay.get_children():
		c.queue_free()


func show_menu() -> void:
	running = false
	hud_root.visible = false
	overlay.visible = true
	_clear()
	play_music("music_menu.ogg")
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.07, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center_column(16)
	var title := _label("وادي الدريفت", 68, Color(1.0, 0.6, 0.2))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("DRIFT VALLEY 3D", 24, Color(0.8, 0.95, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var hint := _label("٩٠ ثانية — اجمع النقاط بالتزحلق وخُذ النيترو في المستقيمات", 20, Color(0.92, 0.95, 1.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	if best_score > 0:
		var bs := _label("أفضل نتيجة: %s" % _fmt_num(best_score), 22, Color(1.0, 0.85, 0.45))
		bs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(bs)
	var b := _big_button("ابدأ", Color(1.0, 0.5, 0.15))
	b.pressed.connect(start_run)
	box.add_child(b)
	_shrink(box)
	# park the camera on the start straight
	var start: Vector3 = track.offset_point(track.points.size() - 12, 0.0)
	var tan: Vector3 = track.tangents[track.points.size() - 12]
	cam_pos = Vector3(start.x, 0, start.z) + Vector3(tan.x, 0, tan.z) * -12.0 + Vector3(0, 6.5, 0)
	cam_look = Vector3(start.x, 1.0, start.z)


func show_results() -> void:
	overlay.visible = true
	_clear()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center_column(16)
	var t := _label("انتهى الوقت!", 56, Color(1.0, 0.8, 0.35))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var s := _label("النقاط: %s" % _fmt_num(score), 34, Color.WHITE)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(s)
	var b2 := _label("أفضل كومبو: x%d   •   أفضل نتيجة: %s" % [max_combo, _fmt_num(best_score)], 22, Color(0.8, 0.95, 1.0))
	b2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(b2)
	_shrink(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var again := _big_button("مرة أخرى", Color(1.0, 0.5, 0.15))
	again.pressed.connect(start_run)
	row.add_child(again)
	var home := _big_button("القائمة", Color(0.35, 0.4, 0.6))
	home.pressed.connect(show_menu)
	row.add_child(home)


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.position.x < 960 * 0.42:
			set_meta("steer_active", t.pressed)
			set_meta("steer_origin", t.position if t.pressed else Vector2.ZERO)
			if not t.pressed:
				touch_steer = 0.0
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if bool(get_meta("steer_active", false)):
			var origin: Vector2 = get_meta("steer_origin", d.position)
			touch_steer = clampf((d.position.x - origin.x) / 80.0, -1.0, 1.0)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			set_meta("steer_active", mb.pressed)
			set_meta("steer_origin", mb.position if mb.pressed else Vector2.ZERO)
			if not mb.pressed:
				touch_steer = 0.0
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if bool(get_meta("steer_active", false)):
			var origin2: Vector2 = get_meta("steer_origin", mm.position)
			touch_steer = clampf((mm.position.x - origin2.x) / 80.0, -1.0, 1.0)
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		show_menu()


func _process(_delta: float) -> void:
	if steering_knob:
		steering_knob.position = Vector2(126 + touch_steer * 90.0, 27)
