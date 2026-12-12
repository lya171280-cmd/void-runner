extends Node3D
## Player car: arcade-ish drift handling on the city grid.
## Model: Cartoon City pack (Car_13), +Z forward.

const MAX_SPEED := 23.0
const BOOST_SPEED := 31.0
const ACCEL := 16.0
const BRAKE := 24.0
const REVERSE := 8.0
const TURN := 2.1
const GRIP_ON_ROAD := 8.5
const GRIP_DRIFT := 2.1
const GRIP_GRASS := 4.0

var main: Node3D
var art: Node3D
var wheels: Array[Node3D] = []
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var yaw := 0.0
var steer := 0.0
var gas := 0.0
var brake := 0.0
var drifting := false
var speed_kmh := 0.0
var on_road := true
var boost := 1.0
var boosting := false
var impulse := Vector2.ZERO

var smoke: GPUParticles3D
var flames: GPUParticles3D
var engine_snd: AudioStreamPlayer3D
var skid: Node3D
var skid_clock := 0.0
var spin := 0.0


func setup(p_main: Node3D, model: String, tint: Color) -> void:
	main = p_main
	art = (load("res://assets/models/city/%s.glb" % model) as PackedScene).instantiate() as Node3D
	# the pack is +Z forward; keep it
	add_child(art)
	for mi in art.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		var mat := StandardMaterial3D.new()
		var src := g.get_active_material(0) as StandardMaterial3D
		mat.albedo_texture = src.albedo_texture if src else null
		mat.albedo_color = tint
		mat.roughness = 0.35
		mat.metallic = 0.35
		g.material_override = mat
		var n := str(g.name).to_lower()
		if n.contains("wheel"):
			wheels.append(g)
	skid = Node3D.new()
	skid.top_level = true
	add_child(skid)
	_make_fx()
	engine_snd = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/engine.ogg"):
		engine_snd.stream = load("res://assets/audio/engine.ogg")
	engine_snd.unit_size = 26.0
	engine_snd.volume_db = -14.0
	add_child(engine_snd)
	if engine_snd.stream:
		engine_snd.play()
	sync()


func _make_fx() -> void:
	smoke = _puffs(Color(0.86, 0.86, 0.9, 0.22), 0.55)
	smoke.position = Vector3(0, 0.35, 1.9)
	smoke.emitting = false
	add_child(smoke)
	flames = GPUParticles3D.new()
	flames.amount = 36
	flames.lifetime = 0.25
	flames.local_coords = false
	var fm := ParticleProcessMaterial.new()
	fm.direction = Vector3(0, 0, 1)
	fm.spread = 16.0
	fm.initial_velocity_min = 9.0
	fm.initial_velocity_max = 16.0
	fm.gravity = Vector3.ZERO
	fm.scale_min = 0.25
	fm.scale_max = 0.6
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.55, 0.2, 0.9)
	q.material = m
	flames.draw_pass_1 = q
	flames.process_material = fm
	flames.position = Vector3(0, 0.45, -2.1)
	flames.emitting = false
	add_child(flames)


func _puffs(color: Color, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 34
	p.lifetime = 0.65
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0, 1.0, 0)
	pm.scale_min = size * 0.5
	pm.scale_max = size * 1.4
	pm.color = color
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	q.material = m
	p.draw_pass_1 = q
	return p


func sync() -> void:
	global_position = Vector3(pos.x, 0.02, pos.y)
	rotation.y = yaw


func reset(p: Vector2, y: float) -> void:
	pos = p
	yaw = y
	vel = Vector2.ZERO
	impulse = Vector2.ZERO
	boost = 1.0
	sync()


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var running: bool = main.get("running")
	gas = 0.0
	brake = 0.0
	if running:
		gas = maxf(Input.get_action_strength("accelerate"), float(main.get("touch_gas")))
		brake = maxf(Input.get_action_strength("brake"), float(main.get("touch_brake")))
		steer = clampf(Input.get_axis("steer_left", "steer_right") + float(main.get("touch_steer")), -1.0, 1.0)
		boosting = (Input.is_action_pressed("boost") or bool(main.get("touch_boost"))) and boost > 0.02
		var hand := Input.is_action_pressed("handbrake") or bool(main.get("touch_drift"))
		if hand:
			boosting = false
	else:
		steer = 0.0
		boosting = false

	var fwd := Vector2(sin(yaw), cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var v_long := vel.dot(fwd)
	var v_lat := vel.dot(right)

	var target := MAX_SPEED
	if boosting:
		target = BOOST_SPEED
		boost = maxf(0.0, boost - delta * 0.45)
	else:
		boost = minf(1.0, boost + delta * 0.1)

	var hand2 := Input.is_action_pressed("handbrake") or bool(main.get("touch_drift"))
	if gas > 0.05 and not hand2:
		v_long = move_toward(v_long, target, ACCEL * delta)
	else:
		v_long = move_toward(v_long, 0.0, 5.0 * delta)
	if brake > 0.05:
		v_long = move_toward(v_long, -REVERSE, BRAKE * delta)

	var grip := GRIP_ON_ROAD if on_road else GRIP_GRASS
	if hand2:
		grip = GRIP_DRIFT
	v_lat = lerpf(v_lat, 0.0, clampf(grip * delta, 0.0, 1.0))

	var speed_factor := clampf(absf(v_long) / 6.0, 0.0, 1.0)
	var turn := steer * TURN * speed_factor * (1.6 if hand2 else 1.0)
	yaw += turn * delta * (1.0 if v_long >= 0.0 else -1.0)
	drifting = absf(v_lat) > 3.5 and absf(v_long) > 5.0

	vel = fwd * v_long + right * v_lat + impulse
	if vel.length() > 36.0:
		vel = vel.normalized() * 36.0
	impulse = impulse.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))
	pos += vel * delta
	speed_kmh = vel.length() * 3.6

	on_road = main.call("is_on_road", Vector3(pos.x, 0, pos.y))
	pos.x = clampf(pos.x, -124.0, 124.0)
	pos.y = clampf(pos.y, -124.0, 124.0)
	_wall_check(delta)
	sync()

	spin += v_long * delta * 1.2
	for w in wheels:
		w.rotate_x(spin * 0.4)
	art.rotation.z = lerpf(art.rotation.z, steer * clampf(absf(v_long) / MAX_SPEED, 0.0, 1.0) * 0.07, delta * 6.0)

	smoke.emitting = drifting or (hand2 and absf(v_long) > 4.0)
	flames.emitting = boosting
	if drifting:
		skid_clock -= delta
		if skid_clock <= 0.0:
			skid_clock = 0.045
			_drop_skid()
	if engine_snd and engine_snd.stream:
		var t := clampf(absf(v_long) / BOOST_SPEED, 0.0, 1.0)
		engine_snd.pitch_scale = 0.62 + t * 1.25
		engine_snd.volume_db = -18.0 + t * 8.0
	main.call("car_updated", self)


func _drop_skid() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, 0.02, 1.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.03, 0.03, 0.04, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat
	for s in [-1.0, 1.0]:
		var m := MeshInstance3D.new()
		m.mesh = bm
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		m.global_position = Vector3(pos.x, 0.04, pos.y) + right * (0.75 * s) - Vector3(sin(yaw), 0, cos(yaw)) * 1.2
		m.rotation.y = yaw
		skid.add_child(m)
	if skid.get_child_count() > 420:
		skid.get_child(0).queue_free()


## The city blocks are solid: the car may only use the avenue corridors.
func _wall_check(delta: float) -> void:
	var nx := roundf(pos.x / 60.0) * 60.0
	var nz := roundf(pos.y / 60.0) * 60.0
	var dx := absf(pos.x - nx)
	var dz := absf(pos.y - nz)
	var lim: float = main.get("city").get("DRIVE_HALF")
	if dx <= lim or dz <= lim:
		return
	var pen_x := dx - lim
	var pen_z := dz - lim
	var normal := Vector2.ZERO
	if pen_x < pen_z:
		pos.x = nx + signf(pos.x - nx) * lim
		normal = Vector2(-signf(pos.x - nx), 0)
	else:
		pos.y = nz + signf(pos.y - nz) * lim
		normal = Vector2(0, -signf(pos.y - nz))
	var impact := absf(vel.dot(normal))
	# cancel only the component pushing into the wall, keep the tangential speed
	vel -= normal * vel.dot(normal) * 1.35
	vel *= 0.985
	if impact > 6.0:
		main.call("on_wall_hit", Vector3(pos.x, 1.0, pos.y), impact)


func bump(dir: Vector2, force: float) -> void:
	impulse += dir * force
