extends CharacterBody3D
## Player: the island crab from the Toon Tropical pack.
## Camera-relative movement, coyote-time jump, double jump and a dash.
## The pack ships Idle / Walk / Snap animations on the crab skeleton.

const WALK_SPEED := 6.4
const RUN_SPEED := 9.6
const ACCEL := 42.0
const FRICTION := 26.0
const JUMP_V := 9.8
const GRAVITY := 22.0
const DASH_SPEED := 21.0
const DASH_TIME := 0.22
const DASH_COOLDOWN := 0.9
const COYOTE := 0.12
const ART_SCALE := 5.0

var main: Node3D
var art: Node3D
var ap: AnimationPlayer
var cam_yaw := 0.0

var jumps_left := 2
var coyote := 0.0
var dash_t := 0.0
var dash_cd := 0.0
var squash := 1.0
var alive := true
var dust: GPUParticles3D
var was_on_floor := true


func setup(p_main: Node3D) -> void:
	main = p_main
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.55
	cap.height = 1.5
	shape.shape = cap
	shape.position = Vector3(0, 0.75, 0)
	add_child(shape)

	art = (load("res://assets/models/char/SK_Island_Crab.glb") as PackedScene).instantiate() as Node3D
	art.scale = Vector3.ONE * ART_SCALE
	add_child(art)
	ap = art.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for nm in ["Idle", "Walk", "Snap"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		ap.play("Idle")
	_dust_fx()


func _dust_fx() -> void:
	dust = GPUParticles3D.new()
	dust.amount = 18
	dust.lifetime = 0.5
	dust.local_coords = false
	dust.emitting = false
	dust.position = Vector3(0, 0.1, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -3, 0)
	pm.scale_min = 0.18
	pm.scale_max = 0.4
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.95, 0.9, 0.75, 0.65)
	q.material = m
	dust.draw_pass_1 = q
	dust.process_material = pm
	add_child(dust)


func respawn(pos: Vector3) -> void:
	velocity = Vector3.ZERO
	global_position = pos
	jumps_left = 2
	alive = true
	visible = true


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var running: bool = main.get("running")
	var input := Vector2.ZERO
	if running:
		input.x = Input.get_axis("move_left", "move_right")
		input.y = Input.get_axis("move_fwd", "move_back")
		var stick_in: Vector2 = main.call("stick_vector")
		input += stick_in
		input = input.limit_length(1.0)

	var fwd := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var wish := (-fwd * input.y + right * input.x)
	if wish.length() > 1.0:
		wish = wish.normalized()

	dash_cd = maxf(0.0, dash_cd - delta)
	var want_dash: bool = Input.is_action_just_pressed("dash") or bool(main.get("touch_dash"))
	if running and want_dash and dash_cd <= 0.0 and wish.length() > 0.1:
		dash_t = DASH_TIME
		dash_cd = DASH_COOLDOWN
		main.call("play_sfx", "whoosh", 0.15)
		main.call("puff", global_position)
	if dash_t > 0.0:
		dash_t -= delta
		var dir: Vector3 = wish if wish.length() > 0.1 else Vector3(sin(rotation.y), 0, cos(rotation.y))
		velocity.x = dir.x * DASH_SPEED
		velocity.z = dir.z * DASH_SPEED
		velocity.y = maxf(velocity.y, -1.0)
	else:
		var speed: float = RUN_SPEED if Input.is_action_pressed("run") else WALK_SPEED
		var target := wish * speed
		velocity.x = move_toward(velocity.x, target.x, ACCEL * delta)
		velocity.z = move_toward(velocity.z, target.z, ACCEL * delta)
		if wish.length() < 0.05 and is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
			velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)

	if is_on_floor():
		jumps_left = 2
		coyote = COYOTE
	else:
		coyote = maxf(0.0, coyote - delta)
	var want_jump: bool = Input.is_action_just_pressed("jump") or bool(main.get("touch_jump"))
	if running and want_jump:
		if coyote > 0.0 or jumps_left > 0:
			velocity.y = JUMP_V * (0.86 if coyote <= 0.0 else 1.0)
			jumps_left -= 1
			coyote = 0.0
			squash = 0.75
			main.call("play_sfx", "jump", 0.12)
			if jumps_left == 0:
				main.call("puff", global_position)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = -0.5  # small downward bias keeps the capsule glued to slopes
	if velocity.y < -34.0:
		velocity.y = -34.0
	move_and_slide()

	if wish.length() > 0.15:
		var want_yaw: float = atan2(wish.x, wish.z)
		rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * 12.0, 0.0, 1.0))

	var horiz := Vector2(velocity.x, velocity.z).length()
	if ap:
		var want_anim: String = "Idle"
		if not is_on_floor():
			want_anim = "Idle"
		elif horiz > 0.6:
			want_anim = "Walk"
		if ap.current_animation != want_anim and ap.has_animation(want_anim):
			ap.play(want_anim)
		ap.speed_scale = clampf(horiz / WALK_SPEED, 0.7, 1.9) if want_anim == "Walk" else 1.0

	squash = lerpf(squash, 1.0, clampf(delta * 9.0, 0.0, 1.0))
	if not was_on_floor and is_on_floor():
		squash = 1.26
		main.call("land", global_position)
	was_on_floor = is_on_floor()
	art.scale = Vector3(ART_SCALE * (2.0 - squash), ART_SCALE * squash, ART_SCALE * (2.0 - squash))

	dust.emitting = is_on_floor() and horiz > 5.0
	if global_position.y < -8.0 and alive:
		main.call("fell")
