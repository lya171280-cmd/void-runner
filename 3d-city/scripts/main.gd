extends Node3D
## CITY RUSH 3D — free-roam delivery in a cartoon city built entirely from the
## Cartoon City pack inside FAB_ASSETS_VAULT. Drive through the glowing rings
## before the clock runs out; each ring adds time and score.

const RUN_TIME := 75.0
const RING_TIME_BONUS := 9.0

var city: Node3D
var player: Node3D
var traffic: Array[Node3D] = []
var camera: Camera3D
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO

var running := false
var time_left := RUN_TIME
var score := 0
var rings_hit := 0
var drift_pts := 0.0
var best := 0
var ring: Node3D
var ring_light: OmniLight3D
var ring_t := 0.0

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
var hint: Label

var touch_gas := 0.0
var touch_steer := 0.0
var touch_drift := false
var touch_boost := false
var knob: Panel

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
	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.4
	camera.far = 900.0
	add_child(camera)
	cam_pos = Vector3(0, 8, 44)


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


var last_bump := 0.0
var last_wall := 0.0


func on_wall_hit(pos: Vector3, impact: float) -> void:
	if not running:
		return
	if Time.get_ticks_msec() / 1000.0 - last_wall < 0.8:
		return
	last_wall = Time.get_ticks_msec() / 1000.0
	play_sfx("hit_metal", 0.25)
	_spark(pos)


var last_hit := 0.0


func speed_penalty() -> void:
	if Time.get_ticks_msec() / 1000.0 - last_hit < 0.7:
		return
	last_hit = Time.get_ticks_msec() / 1000.0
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
	time_left = RUN_TIME
	player.call("reset", Vector2(0, 60.0), PI)
	cam_pos = Vector3(0, 9, 74)
	cam_look = Vector3(0, 2, 48)
	overlay.visible = false
	hud_root.visible = true
	running = true
	play_music("music_game.ogg")
	_place_ring()
	big_text("انطلق!")


func _place_ring() -> void:
	if ring and is_instance_valid(ring):
		ring.queue_free()
	var cells: Array = []
	for r in range(-4, 5):
		for c in range(-4, 5):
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
	_update_camera(delta)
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


func _update_camera(delta: float) -> void:
	var yaw: float = player.get("yaw")
	var spd: float = float(player.get("speed_kmh"))
	var t := clampf(spd / 140.0, 0.0, 1.0)
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var want: Vector3 = player.global_position + back * (8.2 + t * 3.2) + Vector3(0, 4.4 + t * 1.1, 0)
	cam_pos = cam_pos.lerp(want, clampf(delta * 5.0, 0.0, 1.0))
	camera.global_position = cam_pos
	var look: Vector3 = player.global_position - back * 12.0 + Vector3(0, 2.4, 0)
	cam_look = cam_look.lerp(look, clampf(delta * 6.0, 0.0, 1.0))
	camera.look_at(cam_look, Vector3.UP)
	camera.fov = lerpf(camera.fov, 66.0 + t * 12.0, delta * 2.5)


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


func _btn(text: String, color: Color) -> Button:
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


func _hold(text: String, color: Color) -> Button:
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


func _round(color: Color, size: Vector2) -> Panel:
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
	top.offset_top = 14
	top.offset_right = -24
	root.add_child(top)
	var left := VBoxContainer.new()
	top.add_child(left)
	left.add_child(_label("النقاط", 16, Color(1.0, 0.85, 0.45)))
	score_label = _label("0", 40, Color.WHITE)
	left.add_child(score_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	left.add_child(row)
	speed_label = _label("0", 28, Color(0.75, 0.95, 1.0))
	row.add_child(speed_label)
	row.add_child(_label("كم/سا", 14, Color(0.6, 0.8, 0.95)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var right := VBoxContainer.new()
	top.add_child(right)
	var tl := _label("الوقت", 16, Color(0.75, 0.95, 1.0))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(tl)
	time_label = _label("75", 40, Color.WHITE)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(time_label)
	rings_label = _label("حلقات: 0", 16, Color(1.0, 0.85, 0.45))
	rings_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(rings_label)

	bar = ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 24
	bar.offset_top = 158
	bar.offset_right = -24
	bar.offset_bottom = 170
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ф := StyleBoxFlat.new()
	ф.bg_color = Color(1.0, 0.6, 0.2)
	bar.add_theme_stylebox_override("fill", ф)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.12, 0.16, 0.6)
	bar.add_theme_stylebox_override("background", bg)
	root.add_child(bar)

	big = _label("", 66, Color(1, 0.9, 0.5))
	big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	big.position = Vector2(0, 150)
	big.size = Vector2(960, 90)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.modulate.a = 0.0
	root.add_child(big)
	hint = _label("اتجه للحلقة الصفراء", 22, Color(0.95, 0.97, 1.0))
	hint.position = Vector2(0, 250)
	hint.size = Vector2(960, 40)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.0
	root.add_child(hint)

	arrow = _label("▲", 44, Color(1.0, 0.85, 0.3))
	arrow.set_anchors_preset(Control.PRESET_CENTER_TOP)
	arrow.position = Vector2(-24, 185)
	arrow.size = Vector2(48, 48)
	arrow.pivot_offset = Vector2(24, 24)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(arrow)
	dist_label = _label("", 18, Color(1.0, 0.92, 0.6))
	dist_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	dist_label.position = Vector2(-80, 238)
	dist_label.size = Vector2(160, 26)
	dist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(dist_label)

	var pad := _round(Color(0.2, 0.5, 0.85, 0.22), Vector2(300, 150))
	pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pad.offset_left = 24
	pad.offset_top = -190
	pad.offset_right = 324
	pad.offset_bottom = -40
	root.add_child(pad)
	knob = _round(Color(0.9, 1, 1, 0.8), Vector2(96, 96))
	knob.position = Vector2(126, 27)
	pad.add_child(knob)

	var gas := _hold("بنزين", Color(0.2, 0.8, 0.35))
	gas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gas.offset_left = -196
	gas.offset_top = -250
	gas.offset_right = -28
	gas.offset_bottom = -160
	root.add_child(gas)
	gas.button_down.connect(func(): touch_gas = 1.0)
	gas.button_up.connect(func(): touch_gas = 0.0)
	var drift := _hold("دريفت", Color(0.9, 0.55, 0.15))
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


func _update_hud() -> void:
	score_label.text = _num(score)
	time_label.text = "%d" % int(ceil(time_left))
	speed_label.text = str(int(player.get("speed_kmh")))
	rings_label.text = "حلقات: %d" % rings_hit
	bar.value = time_left / RUN_TIME * 100.0
	if ring and arrow:
		var to: Vector3 = ring.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		var fwd_c := -camera.global_transform.basis.z
		fwd_c.y = 0.0
		fwd_c = fwd_c.normalized()
		var right_c := camera.global_transform.basis.x
		right_c.y = 0.0
		right_c = right_c.normalized()
		var rel := to.normalized()
		var ang := atan2(rel.dot(right_c), rel.dot(fwd_c))
		arrow.rotation = ang
		arrow.modulate.a = clampf(d / 30.0, 0.0, 1.0)
		dist_label.text = "%d م" % int(d)
	if knob:
		knob.position = Vector2(126 + touch_steer * 90.0, 27)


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
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(big, "modulate:a", 0.0, 0.5)


# ------------------------------------------------------------------ screens
func _center(sep: int) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	hud_root.visible = false
	overlay.visible = true
	_clear()
	play_music("music_menu.ogg")
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.06, 0.09, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(16)
	var title := _label("سرعة المدينة", 66, Color(1.0, 0.8, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("CITY RUSH 3D", 24, Color(0.8, 0.95, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var hint2 := _label("اجمع الحلقات الصفراء قبل نهاية الوقت — كل حلقة تضيف ٩ ثواني", 20, Color(0.95, 0.97, 1.0))
	hint2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint2)
	if best > 0:
		var bs := _label("أفضل نتيجة: %s" % _num(best), 22, Color(1.0, 0.85, 0.45))
		bs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(bs)
	var b := _btn("ابدأ القيادة", Color(1.0, 0.55, 0.15))
	b.pressed.connect(start_run)
	box.add_child(b)
	_shrink(box)
	cam_pos = Vector3(0, 30, 46)
	cam_look = Vector3(0, 2, 0)
	if camera:
		camera.global_position = cam_pos
		camera.look_at(cam_look, Vector3.UP)


func show_results() -> void:
	overlay.visible = true
	_clear()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.08, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(16)
	var t := _label("انتهى الوقت!", 54, Color(1.0, 0.8, 0.35))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	box.add_child(_label("النقاط: %s" % _num(score), 34, Color.WHITE))
	box.get_child(box.get_child_count() - 1).set("horizontal_alignment", HORIZONTAL_ALIGNMENT_CENTER)
	var s2 := _label("الحلقات: %d   •   أفضل نتيجة: %s" % [rings_hit, _num(best)], 22, Color(0.8, 0.95, 1.0))
	s2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(s2)
	_shrink(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var again := _btn("مرة أخرى", Color(1.0, 0.55, 0.15))
	again.pressed.connect(start_run)
	row.add_child(again)
	var home := _btn("القائمة", Color(0.35, 0.4, 0.6))
	home.pressed.connect(show_menu)
	row.add_child(home)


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
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.position.x < 960 * 0.42:
			set_meta("steer_on", t.pressed)
			set_meta("steer_origin", t.position if t.pressed else Vector2.ZERO)
			if not t.pressed:
				touch_steer = 0.0
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if bool(get_meta("steer_on", false)):
			var o: Vector2 = get_meta("steer_origin", d.position)
			touch_steer = clampf((d.position.x - o.x) / 80.0, -1.0, 1.0)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			set_meta("steer_on", mb.pressed)
			set_meta("steer_origin", mb.position if mb.pressed else Vector2.ZERO)
			if not mb.pressed:
				touch_steer = 0.0
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if bool(get_meta("steer_on", false)):
			var o2: Vector2 = get_meta("steer_origin", mm.position)
			touch_steer = clampf((mm.position.x - o2.x) / 80.0, -1.0, 1.0)
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		show_menu()


# ------------------------------------------------------------------ probe
func _shot() -> void:
	await get_tree().create_timer(1.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_menu.png")
	start_run()
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_start.png")
	Input.action_press("accelerate")
	await get_tree().create_timer(2.0).timeout
	Input.action_press("steer_right")
	await get_tree().create_timer(1.4).timeout
	Input.action_release("steer_right")
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_drive.png")
	print("PROBE score=", score, " rings=", rings_hit, " speed=", player.get("speed_kmh"), " t=", time_left, " ring=", ring.position if ring else "none")
	Input.action_release("steer_right")
	Input.action_press("steer_left")
	Input.action_press("handbrake")
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/c_drift.png")
	print("PROBE2 pos=", player.get("pos"), " drift=", player.get("drifting"), " road=", player.get("on_road"))
	get_tree().quit()
