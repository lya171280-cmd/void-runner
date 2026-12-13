class_name CrabPlayer
extends CharacterBody3D
## The crab: camera-relative movement, buffered jump + coyote time, double jump,
## dash with cooldown, model-pivot rotation, squash & stretch, dust.
##
## Fixes over the previous version:
##  * jump is edge-triggered (queued by the UI) instead of a held boolean, so a
##    double jump no longer burns both hops in one frame;
##  * the body never rotates — only `model_pivot` does, keeping the capsule's
##    facing irrelevant to physics and slope handling;
##  * floor snap + gravity applied every frame (no more "sticking" on slopes);
##  * dash respects a wall probe so it cannot throw the crab into the sea.

signal jumped(double: bool)
signal dashed
signal landed(impact: float)
signal fell_in_water

const WALK_SPEED := 6.6
const RUN_SPEED := 9.8
const ACCEL := 46.0
const AIR_ACCEL := 26.0
const FRICTION := 32.0
const JUMP_V := 10.2
const DOUBLE_JUMP_V := 9.0
const GRAVITY := 24.0
const FALL_MULT := 1.35
const MAX_FALL := 32.0
const DASH_SPEED := 22.0
const DASH_TIME := 0.20
const DASH_COOLDOWN := 1.1
const COYOTE := 0.12
const JUMP_BUFFER := 0.14
const ART_SCALE := 5.0
const WATER_LEVEL := -6.5

@export var use_gravity_from_settings := true

var main: Node3D

## Model hierarchy: pivot (rotation) -> art (squash & stretch).
var model_pivot: Node3D
var art: Node3D
var ap: AnimationPlayer

var cam_yaw := 0.0
var cam_pitch := -0.6

var jumps_left := 2
var coyote := 0.0
var jump_buffer := 0.0
var dash_buffer_pending := false
var _bot_dir := Vector3.ZERO
var _bot_frames := 0
var _bot_last := Vector3.ZERO

var dash_t := 0.0
var dash_cd := 0.0
var dash_dir := Vector3.FORWARD

var squash := 1.0
var alive := true
var was_on_floor := true
var air_time := 0.0
var dust: GPUParticles3D
var blob_shadow: MeshInstance3D
var _facing := 0.0
var _idle_since := 0.0


func setup(p_main: Node3D) -> void:
	main = p_main
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(52.0)
	floor_constant_speed = true
	slide_on_ceiling = true

	var shape := CollisionShape3D.new()
	shape.name = "Body"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.52
	cap.height = 1.5
	shape.shape = cap
	shape.position = Vector3(0, 0.75, 0)
	add_child(shape)

	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	add_child(model_pivot)

	art = (
		(load("res://assets/models/char/SK_Island_Crab.glb") as PackedScene).instantiate() as Node3D
	)
	art.scale = Vector3.ONE * ART_SCALE
	# the pack's crab looks down +Z, which is what we rotate to, so no extra
	# 180-degree flip is needed here (verified with a top-down screenshot)
	model_pivot.add_child(art)

	ap = art.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for nm in ["Idle", "Walk", "Snap"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		ap.play("Idle")

	_build_dust()
	_build_blob_shadow()


# ------------------------------------------------------------------ fx
func _build_dust() -> void:
	dust = GPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 16
	dust.lifetime = 0.55
	dust.local_coords = false
	dust.emitting = false
	dust.position = Vector3(0, 0.08, 0)
	dust.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 3, 8))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 65.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0, -4.5, 0)
	pm.scale_min = 0.16
	pm.scale_max = 0.40
	pm.color = Color(1.0, 0.93, 0.78, 0.75)
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 0.42)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	q.material = m
	dust.draw_pass_1 = q
	dust.process_material = pm
	add_child(dust)


## A soft round sprite drawn once, so particles do not look like hard squares.
func _soft_dot() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)


## Cheap fallback shadow that always sits under the crab (works even when the
## shadow map is disabled on the LOW quality preset).
func _build_blob_shadow() -> void:
	blob_shadow = MeshInstance3D.new()
	blob_shadow.name = "BlobShadow"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.5, 1.5)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.14, 0.1, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _soft_dot()
	m.no_depth_test = false
	plane.material = m
	blob_shadow.mesh = plane
	blob_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob_shadow)


# ------------------------------------------------------------------ api
func respawn(pos: Vector3) -> void:
	velocity = Vector3.ZERO
	global_position = pos
	jumps_left = 2
	coyote = 0.0
	jump_buffer = 0.0
	dash_t = 0.0
	alive = true
	visible = true
	was_on_floor = true


## Called by the UI when the jump control is tapped (edge, not level).
## Bot/physics-test driving: a world-space direction the game overrides the
## human input with (used by the Beehave behaviour tree and by --playtest).
func bot_input(dir: Vector2) -> void:
	_bot_dir = Vector3(dir.x, 0.0, dir.y).limit_length(1.0)
	# hold for ~2 physics frames; set on every tick so movement stays smooth
	_bot_frames = 2


## Bot/physics-test driving: request a dash on the next physics frame.
func bot_dash() -> void:
	dash_buffer_pending = true


func queue_jump() -> void:
	jump_buffer = JUMP_BUFFER


func queue_dash() -> void:
	if dash_cd <= 0.0:
		dash_buffer_pending = true


func is_dashing() -> bool:
	return dash_t > 0.0


func dash_ready_ratio() -> float:
	return 1.0 - clampf(dash_cd / DASH_COOLDOWN, 0.0, 1.0)


# ------------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	if main == null:
		return
	var running: bool = bool(main.get("running"))

	# ---- input (keyboard / gamepad / touch all funnel into one vector)
	var input := Vector2.ZERO
	if running:
		input.x = Input.get_axis("move_left", "move_right")
		input.y = Input.get_axis("move_forward", "move_back")
		input += main.call("stick_vector")
		if input.length() > 1.0:
			input = input.normalized()

	# ---- camera-relative, flattened wish direction
	var wish := _camera_relative(input)
	if _bot_frames > 0:
		_bot_frames -= 1
		wish = _bot_dir
		# keep the last command alive for one extra frame so a 60 Hz tree tick
		# and the physics step never leave a gap (which stopped the bot dead)
		_bot_last = _bot_dir
	elif _bot_last.length() > 0.01:
		wish = _bot_last
		_bot_last = Vector3.ZERO
		if wish.length() > 1.0:
			wish = wish.normalized()

	dash_cd = maxf(0.0, dash_cd - delta)
	jump_buffer = maxf(0.0, jump_buffer - delta)

	# ---- dash start
	var want_dash: bool = (
		Input.is_action_just_pressed("dash") or dash_buffer_pending or bool(main.get("touch_dash"))
	)
	dash_buffer_pending = false
	if running and want_dash and dash_cd <= 0.0:
		var dir: Vector3 = wish if wish.length() > 0.1 else Vector3(sin(_facing), 0, cos(_facing))
		if not _dash_blocked(dir):
			dash_dir = dir.normalized()
			dash_t = DASH_TIME
			dash_cd = DASH_COOLDOWN
			dashed.emit()
			main.call("on_player_dash")
		dash_cd = DASH_COOLDOWN  # spend the cooldown even on a blocked dash

	# ---- horizontal motion
	if dash_t > 0.0:
		dash_t -= delta
		velocity.x = dash_dir.x * DASH_SPEED
		velocity.z = dash_dir.z * DASH_SPEED
		if velocity.y < 0.0:
			velocity.y *= 0.35
	else:
		var fast: bool = Input.is_action_pressed("run") or input.length() > 0.92
		var speed: float = RUN_SPEED if fast else WALK_SPEED
		var target := wish * speed
		var accel: float = ACCEL if is_on_floor() else AIR_ACCEL
		velocity.x = move_toward(velocity.x, target.x, accel * delta)
		velocity.z = move_toward(velocity.z, target.z, accel * delta)
		if wish.length() < 0.05 and is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
			velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)

	# ---- ground state / coyote / jump
	if is_on_floor():
		jumps_left = 2
		coyote = COYOTE
		air_time = 0.0
	else:
		coyote = maxf(0.0, coyote - delta)
		air_time += delta

	var want_jump: bool = (
		Input.is_action_just_pressed("jump") or (main.call("consume_jump") as bool)
	)
	if running and want_jump:
		jump_buffer = JUMP_BUFFER
	if jump_buffer > 0.0 and (coyote > 0.0 or jumps_left > 0):
		var is_double: bool = coyote <= 0.0
		if true:
			velocity.y = DOUBLE_JUMP_V if is_double else JUMP_V
			jumps_left = maxi(0, jumps_left - 1)
			coyote = 0.0
			jump_buffer = 0.0
			squash = 0.72
			jumped.emit(is_double)
			main.call("on_player_jump", is_double)
			if is_double:
				main.call("burst", global_position + Vector3(0, 0.2, 0), Color(1, 1, 1, 0.9), 8)

	# ---- gravity (variable height: releasing early cuts the rise)
	var g := GRAVITY
	if velocity.y < 0.0:
		g *= FALL_MULT
	elif (
		velocity.y > 0.0
		and not Input.is_action_pressed("jump")
		and not bool(main.get("touch_jump_held"))
	):
		g *= 1.9
	velocity.y = maxf(velocity.y - g * delta, -MAX_FALL)

	move_and_slide()

	# ---- landing
	var was_floor := was_on_floor
	was_on_floor = is_on_floor()
	if not was_floor and was_on_floor:
		var impact := clampf(absf(velocity.y) / MAX_FALL, 0.0, 1.0)
		squash = 1.0 + 0.30 * impact
		landed.emit(impact)
		main.call("on_player_land", impact)

	# ---- model rotation (pivot only, never the body)
	var horiz := Vector2(velocity.x, velocity.z).length()
	if horiz > 0.25:
		_facing = lerp_angle(_facing, atan2(velocity.x, velocity.z), clampf(delta * 11.0, 0.0, 1.0))
		_idle_since = 0.0
	else:
		_idle_since += delta
	if model_pivot:
		model_pivot.rotation.y = _facing
		# lean into acceleration a little for weight
		var lean := clampf(-velocity.dot(model_pivot.global_transform.basis.x) * 0.012, -0.16, 0.16)
		model_pivot.rotation.z = lerpf(model_pivot.rotation.z, lean, clampf(delta * 8.0, 0.0, 1.0))

	# ---- animation state
	if ap:
		var want_anim := "Idle"
		if not is_on_floor() and horiz > 1.2:
			want_anim = "Walk"
		elif horiz > 0.6:
			want_anim = "Walk"
		elif _idle_since > 2.5 and ap.has_animation("Snap"):
			want_anim = "Snap"
		if ap.current_animation != want_anim and ap.has_animation(want_anim):
			ap.play(want_anim, 0.15)
		if want_anim == "Walk":
			ap.speed_scale = clampf(horiz / WALK_SPEED, 0.65, 2.0)
		else:
			ap.speed_scale = 1.0

	# ---- squash & stretch back to rest
	squash = lerpf(squash, 1.0, clampf(delta * 10.0, 0.0, 1.0))
	if art:
		var sxz: float = ART_SCALE * (2.0 - squash)
		var sy: float = ART_SCALE * squash
		art.scale = Vector3(maxf(sxz, 0.01), maxf(sy, 0.01), maxf(sxz, 0.01))

	# ---- blob shadow follows the ground under the crab
	_update_blob_shadow()

	# ---- dust while running on sand
	if dust:
		dust.emitting = is_on_floor() and horiz > 4.2 and velocity.y < 1.0

	# ---- water
	if global_position.y < WATER_LEVEL and alive:
		alive = false
		fell_in_water.emit()
		main.call("on_player_water", global_position)


func _camera_relative(input: Vector2) -> Vector3:
	if input.length() < 0.001:
		return Vector3.ZERO
	# flatten the camera basis and normalise: "up on the stick" must always
	# mean "away from the camera", whatever way the camera is pointing
	var cam: Camera3D = (main.get("cam") as ChaseCamera).camera
	var fwd: Vector3
	if cam:
		fwd = -cam.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length() < 0.001:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
	else:
		fwd = Vector3(sin(cam_yaw + PI), 0, cos(cam_yaw + PI))
	var right := Vector3(fwd.z, 0.0, -fwd.x)  # fwd rotated -90 deg around Y
	var wish := fwd * (-input.y) + right * input.x
	if wish.length() > 1.0:
		wish = wish.normalized()
	return wish


## Short ray ahead so a dash near an edge does not launch the crab into the sea.
func _dash_blocked(dir: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.6, 0)
	var to := from + dir.normalized() * 2.2
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return not hit.is_empty()


func _update_blob_shadow() -> void:
	if blob_shadow == null:
		return
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.4, 0)
	var to := global_position + Vector3(0, -30.0, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		blob_shadow.visible = false
		return
	blob_shadow.visible = true
	var ground: Vector3 = hit.position
	var dist := global_position.y - ground.y
	blob_shadow.global_position = ground + Vector3(0, 0.06, 0)
	blob_shadow.rotation = Vector3.ZERO
	var scale_f := clampf(1.15 - dist * 0.05, 0.45, 1.15)
	blob_shadow.scale = Vector3(scale_f, 1.0, scale_f)
	var mat := (blob_shadow.mesh as PlaneMesh).material as StandardMaterial3D
	if mat:
		mat.albedo_color.a = clampf(0.34 - dist * 0.02, 0.08, 0.34)
