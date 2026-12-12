extends Node3D
## STEEL ARENA — 2.5D tank battle. Top-down-ish camera, WASD / virtual stick to drive,
## the turret auto-aims at the closest opponent, tap to fire. Survive 8 waves.

const ARENA_RADIUS := 34.0

var arena_radius := ARENA_RADIUS
const TANK_SCALE := 1.35
const TOTAL_WAVES := 8

var running := false
var wave := 0
var score := 0
var kills := 0
var wave_timer := 0.0
var spawn_queue := 0
var spawn_cooldown := 0.0
var player_tank: Node3D
var tanks: Array = []
var camera: Camera3D
var cam_pos := Vector3.ZERO
var arena_center := Vector3.ZERO
var move_input := Vector2.ZERO
var touch_move := Vector2.ZERO
var touch_fire := false
var fire_hold := false
var bullets_root: Node3D

var hud: CanvasLayer
var ui_base: Control
var hud_root: Control
var overlay: Control
var hp_bar: ProgressBar
var wave_label: Label
var score_label: Label
var kills_label: Label
var alert_label: Label

var sfx_cache := {}
var sfx_players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer


func _ready() -> void:
	randomize()
	_setup_audio()
	_ensure_dirs()
	_build_environment()
	_build_arena()
	_build_player()
	_build_camera()
	_build_hud()
	show_menu()

# =============================================================== audio
func _setup_audio() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -15.0
	add_child(music)
	for n in ["explosion_small", "explosion_big", "hit_metal", "pickup", "engine", "shield_on"]:
		var path: String = "res://assets/audio/" + n + ".ogg"
		if ResourceLoader.exists(path):
			sfx_cache[n] = load(path)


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
			p.volume_db = -8.0
			p.play()
			return


func _ensure_dirs() -> void:
	for d in ["/home/user/meta/shots"]:
		DirAccess.make_dir_recursive_absolute(d)


# =============================================================== world
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.09, 0.12, 0.2)
	psm.sky_horizon_color = Color(0.62, 0.45, 0.36)
	psm.ground_horizon_color = Color(0.35, 0.3, 0.25)
	psm.ground_bottom_color = Color(0.08, 0.08, 0.09)
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.15
	env.fog_enabled = false
	env.fog_light_color = Color(0.55, 0.45, 0.4)
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.rotation_degrees = Vector3(-58, 25, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.shadow_bias = 0.04
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)


func _build_arena() -> void:
	# ground
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = ARENA_RADIUS + 8.0
	disc.bottom_radius = ARENA_RADIUS + 8.0
	disc.height = 1.0
	disc.radial_segments = 64
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.15, 0.18, 0.11)
	gm.roughness = 1.0
	disc.material = gm
	ground.mesh = disc
	ground.position = Vector3(0, -0.5, 0)
	add_child(ground)

	# plaza slab
	var slab := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = ARENA_RADIUS
	cyl.bottom_radius = ARENA_RADIUS
	cyl.height = 0.3
	cyl.radial_segments = 64
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.22, 0.235, 0.27)
	sm.roughness = 0.85
	cyl.material = sm
	slab.mesh = cyl
	slab.position = Vector3(0, 0.08, 0)
	add_child(slab)

	# radial markings so the arena reads as a screen at a glance
	var mark := StandardMaterial3D.new()
	mark.albedo_color = Color(0.13, 0.13, 0.12)
	mark.emission_enabled = true
	mark.emission = Color(0.06, 0.055, 0.04)
	for i in 12:
		var a2 := TAU * i / 12.0
		var stripe := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(ARENA_RADIUS * 1.85, 0.05, 0.45)
		bm2.material = mark
		stripe.mesh = bm2
		stripe.position = Vector3(0, 0.24, 0)
		stripe.rotation.y = a2
		add_child(stripe)
	for r: float in [13.0, 22.0, 30.0]:
		var cring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r
		tm.outer_radius = r + 0.55
		var cm2 := StandardMaterial3D.new()
		cm2.albedo_color = Color(0.15, 0.145, 0.125)
		cm2.emission_enabled = true
		cm2.emission = Color(0.06, 0.055, 0.04)
		tm.material = cm2
		cring.mesh = tm
		cring.position = Vector3(0, 0.25, 0)
		add_child(cring)

	# centre ring marking
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 9.0
	tor.outer_radius = 10.0
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.85, 0.72, 0.25)
	rm.emission_enabled = true
	rm.emission = Color(0.5, 0.4, 0.1)
	tor.material = rm
	ring.mesh = tor
	ring.position = Vector3(0, 0.25, 0)
	add_child(ring)

	# perimeter wall: chunky blocks with the nature pack wall pieces
	var wall_model := "res://assets/models/props/SM_StoneWall_01.fbx"
	var count := 24
	for i in count:
		var a := TAU * float(i) / float(count)
		var p := Vector3(cos(a), 0, sin(a)) * (ARENA_RADIUS + 2.0)
		_place(wall_model, p, -a + PI * 0.5, 3.6)
	# scenery ring: trees, rocks, rune stones
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var kinds := ["SM_Tree_01", "SM_Fir_02", "SM_Rock_10", "SM_RuneStone_06", "SM_SignPost_02"]
	for i in 44:
		var a := TAU * rng.randf()
		var r := ARENA_RADIUS + rng.randf_range(5.0, 20.0)
		var p := Vector3(cos(a), 0, sin(a)) * r
		var k: String = kinds[i % kinds.size()]
		var s := rng.randf_range(0.8, 1.5)
		var node := _place("res://assets/models/props/%s.fbx" % k, p, rng.randf() * TAU, s)
		node.name = "Scenery%d" % i

	# barrels near the centre: cover to shoot past
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var p := Vector3(cos(a), 0, sin(a)) * 13.0
		var b := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.8
		cm.bottom_radius = 0.8
		cm.height = 1.8
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.45, 0.22, 0.12)
		bm.metallic = 0.6
		bm.roughness = 0.5
		cm.material = bm
		b.mesh = cm
		b.position = p + Vector3(0, 0.9, 0)
		add_child(b)


func _prop_material(model: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var n := model.get_file().to_lower()
	if n.contains("fir"):
		m.albedo_color = Color(0.10, 0.24, 0.16)
	elif n.contains("tree"):
		m.albedo_color = Color(0.16, 0.32, 0.18)
	elif n.contains("rock"):
		m.albedo_color = Color(0.34, 0.33, 0.31)
	elif n.contains("rune"):
		m.albedo_color = Color(0.44, 0.45, 0.48)
	elif n.contains("wall"):
		m.albedo_color = Color(0.48, 0.45, 0.38)
	else:
		m.albedo_color = Color(0.40, 0.38, 0.34)
	m.roughness = 0.9
	m.metallic = 0.0
	return m


func _place(model: String, pos: Vector3, yaw: float, s: float) -> Node3D:
	var holder := Node3D.new()
	if ResourceLoader.exists(model):
		var art := (load(model) as PackedScene).instantiate()
		var box := AABB()
		var first := true
		for mi in art.find_children("*", "MeshInstance3D", true, false):
			var g := mi as MeshInstance3D
			var b: AABB = g.transform * g.get_aabb()
			box = b if first else box.merge(b)
			first = false
		if not first:
			art.position.y = -box.position.y
		var pm := _prop_material(model)
		for mi in art.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = pm
		holder.add_child(art)
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * s
	add_child(holder)
	return holder


func _build_player() -> void:
	bullets_root = Node3D.new()
	add_child(bullets_root)
	player_tank = Node3D.new()
	player_tank.set_script(load("res://scripts/tank.gd"))
	add_child(player_tank)
	player_tank.call("setup", self, "res://assets/models/tanks/main_battle_tank_LOD0.glb", TANK_SCALE, true)
	player_tank.set("team", 0)
	player_tank.set("radius", 2.6)
	player_tank.set("hp", 6.0)
	player_tank.set("max_hp", 6.0)
	tanks.append(player_tank)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 52.0
	camera.near = 0.5
	camera.far = 600.0
	add_child(camera)
	camera.global_position = Vector3(0, 46, 31)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	cam_pos = camera.global_position


# =============================================================== game flow
func start_run() -> void:
	for t in tanks.duplicate():
		if t != player_tank and is_instance_valid(t):
			t.queue_free()
	tanks = [player_tank]
	for b in bullets_root.get_children():
		b.queue_free()
	player_tank.global_position = Vector3(0, 0, 10)
	player_tank.set("alive", true)
	player_tank.set("hp", 6.0)
	player_tank.set("speed", 0.0)
	player_tank.rotation.y = PI * 0.5
	player_tank.set("hull_yaw", PI * 0.5)
	wave = 0
	score = 0
	kills = 0
	wave_timer = 2.0
	spawn_queue = 0
	running = true
	overlay.visible = false
	hud_root.visible = true
	play_music("music_game.ogg")
	_next_wave()


func _next_wave() -> void:
	wave += 1
	if wave > TOTAL_WAVES:
		_finish(true)
		return
	spawn_queue = 2 + wave
	spawn_cooldown = 0.4
	alert("الموجة %d" % wave)


func _finish(won: bool) -> void:
	running = false
	play_music("music_gameover.ogg")
	show_results(won)


func _physics_process(delta: float) -> void:
	if running:
		wave_timer -= delta
		if spawn_queue > 0:
			spawn_cooldown -= delta
			if spawn_cooldown <= 0.0:
				spawn_cooldown = randf_range(0.8, 1.8)
				spawn_queue -= 1
				_spawn_enemy()
		elif _living_enemies() == 0:
			if wave_timer <= 0.0:
				wave_timer = 5.0
				_next_wave()
	# camera follow
	if player_tank and camera:
		var target := player_tank.global_position + Vector3(0, 0, 0)
		var want := target + Vector3(0, 44, 30)
		cam_pos = cam_pos.lerp(want, clampf(delta * 3.2, 0.0, 1.0))
		camera.global_position = cam_pos
		camera.look_at(target + Vector3(0, 2.0, 6.0), Vector3.UP)
	_update_hud()
	_update_reticle()


func _living_enemies() -> int:
	var n := 0
	for t in tanks:
		if t != player_tank and is_instance_valid(t) and t.alive:
			n += 1
	return n


func _spawn_enemy() -> void:
	var kinds := [
		["res://assets/models/tanks/tank_early_LOD0.glb", 1.35, 2.0, 26.0],
		["res://assets/models/tanks/tank_improved_LOD0.glb", 1.3, 3.0, 34.0],
		["res://assets/models/tanks/heavy_advanced_LOD0.glb", 1.15, 5.0, 24.0],
		["res://assets/models/tanks/td_early_LOD0.glb", 1.4, 2.0, 40.0],
	]
	var pick: Array = kinds[mini(wave - 1, kinds.size() - 1)]
	if wave >= 5 and randf() > 0.6:
		pick = kinds[2]
	var e := Node3D.new()
	e.set_script(load("res://scripts/ai_tank.gd"))
	add_child(e)
	var a := randf() * TAU
	var pos := Vector3(cos(a), 0, sin(a)) * (ARENA_RADIUS - 8.0)
	e.global_position = pos
	e.call("setup", self, pick[0], pick[1])
	e.set("hp", pick[2])
	e.set("max_hp", pick[2])
	e.set("preferred_range", minf(pick[3], 18.0))
	e.set("bullet_speed", 32.0 + wave * 1.5)
	e.set("fire_rate", maxf(0.9, 2.0 - wave * 0.1))
	e.set("max_speed", 8.0 + wave * 0.4)
	tanks.append(e)


func spawn_bullet(from: Vector3, dir: Vector3, speed: float, dmg: float, shooter: Node3D) -> void:
	var b := Node3D.new()
	b.set_script(load("res://scripts/bullet.gd"))
	bullets_root.add_child(b)
	b.global_position = from
	var raw: Variant = shooter.get("team")
	var team: int = 0 if raw == null else int(raw)
	b.call("setup", dir, speed, dmg, shooter, team, Color(1.0, 0.85, 0.3) if team == 0 else Color(1.0, 0.35, 0.25))
	flash_muzzle(from)
	play_sfx("hit_metal", 0.25)


func flash_muzzle(pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_energy = 4.0
	l.omni_range = 9.0
	l.light_color = Color(1.0, 0.8, 0.4)
	l.position = pos
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.16)
	tw.tween_callback(l.queue_free)


func spawn_debris(pos: Vector3, color: Color) -> void:
	var p := GPUParticles3D.new()
	p.amount = 26
	p.one_shot = true
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 75.0
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 16.0
	pm.gravity = Vector3(0, -18.0, 0)
	pm.scale_min = 0.25
	pm.scale_max = 0.6
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.35, 0.35, 0.35)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	m.material = mat
	p.draw_pass_1 = m
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_callback(p.queue_free)

	# shockwave ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.6
	tm.outer_radius = 1.2
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(1.0, 0.7, 0.3, 0.8)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.6, 0.2)
	rm.emission_energy_multiplier = 3.0
	tm.material = rm
	ring.mesh = tm
	ring.position = Vector3(pos.x, 0.5, pos.z)
	add_child(ring)
	var tw2 := create_tween()
	tw2.tween_property(ring, "scale", Vector3(7, 1, 7), 0.5)
	tw2.parallel().tween_property(ring, "transparency", 1.0, 0.5)
	tw2.tween_callback(ring.queue_free)


func spawn_hit_fx(pos: Vector3) -> void:
	play_sfx("explosion_small", 0.15)
	var p := GPUParticles3D.new()
	p.amount = 1
	p.one_shot = true
	p.lifetime = 0.5
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 90.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0, -6, 0)
	pm.scale_min = 0.3
	pm.scale_max = 0.7
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.3, 0.3, 0.3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.7, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.2)
	mat.emission_energy_multiplier = 3.0
	m.material = mat
	p.draw_pass_1 = m
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(p.queue_free)


func tank_died(t: Node3D) -> void:
	play_sfx("explosion_big", 0.1)
	spawn_debris(t.global_position + Vector3(0, 1.0, 0), Color(0.45, 0.42, 0.34))
	var p: Vector3 = t.global_position
	var blast := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.15)
	mat.emission_energy_multiplier = 5.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = mat
	blast.mesh = sm
	blast.position = p + Vector3(0, 1.2, 0)
	blast.scale = Vector3.ONE * 0.6
	add_child(blast)
	var tw := create_tween()
	tw.tween_property(blast, "scale", Vector3.ONE * 6.0, 0.45)
	tw.parallel().tween_property(blast, "transparency", 1.0, 0.45)
	tw.tween_callback(blast.queue_free)
	if t == player_tank:
		_finish(false)
	else:
		kills += 1
		score += 100 + wave * 20
		t.queue_free()
		tanks.erase(t)


# =============================================================== input
func get_move_input() -> Vector2:
	return move_input


func tank_input() -> Vector2:
	var k := Vector2.ZERO
	k.x = Input.get_axis("move_left", "move_right")
	k.y = Input.get_axis("move_forward", "move_back")
	if k.length() > 1.0:
		k = k.normalized()
	move_input = k
	if touch_move.length() > 0.08:
		move_input = touch_move
	return move_input


func wants_fire() -> bool:
	return true


func has_target() -> bool:
	return _living_enemies() > 0


func aim_target() -> Vector3:
	## the player turret always tracks the nearest living enemy
	var best: Node3D = null
	var bd := INF
	for t in tanks:
		if t == player_tank or not is_instance_valid(t) or not t.alive:
			continue
		var d: float = t.global_position.distance_squared_to(player_tank.global_position)
		if d < bd:
			bd = d
			best = t
	if best:
		return best.global_position + Vector3(0, 1.1, 0)
	return player_tank.global_position + Vector3(0, 0, -30)


func _unhandled_input(event: InputEvent) -> void:
	if player_tank == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.position.x < 640 * 0.45:
			player_tank.set_meta("touch_active", t.pressed)
			player_tank.set_meta("touch_origin", t.position if t.pressed else Vector2.ZERO)
			if not t.pressed:
				touch_move = Vector2.ZERO
		else:
			touch_fire = t.pressed
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if bool(player_tank.get_meta("touch_active", false)):
			var origin: Vector2 = player_tank.get_meta("touch_origin", d.position)
			var v := (d.position - origin) / 90.0
			v = v.limit_length(1.0)
			touch_move = v
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			player_tank.set_meta("touch_active", mb.pressed)
			player_tank.set_meta("touch_origin", mb.position if mb.pressed else Vector2.ZERO)
			if not mb.pressed:
				touch_move = Vector2.ZERO
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if bool(player_tank.get_meta("touch_active", false)):
			var origin: Vector2 = player_tank.get_meta("touch_origin", mm.position)
			var v := (mm.position - origin) / 90.0
			touch_move = v.limit_length(1.0)
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		show_menu()


# =============================================================== HUD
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
	top.offset_top = 18
	top.offset_right = -24
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var left := VBoxContainer.new()
	top.add_child(left)
	left.add_child(_label("النقاط", 18, Color(1.0, 0.82, 0.4)))
	score_label = _label("0", 40, Color.WHITE)
	left.add_child(score_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var right := VBoxContainer.new()
	top.add_child(right)
	var wl := _label("الموجة", 18, Color(0.7, 0.9, 1.0))
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(wl)
	wave_label = _label("1/%d" % TOTAL_WAVES, 40, Color.WHITE)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(wave_label)

	# hull integrity bar bottom-left
	var hp_box := VBoxContainer.new()
	hp_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hp_box.offset_left = 26
	hp_box.offset_top = -92
	hp_box.offset_right = 286
	hp_box.offset_bottom = -30
	root.add_child(hp_box)
	var hl := _label("المدرعة", 16, Color(0.85, 0.9, 1.0))
	hp_box.add_child(hl)
	hp_bar = ProgressBar.new()
	hp_bar.max_value = 100
	hp_bar.value = 100
	hp_bar.custom_minimum_size = Vector2(240, 18)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.85, 0.45)
	fill.corner_radius_top_left = 8
	fill.corner_radius_top_right = 8
	fill.corner_radius_bottom_left = 8
	fill.corner_radius_bottom_right = 8
	hp_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.12, 0.16, 0.8)
	bg.corner_radius_top_left = 8
	bg.corner_radius_top_right = 8
	bg.corner_radius_bottom_left = 8
	bg.corner_radius_bottom_right = 8
	hp_bar.add_theme_stylebox_override("background", bg)
	hp_box.add_child(hp_bar)

	alert_label = _label("", 56, Color(1.0, 0.75, 0.3))
	alert_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	alert_label.position = Vector2(0, 96)
	alert_label.size = Vector2(960, 80)
	alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert_label.modulate.a = 0.0
	root.add_child(alert_label)

	# virtual stick graphic
	stick = Control.new()
	stick.set_anchors_preset(Control.PRESET_FULL_RECT)
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stick)
	stick_base = _circle(Color(0.2, 0.55, 0.9, 0.28), 150)
	stick_base.position = Vector2(40, 540 - 210)
	stick.add_child(stick_base)
	stick_knob = _circle(Color(0.85, 1, 1, 0.85), 62)
	stick_knob.position = stick_base.position + Vector2(44, 44)
	stick.add_child(stick_knob)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	ui_base.add_child(overlay)


var stick: Control
var stick_base: Control
var stick_knob: Control


func _circle(color: Color, d: float) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = int(d / 2)
	sb.corner_radius_top_right = int(d / 2)
	sb.corner_radius_bottom_left = int(d / 2)
	sb.corner_radius_bottom_right = int(d / 2)
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(d, d)
	p.custom_minimum_size = Vector2(d, d)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 8
	ls.outline_color = Color(0, 0, 0, 0.8)
	l.label_settings = ls
	return l


func _big_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 70)
	b.add_theme_font_size_override("font_size", 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_left = 16
	sb.corner_radius_bottom_right = 16
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate() as StyleBoxFlat
	hv.bg_color = color.lightened(0.2)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	return b


func _update_reticle() -> void:
	if player_tank == null:
		return
	var target := aim_target()
	if reticle == null:
		reticle = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 2.6
		tm.outer_radius = 3.1
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(1.0, 0.3, 0.25)
		rm.emission_enabled = true
		rm.emission = Color(1.0, 0.25, 0.2)
		rm.emission_energy_multiplier = 2.0
		tm.material = rm
		reticle.mesh = tm
		add_child(reticle)
	reticle.global_position = Vector3(target.x, 0.4, target.z)
	reticle.rotation.y += 0.02


var reticle: MeshInstance3D

func _update_hud() -> void:
	if player_tank == null:
		return
	hp_bar.value = clampf(float(player_tank.get("hp")) / maxf(1.0, float(player_tank.get("max_hp"))) * 100.0, 0.0, 100.0)
	score_label.text = str(score)
	wave_label.text = "%d/%d" % [wave, TOTAL_WAVES]
	kills_label = kills_label
	# stick knob follows input
	if stick_knob and stick_base:
		var v := touch_move
		stick_knob.position = stick_base.position + Vector2(v.x, v.y) * 44.0 + Vector2(44, 44)


func alert(text: String) -> void:
	alert_label.text = text
	alert_label.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(alert_label, "modulate:a", 0.0, 0.6)


# =============================================================== screens
func _clear(container: Control) -> void:
	for c in container.get_children():
		c.queue_free()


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


func show_menu() -> void:
	running = false
	hud_root.visible = false
	overlay.visible = true
	_clear(overlay)
	play_music("music_menu.ogg")
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.07, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center_column(16)
	var title := _label("حلبة الفولاذ", 66, Color(1.0, 0.82, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("STEEL ARENA 3D", 24, Color(0.75, 0.9, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var hint := _label("حرّك مدرعتك وأبقِ البرج على العدو — الإطلاق تلقائي", 20, Color(0.9, 0.93, 1.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	var b := _big_button("ابدأ المعركة", Color(0.85, 0.45, 0.15))
	b.pressed.connect(start_run)
	box.add_child(b)
	_shrink(box)
	# park the camera over the arena for the title shot
	if player_tank:
		player_tank.global_position = Vector3(0, 0, 10)
		player_tank.rotation.y = PI * 0.5
	cam_pos = Vector3(0, 46, 31)


func show_results(won: bool) -> void:
	overlay.visible = true
	hud_root.visible = false
	_clear(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center_column(16)
	var t := _label("انتصار!" if won else "دُمّرت المدرعة", 54, Color(0.55, 1.0, 0.6) if won else Color(1.0, 0.45, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var s := _label("النقاط: %d   •   الموجة: %d   •   تدمير: %d" % [score, wave, kills], 26, Color(0.9, 0.95, 1.0))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(s)
	_shrink(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var again := _big_button("مرة أخرى", Color(0.85, 0.45, 0.15))
	again.pressed.connect(start_run)
	row.add_child(again)
	var home := _big_button("القائمة", Color(0.32, 0.35, 0.55))
	home.pressed.connect(show_menu)
	row.add_child(home)
