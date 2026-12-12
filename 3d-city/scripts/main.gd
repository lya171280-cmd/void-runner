extends Node3D
## CITY RUSH 3D — free-roam ring hunt in a cartoon city built entirely from the
## Cartoon City pack inside FAB_ASSETS_VAULT.
##
## Addons used (addons/):
##   Phantom Camera  — camera presets + damping + tweening (scripts/camera_rig.gd)
##   Virtual Joystick — analog touch steering / throttle

const RUN_TIME := 75.0
const RING_TIME_BONUS := 9.0

var city: Node3D
var player: Node3D
var traffic: Array[Node3D] = []
var rig: Node

var running := false
var time_left := RUN_TIME
var score := 0
var rings_hit := 0
var best := 0
var drift_pts := 0.0
var ring: Node3D
var ring_light: OmniLight3D
var ring_t := 0.0
var last_bump := 0.0
var last_wall := 0.0

var hud: CanvasLayer
var ui_base: Control
var hud_root: Control
var overlay: Control
var score_label: Label
var time_label: Label
var speed_label: Label
var rings_label: Label
var bar: ProgressBar
var big: Label
var arrow: Label
var dist_label: Label
var nitro_bar: ProgressBar

var stick: Control
var touch_gas := 0.0
var touch_brake := 0.0
var touch_steer := 0.0
var touch_drift := false
var touch_boost := false

var sfx_cache := {}
var sfx_players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer


func _ready() -> void:
	randomize()
	_load_best()
	_setup_audio()
	_build_env()
	_build_city()
	_build_player()
	_build_traffic()
	_build_camera()
	_build_hud()
	show_menu()
	if OS.get_cmdline_user_args().has("--shot"):
		# keep the software-rendered probe quick: step the clock instead of
		# waiting real seconds for every frame
		Engine.max_fps = 30
		call_deferred("_shot")


# ------------------------------------------------------------------ audio
func _setup_audio() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -16.0
	add_child(music)
	for n in ["hit_metal", "shield_on", "explosion_small"]:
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


func play_sfx(n: String, pv := 0.08) -> void:
	if not sfx_cache.has(n):
		return
	for p in sfx_players:
		if not p.playing:
			p.stream = sfx_cache[n]
			p.pitch_scale = 1.0 + randf_range(-pv, pv)
			p.volume_db = -9.0
			p.play()
			return


# ------------------------------------------------------------------ world
func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.1, 0.32, 0.72)
	psm.sky_horizon_color = Color(0.82, 0.78, 0.72)
	psm.ground_horizon_color = Color(0.55, 0.56, 0.5)
	psm.ground_bottom_color = Color(0.2, 0.22, 0.2)
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.55
	env.glow_enabled = true
	env.glow_intensity = 0.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.8, 0.8)
	env.fog_density = 0.0008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.05
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.rotation_degrees = Vector3(-46, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)


func _build_city() -> void:
	city = Node3D.new()
	city.set_script(load("res://scripts/city.gd"))
	add_child(city)
	city.call("build")


func _build_player() -> void:
	player = Node3D.new()
	player.set_script(load("res://scripts/player_car.gd"))
	add_child(player)
	player.call("setup", self, "Car_13", Color(1.0, 1.0, 1.0))
	player.call("reset", Vector2(0, 60.0), PI)


func _build_traffic() -> void:
	var kinds := ["Car_06", "Car_16", "Car_19", "Van", "Futuristic_Car_1"]
	var tints := [Color(0.9, 0.3, 0.25), Color(0.25, 0.5, 0.9), Color(0.95, 0.85, 0.3), Color(0.85, 0.85, 0.9), Color(0.4, 0.8, 0.55)]
	var lanes := [
		Vector2i(0, -8), Vector2i(0, 0), Vector2i(0, 4), Vector2i(0, 8),
		Vector2i(-8, 0), Vector2i(-4, 0), Vector2i(4, 0), Vector2i(8, 0),
		Vector2i(-4, 4), Vector2i(4, -4), Vector2i(-8, -4), Vector2i(8, 4)
	]
	for i in 14:
		var t := Node3D.new()
		t.set_script(load("res://scripts/traffic_car.gd"))
		add_child(t)
		var lane_cell: Vector2i = lanes[i % lanes.size()]
		var d := Vector2i(1, 0) if lane_cell.y == 0 else Vector2i(0, 1)
		t.call("setup", self, kinds[i % kinds.size()], lane_cell, d, tints[i % tints.size()])
		var c: Vector3 = city.call("cell_center", lane_cell.x, lane_cell.y)
		var off := Vector2(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0))
		t.set("pos", Vector2(c.x, c.z) + off)
		t.set("yaw", randf() * TAU)
		traffic.append(t)


func _build_camera() -> void:
	rig = Node.new()
	rig.set_script(load("res://scripts/camera_rig.gd"))
	add_child(rig)
	rig.call("setup", self, player)


# ------------------------------------------------------------------ helpers
func is_on_road(p: Vector3) -> bool:
	return bool(city.call("on_road", p.x, p.z))


func car_updated(c: Node3D) -> void:
	pass


func on_traffic_hit(pos: Vector3, dir := Vector2.ZERO) -> void:
	if not running:
		return
	if Time.get_ticks_msec() / 1000.0 - last_bump < 0.6:
		return
	last_bump = Time.get_ticks_msec() / 1000.0
	player.call("bump", dir * 0.45 + Vector2(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3)), 3.0)
	speed_penalty()
	play_sfx("hit_metal", 0.2)
	_spark(pos)


func on_wall_hit(pos: Vector3, impact: float) -> void:
	if not running:
		return
	if Time.get_ticks_msec() / 1000.0 - last_wall < 0.8:
		return
	last_wall = Time.get_ticks_msec() / 1000.0
	play_sfx("hit_metal", 0.25)
	_spark(pos)


func speed_penalty() -> void:
	time_left = maxf(0.0, time_left - 2.0)
	big_text("اصطدام!")


func _spark(pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 16
	p.one_shot = true
	p.lifetime = 0.6
	p.explosiveness = 1.0
	p.position = pos + Vector3(0, 1, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 80.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3(0, -14, 0)
	pm.scale_min = 0.15
	pm.scale_max = 0.35
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.25, 0.25, 0.25)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.75, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.2)
	mat.emission_energy_multiplier = 3.0
	m.material = mat
	p.draw_pass_1 = m
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(p.queue_free)


# ------------------------------------------------------------------ run
func start_run() -> void:
	score = 0
	rings_hit = 0
	drift_pts = 0.0
	time_left = RUN_TIME
	player.call("reset", Vector2(0, 60.0), PI)
	overlay.visible = false
	hud_root.visible = true
	running = true
	rig.call("to_play")
	play_music("music_game.ogg")
	_place_ring()
	big_text("انطلق!")


func _place_ring() -> void:
	if ring and is_instance_valid(ring):
		ring.queue_free()
	var cells: Array = []
	for r in range(-8, 9):
		for c in range(-8, 9):
			if city.call("is_road_cell", c, r):
				cells.append(Vector2i(c, r))
	var pick: Vector2i = cells[randi() % cells.size()]
	var p: Vector3 = city.call("cell_center", pick.x, pick.y)
	var tries := 0
	while Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < 45.0 and tries < 40:
		pick = cells[randi() % cells.size()]
		p = city.call("cell_center", pick.x, pick.y)
		tries += 1
	ring = Node3D.new()
	var mi := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 3.4
	tor.outer_radius = 4.2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.75, 0.2)
	mat.emission_energy_multiplier = 3.0
	tor.material = mat
	mi.mesh = tor
	mi.rotation.x = PI * 0.5
	mi.position.y = 3.6
	ring.add_child(mi)
	ring_light = OmniLight3D.new()
	ring_light.light_energy = 2.2
	ring_light.omni_range = 16.0
	ring_light.light_color = Color(1.0, 0.8, 0.3)
	ring.add_child(ring_light)
	ring.position = p
	add_child(ring)


func _physics_process(delta: float) -> void:
	if running:
		time_left -= delta
		if bool(player.get("drifting")):
			drift_pts += 45.0 * delta
			if drift_pts >= 1.0:
				score += int(drift_pts)
				drift_pts -= int(drift_pts)
		ring_t += delta
		if ring:
			ring.rotation.y += delta * 1.2
			ring.position.y = sin(ring_t * 2.0) * 0.25
			if ring_light:
				ring_light.light_energy = 1.8 + sin(ring_t * 6.0) * 0.6
			var d: float = Vector2(ring.position.x - player.global_position.x, ring.position.z - player.global_position.z).length()
			if d < 5.0:
				_collect_ring()
		if time_left <= 0.0:
			time_left = 0.0
			_finish()
	_update_hud()


func _collect_ring() -> void:
	rings_hit += 1
	score += 100
	time_left = minf(RUN_TIME, time_left + RING_TIME_BONUS)
	play_sfx("pickup")
	big_text("+%d ثانية" % int(RING_TIME_BONUS))
	_place_ring()


func _finish() -> void:
	running = false
	if score > best:
		best = score
		_save_best()
	play_music("music_gameover.ogg")
	show_results()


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


func _card(color: Color, radius := 18, border := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if border > 0:
		sb.border_width_left = border
		sb.border_width_top = border
		sb.border_width_right = border
		sb.border_width_bottom = border
		sb.border_color = Color(1, 1, 1, 0.35)
	return sb


func _panel(color: Color, radius := 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _card(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _btn(text: String, color: Color, size := Vector2(300, 76), font := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 0.85))
	var sb := _card(color, 20)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	b.add_theme_stylebox_override("normal", sb)
	var hv := _card(color.lightened(0.16), 20)
	hv.content_margin_left = 24
	hv.content_margin_right = 24
	hv.shadow_color = Color(0, 0, 0, 0.35)
	hv.shadow_size = 8
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", _card(color.darkened(0.12), 20))
	return b


## Hold-to-press pedal with a glyph above the Arabic label.
func _pedal(glyph: String, text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = "%s\n%s" % [glyph, text]
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	var sb := _card(Color(color.r, color.g, color.b, 0.5), 26, 3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", _card(Color(color.r, color.g, color.b, 0.62), 26, 3))
	var pr := _card(Color(color.r, color.g, color.b, 0.98), 26, 3)
	pr.shadow_color = Color(color.r, color.g, color.b, 0.5)
	pr.shadow_size = 14
	b.add_theme_stylebox_override("pressed", pr)
	return b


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
	# phones get a larger UI: the design canvas is 960x540, so anything wider than
	# ~1.5x that is a phone in landscape and the controls are scaled up
	var vp := get_viewport().get_visible_rect().size
	var ui_scale := clampf(vp.x / 960.0 * 1.15, 1.0, 1.9)
	hud_root.scale = Vector2(ui_scale, ui_scale)
	hud_root.size = vp / ui_scale
	var root := hud_root

	# ---------------- top-left: score + speed
	var left_card := _panel(Color(0.05, 0.08, 0.13, 0.42))
	left_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_card.position = Vector2(14, 12)
	root.add_child(left_card)
	var lpad := MarginContainer.new()
	lpad.add_theme_constant_override("margin_left", 14)
	lpad.add_theme_constant_override("margin_right", 18)
	lpad.add_theme_constant_override("margin_top", 2)
	lpad.add_theme_constant_override("margin_bottom", 4)
	left_card.add_child(lpad)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 0)
	lpad.add_child(lv)
	lv.add_child(_label("النقاط", 15, Color(1.0, 0.85, 0.45)))
	score_label = _label("0", 34, Color.WHITE)
	lv.add_child(score_label)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 4)
	lv.add_child(srow)
	speed_label = _label("0", 24, Color(0.75, 0.95, 1.0))
	srow.add_child(speed_label)
	srow.add_child(_label("كم/سا", 13, Color(0.6, 0.8, 0.95)))

	# ---------------- top-right: time + rings
	var right_card := _panel(Color(0.05, 0.08, 0.13, 0.42))
	right_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_card.position = Vector2(-182, 12)
	root.add_child(right_card)
	var rpad := MarginContainer.new()
	rpad.add_theme_constant_override("margin_left", 18)
	rpad.add_theme_constant_override("margin_right", 14)
	rpad.add_theme_constant_override("margin_top", 2)
	rpad.add_theme_constant_override("margin_bottom", 4)
	right_card.add_child(rpad)
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_END
	rpad.add_child(rv)
	var tl := _label("الوقت", 15, Color(0.75, 0.95, 1.0))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(tl)
	time_label = _label("75", 34, Color.WHITE)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(time_label)
	rings_label = _label("حلقات 0", 15, Color(1.0, 0.85, 0.45))
	rings_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(rings_label)

	# ---------------- top centre: thin time bar
	bar = ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 200
	bar.offset_right = -200
	bar.offset_top = 18
	bar.offset_bottom = 30
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", _card(Color(1.0, 0.62, 0.2), 6))
	bar.add_theme_stylebox_override("background", _card(Color(0.05, 0.08, 0.12, 0.55), 6))
	root.add_child(bar)

	# ---------------- ring compass
	arrow = _label("▲", 42, Color(1.0, 0.85, 0.3))
	arrow.set_anchors_preset(Control.PRESET_CENTER_TOP)
	arrow.position = Vector2(-22, 168)
	arrow.size = Vector2(44, 44)
	arrow.pivot_offset = Vector2(22, 22)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(arrow)
	dist_label = _label("", 17, Color(1.0, 0.92, 0.6))
	dist_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	dist_label.position = Vector2(-70, 214)
	dist_label.size = Vector2(140, 24)
	dist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(dist_label)

	big = _label("", 62, Color(1, 0.9, 0.5))
	big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	big.position = Vector2(0, 250)
	big.size = Vector2(960, 84)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.modulate.a = 0.0
	root.add_child(big)

	# ---------------- touch controls
	_build_controls(root)

	var pause_btn := _pedal("‖", "إيقاف", Color(0.25, 0.3, 0.45))
	pause_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pause_btn.position = Vector2(14, 108)
	pause_btn.size = Vector2(104, 56)
	pause_btn.add_theme_font_size_override("font_size", 15)
	root.add_child(pause_btn)
	pause_btn.pressed.connect(show_pause)

	var cam_btn := _pedal("◉", "كاميرا", Color(0.22, 0.36, 0.5))
	cam_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cam_btn.position = Vector2(-118, 108)
	cam_btn.size = Vector2(104, 56)
	cam_btn.add_theme_font_size_override("font_size", 15)
	root.add_child(cam_btn)
	cam_btn.pressed.connect(func(): rig.call("cycle_preset"))

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	ui_base.add_child(overlay)


func _build_controls(root: Control) -> void:
	# Virtual Joystick addon — analog steering + throttle. Its scene is authored
	# for a portrait layout, so it gets explicit anchors/size here.
	stick = (load("res://addons/virtual_joystick/virtual_joystick_scene.tscn") as PackedScene).instantiate() as Control
	stick.set("use_input_actions", false)
	stick.set("joystick_mode", 0)          # FIXED
	stick.set("visibility_mode", 0)        # ALWAYS
	stick.set("clampzone_size", 78.0)
	stick.set("deadzone_size", 6.0)
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stick.position = Vector2(10, -272)
	stick.size = Vector2(262, 262)
	root.add_child(stick)
	var tip := stick.get_node_or_null("Base/Tip")
	if tip is TextureRect:
		(tip as TextureRect).modulate = Color(1.0, 0.85, 0.5, 0.95)
	var base := stick.get_node_or_null("Base")
	if base is TextureRect:
		(base as TextureRect).modulate = Color(1, 1, 1, 0.55)

	# pedals on the right thumb
	var gas := _pedal("▲", "بنزين", Color(0.2, 0.78, 0.35))
	gas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gas.position = Vector2(-150, -186)
	gas.size = Vector2(140, 176)
	root.add_child(gas)
	gas.button_down.connect(func(): touch_gas = 1.0)
	gas.button_up.connect(func(): touch_gas = 0.0)

	var drift := _pedal("⟲", "دريفت", Color(0.95, 0.6, 0.15))
	drift.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drift.position = Vector2(-314, -186)
	drift.size = Vector2(154, 106)
	root.add_child(drift)
	drift.button_down.connect(func(): touch_drift = true)
	drift.button_up.connect(func(): touch_drift = false)

	var brake := _pedal("■", "فرامل", Color(0.85, 0.3, 0.28))
	brake.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	brake.position = Vector2(-314, -74)
	brake.size = Vector2(154, 64)
	root.add_child(brake)
	brake.button_down.connect(func(): touch_brake = 1.0)
	brake.button_up.connect(func(): touch_brake = 0.0)

	var nitro := _pedal("»", "نيترو", Color(0.35, 0.55, 0.95))
	nitro.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	nitro.position = Vector2(-150, -262)
	nitro.size = Vector2(140, 66)
	nitro.add_theme_font_size_override("font_size", 19)
	root.add_child(nitro)
	nitro.button_down.connect(func(): touch_boost = true)
	nitro.button_up.connect(func(): touch_boost = false)

	nitro_bar = ProgressBar.new()
	nitro_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	nitro_bar.position = Vector2(-150, -276)
	nitro_bar.size = Vector2(140, 10)
	nitro_bar.show_percentage = false
	nitro_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nitro_bar.max_value = 100.0
	nitro_bar.value = 100.0
	nitro_bar.add_theme_stylebox_override("fill", _card(Color(0.45, 0.7, 1.0), 5))
	nitro_bar.add_theme_stylebox_override("background", _card(Color(0.05, 0.08, 0.12, 0.55), 5))
	root.add_child(nitro_bar)


func _update_hud() -> void:
	score_label.text = _num(score)
	time_label.text = "%d" % int(ceil(time_left))
	speed_label.text = str(int(player.get("speed_kmh")))
	rings_label.text = "حلقات %d" % rings_hit
	bar.value = time_left / RUN_TIME * 100.0
	nitro_bar.value = float(player.get("boost")) * 100.0

	# joystick → steering + throttle
	if stick:
		var out: Vector2 = stick.get("output")
		touch_steer = clampf(out.x, -1.0, 1.0)
		if out.y < -0.15:
			touch_gas = maxf(touch_gas, clampf(-out.y, 0.0, 1.0) * 1.0)
		elif touch_gas < 1.0 and not Input.is_action_pressed("accelerate"):
			touch_gas = 0.0

	var cam: Camera3D = rig.get("camera")
	if ring and arrow and cam:
		var to: Vector3 = ring.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		var fwd_c := -cam.global_transform.basis.z
		fwd_c.y = 0.0
		fwd_c = fwd_c.normalized()
		var right_c := cam.global_transform.basis.x
		right_c.y = 0.0
		right_c = right_c.normalized()
		var rel := to.normalized()
		arrow.rotation = atan2(rel.dot(right_c), rel.dot(fwd_c))
		arrow.modulate.a = clampf(d / 26.0, 0.05, 1.0)
		dist_label.text = "%d م" % int(d)


func _num(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out


func big_text(text: String) -> void:
	big.text = text
	big.modulate.a = 1.0
	big.scale = Vector2(0.85, 0.85)
	big.pivot_offset = Vector2(480, 42)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(big, "scale", Vector2.ONE, 0.18)
	tw.tween_interval(0.8)
	tw.tween_property(big, "modulate:a", 0.0, 0.45)


# ------------------------------------------------------------------ screens
func show_pause() -> void:
	if not running:
		return
	running = false
	overlay.visible = true
	_clear()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.07, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(12)
	var t := _label("إيقاف مؤقت", 44, Color(1.0, 0.85, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var info := _label("النقاط %s   •   الوقت %d   •   الحلقات %d" % [_num(score), int(ceil(time_left)), rings_hit], 18, Color(0.8, 0.9, 1.0))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	_shrink(box)
	var resume := _btn("متابعة", Color(0.25, 0.7, 0.4), Vector2(240, 66), 26)
	resume.pressed.connect(resume_run)
	box.add_child(resume)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var restart := _btn("من جديد", Color(1.0, 0.55, 0.15), Vector2(180, 62), 22)
	restart.pressed.connect(start_run)
	row.add_child(restart)
	var home := _btn("القائمة", Color(0.32, 0.38, 0.58), Vector2(180, 62), 22)
	home.pressed.connect(show_menu)
	row.add_child(home)
	_shrink(box)


func resume_run() -> void:
	overlay.visible = false
	_clear()
	running = true
	touch_gas = 0.0
	touch_steer = 0.0

func _center(sep: int) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(cc)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", sep)
	cc.add_child(box)
	return box


func _shrink(b: VBoxContainer) -> void:
	for c in b.get_children():
		(c as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _clear() -> void:
	for c in overlay.get_children():
		c.queue_free()


func show_menu() -> void:
	running = false
	touch_gas = 0.0
	touch_steer = 0.0
	touch_drift = false
	touch_boost = false
	hud_root.visible = false
	overlay.visible = true
	_clear()
	rig.call("to_menu")
	play_music("music_menu.ogg")

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.06, 0.11, 0.42)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)

	var box := _center(10)
	var title := _label("سرعة المدينة", 62, Color(1.0, 0.82, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("CITY RUSH 3D", 22, Color(0.8, 0.95, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var card := _panel(Color(0.05, 0.09, 0.15, 0.62))
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	card.add_child(pad)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	pad.add_child(cv)
	var l1 := _label("اجمع الحلقات الصفراء قبل نهاية الوقت", 20, Color(0.95, 0.97, 1.0))
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l1)
	var l2 := _label("كل حلقة: +١٠٠ نقطة و +٩ ثواني  •  اصطدام = −٢ ثانية", 17, Color(0.78, 0.86, 0.95))
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l2)
	box.add_child(card)

	if best > 0:
		var bs := _label("أفضل نتيجة: %s" % _num(best), 21, Color(1.0, 0.85, 0.45))
		bs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(bs)

	var b := _btn("ابدأ القيادة", Color(1.0, 0.55, 0.15), Vector2(320, 78), 32)
	b.pressed.connect(start_run)
	box.add_child(b)
	_shrink(box)


func show_results() -> void:
	overlay.visible = true
	_clear()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.07, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(14)
	var t := _label("انتهى الوقت!", 52, Color(1.0, 0.82, 0.35))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)

	var card := _panel(Color(0.06, 0.1, 0.16, 0.75))
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 30)
	pad.add_theme_constant_override("margin_right", 30)
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 14)
	card.add_child(pad)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	pad.add_child(cv)
	var sc := _label("النقاط: %s" % _num(score), 34, Color.WHITE)
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(sc)
	var det := _label("الحلقات: %d      أفضل نتيجة: %s" % [rings_hit, _num(best)], 20, Color(0.8, 0.95, 1.0))
	det.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(det)
	box.add_child(card)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var again := _btn("مرة أخرى", Color(1.0, 0.55, 0.15), Vector2(220, 68), 26)
	again.pressed.connect(start_run)
	row.add_child(again)
	var home := _btn("القائمة", Color(0.32, 0.38, 0.58), Vector2(200, 68), 26)
	home.pressed.connect(show_menu)
	row.add_child(home)
	_shrink(box)


func _save_best() -> void:
	var f := FileAccess.open("user://best.save", FileAccess.WRITE)
	if f:
		f.store_32(best)
		f.close()


func _load_best() -> void:
	if FileAccess.file_exists("user://best.save"):
		var f := FileAccess.open("user://best.save", FileAccess.READ)
		if f:
			best = f.get_32()
			f.close()


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_ESCAPE:
			if running:
				show_pause()
			else:
				show_menu()
		elif k == KEY_C:
			rig.call("cycle_preset")


# ------------------------------------------------------------------ probe
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if running:
			show_pause()


func _shot() -> void:
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_menu.png")
	start_run()
	await get_tree().create_timer(2.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_start.png")
	Input.action_press("accelerate")
	await get_tree().create_timer(1.6).timeout
	Input.action_press("steer_right")
	await get_tree().create_timer(1.0).timeout
	Input.action_release("steer_right")
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_drive.png")
	print("PROBE score=", score, " rings=", rings_hit, " speed=", player.get("speed_kmh"), " mode=", rig.get("mode"))
	Input.action_press("steer_left")
	Input.action_press("handbrake")
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_drift.png")
	print("PROBE2 pos=", player.get("pos"), " drift=", player.get("drifting"), " mode=", rig.get("mode"))
	Input.action_release("handbrake")
	Input.action_press("boost")
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_boost.png")
	print("PROBE3 mode=", rig.get("mode"), " cam=", rig.call("current_camera"))
	get_tree().quit()
