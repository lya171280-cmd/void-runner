extends Node3D
## main.gd — game shell for Rover Salvage 3D.
## Builds the scene by code (no hand-edited .tscn trees), runs the game loop,
## handles touch/keyboard input, HUD, waves and the survival timer.

# ------------------------------------------------------------------ tuning
const ARENA := 26.0          # half-size of the playable platform (metres)
const CAM_OFFSET := Vector3(0, 14.5, 12.0)
const RUN_TIME := 90.0       # seconds to survive

# ------------------------------------------------------------------ nodes
var cam: Camera3D
var world: Node3D
var player: CharacterBody3D
var player_ctl: Player3D
var hud: CanvasLayer
var hud_root: Control
var ui_base: Control
var score_label: Label
var time_label: Label
var wave_label: Label
var lives_box: HBoxContainer
var overlay: Control
var banner: Label
var banner_tween: Tween

# ------------------------------------------------------------------ state
var rng := RandomNumberGenerator.new()
var enemies: Array = []
var pickups: Array = []
var shots: Array = []
var running := false
var time_left := RUN_TIME
var score := 0
var wave := 1
var lives := 3
var wave_timer := 0.0
var spawn_timer := 0.0
var enemy_budget := 0
var magnet := 0.0

# model cache -------------------------------------------------------
const MODELS := {
	"rover": "res://assets/models/space/craft_speederC.glb",
	"cargoA": "res://assets/models/space/craft_cargoA.glb",
	"speederA": "res://assets/models/space/craft_speederA.glb",
	"speederB": "res://assets/models/space/craft_speederB.glb",
	"miner": "res://assets/models/space/craft_miner.glb",
	"racer": "res://assets/models/space/craft_racer.glb",
	"alien": "res://assets/models/space/alien.glb",
	"astronaut": "res://assets/models/space/astronautA.glb",
	"meteor": "res://assets/models/space/meteor.glb",
	"meteor_detailed": "res://assets/models/space/meteor_detailed.glb",
	"rock": "res://assets/models/space/rock_largeA.glb",
	"crate": "res://assets/models/prototype/crate.glb",
	"barrel": "res://assets/models/space/barrel.glb",
	"column": "res://assets/models/prototype/column.glb",
	"column_low": "res://assets/models/prototype/column-low.glb",
	"floor": "res://assets/models/prototype/floor-square.glb",
	"wall": "res://assets/models/prototype/wall.glb",
	"wall_low": "res://assets/models/prototype/wall-low.glb",
	"turret": "res://assets/models/space/turret_single.glb",
	"hangar": "res://assets/models/space/hangar_smallA.glb",
	"dish": "res://assets/models/space/satelliteDish.glb",
	"generator": "res://assets/models/space/machine_generator.glb",
	"blaster": "res://assets/models/blaster/blaster-a.glb",
	"bullet": "res://assets/models/blaster/bullet-foam.glb",
	"target": "res://assets/models/blaster/target-large.glb",
	"coin": "res://assets/models/prototype/coin.glb",
}
var cache := {}


# =================================================================== audio
var sfx_players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var sfx_cache := {}


func _setup_audio() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		sfx_players.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -16.0
	add_child(music)
	for n in ["shoot_player", "explosion_small", "explosion_big", "hit_metal", "pickup", "ui_confirm", "shield_hit", "warp"]:
		var path := "res://assets/audio/%s.ogg" % n
		if ResourceLoader.exists(path):
			sfx_cache[n] = load(path)
		elif ResourceLoader.exists("res://assets/audio/%s.wav" % n):
			sfx_cache[n] = load("res://assets/audio/%s.wav" % n)
	if ResourceLoader.exists("res://assets/audio/music_game.ogg"):
		music.stream = load("res://assets/audio/music_game.ogg")


func play_sfx(sound_name: String, pitch_var: float = 0.08) -> void:
	if not sfx_cache.has(sound_name):
		return
	for p in sfx_players:
		if not p.playing:
			p.stream = sfx_cache[sound_name]
			p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
			p.volume_db = -6.0
			p.play()
			return


# =================================================================== boot
func _ready() -> void:
	rng.randomize()
	_setup_audio()
	_build_environment()
	_build_platform()
	_build_player()
	_build_hud()
	show_menu()


var _mat_cache := {}


func _fix_materials(root: Node, model_path: String, tint: Color = Color.WHITE, metallic := 0.15) -> void:
	## Kenney glbs use metallic=1 with no texture; tame them so the GL renderer reads form.
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var src := m.get_active_material(0) as StandardMaterial3D
		var mk := model_path + "|" + (src.resource_name if src else "none") + "|" + str(tint) + "|" + str(metallic)
		if _mat_cache.has(mk):
			m.material_override = _mat_cache[mk]
			continue
		var mat := StandardMaterial3D.new()
		if src:
			mat.albedo_color = src.albedo_color * tint
		else:
			mat.albedo_color = Color(0.7, 0.75, 0.85) * tint
		mat.metallic = metallic
		mat.roughness = 0.55
		mat.metallic_specular = 0.55
		_mat_cache[mk] = mat
		m.material_override = mat


func model(key: String) -> Node3D:
	if cache.has(key):
		return cache[key].instantiate()
	var path: String = MODELS[key]
	if not ResourceLoader.exists(path):
		push_warning("missing model " + path)
		return Node3D.new()
	var packed: PackedScene = load(path)
	cache[key] = packed
	var inst := packed.instantiate()
	var tint := Color.WHITE
	if key == "alien":
		tint = Color(1.15, 0.72, 1.05)
	elif key.begins_with("speeder") or key == "miner" or key == "racer":
		tint = Color(1.25, 0.62, 0.55)   # hostiles: warm red plating
	elif key == "rover":
		tint = Color(0.30, 0.78, 1.05)   # player: cyan hero plating
	_fix_materials(inst, path, tint)
	return inst


func centered_model(key: String, s: float) -> Node3D:
	## Kenney glb roots carry an arbitrary pivot; wrap them so the visual centre is the origin.
	var holder := Node3D.new()
	var art := model(key)
	art.scale = Vector3.ONE * s
	holder.add_child(art)
	var box := AABB()
	var first := true
	for mi in art.find_children("*", "MeshInstance3D", true, false):
		var gi := mi as MeshInstance3D
		var b: AABB = gi.transform * gi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		art.position = -box.get_center() * s
	return holder


func instance_model(key: String, parent: Node, pos: Vector3, s: float = 1.0) -> Node3D:
	var n := model(key)
	n.position = pos
	n.scale = Vector3(s, s, s)
	parent.add_child(n)
	return n


# =================================================================== scene
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.015, 0.02, 0.07)
	sky_mat.sky_horizon_color = Color(0.10, 0.07, 0.22)
	sky_mat.sky_curve = 0.18
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.05)
	sky_mat.ground_horizon_color = Color(0.08, 0.07, 0.18)
	sky_mat.sun_angle_max = 0.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.75
	env.ambient_light_energy = 1.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_bloom = 0.05
	env.fog_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.5
	sun.light_color = Color(0.85, 0.92, 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.45, 0.6, 1.0)
	add_child(rim)

	# starfield sky dome made of tiny emissive quads
	var stars := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1)
	mat.emission_enabled = true
	mat.emission = Color(0.85, 0.9, 1.0)
	mat.emission_energy_multiplier = 2.4
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	mm.mesh = quad
	mm.instance_count = 900
	for i in 900:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.35, 1), rng.randf_range(-1, 1)).normalized()
		var dist := rng.randf_range(120.0, 260.0)
		var basis := Basis().scaled(Vector3.ONE * rng.randf_range(0.5, 2.4))
		mm.set_instance_transform(i, Transform3D(basis, dir * dist))
	stars.multimesh = mm
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)

	# a gas giant and a moon for scale
	_decor_sphere(Vector3(-70, 45, -150), 34.0, Color(0.42, 0.3, 0.75), 0.35)
	_decor_sphere(Vector3(90, 18, -120), 12.0, Color(0.65, 0.7, 0.85), 0.25)

	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 600.0
	add_child(cam)
	current_camera_setup()


func _decor_sphere(pos: Vector3, r: float, col: Color, emission: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = emission
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	sm.material = mat
	mi.mesh = sm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func current_camera_setup() -> void:
	if cam == null:
		return
	cam.position = CAM_OFFSET
	cam.look_at(Vector3(0, 0.0, 2.0))


func _build_platform() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)

	# base deck: one big slab so the arena never looks hollow
	var deck := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(ARENA * 2.0 + 3.0, 0.6, ARENA * 2.0 + 3.0)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.055, 0.07, 0.115)
	dm.metallic = 0.55
	dm.roughness = 0.42
	slab.material = dm
	deck.mesh = slab
	deck.position = Vector3(0, -0.3, 0)
	world.add_child(deck)

	# glowing seams every 6 m (cheap, reads as station lighting)
	var seam_mat := StandardMaterial3D.new()
	seam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	seam_mat.albedo_color = Color(0.25, 0.65, 0.95)
	seam_mat.emission_enabled = true
	seam_mat.emission = Color(0.3, 0.8, 1.0)
	seam_mat.emission_energy_multiplier = 1.6
	var d := int(ARENA / 6.0)
	for i in range(-d, d + 1):
		for axis in 2:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(ARENA * 2.0, 0.03, 0.12) if axis == 0 else Vector3(0.12, 0.03, ARENA * 2.0)
			bm.material = seam_mat
			bar.mesh = bm
			bar.position = Vector3(0, 0.06, i * 6.0) if axis == 0 else Vector3(i * 6.0, 0.06, 0)
			world.add_child(bar)

	# perimeter: columns + rails + light strip
	for i in 16:
		var a := TAU * i / 16.0
		var p := Vector3(cos(a), 0, sin(a)) * (ARENA + 0.9)
		instance_model("column", world, p, 1.6)
		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.6, 0.08, 0.6)
		lm.material = seam_mat
		lamp.mesh = lm
		lamp.position = p + Vector3(0, 1.55, 0)
		world.add_child(lamp)
	for s_ in [-1, 1]:
		var w1 := instance_model("wall_low", world, Vector3(0, 0.0, s_ * (ARENA + 0.6)), 3.0)
		w1.rotation.y = 0.0
		var w2 := instance_model("wall_low", world, Vector3(s_ * (ARENA + 0.6), 0.0, 0), 3.0)
		w2.rotation.y = PI * 0.5

	# props: crates / barrels / turrets near the rim, plus big hardware outside the deck
	var prop_kinds := ["crate", "barrel", "turret", "generator", "crate"]
	for i in 18:
		var a := rng.randf() * TAU
		var r := rng.randf_range(11.0, ARENA - 1.5)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		var kind: String = prop_kinds[i % prop_kinds.size()]
		var sc := 1.0
		match kind:
			"crate": sc = 1.3
			"barrel": sc = 1.8
			"turret": sc = 2.0
			"generator": sc = 1.4
		var prop := instance_model(kind, world, p, sc)
		prop.rotation.y = rng.randf() * TAU
	# silhouette ring of hangars / dishes / rocks just outside the play area
	for i in 10:
		var a2 := TAU * i / 10.0 + 0.3
		var p2 := Vector3(cos(a2), 0, sin(a2)) * (ARENA + 12.0)
		var kind2: String = ["hangar", "dish", "rock", "hangar", "generator"][i % 5]
		var sc2 := 2.0
		match kind2:
			"hangar": sc2 = 3.2
			"dish": sc2 = 2.2
			"rock": sc2 = 1.4
			"generator": sc2 = 1.6
		var big := instance_model(kind2, world, p2 + Vector3(0, -1.0, 0), sc2)
		big.rotation.y = rng.randf() * TAU

	# world physics: floor + 4 invisible walls
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	var gs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(ARENA * 2.0 + 4.0, 1.0, ARENA * 2.0 + 4.0)
	gs.shape = box
	gs.position = Vector3(0, -0.5, 0)
	ground.add_child(gs)
	world.add_child(ground)

	for i in 4:
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		wall.collision_mask = 0
		var cs := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(1.0, 8.0, ARENA * 2.0 + 4.0)
		cs.shape = wb
		var a2 := TAU * i / 4.0
		wall.rotation.y = a2
		wall.position = Vector3(sin(a2) * (ARENA + 1.0), 3.0, cos(a2) * (ARENA + 1.0))
		wall.add_child(cs)
		world.add_child(wall)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Rover"
	player.collision_layer = 2
	player.collision_mask = 1
	player.position = Vector3(0, 0.6, 6)

	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.0
	cap.height = 2.0
	shape.shape = cap
	shape.position = Vector3(0, 0.5, 0)
	player.add_child(shape)

	var body := centered_model("rover", 2.4)
	body.name = "Body"
	player.add_child(body)
	body.name = "Body"
	player.set_meta("body", body)

	# thrusters glow
	var glow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.4, 0.95, 1.0)
	gm.emission_enabled = true
	gm.emission = Color(0.35, 0.9, 1.0)
	gm.emission_energy_multiplier = 3.0
	sm.material = gm
	glow.mesh = sm
	glow.name = "Glow"
	glow.position = Vector3(0, 0.5, 0.9)
	player.add_child(glow)

	# engine trail puffs
	var trail := GPUParticles3D.new()
	trail.amount = 26
	trail.lifetime = 0.7
	trail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 12.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.18
	pm.scale_max = 0.38
	pm.color = Color(0.35, 0.85, 1.0, 0.45)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	trail.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	tmat.albedo_color = Color(0.35, 0.85, 1.0, 0.45)
	tmat.emission_enabled = true
	tmat.emission = Color(0.3, 0.85, 1.0)
	tmat.emission_energy_multiplier = 2.0
	quad.material = tmat
	trail.draw_pass_1 = quad
	trail.position = Vector3(0, 0.45, -1.9)
	player.add_child(trail)

	# ground halo so the rover is always readable against the deck
	var halo := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 2.6
	hm.outer_radius = 3.0
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = Color(0.35, 0.95, 1.0, 0.55)
	hmat.emission_enabled = true
	hmat.emission = Color(0.3, 0.9, 1.0)
	hmat.emission_energy_multiplier = 2.2
	hm.material = hmat
	halo.mesh = hm
	halo.name = "Halo"
	halo.position = Vector3(0, 0.12, 0)
	player.add_child(halo)

	# a soft follow light keeps the rover readable when it drives into the shadows
	var key_light := OmniLight3D.new()
	key_light.light_energy = 1.1
	key_light.omni_range = 9.0
	key_light.light_color = Color(0.75, 0.92, 1.0)
	key_light.position = Vector3(0, 4.0, 0)
	player.add_child(key_light)

	# turret / gun mount
	var gun := instance_model("blaster", player, Vector3(0, 0.9, -0.4), 1.1)
	gun.name = "Gun"
	gun.rotation.y = PI
	player.set_meta("gun", gun)

	# game logic for the rover lives in a small helper node
	player_ctl = Player3D.new()
	player_ctl.name = "Controller"
	player_ctl.rig = player
	player_ctl.main = self
	player.add_child(player_ctl)
	add_child(player)
# =================================================================== spawning
func spawn_enemy(kind: String) -> void:
	var keys := {
		"drone": "speederA",
		"speeder": "speederB",
		"alien": "alien",
		"asteroid": "meteor_detailed",
		"raider": "miner",
	}
	var key: String = keys.get(kind, "speederA")
	var body := CharacterBody3D.new()
	body.name = "Enemy_" + kind
	body.collision_layer = 4
	body.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.1
	cap.height = 2.2
	cs.shape = cap
	cs.position = Vector3(0, 0.6, 0)
	body.add_child(cs)
	var art := centered_model(key, 1.15 if kind != "asteroid" else 1.6)
	if kind == "asteroid":
		art.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	else:
		art.rotation.y = PI
	body.add_child(art)

	var ctl: Node = load("res://scripts/enemy3d.gd").new()
	ctl.name = "Ctl"
	ctl.rig_node = body
	body.set_meta("enemy_ctl", ctl)
	body.add_child(ctl)

	# spawn in a ring away from the rover
	var a := rng.randf() * TAU
	var r := rng.randf_range(17.0, ARENA - 2.0)
	var pos := Vector3(cos(a) * r, 1.0, sin(a) * r)
	if player and pos.distance_to(player.global_position) < 11.0:
		pos = -pos
	world.add_child(body)
	# hostile marker so targets read instantly
	var mark := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.5
	tm.outer_radius = 1.75
	var mm2 := StandardMaterial3D.new()
	mm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm2.albedo_color = Color(1.0, 0.35, 0.35, 0.8)
	mm2.emission_enabled = true
	mm2.emission = Color(1.0, 0.3, 0.3)
	mm2.emission_energy_multiplier = 2.0
	tm.material = mm2
	mark.mesh = tm
	mark.position = Vector3(0, 0.15, 0)
	body.add_child(mark)
	ctl.setup(self, player, kind, key, pos)
	ctl.attach_body(art)
	enemies.append(ctl)


func spawn_shot(origin: Vector3, vel: Vector3, friendly: bool) -> void:
	var p: Area3D = load("res://scripts/projectile.gd").new()
	p.setup(self, origin, vel, friendly)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22 if friendly else 0.26
	sm.height = 0.44 if friendly else 0.52
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var col: Color = Color(0.45, 0.95, 1.0) if friendly else Color(1.0, 0.35, 0.35)
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.0
	sm.material = mat
	mi.mesh = sm
	p.add_child(mi)
	var halo := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.55
	hm.height = 1.1
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(col.r, col.g, col.b, 0.25)
	gm.emission_enabled = true
	gm.emission = col
	gm.emission_energy_multiplier = 1.2
	hm.material = gm
	halo.mesh = hm
	p.add_child(halo)
	world.add_child(p)
	shots.append(p)


func spawn_pickup(pos: Vector3) -> void:
	var kinds := ["shield", "rapid", "triple", "life"]
	var k: String = kinds[rng.randi() % kinds.size()]
	var area := Area3D.new()
	area.collision_layer = 16
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.5
	cs.shape = sph
	area.add_child(cs)
	var key := "coin"
	if k == "life":
		key = "coin"
	var art := model(key)
	art.scale = Vector3.ONE * 1.5
	area.add_child(art)
	var col := Color(0.4, 0.9, 1.0)
	match k:
		"shield": col = Color(0.35, 0.7, 1.0)
		"rapid": col = Color(0.45, 1.0, 0.45)
		"triple": col = Color(1.0, 0.85, 0.3)
		"life": col = Color(1.0, 0.4, 0.5)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.1
	tm.outer_radius = 1.35
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = col
	rm.emission_enabled = true
	rm.emission = col
	rm.emission_energy_multiplier = 3.0
	tm.material = rm
	ring.mesh = tm
	ring.name = "Ring"
	area.add_child(ring)
	area.position = Vector3(pos.x, 1.2, pos.z)
	area.set_meta("kind", k)
	world.add_child(area)
	pickups.append(area)


func spawn_hit(pos: Vector3) -> void:
	play_sfx("hit_metal", 0.2)
	_burst(pos, Color(0.7, 0.95, 1.0), 5, 0.5)


func _burst(pos: Vector3, col: Color, count: int, size: float) -> void:
	for i in count:
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size * rng.randf_range(0.4, 1.0)
		sm.height = sm.radius * 2.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 3.0
		sm.material = m
		s.mesh = sm
		s.position = pos
		world.add_child(s)
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 1), rng.randf_range(-1, 1)).normalized()
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(s, "position", pos + dir * rng.randf_range(1.5, 4.0), 0.5)
		tw.tween_property(s, "scale", Vector3.ZERO, 0.45)
		tw.chain().tween_callback(s.queue_free)

# =================================================================== input
var move_input := Vector3.ZERO
var auto_fire := true

func _process(delta: float) -> void:
	# ---- keyboard / gamepad movement
	var kx := Input.get_axis("move_left", "move_right")
	var kz := Input.get_axis("move_forward", "move_back")
	var dir := Vector3(kx, 0, kz)
	if touch_active:
		dir = touch_dir
	dir = dir.limit_length(1.0)
	if player and player_ctl and player_ctl.alive:
		move_input = dir
		var target_v := dir * player_ctl.speed
		var v: Vector3 = player.velocity
		v.x = move_toward(v.x, target_v.x, player_ctl.accel * delta)
		v.z = move_toward(v.z, target_v.z, player_ctl.accel * delta)
		player.velocity = Vector3(v.x, -1.0, v.z)
		player.move_and_slide()
		var lim := ARENA - 1.2
		player.global_position.x = clampf(player.global_position.x, -lim, lim)
		player.global_position.z = clampf(player.global_position.z, -lim, lim)
		player.global_position.y = 0.0
		# rover faces its travel direction
		var body := player.get_node_or_null("Body") as Node3D
		if body and dir.length() > 0.05:
			var want := atan2(dir.x, dir.z)
			body.rotation.y = lerp_angle(body.rotation.y, want, delta * 8.0)

	# camera gently follows the rover, keeps the arena readable
	if cam and player:
		var want_pos := player.global_position + CAM_OFFSET
		cam.position = cam.position.lerp(want_pos, clampf(delta * 4.0, 0.0, 1.0))
		var look := player.global_position + Vector3(0, 0.8, 1.5)
		cam.look_at(look)

	if not running:
		return

	# ---- survival clock
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		finish_run(true)
		return

	# ---- waves: keep the arena busy but finite
	wave_timer += delta
	spawn_timer -= delta
	if wave_timer > 16.0:
		wave_timer = 0.0
		wave += 1
		on_new_wave()
	if spawn_timer <= 0.0:
		spawn_timer = maxf(0.55, 1.9 - wave * 0.09)
		var alive_count := 0
		for e in enemies:
			if e != null and is_instance_valid(e) and e.get("dead") != true:
				alive_count += 1
		if alive_count < 5 + wave:
			var roll := rng.randf()
			var kind := "drone"
			if wave >= 2 and roll > 0.62:
				kind = "speeder"
			if wave >= 3 and roll > 0.82:
				kind = "alien"
			if wave >= 4 and roll > 0.93:
				kind = "raider"
			if rng.randf() < 0.16:
				kind = "asteroid"
			spawn_enemy(kind)

	# ---- pickups float and get collected
	for pk in pickups.duplicate():
		if pk == null or not is_instance_valid(pk):
			pickups.erase(pk)
			continue
		var ring := pk.get_node_or_null("Ring") as Node3D
		if ring:
			ring.rotation.y += delta * 2.0
		pk.position.y = 1.2 + sin(Time.get_ticks_msec() * 0.003) * 0.25
		if player and pk.global_position.distance_to(player.global_position) < 2.2:
			_collect(pk)

	# prune dead references
	for i in range(enemies.size() - 1, -1, -1):
		var e = enemies[i]
		if e == null or not is_instance_valid(e):
			enemies.remove_at(i)
	for i in range(shots.size() - 1, -1, -1):
		if shots[i] == null or not is_instance_valid(shots[i]):
			shots.remove_at(i)
	_update_hud()


func _collect(pk: Area3D) -> void:
	var k: String = pk.get_meta("kind", "shield")
	pickups.erase(pk)
	if k == "life":
		lives = mini(lives + 1, 5)
	else:
		score += 50
	match k:
		"shield": player_ctl.shield = 10.0
		"rapid": player_ctl.rapid = 9.0
		"triple": player_ctl.triple = 9.0
	play_sfx("pickup", 0.1)
	_burst(pk.global_position, Color(1, 1, 0.6), 8, 0.4)
	pk.queue_free()
	if k == "life":
		_refresh_lives()


# =================================================================== touch
var touch_active := false
var touch_dir := Vector3.ZERO
var touch_start := Vector2.ZERO
var touch_id := -1
const STICK_RANGE := 90.0

func _input(event: InputEvent) -> void:
	if not running:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and touch_id < 0:
			touch_id = st.index
			touch_start = st.position
			touch_active = true
			touch_dir = Vector3.ZERO
		elif not st.pressed and st.index == touch_id:
			touch_id = -1
			touch_active = false
			touch_dir = Vector3.ZERO
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == touch_id:
			var d := (sd.position - touch_start) / STICK_RANGE
			d = d.limit_length(1.0)
			touch_dir = Vector3(d.x, 0, d.y)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
			if mb.pressed:
				touch_id = 0
				touch_start = mb.position
				touch_active = true
			else:
				touch_id = -1
				touch_active = false
				touch_dir = Vector3.ZERO
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if touch_active and not DisplayServer.is_touchscreen_available():
			var d := (mm.position - touch_start) / STICK_RANGE
			d = d.limit_length(1.0)
			touch_dir = Vector3(d.x, 0, d.y)

# =================================================================== HUD
func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)
	ui_base = root
	hud_root = Control.new()
	hud_root.name = "GameUI"
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_root)
	root = hud_root

	# top bar
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 20
	top.offset_top = 22
	top.offset_right = -18
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	top.add_child(left)
	left.add_child(_label("النقاط", 14, Color(0.5, 0.85, 1.0)))
	score_label = _label("0", 34, Color.WHITE)
	left.add_child(score_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)

	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.add_child(center)
	wave_label = _label("الموجة 1", 20, Color(1, 0.85, 0.3))
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	center.add_child(wave_label)
	time_label = _label("90", 30, Color.WHITE)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	center.add_child(time_label)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp2)

	lives_box = HBoxContainer.new()
	lives_box.add_theme_constant_override("separation", 4)
	top.add_child(lives_box)
	_refresh_lives()

	# virtual stick visual (bottom-left)
	stick_root = Control.new()
	stick_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	stick_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stick_root)
	stick_base = _circle(Color(0.15, 0.6, 0.9, 0.30), 150)
	stick_base.position = Vector2(40, 540 - 210)
	stick_root.add_child(stick_base)
	stick_knob = _circle(Color(0.85, 1.0, 1.0, 0.85), 64)
	stick_knob.position = stick_base.position + Vector2(43, 43)
	stick_root.add_child(stick_knob)

	banner = _label("", 46, Color(1, 0.85, 0.3))
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(0, 150)
	banner.size = Vector2(960, 70)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.modulate.a = 0.0
	root.add_child(banner)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	ui_base.add_child(overlay)


var stick_root: Control
var stick_base: Control
var stick_knob: Control


func _circle(col: Color, diameter: float) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(diameter, diameter)
	p.size = Vector2(diameter, diameter)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(diameter * 0.5))
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _refresh_lives() -> void:
	for c in lives_box.get_children():
		c.queue_free()
	for i in 5:
		var dot := _circle(Color(0.4, 0.9, 1.0) if i < lives else Color(0.2, 0.25, 0.35, 0.7), 18)
		lives_box.add_child(dot)


func _update_hud() -> void:
	if score_label:
		score_label.text = str(score)
	if time_label:
		time_label.text = "%02d" % int(ceil(time_left))
		time_label.add_theme_color_override("font_color", Color(1, 0.4, 0.4) if time_left < 15.0 else Color.WHITE)
	if wave_label:
		wave_label.text = "الموجة " + str(wave)
	# stick follows the finger
	if stick_base and stick_knob:
		if touch_active:
			var c := stick_base.position + stick_base.size * 0.5
			var v := Vector2(touch_dir.x, touch_dir.z) * STICK_RANGE
			stick_knob.position = c + v - stick_knob.size * 0.5
		else:
			stick_knob.position = stick_base.position + stick_base.size * 0.5 - stick_knob.size * 0.5


func on_new_wave() -> void:
	show_banner("الموجة " + str(wave))
	for i in mini(1 + wave / 3, 3):
		spawn_pickup(Vector3(rng.randf_range(-ARENA + 5, ARENA - 5), 0, rng.randf_range(-ARENA + 5, ARENA - 5)))


func show_banner(text: String) -> void:
	banner.text = text
	if banner_tween:
		banner_tween.kill()
	banner.modulate.a = 0.0
	banner_tween = create_tween()
	banner_tween.tween_property(banner, "modulate:a", 1.0, 0.25)
	banner_tween.tween_interval(1.0)
	banner_tween.tween_property(banner, "modulate:a", 0.0, 0.5)


# =================================================================== damage plumbing
func player_hit(amount: int = 1) -> void:
	if player_ctl == null or not running:
		return
	player_ctl.call("hit", amount)


func player_bumped(enemy: Node) -> void:
	if player_ctl == null or not running:
		return
	if enemy != null and is_instance_valid(enemy):
		enemy.call("die", player.global_position)
	player_ctl.call("hit", 1)


func player_damaged(amount: int) -> void:
	play_sfx("explosion_big", 0.1)
	lives -= amount
	_refresh_lives()
	flash_screen(Color(1, 0.35, 0.35))
	_burst(player.global_position + Vector3(0, 1, 0), Color(1, 0.5, 0.3), 10, 0.5)
	if lives <= 0:
		lives = 0
		finish_run(false)


func flash_screen(col: Color) -> void:
	var rect := ColorRect.new()
	rect.color = Color(col.r, col.g, col.b, 0.35)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(rect)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.35)
	tw.tween_callback(rect.queue_free)


func enemy_killed(e: Node, from: Vector3) -> void:
	play_sfx("explosion_small", 0.15)
	score += int(e.get("score_value"))
	var body = e.get("rig_node")
	var pos: Vector3 = (body as Node3D).global_position if body != null and is_instance_valid(body) else Vector3.ZERO
	_burst(pos, Color(1, 0.65, 0.3), 12, 0.55)
	enemies.erase(e)
	if rng.randf() < 0.14:
		spawn_pickup(pos)



# =================================================================== flow
func show_menu() -> void:
	running = false
	if hud_root:
		hud_root.visible = false
	overlay.visible = true
	for c in overlay.get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-380, -180)
	box.custom_minimum_size = Vector2(760, 360)
	box.add_theme_constant_override("separation", 12)
	overlay.add_child(box)

	var title := _label("سَـالِـج رَافِـر", 60, Color(0.45, 0.95, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size = Vector2(760, 74)
	box.add_child(title)
	var sub := _label("ROVER SALVAGE 3D", 22, Color(1, 0.45, 0.75))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.custom_minimum_size = Vector2(760, 30)
	box.add_child(sub)
	var how := _label("اسحب إصبعك للتحرك — السلاح يطلق ويصوّب تلقائيًا\nاصمد 90 ثانية وجمّع المعززات", 20, Color(0.8, 0.9, 1.0))
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.custom_minimum_size = Vector2(760, 64)
	box.add_child(how)

	var btn := _big_button("ابدأ", Color(0.15, 0.55, 0.85))
	btn.custom_minimum_size = Vector2(320, 74)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(start_run)
	box.add_child(btn)


func _big_button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(16)
	sb.border_color = Color(1, 1, 1, 0.6)
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate() as StyleBoxFlat
	sb2.bg_color = col.lightened(0.18)
	b.add_theme_stylebox_override("hover", sb2)
	b.add_theme_stylebox_override("pressed", sb2)
	return b


func start_run() -> void:
	for e in enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.get("rig_node").queue_free()
	enemies.clear()
	for p in pickups.duplicate():
		if p != null and is_instance_valid(p):
			p.queue_free()
	pickups.clear()
	score = 0
	wave = 1
	lives = 3
	time_left = RUN_TIME
	wave_timer = 0.0
	spawn_timer = 1.0
	_refresh_lives()
	if player:
		player.global_position = Vector3(0, 0, 6)
	if player_ctl:
		player_ctl.alive = true
		player_ctl.invuln = 2.0
		player_ctl.shield = 0.0
		player_ctl.rapid = 0.0
		player_ctl.triple = 0.0
	overlay.visible = false
	if hud_root:
		hud_root.visible = true
	running = true
	if music and music.stream:
		music.play()
	show_banner("استعد!")
	on_new_wave()


func finish_run(survived: bool) -> void:
	running = false
	overlay.visible = true
	for c in overlay.get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-380, -150)
	box.custom_minimum_size = Vector2(760, 300)
	box.add_theme_constant_override("separation", 14)
	overlay.add_child(box)
	var t := _label("نجوت!" if survived else "انتهت المهمة", 52, Color(0.5, 1.0, 0.6) if survived else Color(1, 0.4, 0.5))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.custom_minimum_size = Vector2(760, 66)
	box.add_child(t)
	var sc := _label("النقاط: " + str(score) + "    •    الموجة: " + str(wave), 28, Color.WHITE)
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc.custom_minimum_size = Vector2(760, 40)
	box.add_child(sc)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var again := _big_button("مرة أخرى", Color(0.15, 0.55, 0.85))
	again.custom_minimum_size = Vector2(260, 68)
	again.pressed.connect(start_run)
	row.add_child(again)
	var menu := _big_button("القائمة", Color(0.35, 0.3, 0.6))
	menu.custom_minimum_size = Vector2(220, 68)
	menu.pressed.connect(show_menu)
	row.add_child(menu)
