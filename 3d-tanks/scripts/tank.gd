extends Node3D
## Tank on a 2.5D arena. Movement is omnidirectional (WASD / virtual stick) while the
## hull slowly faces the drive direction; the turret aims at `aim_point` independently.
## All models come from the WW2 RTS tank pack and share the same bone rig:
## Root > Hull_Suspension > Turret_Yaw > Gun_Pitch > Gun_Recoil  (+ FX_Muzzle node).

const HULL_TURN := 3.2
const TURRET_TURN := 4.6
const RECOIL_TIME := 0.22

var main: Node3D
var art: Node3D
var skeleton: Skeleton3D
var hull_bone := 1
var yaw_bone := 2
var pitch_bone := 3
var recoil_bone := 4
var muzzle: Node3D

var max_speed := 13.0
var accel := 26.0
var hull_yaw := 0.0
var drive := Vector2.ZERO
var aim_point := Vector3.ZERO
var turret_yaw := 0.0
var gun_pitch := 0.0
var recoil := 0.0
var speed := 0.0
var hp := 5.0
var max_hp := 5.0
var fire_cooldown := 0.0
var fire_rate := 1.15
var bullet_speed := 46.0
var damage := 1.0
var radius := 2.2
var alive := true
var team := 0

var smoke: GPUParticles3D
var track_dust: Array[GPUParticles3D] = []
var engine_player: AudioStreamPlayer3D
var shoot_sfx: AudioStreamPlayer3D
var _recoil_timer := 0.0


func setup(p_main: Node3D, model: String, scale_f: float, is_player: bool) -> void:
	main = p_main
	art = (load(model) as PackedScene).instantiate() as Node3D
	art.scale = Vector3.ONE * scale_f
	add_child(art)
	skeleton = null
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
	_bind_muzzle()
	_make_fx()
	_make_audio(is_player)


func _bind_muzzle() -> void:
	var src := art.find_child("FX_Muzzle", true, false) as Node3D
	muzzle = Node3D.new()
	add_child(muzzle)
	if src:
		muzzle.global_position = src.global_position


func _make_fx() -> void:
	smoke = _puffs(24, Color(0.25, 0.25, 0.28, 0.85), 1.8, Vector3(0, 3.0, 0))
	smoke.position = Vector3(0, 1.8, 0)
	smoke.emitting = false
	add_child(smoke)
	for side in [-1.0, 1.0]:
		var d := _puffs(18, Color(0.55, 0.5, 0.42, 0.5), 1.1, Vector3(0, 0.6, 0))
		d.position = Vector3(side * 1.3, 0.2, 0.0)
		d.emitting = false
		add_child(d)
		track_dust.append(d)


func _puffs(amount: int, color: Color, size: float, up: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.1
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 45.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0, 1.4, 0)
	pm.scale_min = size * 0.6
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


func _make_audio(is_player: bool) -> void:
	if not is_player:
		return
	engine_player = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/engine.ogg"):
		engine_player.stream = load("res://assets/audio/engine.ogg")
	engine_player.unit_size = 30.0
	engine_player.volume_db = -16.0
	add_child(engine_player)
	if engine_player.stream:
		engine_player.play()
	shoot_sfx = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/explosion_small.ogg"):
		shoot_sfx.stream = load("res://assets/audio/explosion_small.ogg")
	shoot_sfx.volume_db = -12.0
	shoot_sfx.unit_size = 30.0
	add_child(shoot_sfx)


# ------------------------------------------------------------------ bones
func _set_bone(idx: int, yaw := 0.0, pitch := 0.0, slide := 0.0) -> void:
	if skeleton == null:
		return
	## turret yaw, gun pitch and a small recoil slide along the barrel axis
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	skeleton.set_bone_pose_rotation(idx, b.get_rotation_quaternion())
	if idx == recoil_bone:
		skeleton.set_bone_pose_position(idx, Vector3(-slide, 0, 0))


func aim_at(point: Vector3) -> void:
	aim_point = point


func _update_turret(delta: float) -> void:
	var to := aim_point - global_position
	var want := atan2(-to.z, to.x)  # model faces +X
	var diff := wrapf(want - turret_yaw, -PI, PI)
	turret_yaw += clampf(diff, -TURRET_TURN * delta, TURRET_TURN * delta)
	var flat := Vector2(to.x, to.z).length()
	var pitch := atan2(to.y, maxf(flat, 0.1)) - 0.06
	gun_pitch = lerpf(gun_pitch, clampf(pitch, -0.12, 0.42), delta * 5.0)
	_recoil_timer = maxf(0.0, _recoil_timer - delta)
	var slide := 0.0
	if _recoil_timer > 0.0:
		slide = sin((1.0 - _recoil_timer / RECOIL_TIME) * PI) * 0.45
	_set_bone(yaw_bone, turret_yaw)
	_set_bone(pitch_bone, 0.0, gun_pitch)
	_set_bone(recoil_bone, 0.0, 0.0, slide)


# ------------------------------------------------------------------ update
func _physics_process(delta: float) -> void:
	if main == null or not alive:
		return
	var running: bool = main.get("running")
	var dir: Vector2 = main.get("move_input") if main.has_method("get_move_input") else drive
	if main.has_method("tank_input"):
		dir = main.call("tank_input")
	if not running:
		dir = Vector2.ZERO
	drive = dir

	var target := dir.length() * max_speed
	speed = move_toward(speed, target, accel * delta)
	if dir.length() > 0.1:
		var want_hull: float = atan2(-dir.y, dir.x)
		var d := wrapf(want_hull - hull_yaw, -PI, PI)
		hull_yaw += clampf(d, -HULL_TURN * delta, HULL_TURN * delta)
		global_position += Vector3(dir.x, 0, dir.y) * speed * delta
	rotation.y = hull_yaw

	_update_turret(delta)

	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	var wants_fire: bool = true if (main.has_method("wants_fire") and main.call("wants_fire")) else true
	# the player turret only opens up once something is in line of sight
	var has_target := false
	if main.has_method("has_target"):
		has_target = bool(main.call("has_target"))
	var allowed := wants_fire and has_target
	if running and fire_cooldown <= 0.0 and allowed and main.has_method("spawn_bullet"):
		fire_cooldown = fire_rate
		_recoil_timer = RECOIL_TIME
		var aim_dir := (aim_point - muzzle.global_position).normalized()
		main.call("spawn_bullet", muzzle.global_position, aim_dir, bullet_speed, damage, self)
		if shoot_sfx:
			shoot_sfx.play()
	elif running and fire_cooldown <= 0.0:
		fire_cooldown = 0.25

	for d2 in track_dust:
		d2.emitting = speed > 2.0
	if engine_player and engine_player.stream:
		engine_player.pitch_scale = 0.7 + clampf(speed / max_speed, 0.0, 1.0) * 0.9


func take_damage(amount: float, _from: Vector3) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0.0:
		alive = false
		smoke.emitting = true
		for d in track_dust:
			d.emitting = false
		if main.has_method("tank_died"):
			main.call("tank_died", self)
	elif main.has_method("spawn_hit_fx"):
		main.call("spawn_hit_fx", global_position + Vector3(0, 1.2, 0))
