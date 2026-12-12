extends Node3D
## Player kart: arcade drift-ish steering, engine sound, tyre smoke, boost.

const MAX_SPEED := 30.0
const BOOST_SPEED := 46.0
const ACCEL := 17.0
const BRAKE := 30.0
const REVERSE_SPEED := 10.0
const TURN_RATE := 2.35
const GRIP := 7.0

var main: Node3D
var art: Node3D
var wheels: Array[Node3D] = []
var speed := 0.0
var steer_input := 0.0
var throttle := 0.0
var brake := 0.0
var boost := 1.0            # refilled by boost pads / drift
var boosting := false
var on_road := true
var laps := 0
var progress := 0.0
var lap_time := 0.0
var best_lap := 0.0
var track_idx := 0
var finished := false
var smoke: GPUParticles3D
var boost_flames: GPUParticles3D
var engine_player: AudioStreamPlayer3D

var input_vec := Vector2.ZERO
var touch_vec := Vector2.ZERO
var use_touch := false
var autopilot := false


func setup(p_main: Node3D, model_path: String, s: float) -> void:
	main = p_main
	var holder := Node3D.new()
	art = (load(model_path) as PackedScene).instantiate() as Node3D
	# pivot is already centred for car/*; scale from Kenney's grid
	art.scale = Vector3.ONE * s
	art.position.y = 0.0
	holder.add_child(art)
	add_child(holder)
	art = holder
	# find wheel meshes so they can spin / turn
	for mi in holder.find_children("*", "MeshInstance3D", true, false):
		var n := (mi as Node3D).name.to_lower()
		if n.begins_with("wheel") or n.contains("tire") or n.contains("wheel"):
			wheels.append(mi as Node3D)
	main.call("_fix_kart_materials", holder, Color(1, 1, 1))
	_make_smoke()
	engine_player = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/engine.ogg"):
		engine_player.stream = load("res://assets/audio/engine.ogg")
	engine_player.unit_size = 40.0
	engine_player.max_distance = 160.0
	engine_player.volume_db = -14.0
	add_child(engine_player)
	if engine_player.stream:
		engine_player.play()


func _make_smoke() -> void:
	smoke = GPUParticles3D.new()
	smoke.amount = 40
	smoke.lifetime = 0.9
	smoke.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.6, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, 1.2, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.color = Color(0.85, 0.86, 0.9, 0.5)
	smoke.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.9, 0.92, 1.0, 0.45)
	quad.material = m
	smoke.draw_pass_1 = quad
	smoke.emitting = false
	add_child(smoke)

	boost_flames = GPUParticles3D.new()
	boost_flames.amount = 60
	boost_flames.lifetime = 0.35
	boost_flames.local_coords = false
	var fm := ParticleProcessMaterial.new()
	fm.direction = Vector3(0, 0, 1)
	fm.spread = 18.0
	fm.initial_velocity_min = 8.0
	fm.initial_velocity_max = 16.0
	fm.gravity = Vector3.ZERO
	fm.scale_min = 0.5
	fm.scale_max = 1.1
	fm.color = Color(1.0, 0.6, 0.2)
	boost_flames.process_material = fm
	var fq := QuadMesh.new()
	fq.size = Vector2(0.8, 0.8)
	var fmat := StandardMaterial3D.new()
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.65, 0.25, 0.9)
	fq.material = fmat
	boost_flames.draw_pass_1 = fq
	boost_flames.position = Vector3(0, 0.45, 1.6)
	boost_flames.emitting = false
	add_child(boost_flames)


func reset(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation = Vector3(0, yaw, 0)
	speed = 0.0
	boosting = false
	boost = 1.0
	finished = false
	smoke.emitting = false
	boost_flames.emitting = false


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var running: bool = main.get("running")
	if not running:
		speed = lerpf(speed, 0.0, delta * 3.0)
		_update_engine_audio()
		return

	# --- input: keyboard + on-screen pedals/steer
	var steer := Input.get_axis("steer_left", "steer_right") + touch_vec.x
	var gas := Input.get_action_strength("accelerate") + maxf(touch_vec.y, 0.0) * -1.0
	var brk := maxf(Input.get_action_strength("brake"), float(main.get("touch_brake")))
	if absf(steer) < 0.01 and touch_vec.x != 0.0:
		steer = touch_vec.x
	if autopilot:
		var tr = main.track
		var pts: PackedVector3Array = tr.points
		var ahead := (track_idx + 6) % pts.size()
		var tgt: Vector3 = pts[ahead]
		var to := tgt - global_position
		to.y = 0.0
		var want := atan2(-to.x, -to.z)
		var d := wrapf(want - rotation.y, -PI, PI)
		steer = clampf(-d * 2.2, -1.0, 1.0)
		gas = 0.75 if absf(d) < 0.5 else 0.25
	steer = clampf(steer, -1.0, 1.0)
	gas = clampf(gas, 0.0, 1.0)
	steer_input = steer
	throttle = gas
	brake = brk

	# --- longitudinal
	var target := MAX_SPEED
	if gas > 0.05:
		speed = move_toward(speed, target, ACCEL * gas * delta)
	else:
		speed = move_toward(speed, 0.0, 7.0 * delta)
	if brk > 0.05:
		speed = move_toward(speed, -REVERSE_SPEED, BRAKE * delta)

	# --- boost
	boosting = (Input.is_action_pressed("boost") or bool(main.get("touch_boost"))) and boost > 0.02
	if boosting:
		boost = maxf(0.0, boost - delta * 0.42)
		speed = move_toward(speed, BOOST_SPEED, ACCEL * 2.2 * delta)
	else:
		boost = minf(1.0, boost + delta * 0.07)
	boost_flames.emitting = boosting
	if boosting:
		boost_flames.position = Vector3(0, 0.45, 1.6)

	# --- steering: turn rate falls off with speed so it stays controllable
	var speed_factor := clampf(absf(speed) / 8.0, 0.0, 1.0)
	var turn := steer * TURN_RATE * speed_factor * (1.0 - clampf(absf(speed) / BOOST_SPEED, 0.0, 1.0) * 0.35)
	rotation.y -= turn * delta * signf(speed if absf(speed) > 0.1 else 1.0)

	# --- move
	var fwd := -global_transform.basis.z
	var before := global_position
	global_position += fwd * speed * delta
	# keep the kart glued to the tarmac
	var surface: float = main.track_height(global_position)
	global_position.y = lerpf(global_position.y, surface, delta * 12.0)
	on_road = main.is_on_road(global_position)

	if not on_road:
		speed = move_toward(speed, 0.0, 26.0 * delta)
		smoke.emitting = absf(speed) > 6.0
	else:
		smoke.emitting = brake > 0.05 and absf(speed) > 12.0

	# --- body roll + wheel spin
	var roll := -steer * 0.09 * clampf(absf(speed) / MAX_SPEED, 0.0, 1.0)
	art.rotation.z = lerpf(art.rotation.z, roll, delta * 6.0)
	var spin := speed * delta * 1.4
	for w in wheels:
		w.rotate_x(spin)

	# --- track progress / laps (only meaningful when moving forward)
	track_idx = main.track.nearest_index(global_position)
	main.player_moved(self, track_idx, before.distance_to(global_position))
	_update_engine_audio()


func _update_engine_audio() -> void:
	if engine_player == null or engine_player.stream == null:
		return
	var t := clampf(absf(speed) / BOOST_SPEED, 0.0, 1.0)
	engine_player.pitch_scale = 0.65 + t * 1.05
	engine_player.volume_db = -20.0 + t * 8.0
	if not engine_player.playing:
		engine_player.play()
