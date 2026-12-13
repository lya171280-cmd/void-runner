class_name IslandWorld
extends Node3D
## Builds and owns all level geometry: sky, sea, islands, props, collectibles,
## hazards and the goal shrine. The world never touches the UI or the score —
## it emits signals and Game.gd decides what they mean.

signal island_built(index: int, top: Vector3, radius: float)

const SAND_TILE := "res://assets/models/tiles/SM_Island_Tile_Sand.glb"
const SHORE_TILE := "res://assets/models/tiles/SM_Island_Tile_ShoreEdge.glb"
const ROCK := "res://assets/models/props/SM_Island_Rock_Medium.glb"
const PALM_TALL := "res://assets/models/props/SM_Island_PalmTree_Tall.glb"
const PALM_SHORT := "res://assets/models/props/SM_Island_PalmTree_Short.glb"
const BUSH := "res://assets/models/props/SM_Island_Bush_A.glb"
const CRATE := "res://assets/models/props/SM_Island_Crate.glb"
const BARREL := "res://assets/models/props/SM_Island_Barrel.glb"
const CAMPFIRE := "res://assets/models/props/SM_Island_Campfire.glb"
const CHEST := "res://assets/models/props/SM_Island_Chest_Open.glb"
const PLANT_A := "res://assets/models/props/EA_Plant_01a.glb"
const PLANT_C := "res://assets/models/props/EA_Plant_01c.glb"

const SEA_LEVEL := -1.4
const WATER_Y := -6.5

var env_node: WorldEnvironment
var sun: DirectionalLight3D
var sea: MeshInstance3D
var sea_mat: ShaderMaterial
var level_root: Node3D
var islands: Array[Dictionary] = []
var shells: Array[Node3D] = []
var goal: Node3D
var rng := RandomNumberGenerator.new()
var quality_scale := 1.0

var _palm_spots: Array[Vector3] = []
var _time := 0.0
var _foam_rings: Array[Node3D] = []


# ------------------------------------------------------------------ setup
func _ready() -> void:
	set_process(true)
	set_physics_process(true)


func apply_quality(q: int) -> void:
	quality_scale = 1.0 if q > 0 else 0.6
	if sun:
		sun.directional_shadow_max_distance = 62.0 if q >= 1 else 38.0
		sun.shadow_enabled = q >= 1
	_apply_cloud_visibility(q)


func _apply_cloud_visibility(q: int) -> void:
	for c in get_children():
		if c.name.begins_with("Clouds"):
			(c as Node3D).visible = q >= 1


func build_environment() -> void:
	env_node = WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.13, 0.42, 0.82)
	psm.sky_horizon_color = Color(0.74, 0.90, 0.98)
	psm.ground_horizon_color = Color(0.42, 0.68, 0.82)
	psm.ground_bottom_color = Color(0.13, 0.44, 0.62)
	psm.sun_angle_max = 12.0
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.82, 0.93)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.4
	env.ssao_enabled = false
	env_node.environment = env
	add_child(env_node)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = 1.65
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.rotation_degrees = Vector3(-48, 38, 0)
	sun.shadow_enabled = true
	# PCF-13 soft shadows need a tiny positive bias + generous normal bias, or
	# the palms and rocks get speckled, half-missing shadows (visible before).
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 2.5
	sun.shadow_blur = 1.15
	sun.light_angular_distance = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 62.0
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_split_2 = 0.32
	sun.directional_shadow_split_3 = 0.62
	add_child(sun)

	_build_sea()
	_build_clouds()


# ------------------------------------------------------------------ sea
func _build_sea() -> void:
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	sea_mat = ShaderMaterial.new()
	sea_mat.shader = _sea_shader()
	sea_mat.set_shader_parameter("deep_color", Color(0.03, 0.28, 0.52))
	sea_mat.set_shader_parameter("shallow_color", Color(0.16, 0.68, 0.80))
	sea_mat.set_shader_parameter("foam_color", Color(0.94, 0.99, 1.0))
	plane.material = sea_mat
	sea.mesh = plane
	sea.position.y = SEA_LEVEL
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


## Cheap stylised water: two scrolling normal-ish sine bands + depth tint + a
## fresnel highlight. No screen textures, one pass, mobile friendly.
func _sea_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.03, 0.28, 0.52);
uniform vec3 shallow_color : source_color = vec3(0.16, 0.68, 0.80);
uniform vec3 foam_color : source_color = vec3(0.94, 0.99, 1.0);
uniform float wave_strength = 0.12;
uniform float wave_speed = 0.65;
uniform float sparkle = 0.14;

float wave(vec2 p, float t) {
    // big slow swell + two finer ripples: keeps the mid-ocean from looking
    // like brushed metal (it did when all bands were horizontal-dominant)
    float w = sin(p.x * 0.42 + t * 0.9) * cos(p.y * 0.31 - t * 0.7);
    w += 0.5 * sin(p.x * 1.27 - t * 1.6 + p.y * 0.55);
    w += 0.28 * sin((p.x - p.y) * 2.4 + t * 2.1);
    return w;
}

void vertex() {
    float t = TIME * wave_speed;
    vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float h = wave(wp.xz * 0.42, t);
    VERTEX.y += h * wave_strength;
    NORMAL = normalize(vec3(-h * 0.25, 1.0, -h * 0.18));
}

void fragment() {
    float t = TIME * wave_speed;
    vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float h = wave(wp.xz * 0.42, t) * 0.5 + 0.5;
    vec3 col = mix(deep_color, shallow_color, clamp(h * 0.9, 0.0, 1.0));
    // distance fade to the fog colour so the sea meets the sky softly
    float dist = length(VERTEX);
    col = mix(col, vec3(0.62, 0.80, 0.92), smoothstep(120.0, 420.0, dist));
    // fresnel-ish rim brightening toward the horizon
    float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
    col = mix(col, foam_color, fres * 0.22);
    // sparse sparkle highlights
    float sp = smoothstep(0.965, 1.0, h) * sparkle;
    float sp2 = smoothstep(0.93, 1.0, wave(wp.xz * 2.6, t * 1.7) * 0.5 + 0.5) * sparkle * 0.8;
    col += vec3(max(sp, sp2));
    ALBEDO = col;
    ROUGHNESS = 0.18;
    METALLIC = 0.05;
    SPECULAR = 0.55;
}
"""
	return sh


# ------------------------------------------------------------------ clouds
func _build_clouds() -> void:
	if get_node_or_null("Clouds") != null:
		return
	var holder := Node3D.new()
	holder.name = "Clouds"
	add_child(holder)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.95)
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.85, 0.93, 1.0)
	mat.emission_energy_multiplier = 0.22
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = 90210
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 6.0
	cloud_mesh.height = 5.0
	cloud_mesh.radial_segments = 8
	cloud_mesh.rings = 4
	for i in 22:
		var cluster := Node3D.new()
		var a := local_rng.randf() * TAU
		var r := local_rng.randf_range(70.0, 190.0)
		cluster.position = Vector3(cos(a) * r, local_rng.randf_range(16.0, 34.0), sin(a) * r)
		holder.add_child(cluster)
		for k in local_rng.randi_range(2, 4):
			var puff := MeshInstance3D.new()
			puff.mesh = cloud_mesh
			puff.material_override = mat
			puff.position = Vector3(
				local_rng.randf_range(-14.0, 14.0),
				local_rng.randf_range(-2.5, 2.5),
				local_rng.randf_range(-9.0, 9.0)
			)
			var sc := local_rng.randf_range(0.8, 1.6)
			puff.scale = Vector3(sc, sc * local_rng.randf_range(0.45, 0.7), sc)
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cluster.add_child(puff)


# ------------------------------------------------------------------ level
func clear_level() -> void:
	if level_root and is_instance_valid(level_root):
		# free immediately: queue_free() would keep the old islands (and their
		# collision) alive for a frame, so the crab could spawn inside the
		# previous stage's geometry on a fast "next stage" tap.
		remove_child(level_root)
		level_root.queue_free()
	level_root = null
	islands.clear()
	shells.clear()
	_palm_spots.clear()
	_foam_rings.clear()
	goal = null


func build_level(idx: int, seed_value: int = 0) -> void:
	clear_level()
	rng.seed = seed_value if seed_value != 0 else 1337 + idx
	level_root = Node3D.new()
	level_root.name = "Level"
	add_child(level_root)

	var data := StageData.get_level(idx)
	_apply_palette(int(data["palette"]))
	var list: Array = data["islands"]
	for i in list.size():
		var row: Array = list[i]
		_make_island(
			Vector3(float(row[0]), float(row[3]) if row.size() > 3 else 0.0, float(row[1])),
			float(row[2])
		)
	_make_goal(int(data["goal"]))


func _apply_palette(pal: int) -> void:
	if env_node == null:
		return
	var env := env_node.environment
	var mat := env.sky.sky_material as ProceduralSkyMaterial
	match pal:
		1:
			mat.sky_top_color = Color(0.26, 0.30, 0.62)
			mat.sky_horizon_color = Color(0.99, 0.74, 0.60)
			env.fog_light_color = Color(0.86, 0.72, 0.70)
			sun.light_color = Color(1.0, 0.86, 0.74)
			sea_mat.set_shader_parameter("deep_color", Color(0.06, 0.22, 0.44))
			sea_mat.set_shader_parameter("shallow_color", Color(0.26, 0.62, 0.78))
		2:
			mat.sky_top_color = Color(0.24, 0.10, 0.20)
			mat.sky_horizon_color = Color(0.97, 0.56, 0.32)
			env.fog_light_color = Color(0.74, 0.46, 0.36)
			sun.light_color = Color(1.0, 0.74, 0.56)
			sea_mat.set_shader_parameter("deep_color", Color(0.10, 0.10, 0.24))
			sea_mat.set_shader_parameter("shallow_color", Color(0.34, 0.44, 0.62))
		_:
			mat.sky_top_color = Color(0.13, 0.42, 0.82)
			mat.sky_horizon_color = Color(0.74, 0.90, 0.98)
			env.fog_light_color = Color(0.62, 0.82, 0.93)
			sun.light_color = Color(1.0, 0.96, 0.88)
			sea_mat.set_shader_parameter("deep_color", Color(0.03, 0.28, 0.52))
			sea_mat.set_shader_parameter("shallow_color", Color(0.16, 0.68, 0.80))


## One island = collision cylinder + sand dome + tidal collar + foam ring +
## props. Everything is parented under a holder positioned at the island centre.
func _make_island(center: Vector3, radius: float) -> void:
	var holder := Node3D.new()
	holder.position = center
	level_root.add_child(holder)

	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius * 0.985
	cyl.height = 1.2
	shape.shape = cyl
	shape.position = Vector3(0, -0.6, 0)
	body.add_child(shape)
	holder.add_child(body)

	# sand dome — the top surface the crab actually stands on
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 0.34
	sphere.radial_segments = 22 if quality_scale > 0.8 else 14
	sphere.rings = 8 if quality_scale > 0.8 else 5
	var sand_mat := StandardMaterial3D.new()
	sand_mat.albedo_color = Color(0.97, 0.83, 0.60)
	sand_mat.roughness = 0.92
	sphere.material = sand_mat
	dome.mesh = sphere
	# flat-topped sand bank: only a shallow cap pokes above the collision plane
	dome.position.y = -radius * 0.15 + 0.3
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(dome)

	# darker cliff skirt so the island does not float on a clean cut
	var skirt := MeshInstance3D.new()
	var skirt_mesh := CylinderMesh.new()
	skirt_mesh.top_radius = radius * 0.98
	skirt_mesh.bottom_radius = radius * 0.55
	skirt_mesh.height = radius * 0.9
	skirt_mesh.radial_segments = 16
	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.albedo_color = Color(0.80, 0.65, 0.46)
	skirt_mat.roughness = 1.0
	skirt_mesh.material = skirt_mat
	skirt.mesh = skirt_mesh
	skirt.position.y = -radius * 0.62
	holder.add_child(skirt)

	# foam ring: a thin ring mesh that pulses, cheap and readable from above
	var foam := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 1.02
	torus.outer_radius = radius * 1.10
	torus.rings = 22
	torus.ring_segments = 5
	var foam_mat := StandardMaterial3D.new()
	foam_mat.albedo_color = Color(0.96, 1.0, 1.0, 0.55)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.emission_enabled = true
	foam_mat.emission = Color(0.9, 0.98, 1.0)
	foam_mat.emission_energy_multiplier = 0.12
	torus.material = foam_mat
	foam.mesh = torus
	foam.position.y = SEA_LEVEL - center.y + 0.02
	foam.scale = Vector3(1.0, 0.45, 1.0)
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(foam)
	_foam_rings.append(foam)

	_add_rock_rim(holder, radius)
	_add_pebbles(holder, radius)
	_add_props(holder, radius, center)

	(
		islands
		. append(
			{
				"node": holder,
				"center": center,
				"radius": radius,
				"top": center + Vector3(0, 0.35, 0),
				"body": body,
			}
		)
	)
	island_built.emit(islands.size() - 1, center, radius)


## A ring of boulders around the rim: stops the sand dome from reading as a
## bare sphere and marks the edge of safety.
##
## The kit's props ship as a two-mesh pair (solid + inverted-hull outline), so
## we build TWO MultiMeshes — solid and outline — keeping the cartoon outline
## while paying 2 draw calls per island instead of 2 per rock.
func _add_rock_rim(holder: Node3D, radius: float) -> void:
	var count := int(clampf(radius * 2.4, 10.0, 20.0))
	var xforms: Array[Transform3D] = []
	for k in count:
		var a := TAU * float(k) / float(count) + rng.randf_range(-0.10, 0.10)
		var r := radius * rng.randf_range(0.86, 0.95)
		var sc := rng.randf_range(0.50, 0.85) * clampf(radius / 6.0, 0.7, 1.25)
		var basis := (
			Basis
			. from_euler(
				Vector3(
					rng.randf_range(-0.12, 0.12),
					a + rng.randf_range(-0.6, 0.6),
					rng.randf_range(-0.12, 0.12)
				)
			)
			. scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.15), sc))
		)
		xforms.append(Transform3D(basis, Vector3(cos(a) * r, -0.22, sin(a) * r)))
	_instanced_prop(holder, ROCK, xforms, "RimRocks")


## Turns a prop scene into one or two MultiMeshInstance3D (solid + outline).
func _instanced_prop(
	holder: Node3D, path: String, xforms: Array[Transform3D], node_name: String
) -> void:
	var ps := load(path) as PackedScene
	if ps == null or xforms.is_empty():
		return
	var src := ps.instantiate()
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		if g.mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g.mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = node_name + ("_Outline" if g.name.ends_with("Outline") else "")
		mmi.multimesh = mm
		mmi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if g.name.ends_with("Outline")
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		holder.add_child(mmi)
	src.free()


## Scattered shells/pebbles on the sand, drawn as one MultiMeshInstance3D so
## dozens of them cost a single draw call.
func _add_pebbles(holder: Node3D, radius: float) -> void:
	var count := int(clampf(radius * 3.2, 10.0, 26.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var sphere := SphereMesh.new()
	sphere.radius = 0.055
	sphere.height = 0.08
	sphere.radial_segments = 6
	sphere.rings = 3
	mm.mesh = sphere
	mm.instance_count = count
	for k in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius * 0.84
		var sc := rng.randf_range(0.6, 1.5)
		var basis := Basis.IDENTITY.scaled(Vector3(sc, sc * 0.65, sc))
		mm.set_instance_transform(k, Transform3D(basis, Vector3(cos(a) * r, 0.0, sin(a) * r)))
		var c := Color(0.62, 0.50, 0.36).lerp(Color(0.90, 0.84, 0.74), rng.randf())
		mm.set_instance_color(k, c)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Pebbles"
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.set_shading_mode(BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)


## Props are placed in a ring near the rim so the playable centre stays clear.
func _add_props(holder: Node3D, radius: float, center: Vector3) -> void:
	var palms := 1 if radius < 4.2 else 2
	for k in palms:
		var path := PALM_TALL if (k + int(radius)) % 2 == 0 else PALM_SHORT
		var palm := (load(path) as PackedScene).instantiate() as Node3D
		var a := TAU * float(k) / float(palms) + rng.randf_range(-0.6, 0.6)
		var r := radius * rng.randf_range(0.68, 0.80)
		palm.position = Vector3(cos(a) * r, 0, sin(a) * r)
		palm.rotation.y = rng.randf() * TAU
		palm.scale = Vector3.ONE * (clampf(radius / 6.5, 0.45, 0.95) * rng.randf_range(0.9, 1.05))
		_mark_camera_blocker(palm)
		holder.add_child(palm)
		_palm_spots.append(center + palm.position)

	var bushes := int(clampf(radius * 0.55, 2.0, 5.0))
	for k in bushes:
		var bush := (load(BUSH) as PackedScene).instantiate() as Node3D
		var a := TAU * float(k) / float(bushes) + rng.randf_range(-0.4, 0.4)
		var r := radius * rng.randf_range(0.5, 0.78)
		bush.position = Vector3(cos(a) * r, -0.05, sin(a) * r)
		bush.rotation.y = rng.randf() * TAU
		bush.scale = Vector3.ONE * (clampf(radius / 6.0, 0.5, 1.1) * rng.randf_range(0.9, 1.3))
		holder.add_child(bush)

	# small grass tufts only — the big EA foliage props render as pale,
	# texture-less slabs next to the kit's flat-colour art, so they are out
	for k in 2:
		var tuft := (load(BUSH) as PackedScene).instantiate() as Node3D
		var a := rng.randf() * TAU
		tuft.position = Vector3(cos(a) * radius * 0.45, -0.06, sin(a) * radius * 0.45)
		tuft.scale = Vector3.ONE * (0.42 * clampf(radius / 6.0, 0.6, 1.1))
		tuft.rotation.y = rng.randf() * TAU
		holder.add_child(tuft)

	if rng.randf() > 0.6:
		var barrel := (load(BARREL) as PackedScene).instantiate() as Node3D
		var a := rng.randf() * TAU
		barrel.position = Vector3(cos(a) * radius * 0.55, 0, sin(a) * radius * 0.55)
		barrel.rotation.y = rng.randf() * TAU
		holder.add_child(barrel)

	if rng.randf() > 0.75:
		var camp := (load(CAMPFIRE) as PackedScene).instantiate() as Node3D
		camp.position = Vector3(-radius * 0.3, 0, radius * 0.3)
		holder.add_child(camp)


## Palms block the camera (layer 3) but not the crab (layer 1).
func _mark_camera_blocker(node: Node3D) -> void:
	var blocker := StaticBody3D.new()
	blocker.collision_layer = 4  # layer 3 = camera only
	blocker.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 4.0
	shape.shape = cyl
	shape.position = Vector3(0, 2.0, 0)
	blocker.add_child(shape)
	node.add_child(blocker)


# ------------------------------------------------------------------ goal
func _make_goal(idx: int) -> void:
	var info: Dictionary = islands[clampi(idx, 0, islands.size() - 1)]
	var top: Vector3 = info["top"]
	var holder := Node3D.new()
	holder.name = "Goal"
	holder.position = top + Vector3(0, 0.0, 0)
	level_root.add_child(holder)

	var plinth := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.35
	cyl.bottom_radius = 1.7
	cyl.height = 0.45
	cyl.radial_segments = 8
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.78, 0.74, 0.68)
	stone.roughness = 0.9
	cyl.material = stone
	plinth.mesh = cyl
	plinth.position.y = 0.1
	holder.add_child(plinth)

	var chest := (load(CHEST) as PackedScene).instantiate() as Node3D
	chest.position.y = 0.30
	chest.scale = Vector3.ONE * 1.15
	holder.add_child(chest)

	var beacon := Node3D.new()
	beacon.name = "Beacon"
	holder.add_child(beacon)

	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.9
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.86, 0.35)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.72, 0.15)
	glow.emission_energy_multiplier = 3.0
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material = glow
	orb.mesh = sphere
	beacon.add_child(orb)

	var pillar := MeshInstance3D.new()
	var pillar_mesh := CylinderMesh.new()
	pillar_mesh.top_radius = 0.22
	pillar_mesh.bottom_radius = 0.30
	pillar_mesh.height = 11.0
	pillar_mesh.radial_segments = 8
	var beam := StandardMaterial3D.new()
	beam.albedo_color = Color(1.0, 0.86, 0.4, 0.09)
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.emission_enabled = true
	beam.emission = Color(1.0, 0.78, 0.2)
	beam.emission_energy_multiplier = 0.8
	pillar_mesh.material = beam
	pillar.mesh = pillar_mesh
	pillar.position.y = 5.6
	beacon.add_child(pillar)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.76, 0.32)
	light.light_energy = 2.2
	light.omni_range = 9.0
	light.shadow_enabled = false
	beacon.add_child(light)

	beacon.position.y = 2.1
	holder.set_meta("beacon", beacon)
	goal = holder


# ------------------------------------------------------------------ tinting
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


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	_time += delta
	# pulsing foam rings read as waves lapping the beaches
	for foam in _foam_rings:
		if is_instance_valid(foam):
			var s := 1.0 + sin(_time * 1.4 + foam.position.x) * 0.018
			foam.scale = Vector3(s, 1.0, s)
	if goal:
		var beacon := goal.get_meta("beacon", null) as Node3D
		if beacon:
			beacon.rotation.y += delta * 1.1
			beacon.position.y = 2.1 + sin(_time * 1.7) * 0.22


## Nearest island by *horizontal* distance — used for respawns, so a tall
## island straight overhead is never chosen over the one just left.
func nearest_island(from: Vector3) -> Dictionary:
	var best: Dictionary = islands[0] if not islands.is_empty() else {}
	var best_d := 1e20
	for isl in islands:
		var c: Vector3 = isl["center"]
		var d := Vector2(from.x - c.x, from.z - c.z).length()
		if d < best_d:
			best_d = d
			best = isl
	return best
