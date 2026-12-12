extends Node3D
## Enemy tank. Same rig as the player tank, simpler brain:
## pick a target, keep a preferred distance, strafe while reloading, shoot when lined up.

var main: Node3D
var art: Node3D
var skeleton: Skeleton3D
var hull_bone := 1
var yaw_bone := 2
var pitch_bone := 3
var recoil_bone := 4
var muzzle: Node3D

var team := 1
var max_speed := 9.0
var accel := 16.0
var hull_yaw := 0.0
var turret_yaw := 0.0
var gun_pitch := 0.0
var speed := 0.0
var hp := 3.0
var max_hp := 3.0
var fire_cooldown := 1.6
var fire_rate := 1.9
var bullet_speed := 34.0
var damage := 1.0
var radius := 2.2
var alive := true
var preferred_range := 22.0
var strafe_dir := 1.0
var smoke: GPUParticles3D
var _recoil_timer := 0.0
var _repath := 0.0
var drive := Vector2.ZERO
var roam_target := Vector3.ZERO
var _score := 0


func setup(p_main: Node3D, model: String, scale_f: float) -> void:
	main = p_main
	art = (load(model) as PackedScene).instantiate() as Node3D
	art.scale = Vector3.ONE * scale_f
	add_child(art)
	for sk in art.find_children("*", "Skeleton3D", true, false):
		skeleton = sk as Skeleton3D
	var found := {}
	if skeleton:
		for i in skeleton.get_bone_count():
			found[skeleton.get_bone_name(i)] = i
		hull_bone = found.get("Hull_Suspension", 1)
		yaw_bone = found.get("Turret_Yaw", 2)
		pitch_bone = found.get("Gun_Pitch", 3)
		recoil_bone = found.get("Gun_Recoil", 4)
	var src := art.find_child("FX_Muzzle", true, false) as Node3D
	muzzle = Node3D.new()
	add_child(muzzle)
	if src:
		muzzle.global_position = src.global_position
	smoke = _puffs()
	smoke.position = Vector3(0, 1.8, 0)
	smoke.emitting = false
	add_child(smoke)
	strafe_dir = 1.0 if randf() > 0.5 else -1.0


func _puffs() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 22
	p.lifetime = 1.4
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, 1.6, 0)
	pm.scale_min = 1.0
	pm.scale_max = 2.2
	pm.color = Color(0.2, 0.2, 0.22, 0.85)
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.25, 0.25, 0.28, 0.8)
	q.material = m
	p.draw_pass_1 = q
	return p


func _set_bone(idx: int, yaw := 0.0, pitch := 0.0, slide := 0.0) -> void:
	if skeleton == null:
		return
	skeleton.set_bone_pose_rotation(idx, Basis.from_euler(Vector3(pitch, yaw, 0.0)).get_rotation_quaternion())
	if idx == recoil_bone:
		skeleton.set_bone_pose_position(idx, Vector3(-slide, 0, 0))


func _physics_process(delta: float) -> void:
	if main == null or not alive:
		return
	var running: bool = main.get("running")
	var target: Node3D = main.get("player_tank")
	if not running or target == null or not target.alive:
		speed = move_toward(speed, 0.0, accel * delta)
		return

	var to_target := target.global_position - global_position
	var flat := Vector2(to_target.x, to_target.z)
	var dist := flat.length()
	_repath -= delta
	if _repath <= 0.0:
		_repath = randf_range(1.2, 2.4)
		strafe_dir = -strafe_dir if randf() > 0.55 else strafe_dir

	# keep preferred range, strafe sideways to make hits harder
	var forward := flat.normalized() if dist > 0.1 else Vector2.RIGHT
	var side := Vector2(-forward.y, forward.x) * strafe_dir
	var want := Vector2.ZERO
	if dist > preferred_range + 4.0:
		want = forward
	elif dist < preferred_range - 6.0:
		want = -forward
	want = (want + side * 0.8).normalized()
	# stay inside the arena
	var ac: Variant = main.get("arena_center")
	var ar: Variant = main.get("arena_radius")
	var cx := 0.0 if ac == null else (ac as Vector3).x
	var cz := 0.0 if ac == null else (ac as Vector3).z
	var radius := 46.0 if ar == null else float(ar)
	var from_center := Vector2(global_position.x - cx, global_position.z - cz)
	if from_center.length() > radius - 6.0:
		want = (want - from_center.normalized() * 1.5).normalized()
	drive = want
	speed = move_toward(speed, max_speed, accel * delta)
	if want.length() > 0.1:
		var want_hull := atan2(-want.y, want.x)
		var d := wrapf(want_hull - hull_yaw, -PI, PI)
		hull_yaw += clampf(d, -2.6 * delta, 2.6 * delta)
		global_position += Vector3(want.x, 0, want.y) * speed * delta
	rotation.y = hull_yaw

	# aim + fire
	var aim_point: Vector3 = target.global_position + Vector3(0, 1.2, 0)
	var to_aim := aim_point - global_position
	var want_yaw := atan2(-to_aim.z, to_aim.x)
	var dy := wrapf(want_yaw - turret_yaw, -PI, PI)
	turret_yaw += clampf(dy, -3.2 * delta, 3.2 * delta)
	var flatd := Vector2(to_aim.x, to_aim.z).length()
	gun_pitch = lerpf(gun_pitch, clampf(atan2(to_aim.y, maxf(flatd, 0.1)), -0.1, 0.35), delta * 4.0)
	_recoil_timer = maxf(0.0, _recoil_timer - delta)
	var slide := sin((1.0 - _recoil_timer / 0.22) * PI) * 0.45 if _recoil_timer > 0.0 else 0.0
	_set_bone(yaw_bone, turret_yaw)
	_set_bone(pitch_bone, 0.0, gun_pitch)
	_set_bone(recoil_bone, 0.0, 0.0, slide)

	fire_cooldown -= delta
	if fire_cooldown <= 0.0 and absf(dy) < 0.22 and dist < preferred_range + 16.0:
		fire_cooldown = fire_rate
		_recoil_timer = 0.22
		var dir := (aim_point - muzzle.global_position).normalized()
		main.call("spawn_bullet", muzzle.global_position, dir, bullet_speed, damage, self)


func take_damage(amount: float, _from: Vector3) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0.0:
		alive = false
		speed = 0.0
		smoke.emitting = true
		art.rotation.z += 0.02
		if main.has_method("tank_died"):
			main.call("tank_died", self)
	elif main.has_method("spawn_hit_fx"):
		main.call("spawn_hit_fx", global_position + Vector3(0, 1.2, 0))
