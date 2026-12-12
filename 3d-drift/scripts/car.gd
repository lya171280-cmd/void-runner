extends Node3D
## Arcade drift car.
## Input: throttle/brake + steering (keyboard or on-screen). Handbrake = drift.
## Physics: a simple bicycle-ish model running on a flat plane — lateral velocity bleeds
## off with grip, so holding the handbrake makes the tail step out and the car slides.

const MAX_SPEED := 34.0
const NITRO_SPEED := 50.0
const ACCEL := 15.0
const BRAKE := 26.0
const REVERSE_MAX := 9.0
const TURN_RATE := 1.85
const GRIP_NORMAL := 7.5
const GRIP_DRIFT := 1.9

var main: Node3D
var art: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []

var position2 := Vector2.ZERO      # xz plane
var velocity := Vector2.ZERO       # world-space xz velocity
var yaw := 0.0
var steer := 0.0
var throttle := 0.0
var brake_input := 0.0
var handbrake := false
var drifting := false
var drift_score := 0.0
var drift_combo := 0
var boost_amount := 1.0
var boosting := false
var speed_kmh := 0.0
var on_road := true
var wheel_spin := 0.0

var smoke: GPUParticles3D
var flame: GPUParticles3D
var engine_player: AudioStreamPlayer3D
var skid_marks: Node3D
var skid_timer := 0.0
var exhaust_timer := 0.0


func setup(p_main: Node3D, model: String, p_position: Vector2, p_yaw: float) -> void:
	main = p_main
	position2 = p_position
	yaw = p_yaw
	art = (load(model) as PackedScene).instantiate() as Node3D
	add_child(art)
	# the pack ships +Z forward with a red body; recolour the shell to a hero orange
	for mi in art.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		var n := str(g.name).to_lower()
		if n.contains("collider"):
			g.visible = false
			continue
		var src := g.get_active_material(0) as StandardMaterial3D
		var m := StandardMaterial3D.new()
		m.albedo_color = src.albedo_color if src else Color(0.6, 0.6, 0.6)
		m.metallic = 0.35
		m.roughness = 0.35
		if n.contains("body"):
			m.albedo_color = Color(0.95, 0.42, 0.12)
			m.metallic = 0.55
			m.roughness = 0.22
		elif n.contains("wheel"):
			m.albedo_color = Color(0.06, 0.06, 0.07)
			m.roughness = 0.85
			m.metallic = 0.0
		elif n.contains("caliper"):
			m.albedo_color = Color(0.9, 0.75, 0.15)
		g.material_override = m
		if n.contains("wheel"):
			wheels.append(g)
			if n.contains("_fl") or n.contains("_fr"):
				front_wheels.append(g)
	skid_marks = Node3D.new()
	skid_marks.top_level = true
	add_child(skid_marks)
	_make_fx()
	_make_audio()
	_sync_transform()


func _make_fx() -> void:
	smoke = _puffs(36, Color(0.85, 0.86, 0.9, 0.5), 1.5, Vector3(0, 1.0, 0))
	smoke.position = Vector3(0, 0.4, 2.0)
	smoke.emitting = false
	add_child(smoke)
	flame = GPUParticles3D.new()
	flame.amount = 40
	flame.lifetime = 0.3
	flame.local_coords = false
	var fm := ParticleProcessMaterial.new()
	fm.direction = Vector3(0, 0, 1)
	fm.spread = 20.0
	fm.initial_velocity_min = 8.0
	fm.initial_velocity_max = 16.0
	fm.gravity = Vector3.ZERO
	fm.scale_min = 0.3
	fm.scale_max = 0.7
	var fq := QuadMesh.new()
	fq.size = Vector2(0.6, 0.6)
	var fmat := StandardMaterial3D.new()
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(0.4, 0.75, 1.0, 0.9)
	fq.material = fmat
	flame.draw_pass_1 = fq
	flame.process_material = fm
	flame.position = Vector3(0, 0.5, 2.3)
	flame.emitting = false
	add_child(flame)


func _puffs(amount: int, color: Color, size: float, _up: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 55.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, 1.2, 0)
	pm.scale_min = size * 0.5
	pm.scale_max = size * 1.3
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


func _make_audio() -> void:
	engine_player = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/engine.ogg"):
		engine_player.stream = load("res://assets/audio/engine.ogg")
	engine_player.unit_size = 30.0
	engine_player.volume_db = -14.0
	add_child(engine_player)
	if engine_player.stream:
		engine_player.play()


func _sync_transform() -> void:
	global_position = Vector3(position2.x, 0.02, position2.y)
	rotation.y = yaw


func reset(p_position: Vector2, p_yaw: float) -> void:
	position2 = p_position
	yaw = p_yaw
	velocity = Vector2.ZERO
	steer = 0.0
	drift_score = 0.0
	drift_combo = 0
	_sync_transform()


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var running: bool = main.get("running")
	throttle = 0.0
	brake_input = 0.0
	handbrake = false
	if running:
		throttle = maxf(Input.get_action_strength("accelerate"), float(main.get("touch_gas")))
		brake_input = Input.get_action_strength("brake")
		steer = Input.get_axis("steer_left", "steer_right") + float(main.get("touch_steer"))
		steer = clampf(steer, -1.0, 1.0)
		handbrake = Input.is_action_pressed("handbrake") or bool(main.get("touch_drift"))
		boosting = Input.is_action_pressed("boost") or bool(main.get("touch_boost"))
	else:
		steer = 0.0
		boosting = false

	# --- longitudinal
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var v_long := velocity.dot(forward)
	var v_lat := velocity.dot(right)

	var target_speed := MAX_SPEED if not boosting else NITRO_SPEED
	if boosting:
		boost_amount = maxf(0.0, boost_amount - delta * 0.5)
	else:
		boost_amount = minf(1.0, boost_amount + delta * 0.12)
		boosting = false
	if handbrake:
		v_long = move_toward(v_long, 0.0, 9.0 * delta)
	else:
		v_long = move_toward(v_long, throttle * target_speed, ACCEL * delta)
		v_long = move_toward(v_long, 0.0, 3.2 * delta)
	if brake_input > 0.05:
		v_long = move_toward(v_long, -REVERSE_MAX, BRAKE * delta)
	if not on_road:
		v_long = move_toward(v_long, 0.0, 14.0 * delta)

	# --- lateral grip (this is what makes it drift)
	var grip := GRIP_DRIFT if handbrake else GRIP_NORMAL
	if not on_road:
		grip *= 0.55
	v_lat = lerpf(v_lat, 0.0, clampf(grip * delta, 0.0, 1.0))

	# --- yaw: more steering authority while drifting
	var speed_factor := clampf(absf(v_long) / 8.0, 0.0, 1.0)
	var yaw_rate := steer * TURN_RATE * speed_factor
	if handbrake:
		yaw_rate *= 1.5
	yaw += yaw_rate * delta * (1.0 if v_long >= 0.0 else -1.0)
	drifting = absf(v_lat) > 4.0 and absf(v_long) > 6.0
	if drifting:
		drift_combo += int(absf(v_lat) * delta * 26.0)

	velocity = forward * v_long + right * v_lat
	position2 += velocity * delta
	speed_kmh = velocity.length() * 3.6

	# --- track limits
	on_road = main.call("is_on_road", Vector3(position2.x, 0, position2.y))
	_sync_transform()

	# --- wheel visuals
	wheel_spin += v_long * delta * 1.1
	for w in wheels:
		w.rotate_x(wheel_spin * 0.5)
	for fw in front_wheels:
		fw.rotation.y = lerpf(fw.rotation.y, -steer * 0.45, delta * 10.0)
	art.rotation.z = lerpf(art.rotation.z, steer * clampf(absf(v_long) / MAX_SPEED, 0.0, 1.0) * 0.06, delta * 5.0)

	# --- fx
	smoke.emitting = (drifting or (handbrake and absf(v_long) > 4.0) or (brake_input > 0.5 and absf(v_long) > 18.0))
	flame.emitting = boosting and boost_amount > 0.02
	if drifting:
		skid_timer -= delta
		if skid_timer <= 0.0:
			skid_timer = 0.05
			_drop_skid()
	if engine_player and engine_player.stream:
		var t := clampf(absf(v_long) / NITRO_SPEED, 0.0, 1.0)
		engine_player.pitch_scale = 0.6 + t * 1.3
		engine_player.volume_db = -18.0 + t * 8.0

	main.call("car_updated", self, position2, speed_kmh, drifting)


func _drop_skid() -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.02, 1.1)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.02, 0.03, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat
	m.mesh = bm
	var side := 0.8
	for s in [-1.0, 1.0]:
		var mark := MeshInstance3D.new()
		mark.mesh = bm
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		mark.global_position = Vector3(position2.x, 0.055, position2.y) + right * (side * s)
		mark.global_position -= Vector3(sin(yaw), 0, cos(yaw)) * 0.9
		mark.rotation.y = yaw
		skid_marks.add_child(mark)
	# keep the mark count bounded
	if skid_marks.get_child_count() > 360:
		skid_marks.get_child(0).queue_free()
