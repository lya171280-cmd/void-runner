extends Node3D
## Kart City 3D — sunset circuit, 3 laps against 3 rivals, boost pads, timer, standings.

const AUDIO_DIR := "res://assets/audio/"
const LAPS := 3
const KART_SCALE := 1.9
const TOTAL_RIVALS := 3

var track: Node3D
var player_kart: Node3D
var rivals: Array[Node3D] = []
var camera: Camera3D
var cam_smooth := Vector3.ZERO

var running := false
var race_time := 0.0
var countdown := 0.0
var race_over := false
var finish_pos := 0

var hud: CanvasLayer

# HUD refs
var hud_root: Control
var lap_label: Label
var time_label: Label
var speed_label: Label
var pos_label: Label
var boost_bar: ProgressBar
var banner: Label
var overlay: Control
var results_label: Label
var menu_box: Control
var btn_brake: Button
var btn_boost: Button
var touch_brake := 0.0
var touch_boost := false

var sfx_cache := {}
var sfx_players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var finish_times: Array[Dictionary] = []
var boost_pads: Array[Node3D] = []


func _ready() -> void:
	randomize()
	_setup_audio()
	_build_world()
	_build_track()
	_build_karts()
	_build_boost_pads()
	_build_camera()
	_build_hud()
	show_menu()

# =============================================================== world
func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.10, 0.17, 0.42)
	psm.sky_horizon_color = Color(0.85, 0.52, 0.34)
	psm.ground_horizon_color = Color(0.85, 0.55, 0.34)
	psm.ground_bottom_color = Color(0.10, 0.12, 0.16)
	psm.sun_angle_max = 24.0
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.95, 0.66, 0.45)
	env.fog_density = 0.0007
	env.fog_sky_affect = 0.3
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 2.1
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.rotation_degrees = Vector3(-38, 42, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.5
	rim.light_color = Color(0.55, 0.72, 1.0)
	rim.rotation_degrees = Vector3(-20, -150, 0)
	add_child(rim)


func _build_track() -> void:
	track = Node3D.new()
	track.set_script(load("res://scripts/track.gd"))
	add_child(track)
	track.call("build")


func _build_karts() -> void:
	player_kart = Node3D.new()
	player_kart.set_script(load("res://scripts/kart.gd"))
	add_child(player_kart)
	player_kart.call("setup", self, "res://assets/models/car/race.glb", KART_SCALE)

	var models := ["res://assets/models/car/race-future.glb", "res://assets/models/car/sedan-sports.glb", "res://assets/models/car/hatchback-sports.glb"]
	var skills := [25.0, 26.0, 27.0]
	for i in TOTAL_RIVALS:
		var r := Node3D.new()
		r.set_script(load("res://scripts/rival.gd"))
		add_child(r)
		r.call("setup", self, models[i], KART_SCALE, 0, 0.0, skills[i])
		rivals.append(r)


func _build_boost_pads() -> void:
	var count: int = track.points.size()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.12)
	mat.emission_energy_multiplier = 4.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.85
	for frac in [0.14, 0.30, 0.47, 0.63, 0.81]:
		var idx := int(count * frac)
		var pad := Node3D.new()
		var plane := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(5.0, 4.0)
		plane.mesh = pm
		plane.material_override = mat
		plane.position = Vector3(0, 0.08, 0)
		pad.add_child(plane)
		var tan: Vector3 = track.tangents[idx]
		pad.position = track.offset_point(idx, 1.5)
		pad.rotation.y = atan2(tan.x, tan.z)
		add_child(pad)
		boost_pads.append(pad)


func _check_boost_pads() -> void:
	if player_kart == null:
		return
	for b in boost_pads:
		if b.global_position.distance_to(player_kart.global_position) < 3.2:
			if player_kart.boost < 0.98:
				player_kart.boost = 1.0
				player_kart.speed = maxf(player_kart.speed + 6.0, player_kart.speed)
				_play_sfx("shield_on")
				var tw := create_tween()
				tw.tween_property(b, "scale", Vector3(1.35, 1.35, 1.35), 0.12)
				tw.tween_property(b, "scale", Vector3.ONE, 0.25)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.2
	camera.far = 900.0
	add_child(camera)
	cam_smooth = Vector3.ZERO


# =============================================================== layout helpers
func slot_transform(index: int) -> Array:
	## Starting grid: index 0 is the player (pole-ish), others fill rows behind.
	var base: int = track.points.size() - 1 - (index / 2) * 3
	var lat := -3.4 if index % 2 == 0 else 3.4
	var pos: Vector3 = track.offset_point(base, lat)
	var tan: Vector3 = track.tangents[base % track.points.size()]
	return [pos, atan2(tan.x, tan.z) + PI]


func track_height(pos: Vector3) -> float:
	return 0.02


func is_on_road(pos: Vector3) -> bool:
	var idx: int = track.nearest_index(pos)
	var p: Vector3 = track.points[idx]
	return Vector2(pos.x - p.x, pos.z - p.z).length() < 8.4


func progress_of(idx: int, laps: int) -> float:
	return float(laps) + float(idx) / float(track.points.size())


func _crossed_line(kart: Node3D, idx: int) -> bool:
	## a lap only counts if the kart has been round at least half the circuit
	var count: int = track.points.size()
	var prev: int = kart.get_meta("prev_idx", idx) if kart.has_meta("prev_idx") else idx
	if idx > count * 0.5:
		kart.set_meta("half_done", true)
	var crossed := prev > count * 0.85 and idx < count * 0.15 and bool(kart.get_meta("half_done", false))
	kart.set_meta("prev_idx", idx)
	if crossed:
		kart.set_meta("half_done", false)
	return crossed


func player_moved(kart: Node3D, idx: int, _dist: float) -> void:
	if _crossed_line(kart, idx):
		_on_player_lap(kart)
	kart.progress = progress_of(idx, kart.laps)


func rival_moved(kart: Node3D, idx: int, _dist: float) -> void:
	if _crossed_line(kart, idx):
		kart.laps += 1
		if kart.laps >= LAPS and not kart.finished:
			kart.finished = true
			kart.finished_time = race_time
			finish_times.append({"name": "متسابق", "time": race_time})
	kart.progress = progress_of(idx, kart.laps)


func _on_player_lap(kart: Node3D) -> void:
	if kart.lap_time > 3.0:
		if kart.best_lap <= 0.0 or kart.lap_time < kart.best_lap:
			kart.best_lap = kart.lap_time
	kart.lap_time = 0.0
	kart.laps += 1
	if kart.laps >= LAPS and not kart.finished:
		kart.finished = true
		finish_pos = 1 + finish_times.size()
		finish_times.append({"name": "أنت", "time": race_time})
		_finish_race()


# =============================================================== state
func start_race() -> void:
	race_time = 0.0
	countdown = 4.4
	race_over = false
	finish_pos = 0
	finish_times.clear()
	running = false
	for r in rivals:
		r.finished = false
		r.laps = 0
	var grid := [player_kart] + rivals
	for i in grid.size():
		var s: Array = slot_transform(i)
		if grid[i] == player_kart:
			grid[i].call("reset", s[0], s[1])
		else:
			grid[i].call("reset", s[0], s[1], track.nearest_index(s[0]))
		grid[i].remove_meta("prev_idx")
		grid[i].set_meta("half_done", false)
	player_kart.lap_time = 0.0
	player_kart.best_lap = 0.0
	overlay.visible = false
	hud_root.visible = true
	_play_music("music_game.ogg")
	_banner("استعد!")
	countdown = 3.2


func _physics_process(delta: float) -> void:
	if countdown > 0.0:
		countdown -= delta
		var n := int(ceil(countdown))
		if n <= 3 and n >= 1:
			_banner(str(n))
		if countdown <= 0.0:
			running = true
			_banner("انطلق!")
			_play_sfx("pickup")
		return
	if running and not race_over:
		race_time += delta
		player_kart.lap_time += delta
	if running and not race_over:
		_check_boost_pads()
	_update_camera(delta)
	_update_hud()


func _update_camera(delta: float) -> void:
	if player_kart == null or camera == null:
		return
	var k := player_kart as Node3D
	var back := k.global_transform.basis.z
	var fwd := -back
	var speed_t := clampf(absf(k.speed) / 40.0, 0.0, 1.0)
	var height := 5.2 + speed_t * 1.1
	var dist := 10.5 + speed_t * 2.6
	var desired: Vector3 = k.global_position - fwd * dist + Vector3(0, height, 0)
	cam_smooth = cam_smooth.lerp(desired, clampf(delta * 6.5, 0.0, 1.0)) if cam_smooth != Vector3.ZERO else desired
	camera.global_position = cam_smooth
	var look: Vector3 = k.global_position + fwd * 9.0 + Vector3(0, 1.2, 0)
	camera.look_at(look, Vector3.UP)
	camera.fov = lerpf(camera.fov, 72.0 + speed_t * 10.0, delta * 3.0)


func _banner(text: String) -> void:
	banner.text = text
	banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(banner, "modulate:a", 0.0, 0.5)


# =============================================================== results
func _finish_race() -> void:
	race_over = true
	running = false
	_banner("النهاية!")
	_play_music("music_gameover.ogg")
	await get_tree().create_timer(1.6).timeout
	show_results()


func show_results() -> void:
	overlay.visible = true
	hud_root.visible = false
	_clear_overlay()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.09, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)

	var box := _centered_column(16)

	var title := _label("نتيجة السباق", 46, Color(1.0, 0.85, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var place := _label(_place_text(finish_pos), 34, Color.WHITE)
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(place)

	var t := _label("الوقت: %s   •   أفضل لفة: %s" % [_fmt(race_time), _fmt(player_kart.best_lap)], 24, Color(0.75, 0.95, 1.0))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)

	_shrink_children(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var again := _big_button("مرة أخرى", Color(0.20, 0.62, 0.95))
	again.pressed.connect(start_race)
	row.add_child(again)
	var home := _big_button("القائمة", Color(0.35, 0.3, 0.6))
	home.pressed.connect(show_menu)
	row.add_child(home)


func _place_text(pos: int) -> String:
	match pos:
		1:
			return "المركز الأول 🏆"
		2:
			return "المركز الثاني 🥈"
		3:
			return "المركز الثالث 🥉"
		_:
			return "المركز الرابع"


# =============================================================== menu
func show_menu() -> void:
	running = false
	race_over = false
	hud_root.visible = false
	overlay.visible = true
	_clear_overlay()
	_play_music("music_menu.ogg")
	_park_menu_camera()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.09, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)

	var box := _centered_column(14)

	var title := _label("كارتنغ المدينة", 64, Color(1, 0.85, 0.45))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("KART CITY 3D", 24, Color(0.55, 0.9, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var hint := _label("٣ لفات ضد ٣ متسابقين  •  ازرع الفرامل في المنعطفات وخُذ النيترو في المستقيمات", 20, Color(0.9, 0.92, 1.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

	var b := _big_button("ابدأ السباق", Color(0.20, 0.62, 0.95))
	b.pressed.connect(start_race)
	box.add_child(b)
	_shrink_children(box)


func _park_menu_camera() -> void:
	if player_kart == null or camera == null:
		return
	var s: Array = slot_transform(0)
	player_kart.call("reset", s[0], s[1])
	var tan: Vector3 = track.tangents[int(track.points.size() * 0.86)]
	var pos: Vector3 = s[0] + tan * 9.0 + Vector3(0, 4.6, 0)
	camera.global_position = pos
	camera.look_at(s[0] + Vector3(0, 1.0, 0), Vector3.UP)
	cam_smooth = pos
	camera.fov = 66.0


func _clear_overlay() -> void:
	for c in overlay.get_children():
		c.queue_free()


# =============================================================== HUD
func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_root)
	root = hud_root

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 22
	top.offset_top = 18
	top.offset_right = -22
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)

	var left := VBoxContainer.new()
	top.add_child(left)
	left.add_child(_label("اللفة", 18, Color(0.6, 0.9, 1.0)))
	lap_label = _label("1/3", 38, Color.WHITE)
	left.add_child(lap_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)

	var center := VBoxContainer.new()
	top.add_child(center)
	var tl := _label("الوقت", 18, Color(1.0, 0.85, 0.5))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(tl)
	time_label = _label("0.0", 38, Color.WHITE)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(time_label)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp2)

	var right := VBoxContainer.new()
	top.add_child(right)
	var pl := _label("المركز", 18, Color(1.0, 0.75, 0.4))
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(pl)
	pos_label = _label("1/4", 38, Color.WHITE)
	pos_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(pos_label)

	# speed + boost bottom-right
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom.offset_left = -250
	bottom.offset_top = -140
	bottom.offset_right = -26
	bottom.offset_bottom = -22
	bottom.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bottom)
	speed_label = _label("0", 56, Color.WHITE)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom.add_child(speed_label)
	var kmh := _label("كم/سا", 16, Color(0.7, 0.85, 1.0))
	kmh.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom.add_child(kmh)
	boost_bar = ProgressBar.new()
	boost_bar.max_value = 100
	boost_bar.value = 100
	boost_bar.custom_minimum_size = Vector2(190, 16)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.6, 0.2)
	fill.corner_radius_top_left = 8
	fill.corner_radius_top_right = 8
	fill.corner_radius_bottom_left = 8
	fill.corner_radius_bottom_right = 8
	boost_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.12, 0.18, 0.75)
	bg.corner_radius_top_left = 8
	bg.corner_radius_top_right = 8
	bg.corner_radius_bottom_left = 8
	bg.corner_radius_bottom_right = 8
	boost_bar.add_theme_stylebox_override("background", bg)
	bottom.add_child(boost_bar)

	banner = _label("", 70, Color(1, 0.9, 0.5))
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(0, 130)
	banner.size = Vector2(960, 90)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.modulate.a = 0.0
	root.add_child(banner)

	# touch controls: steering pad (left) + pedals (right)
	_build_touch_controls(root)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	hud.add_child(overlay)


func _build_touch_controls(root: Control) -> void:
	# brake / reverse (left thumb) and boost (right thumb); gas is automatic
	btn_brake = _hold_button("فرامل", Color(0.85, 0.25, 0.28), Vector2(150, 96))
	btn_brake.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	btn_brake.offset_left = 26
	btn_brake.offset_top = -130
	btn_brake.offset_right = 176
	btn_brake.offset_bottom = -34
	root.add_child(btn_brake)
	btn_brake.button_down.connect(func(): touch_brake = 1.0)
	btn_brake.button_up.connect(func(): touch_brake = 0.0)

	btn_boost = _hold_button("نيترو", Color(1.0, 0.55, 0.15), Vector2(150, 96))
	btn_boost.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_boost.offset_left = -186
	btn_boost.offset_top = -230
	btn_boost.offset_right = -36
	btn_boost.offset_bottom = -134
	root.add_child(btn_boost)
	btn_boost.button_down.connect(func(): touch_boost = true)
	btn_boost.button_up.connect(func(): touch_boost = false)


func _hold_button(text: String, color: Color, _sz: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.55)
	sb.corner_radius_top_left = 20
	sb.corner_radius_top_right = 20
	sb.corner_radius_bottom_left = 20
	sb.corner_radius_bottom_right = 20
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(1, 1, 1, 0.5)
	b.add_theme_stylebox_override("normal", sb)
	var pr := sb.duplicate() as StyleBoxFlat
	pr.bg_color = Color(color.r, color.g, color.b, 0.9)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("hover", pr)
	b.add_theme_font_size_override("font_size", 26)
	return b


func _centered_column(sep: int) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", sep)
	center.add_child(box)
	return box


func _shrink_children(box: VBoxContainer) -> void:
	for c in box.get_children():
		(c as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if c is Container:
			for cc in (c as Container).get_children():
				(cc as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 8
	ls.outline_color = Color(0, 0, 0, 0.75)
	l.label_settings = ls
	return l


func _big_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 68)
	b.add_theme_font_size_override("font_size", 28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_left = 16
	sb.corner_radius_bottom_right = 16
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate() as StyleBoxFlat
	hv.bg_color = color.lightened(0.18)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	return b


func _fmt(t: float) -> String:
	return "%d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]


func _update_hud() -> void:
	var k := player_kart
	lap_label.text = "%d/%d" % [min(k.laps + 1, LAPS), LAPS]
	time_label.text = _fmt(race_time)
	speed_label.text = str(int(absf(k.speed) * 3.6))
	boost_bar.value = k.boost * 100.0
	var ahead := 0
	for r in rivals:
		if r.progress > k.progress:
			ahead += 1
	pos_label.text = "%d/%d" % [ahead + 1, TOTAL_RIVALS + 1]


# =============================================================== audio
func _setup_audio() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -14.0
	add_child(music)
	for n in ["pickup", "hit_metal", "explosion_small", "engine", "shield_on"]:
		var path: String = AUDIO_DIR + n + ".ogg"
		if ResourceLoader.exists(path):
			sfx_cache[n] = load(path)


func _play_music(file: String) -> void:
	var path: String = AUDIO_DIR + file
	if ResourceLoader.exists(path):
		music.stream = load(path)
		music.play()


func _play_sfx(n: String, pitch_var := 0.06) -> void:
	if not sfx_cache.has(n):
		return
	for p in sfx_players:
		if not p.playing:
			p.stream = sfx_cache[n]
			p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
			p.volume_db = -8.0
			p.play()
			return


# =============================================================== input
func _unhandled_input(event: InputEvent) -> void:
	var k := player_kart
	if k == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.position.x < 960 * 0.5:
			k.touch_vec.x = 0.0
			k.set_meta("touch_x0", t.position.x)
			k.set_meta("touch_active", t.pressed)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.position.x < 960 * 0.62:
			var x0: float = k.get_meta("touch_x0", d.position.x)
			k.touch_vec.x = clampf((d.position.x - x0) / 90.0, -1.0, 1.0)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			k.set_meta("touch_x0", mb.position.x)


# =============================================================== material fixups
func _fix_kart_materials(root: Node, tint: Color) -> void:
	var tex: Texture2D = null
	if ResourceLoader.exists("res://assets/models/car/Textures/colormap.png"):
		tex = load("res://assets/models/car/Textures/colormap.png")
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var base := StandardMaterial3D.new()
		var src := m.get_active_material(0) as StandardMaterial3D
		if src:
			base.albedo_color = src.albedo_color
			if src.albedo_texture:
				tex = src.albedo_texture
		if tex:
			base.albedo_texture = tex
		base.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
		base.roughness = 0.45
		base.metallic = 0.25
		base.metallic_specular = 0.6
		m.material_override = base
