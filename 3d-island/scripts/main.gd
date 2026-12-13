extends Node3D
## ISLAND HOPPER 3D — hop a cartoon crab between floating islands, collect every
## shell, then reach the temple beacon. Three levels, each with its own sky.
##
## Assets: Toon Tropical Lite (tiles/props/crab), CosmoKit planets,
## Stylized Ancient Temple, Virtual Joystick addon (touch movement).

const LEVEL_DATA := [
	{
		"name": "الشاطئ الهادئ",
		"islands": [[0, 0, 5.0], [13, 3, 4.0], [24, -4, 4.0], [33, 6, 4.0], [44, -2, 5.0]],
		"shells": 7,
		"goal": 4,
		"palette": 0,
	},
	{
		"name": "الأرخبيل الغائم",
		"islands": [[0, 0, 5.0], [11, 8, 4.2], [20, 1, 3.8], [28, 10, 3.8], [36, 2, 3.8], [46, 9, 4.5]],
		"shells": 9,
		"goal": 5,
		"palette": 1,
	},
	{
		"name": "جزيرة البركان",
		"islands": [[0, 0, 4.5], [10, -7, 3.6], [19, -14, 3.4], [29, -8, 3.4], [39, -15, 3.4], [49, -6, 3.6], [60, -12, 5.0]],
		"shells": 11,
		"goal": 6,
		"palette": 2,
	},
]

var level := 0
var running := false
var total_shells := 0
var shells_found := 0
var score := 0
var best := 0
var elapsed := 0.0
var falls := 0
var level_root: Node3D
var islands: Array = []
var palm_spots: Array = []
var shells: Array = []
var goal: Node3D
var player: CharacterBody3D
var cam: Camera3D
var cam_yaw := 0.5
var cam_pitch := 0.46
var cam_dist := 10.5
var env_node: WorldEnvironment

var hud: CanvasLayer
var overlay: Control
var hud_root: Control
var score_label: Label
var time_label: Label
var shell_label: Label
var level_label: Label
var big: Label
var guide: Label
var guide_hint: Label
var stick: Control
var touch_jump := false
var touch_dash := false

var sfx := {}
var sfx_players: Array = []
var music: AudioStreamPlayer


func _ready() -> void:
	randomize()
	_load_best()
	_setup_audio()
	_build_env()
	_build_sky_props()
	_build_clouds()
	_build_player()
	_build_camera()
	_build_hud()
	_load_level(0)
	show_menu()
	if OS.get_cmdline_user_args().has("--shot"):
		Engine.max_fps = 30
		call_deferred("_shot")


# ------------------------------------------------------------------ audio
func _setup_audio() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -15.0
	add_child(music)
	if ResourceLoader.exists("res://assets/audio/pickup.wav"):
		sfx["pickup"] = load("res://assets/audio/pickup.wav")
	for nm in ["hit_metal", "shield_on"]:
		var path: String = "res://assets/audio/" + nm + ".ogg"
		if ResourceLoader.exists(path):
			sfx[nm] = load(path)
	sfx["jump"] = sfx.get("shield_on")
	sfx["whoosh"] = sfx.get("hit_metal")


func play_music(file: String) -> void:
	var path: String = "res://assets/audio/" + file
	if ResourceLoader.exists(path):
		music.stream = load(path)
		music.play()


func play_sfx(n: String, pitch_var := 0.08) -> void:
	if not sfx.has(n) or sfx[n] == null:
		return
	for p in sfx_players:
		if not p.playing:
			p.stream = sfx[n]
			p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
			p.volume_db = -8.0
			p.play()
			return


# ------------------------------------------------------------------ world
func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.14, 0.42, 0.8)
	psm.sky_horizon_color = Color(0.72, 0.88, 0.95)
	psm.ground_horizon_color = Color(0.42, 0.68, 0.82)
	psm.ground_bottom_color = Color(0.13, 0.44, 0.62)
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.52
	env.glow_enabled = true
	env.glow_intensity = 0.12
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.72, 0.88)
	env.fog_density = 0.0011
	env_node = WorldEnvironment.new()
	env_node.environment = env
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.rotation_degrees = Vector3(-52, 40, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)

	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.08, 0.45, 0.66)
	wmat.roughness = 0.2
	wmat.metallic = 0.25
	plane.material = wmat
	var sea := MeshInstance3D.new()
	sea.mesh = plane
	sea.position.y = -3.2
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


func _build_sky_props() -> void:
	var planets := ["EA05_Planets_Jowisz_01a", "EA05_Planets_Mars_01a", "EA05_Planets_Moon_01a", "EA05_Planets_Earth_01a"]
	var spots := [Vector3(-95, 62, -125), Vector3(78, 48, -155), Vector3(-42, 80, -185), Vector3(125, 70, -95)]
	var tints := [Color(1.0, 0.86, 0.62), Color(1.0, 0.72, 0.62), Color(0.78, 0.86, 1.0), Color(0.72, 0.95, 0.86)]
	for i in planets.size():
		var n := (load("res://assets/models/planets/%s.glb" % planets[i]) as PackedScene).instantiate() as Node3D
		n.position = spots[i]
		n.scale = Vector3.ONE * (3.2 + i * 1.0)
		n.rotation_degrees = Vector3(randf_range(0, 40), randf_range(0, 360), 0)
		_flat_tint(n, tints[i])
		add_child(n)


## Soft low-poly clouds so the sky band never reads as empty colour.
func _build_clouds() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.92)
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.85, 0.93, 1.0)
	mat.emission_energy_multiplier = 0.25
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 26:
		var cluster := Node3D.new()
		var a := rng.randf() * TAU
		var r := rng.randf_range(55.0, 150.0)
		cluster.position = Vector3(cos(a) * r, rng.randf_range(10.0, 26.0), sin(a) * r)
		add_child(cluster)
		for k in rng.randi_range(3, 6):
			var sph := SphereMesh.new()
			sph.radius = rng.randf_range(4.0, 9.0)
			sph.height = sph.radius * 1.25
			sph.radial_segments = 10
			sph.rings = 5
			var puff := MeshInstance3D.new()
			puff.mesh = sph
			puff.material_override = mat
			puff.position = Vector3(rng.randf_range(-11.0, 11.0), rng.randf_range(-2.0, 2.0), rng.randf_range(-7.0, 7.0))
			puff.scale = Vector3(1.0, rng.randf_range(0.45, 0.7), 1.0)
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cluster.add_child(puff)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(load("res://scripts/player_crab.gd"))
	add_child(player)
	player.call("setup", self)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.2
	cam.far = 700.0
	cam.current = true
	add_child(cam)


# ------------------------------------------------------------------ levels
func _load_level(idx: int) -> void:
	level = idx
	if level_root and is_instance_valid(level_root):
		level_root.queue_free()
	islands.clear()
	palm_spots.clear()
	shells.clear()
	goal = null
	level_root = Node3D.new()
	add_child(level_root)

	var data: Dictionary = LEVEL_DATA[idx]
	var list: Array = data["islands"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + idx
	_apply_palette(int(data["palette"]))

	for i in list.size():
		var row: Array = list[i]
		var pos := Vector2(float(row[0]), float(row[1]))
		var radius := float(row[2])
		var y := 0.0
		if i > 0:
			y = float(i % 3) * 1.2
		_make_island(Vector3(pos.x, y, pos.y), radius, rng)

	_make_goal(int(data["goal"]))

	var first: Dictionary = islands[0]
	player.call("respawn", first["top"] + Vector3(0, 1.4, 0))
	cam.global_position = player.global_position + Vector3(0, 9, 12)
	total_shells = int(data["shells"])
	shells_found = 0
	elapsed = 0.0
	_spawn_shells(rng)
	_update_hud_static()


func _apply_palette(pal: int) -> void:
	if env_node == null:
		return
	var mat := (env_node.environment.sky.sky_material as ProceduralSkyMaterial)
	match pal:
		0:
			mat.sky_top_color = Color(0.14, 0.42, 0.8)
			mat.sky_horizon_color = Color(0.72, 0.88, 0.95)
		1:
			mat.sky_top_color = Color(0.28, 0.22, 0.55)
			mat.sky_horizon_color = Color(0.98, 0.68, 0.52)
		2:
			mat.sky_top_color = Color(0.38, 0.1, 0.14)
			mat.sky_horizon_color = Color(0.95, 0.52, 0.28)
	env_node.environment.fog_light_color = mat.sky_horizon_color


func _make_island(center: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	var holder := Node3D.new()
	holder.position = center
	level_root.add_child(holder)

	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius * 0.95
	cyl.height = 0.8
	shape.shape = cyl
	shape.position = Vector3(0, -0.4, 0)
	body.add_child(shape)
	holder.add_child(body)

	var tile_ps := load("res://assets/models/tiles/SM_Island_Tile_Sand.glb") as PackedScene
	if tile_ps == null:
		push_error("island sand tile missing")
		return
	# Sand body: a clean low-poly cylinder reads far better in motion than a
	# stack of puzzle plates, and the kits tiles are kept for detail on top.
	var sand := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = radius
	dome.height = radius * 1.05
	dome.radial_segments = 18
	dome.rings = 6
	var sand_mat := StandardMaterial3D.new()
	sand_mat.albedo_color = Color(0.97, 0.83, 0.6)
	sand_mat.roughness = 0.95
	dome.material = sand_mat
	sand.mesh = dome
	sand.position.y = -radius * 0.52 + 0.03
	holder.add_child(sand)

	var base := MeshInstance3D.new()
	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = radius * 0.99
	cyl_mesh.bottom_radius = radius * 0.72
	cyl_mesh.height = 3.4
	cyl_mesh.radial_segments = 16
	cyl_mesh.rings = 1
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.88, 0.74, 0.55)
	base_mat.roughness = 1.0
	cyl_mesh.material = base_mat
	base.mesh = cyl_mesh
	base.position.y = -1.9
	holder.add_child(base)

	# wet sand lip just under the waterline
	var lip := MeshInstance3D.new()
	var lip_mesh := CylinderMesh.new()
	lip_mesh.top_radius = radius * 1.06
	lip_mesh.bottom_radius = radius * 0.9
	lip_mesh.height = 0.9
	lip_mesh.radial_segments = 14
	var lip_mat := StandardMaterial3D.new()
	lip_mat.albedo_color = Color(0.93, 0.79, 0.6)
	lip_mat.roughness = 1.0
	lip_mesh.material = lip_mat
	lip.mesh = lip_mesh
	lip.position.y = -1.9
	holder.add_child(lip)

	# wet-sand collar where the beach meets the sea
	var collar := MeshInstance3D.new()
	var collar_mesh := CylinderMesh.new()
	collar_mesh.top_radius = radius * 1.02
	collar_mesh.bottom_radius = radius * 0.95
	collar_mesh.height = 0.7
	collar_mesh.radial_segments = 18
	var collar_mat := StandardMaterial3D.new()
	collar_mat.albedo_color = Color(0.84, 0.72, 0.55)
	collar_mat.roughness = 1.0
	collar_mesh.material = collar_mat
	collar.mesh = collar_mesh
	collar.position.y = -0.62
	holder.add_child(collar)

	# a few of the kit's sand plates drifting on the slope for texture
	var tile_plate := load("res://assets/models/tiles/SM_Island_Tile_Sand.glb") as PackedScene
	if tile_plate:
		for k in int(clampf(radius * 0.7, 2.0, 5.0)):
			var a := rng.randf() * TAU
			var plate := tile_plate.instantiate() as Node3D
			_tint(plate, Color(1.0, 0.9, 0.7))
			plate.scale = Vector3(0.45, 0.3, 0.45)
			plate.position = Vector3(cos(a) * radius * 0.86, -0.5, sin(a) * radius * 0.86)
			plate.rotation.y = rng.randf() * TAU
			holder.add_child(plate)

	for k in 3:
		var rock := (load("res://assets/models/props/SM_Island_Rock_Medium.glb") as PackedScene).instantiate() as Node3D
		var a2 := rng.randf() * TAU
		rock.position = Vector3(cos(a2) * radius * 0.72, -0.95, sin(a2) * radius * 0.72)
		rock.scale = Vector3.ONE * rng.randf_range(0.5, 0.85)
		rock.rotation = Vector3(rng.randf() * 0.3, rng.randf() * TAU, rng.randf() * 0.3)
		_tint(rock, Color(0.86, 0.8, 0.72))
		holder.add_child(rock)

	# one or two palms on the rim only, so the playable middle stays readable
	var palms := 1 if radius < 4.2 else 2
	palm_spots.clear()
	for k in palms:
		var palm_name := "SM_Island_PalmTree_Tall" if k % 2 == 0 else "SM_Island_PalmTree_Short"
		var palm := (load("res://assets/models/props/%s.glb" % palm_name) as PackedScene).instantiate() as Node3D
		var a3 := TAU * float(k) / float(palms) + rng.randf_range(-0.5, 0.5)
		var r3 := radius * rng.randf_range(0.68, 0.8)
		var pp := Vector3(cos(a3) * r3, 0, sin(a3) * r3)
		palm.position = pp
		palm.rotation.y = rng.randf() * TAU
		palm.scale = Vector3.ONE * (clampf(radius / 6.5, 0.42, 0.95) * rng.randf_range(0.9, 1.05))
		holder.add_child(palm)
		palm_spots.append(center + pp)
	for k in int(radius * 0.5):
		var bush := (load("res://assets/models/props/SM_Island_Bush_A.glb") as PackedScene).instantiate() as Node3D
		var a4 := TAU * float(k) / maxf(1.0, radius * 0.5) + rng.randf_range(-0.35, 0.35)
		var r4 := radius * rng.randf_range(0.5, 0.78)
		bush.position = Vector3(cos(a4) * r4, -0.05, sin(a4) * r4)
		bush.rotation.y = rng.randf() * TAU
		bush.scale = Vector3.ONE * (clampf(radius / 6.0, 0.5, 1.2) * rng.randf_range(0.9, 1.3))
		holder.add_child(bush)
	if rng.randf() > 0.4:
		var crate := (load("res://assets/models/props/SM_Island_Crate.glb") as PackedScene).instantiate() as Node3D
		crate.position = Vector3(radius * 0.42, 0, radius * 0.3)
		crate.rotation.y = rng.randf() * TAU
		crate.scale = Vector3.ONE * clampf(radius / 6.0, 0.5, 0.9)
		holder.add_child(crate)
	if rng.randf() > 0.6:
		var camp := (load("res://assets/models/props/SM_Island_Campfire.glb") as PackedScene).instantiate() as Node3D
		camp.position = Vector3(-radius * 0.4, 0, radius * 0.25)
		holder.add_child(camp)

	islands.append({"node": holder, "center": center, "radius": radius, "top": center + Vector3(0, 0.4, 0)})


## Give a model a flat pastel colour (used for the sky planets so they read
## as decorative moons instead of grey rock).
func _flat_tint(node: Node, col: Color) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.85
		m.emission_enabled = true
		m.emission = col * 0.35
		for si in (g.mesh.get_surface_count() if g.mesh else 0):
			g.set_surface_override_material(si, m)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Multiply a model's base colour without losing its palette texture.
func _tint(node: Node, col: Color) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		if g.mesh == null:
			continue
		for si in g.mesh.get_surface_count():
			var src := g.get_active_material(si)
			if src is StandardMaterial3D and (src as StandardMaterial3D).albedo_texture:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = col
				g.set_surface_override_material(si, m)


func _make_goal(idx: int) -> void:
	# goal marker: a stone plinth from the island pack topped with a shrine of
	# crates and a big glowing beacon (the temple model is not shipped, its
	# textures blow past this machine's import memory)
	var info: Dictionary = islands[idx]
	goal = Node3D.new()
	var plinth := (load("res://assets/models/props/SM_Island_Rock_Medium.glb") as PackedScene).instantiate() as Node3D
	plinth.scale = Vector3(3.4, 3.0, 3.4)
	plinth.position = Vector3(0, -0.2, 0)
	goal.add_child(plinth)
	for k in 3:
		var crate := (load("res://assets/models/props/SM_Island_Crate.glb") as PackedScene).instantiate() as Node3D
		var ang := TAU * float(k) / 3.0
		crate.position = Vector3(cos(ang) * 1.1, 0.9, sin(ang) * 1.1)
		crate.rotation.y = ang
		crate.scale = Vector3.ONE * 1.2
		goal.add_child(crate)
	var chest := (load("res://assets/models/props/SM_Island_Chest_Open.glb") as PackedScene).instantiate() as Node3D
	chest.position = Vector3(0, 2.2, 0)
	chest.scale = Vector3.ONE * 1.6
	chest.rotation.y = 0.4
	goal.add_child(chest)

	var beacon := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.75
	sph.height = 1.5
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.85, 0.3)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.7, 0.2)
	bmat.emission_energy_multiplier = 4.0
	sph.material = bmat
	beacon.mesh = sph
	beacon.position = Vector3(0, 4.2, 0)
	goal.add_child(beacon)
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.2
	cyl.height = 2.4
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.55, 0.5, 0.42)
	cyl.material = pmat
	pillar.mesh = cyl
	pillar.position = Vector3(0, 3.0, 0)
	goal.add_child(pillar)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.35)
	light.light_energy = 3.2
	light.omni_range = 16.0
	light.position = beacon.position
	goal.add_child(light)
	goal.position = info["top"]
	goal.set_meta("beacon", beacon)
	level_root.add_child(goal)


func _spawn_shells(rng: RandomNumberGenerator) -> void:
	for i in total_shells:
		var info: Dictionary = islands[rng.randi() % islands.size()]
		var centre: Vector3 = info["top"]
		var radius: float = info["radius"]
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(0.15, 0.65)
		var shell := Node3D.new()
		var mesh := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.42
		sphere.height = 0.84
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.6, 0.8)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.4, 0.6)
		mat.emission_energy_multiplier = 1.4
		mat.roughness = 0.25
		sphere.material = mat
		mesh.mesh = sphere
		mesh.position.y = 0.95
		shell.add_child(mesh)
		shell.position = centre + Vector3(cos(a) * r, 0.0, sin(a) * r)
		level_root.add_child(shell)
		shells.append(shell)


# ------------------------------------------------------------------ gameplay
func stick_vector() -> Vector2:
	if stick == null:
		return Vector2.ZERO
	var out: Vector2 = stick.get("output")
	if out.length() < 0.12:
		return Vector2.ZERO
	return Vector2(out.x, -out.y)


func land(pos: Vector3) -> void:
	puff(pos)


func puff(pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 10
	p.one_shot = true
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.position = pos + Vector3(0, 0.2, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 80.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -6, 0)
	pm.scale_min = 0.2
	pm.scale_max = 0.5
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.95, 0.85, 0.8)
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.9)
	tw.tween_callback(p.queue_free)


func fell() -> void:
	falls += 1
	# put the crab back on the nearest island edge, not the very first island,
	# so a missed hop costs time instead of the whole run
	var back: Vector3 = islands[0]["top"]
	var best := 1e9
	for isl in islands:
		var t: Vector3 = isl["top"]
		var d: float = Vector2(player.global_position.x - t.x, player.global_position.z - t.z).length()
		if d < best:
			best = d
			back = t
	player.call("respawn", back + Vector3(0, 1.6, 0))
	elapsed = maxf(0.0, elapsed - 3.0)
	big_text("سقطت! -٣ ثواني")


func _physics_process(delta: float) -> void:
	if running:
		elapsed += delta
	if not running:
		return
	for i in range(shells.size() - 1, -1, -1):
		var s: Node3D = shells[i]
		if not is_instance_valid(s):
			continue
		s.rotation.y += delta * 2.0
		if player.global_position.distance_to(s.global_position + Vector3(0, 1.0, 0)) < 2.0:
			shells.remove_at(i)
			s.queue_free()
			shells_found += 1
			score += 50
			play_sfx("pickup")
			big_text("صدفة %d/%d" % [shells_found, total_shells])
			_update_hud_static()
	if goal:
		var bcn := goal.get_meta("beacon", null) as Node3D
		if bcn:
			bcn.rotation.y += delta * 1.6
			bcn.position.y = 4.2 + sin(Time.get_ticks_msec() / 350.0) * 0.18
	if goal and player.global_position.distance_to(goal.global_position) < 3.6:
		_win_level()
	_update_camera(delta)
	_update_hud()


func _win_level() -> void:
	if shells_found < total_shells:
		if not has_meta("warned") or Time.get_ticks_msec() - int(get_meta("warned")) > 2500:
			set_meta("warned", Time.get_ticks_msec())
			big_text("اجمع الأصداف أولاً %d/%d" % [shells_found, total_shells])
		return
	running = false
	score += 500 + int(maxf(0.0, 180.0 - elapsed) * 2.0)
	play_music("music_gameover.ogg")
	if level + 1 < LEVEL_DATA.size():
		_show_level_clear()
	else:
		_finish_game()


func _show_level_clear() -> void:
	overlay.visible = true
	_clear_overlay()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.1, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(14)
	var t := _label("أكملت %s!" % String(LEVEL_DATA[level]["name"]), 42, Color(1.0, 0.85, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var info := _label("النقاط %d   •   الوقت %.1f ث" % [score, elapsed], 21, Color(0.85, 0.95, 1.0))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var nxt := _btn("المرحلة التالية", Color(1.0, 0.55, 0.15))
	nxt.pressed.connect(next_level)
	box.add_child(nxt)
	_shrink(box)


func next_level() -> void:
	overlay.visible = false
	_clear_overlay()
	_load_level(level + 1)
	running = true
	play_music("music_game.ogg")
	big_text("انطلق!")


func _finish_game() -> void:
	if score > best:
		best = score
		_save_best()
	overlay.visible = true
	_clear_overlay()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.1, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(14)
	var t := _label("خلصت الجزر كلها!", 44, Color(1.0, 0.85, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sc := _label("النقاط: %d" % score, 30, Color.WHITE)
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sc)
	var det := _label("أفضل نتيجة %d   •   السقطات %d" % [best, falls], 20, Color(0.85, 0.95, 1.0))
	det.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(det)
	var again := _btn("من جديد", Color(1.0, 0.55, 0.15))
	again.pressed.connect(start_game)
	box.add_child(again)
	var home := _btn("القائمة", Color(0.32, 0.38, 0.58))
	home.pressed.connect(show_menu)
	box.add_child(home)
	_shrink(box)


func start_game() -> void:
	score = 0
	falls = 0
	_load_level(0)
	overlay.visible = false
	_clear_overlay()
	hud_root.visible = true
	running = true
	touch_jump = false
	touch_dash = false
	play_music("music_game.ogg")
	big_text("انطلق!")


# ------------------------------------------------------------------ camera + HUD
func _update_camera(delta: float) -> void:
	var target: Vector3 = player.global_position + Vector3(0, 1.6, 0)
	var offset := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * cam_dist
	var want: Vector3 = target + offset
	# never let the lens dip under the waves
	want.y = maxf(want.y, 1.5)
	cam.global_position = cam.global_position.lerp(want, clampf(delta * 6.5, 0.0, 1.0))
	cam.global_position.y = maxf(cam.global_position.y, 1.2)
	cam.look_at(target, Vector3.UP)
	player.set("cam_yaw", cam_yaw + PI)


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


func _card(color: Color, radius := 16, border := 0) -> StyleBoxFlat:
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
		sb.border_color = Color(1, 1, 1, 0.4)
	return sb


func _panel(color: Color, radius := 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _card(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _btn(text: String, color: Color, size := Vector2(300, 74), font := 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	var sb := _card(color, 20)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", _card(color.lightened(0.16), 20))
	b.add_theme_stylebox_override("pressed", _card(color.darkened(0.12), 20))
	return b


func _pedal(glyph: String, text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = "%s\n%s" % [glyph, text]
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_stylebox_override("normal", _card(Color(color.r, color.g, color.b, 0.5), 26, 3))
	b.add_theme_stylebox_override("hover", _card(Color(color.r, color.g, color.b, 0.62), 26, 3))
	var pr := _card(Color(color.r, color.g, color.b, 0.98), 26, 3)
	pr.shadow_color = Color(color.r, color.g, color.b, 0.5)
	pr.shadow_size = 14
	b.add_theme_stylebox_override("pressed", pr)
	return b


func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var base := Control.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(base)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.add_child(hud_root)
	var vp := get_viewport().get_visible_rect().size
	var ui_scale := clampf(vp.x / 960.0 * 1.15, 1.0, 1.9)
	hud_root.scale = Vector2(ui_scale, ui_scale)
	hud_root.size = vp / ui_scale

	var left := _panel(Color(0.02, 0.1, 0.16, 0.6))
	left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left.position = Vector2(14, 12)
	hud_root.add_child(left)
	var lpad := MarginContainer.new()
	lpad.add_theme_constant_override("margin_left", 14)
	lpad.add_theme_constant_override("margin_right", 18)
	lpad.add_theme_constant_override("margin_top", 2)
	lpad.add_theme_constant_override("margin_bottom", 4)
	left.add_child(lpad)
	var lv := VBoxContainer.new()
	lpad.add_child(lv)
	lv.add_child(_label("النقاط", 15, Color(1.0, 0.85, 0.45)))
	score_label = _label("0", 32, Color.WHITE)
	lv.add_child(score_label)
	shell_label = _label("أصداف 0/0", 17, Color(1.0, 0.7, 0.85))
	lv.add_child(shell_label)

	var right := _panel(Color(0.02, 0.1, 0.16, 0.6))
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-176, 12)
	hud_root.add_child(right)
	var rpad := MarginContainer.new()
	rpad.add_theme_constant_override("margin_left", 18)
	rpad.add_theme_constant_override("margin_right", 14)
	rpad.add_theme_constant_override("margin_top", 2)
	rpad.add_theme_constant_override("margin_bottom", 4)
	right.add_child(rpad)
	var rv := VBoxContainer.new()
	rpad.add_child(rv)
	var ll := _label("المرحلة", 15, Color(0.8, 0.95, 1.0))
	ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(ll)
	level_label = _label("1/3", 32, Color.WHITE)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(level_label)
	time_label = _label("0.0 ث", 17, Color(0.8, 0.95, 1.0))
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(time_label)

	big = _label("", 54, Color(1, 0.9, 0.5))
	big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	big.position = Vector2(0, 120)
	big.size = Vector2(960, 70)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.modulate.a = 0.0
	hud_root.add_child(big)

	# compass arrow: points at the nearest shell (or the goal when all are
	# collected) and rides the edge of the screen when the target is off-camera
	guide = _label("▲", 40, Color(1.0, 0.82, 0.35))
	guide.size = Vector2(48, 48)
	guide.pivot_offset = Vector2(24, 24)
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	guide.visible = false
	guide.z_index = 100
	hud_root.add_child(guide)
	guide_hint = _label("", 13, Color(1, 1, 1, 0.85))
	guide_hint.size = Vector2(120, 20)
	guide_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_hint.visible = false
	guide_hint.z_index = 100
	hud_root.add_child(guide_hint)

	# virtual joystick (addon) bottom-left
	stick = (load("res://addons/virtual_joystick/virtual_joystick_scene.tscn") as PackedScene).instantiate() as Control
	stick.set("use_input_actions", false)
	stick.set("joystick_mode", 0)
	stick.set("visibility_mode", 0)
	stick.set("clampzone_size", 70.0)
	stick.set("deadzone_size", 6.0)
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stick.position = Vector2(10, -272)
	stick.size = Vector2(262, 262)
	hud_root.add_child(stick)
	var sbase := stick.get_node_or_null("Base")
	if sbase is TextureRect:
		(sbase as TextureRect).modulate = Color(1, 1, 1, 0.55)
	var stip := stick.get_node_or_null("Base/Tip")
	if stip is TextureRect:
		(stip as TextureRect).modulate = Color(0.95, 0.85, 0.6, 0.95)

	var jump := _pedal("▲", "قفز", Color(0.2, 0.75, 0.4))
	jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jump.position = Vector2(-150, -186)
	jump.size = Vector2(140, 176)
	hud_root.add_child(jump)
	jump.button_down.connect(func(): touch_jump = true)
	jump.button_up.connect(func(): touch_jump = false)

	var dash := _pedal("»", "اندفاع", Color(0.35, 0.55, 0.95))
	dash.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dash.position = Vector2(-314, -186)
	dash.size = Vector2(154, 106)
	hud_root.add_child(dash)
	dash.button_down.connect(func(): touch_dash = true)
	dash.button_up.connect(func(): touch_dash = false)

	var pause := _pedal("‖", "إيقاف", Color(0.28, 0.32, 0.45))
	pause.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pause.position = Vector2(14, 112)
	pause.size = Vector2(104, 56)
	pause.add_theme_font_size_override("font_size", 15)
	hud_root.add_child(pause)
	pause.pressed.connect(show_pause)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	base.add_child(overlay)


func _update_hud_static() -> void:
	shell_label.text = "أصداف %d/%d" % [shells_found, total_shells]
	level_label.text = "%d/%d" % [level + 1, LEVEL_DATA.size()]


func _update_hud() -> void:
	score_label.text = str(score)
	time_label.text = "%.1f ث" % elapsed
	var gd: int = int(maxf(0.0, player.global_position.distance_to(goal.global_position) if goal else 0.0))
	level_label.text = "%d/%d" % [level + 1, LEVEL_DATA.size()]
	_update_guide()


## Project the current objective into screen space and swing the arrow at it.
func _update_guide() -> void:
	if guide == null:
		return
	var target: Node3D = null
	if not shells.is_empty():
		var best := 1e9
		for s in shells:
			if not is_instance_valid(s):
				continue
			var d: float = player.global_position.distance_to(s.global_position)
			if d < best:
				best = d
				target = s
	elif goal:
		target = goal
	if target == null:
		guide.visible = false
		guide_hint.visible = false
		return
	var vp := get_viewport().get_visible_rect().size
	var half: Vector2 = vp * 0.5 / hud_root.scale
	var c := half
	var tp: Vector3 = target.global_position + Vector3(0, 1.2, 0)
	var sp: Vector2 = cam.unproject_position(tp) / hud_root.scale
	var behind: bool = cam.is_position_behind(tp)
	var dir: Vector2 = sp - c
	if behind:
		dir = -dir
	if dir.length() < 0.001:
		dir = Vector2(0, 1)
	var on_screen: bool = not behind and absf(sp.x - half.x) < half.x * 0.82 and absf(sp.y - half.y) < half.y * 0.82
	var radius: float = minf(half.x, half.y) * 0.46
	var pos: Vector2 = sp if on_screen else c + dir.normalized() * radius
	guide.visible = true
	guide_hint.visible = true
	guide.position = pos - Vector2(24, 24)
	guide.rotation = dir.angle() - PI * 0.5
	guide.modulate = Color(1, 1, 1, 0.95) if on_screen else Color(1, 1, 1, 0.8)
	var metres: int = int(player.global_position.distance_to(target.global_position))
	guide_hint.text = "%dم" % metres
	guide_hint.position = pos + Vector2(-60, 26)


func big_text(text: String) -> void:
	big.text = text
	big.modulate.a = 1.0
	big.scale = Vector2(0.85, 0.85)
	big.pivot_offset = Vector2(480, 35)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(big, "scale", Vector2.ONE, 0.16)
	tw.tween_interval(0.75)
	tw.tween_property(big, "modulate:a", 0.0, 0.4)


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


func _clear_overlay() -> void:
	for c in overlay.get_children():
		c.queue_free()


func show_menu() -> void:
	running = false
	hud_root.visible = false
	overlay.visible = true
	_clear_overlay()
	play_music("music_menu.ogg")
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.06, 0.12, 0.4)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	var box := _center(10)
	var title := _label("قافز الجزر", 60, Color(1.0, 0.85, 0.35))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("ISLAND HOPPER 3D", 21, Color(0.85, 0.96, 1.0))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var card := _panel(Color(0.05, 0.1, 0.16, 0.6))
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	card.add_child(pad)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	pad.add_child(cv)
	var l1 := _label("اقفز بين الجزر واجمع كل الأصداف", 19, Color(0.95, 0.97, 1.0))
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l1)
	var l2 := _label("قفزة مزدوجة + اندفاع  •  ٣ مراحل  •  سلطعون !", 16, Color(0.8, 0.88, 0.96))
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(l2)
	box.add_child(card)
	if best > 0:
		var bs := _label("أفضل نتيجة: %d" % best, 20, Color(1.0, 0.85, 0.45))
		bs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(bs)
	var b := _btn("ابدأ اللعب", Color(1.0, 0.55, 0.15), Vector2(300, 76), 30)
	b.pressed.connect(start_game)
	box.add_child(b)
	_shrink(box)
	# asset credit line (Fab packs are personal use, so keep the notice visible)
	var credit := _label("أصول Fab — استخدام شخصي  •  Godot 4.8", 13, Color(1, 1, 1, 0.55))
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	credit.position = Vector2(0, -30)
	overlay.add_child(credit)


func show_pause() -> void:
	if not running:
		return
	running = false
	overlay.visible = true
	_clear_overlay()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.1, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := _center(12)
	var t := _label("إيقاف مؤقت", 40, Color(1.0, 0.85, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var info := _label("النقاط %d   •   أصداف %d/%d" % [score, shells_found, total_shells], 18, Color(0.85, 0.92, 1.0))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var resume := _btn("متابعة", Color(0.25, 0.7, 0.4), Vector2(240, 66), 26)
	resume.pressed.connect(resume_game)
	box.add_child(resume)
	var home := _btn("القائمة", Color(0.32, 0.38, 0.58), Vector2(200, 62), 22)
	home.pressed.connect(show_menu)
	box.add_child(home)
	_shrink(box)


func resume_game() -> void:
	overlay.visible = false
	_clear_overlay()
	running = true
	touch_jump = false
	touch_dash = false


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_ESCAPE:
			if running:
				show_pause()
			else:
				show_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if running:
			show_pause()


# ------------------------------------------------------------------ probe
func _shot() -> void:
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/i_menu.png")
	start_game()
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/i_start.png")
	Input.action_press("move_fwd")
	await get_tree().create_timer(0.7).timeout
	Input.action_press("jump")
	await get_tree().create_timer(0.5).timeout
	Input.action_release("jump")
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/i_hop.png")
	print("PROBE pos=", player.global_position, " shells=", shells_found, "/", total_shells, " score=", score)
	Input.action_release("move_fwd")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/i_idle.png")
	get_tree().quit()
