extends Node
## Camera rig powered by the **Phantom Camera** addon.
##
## Every preset is an offset node placed relative to the car; the rig places the
## node and a look-at node each frame, and the addon handles the smooth damping,
## the lookahead, the FOV blending and the tween between presets:
##
##   MENU   slow cinematic orbit around the avenue (title screen)
##   CHASE  default third-person follow, distance grows with speed
##   DRIFT  wider + lower + swung to the outside of the slide
##   BOOST  long lens pulled far back for a sense of speed

const MENU := 0
const CHASE := 1
const DRIFT := 2
const BOOST := 3

var pcs: Array[PhantomCamera3D] = []
var offsets: Array[Node3D] = []
var aims: Array[Node3D] = []
var camera: Camera3D
var host: PhantomCameraHost
var mode := MENU
var main: Node3D
var player: Node3D
var menu_angle := 0.0
var speed_ratio := 0.0
var shake := 0.0
var shake_phase := 0.0
var manual := -1          # -1 = automatic preset switching, else a locked preset


func setup(p_main: Node3D, p_player: Node3D) -> void:
	main = p_main
	player = p_player
	name = "CameraRig"

	# the addon drives a plain Camera3D through a PhantomCameraHost child
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	add_child(camera)
	host = PhantomCameraHost.new()
	host.name = "PhantomCameraHost"
	camera.add_child(host)

	for i in 4:
		var pc := PhantomCamera3D.new()
		pc.name = "PCam%d" % i
		add_child(pc)
		var off := Node3D.new()
		off.name = "Offset%d" % i
		add_child(off)
		var aim := Node3D.new()
		aim.name = "Aim%d" % i
		add_child(aim)
		# follow_mode must be set before the target, otherwise the addon clears
		# the target again (set_follow_target early-returns on NONE)
		pc.follow_mode = PhantomCamera3D.FollowMode.SIMPLE
		pc.look_at_mode = PhantomCamera3D.LookAtMode.SIMPLE
		pc.follow_target = off
		pc.look_at_target = aim
		pc.follow_damping = true
		pc.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		pc.near = 0.4
		pc.far = 900.0
		pc.priority = 0
		pcs.append(pc)
		offsets.append(off)
		aims.append(aim)

	# MENU — orbit, cinematic easing
	var menu := pcs[MENU]
	menu.follow_damping_value = Vector3(0.35, 0.35, 0.35)
	menu.fov = 62.0
	menu.tween_resource.duration = 1.3
	menu.tween_resource.transition = PhantomCameraTween.TransitionType.CUBIC
	menu.tween_resource.ease = PhantomCameraTween.EaseType.EASE_IN_OUT

	# CHASE — the workhorse
	var chase := pcs[CHASE]
	chase.follow_damping_value = Vector3(0.17, 0.2, 0.17)
	chase.follow_lookahead = true
	chase.follow_lookahead_time = Vector3(0.0, 0.0, 0.22)
	chase.fov = 68.0
	chase.tween_resource.duration = 0.7
	chase.tween_resource.transition = PhantomCameraTween.TransitionType.CUBIC
	chase.tween_resource.ease = PhantomCameraTween.EaseType.EASE_IN_OUT

	# DRIFT — snappier so the slide reads
	var drift := pcs[DRIFT]
	drift.follow_damping_value = Vector3(0.11, 0.14, 0.11)
	drift.follow_lookahead = true
	drift.follow_lookahead_time = Vector3(0.0, 0.0, 0.3)
	drift.fov = 63.0
	drift.tween_resource.duration = 0.5
	drift.tween_resource.transition = PhantomCameraTween.TransitionType.QUAD
	drift.tween_resource.ease = PhantomCameraTween.EaseType.EASE_OUT

	# BOOST — long lens, extra shake
	var boost := pcs[BOOST]
	boost.follow_damping_value = Vector3(0.26, 0.3, 0.26)
	boost.follow_lookahead = true
	boost.follow_lookahead_time = Vector3(0.0, 0.0, 0.38)
	boost.fov = 75.0
	boost.tween_resource.duration = 0.45
	boost.tween_resource.transition = PhantomCameraTween.TransitionType.QUINT
	boost.tween_resource.ease = PhantomCameraTween.EaseType.EASE_OUT

	to_menu()


# ---------------------------------------------------------------- control
func to_menu() -> void:
	mode = MENU
	for i in pcs.size():
		pcs[i].priority = 0
	pcs[MENU].priority = 60


func to_play() -> void:
	mode = CHASE
	manual = -1
	for i in pcs.size():
		pcs[i].priority = 0
	pcs[CHASE].priority = 60


## Q / camera button: lock a preset so the player can pick their angle.
func cycle_preset() -> void:
	if mode == MENU:
		return
	manual += 1
	if manual > 1:
		manual = -1
	if manual >= 0:
		var pick := CHASE if manual == 0 else DRIFT
		mode = pick
		_activate(pick)


func _activate(which: int) -> void:
	for i in pcs.size():
		pcs[i].priority = 0
	pcs[which].priority = 60


func current_camera() -> Camera3D:
	return camera


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var yaw: float = player.get("yaw")
	var vel: Vector2 = player.get("vel")
	var spd := vel.length()
	var t := clampf(spd / 26.0, 0.0, 1.0)
	speed_ratio = t
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var ppos: Vector3 = player.global_position
	var pivot := ppos + Vector3(0, 2.1, 0)

	# ---- MENU: slow orbit around the avenue, looking at the crossing
	menu_angle += delta * 0.16
	var r := 19.0
	var c := Vector3(0, 0, 40)
	offsets[MENU].global_position = c + Vector3(sin(menu_angle) * r, 8.5 + sin(menu_angle * 0.6) * 1.6, cos(menu_angle) * r)
	aims[MENU].global_position = c + Vector3(0, 4.0, 0)

	if mode == MENU:
		return

	# ---- CHASE: camera behind/above, aimed just over the roof so the car sits
	# low-centre in frame and the road ahead fills the view
	offsets[CHASE].global_position = ppos + back * (10.5 + t * 3.6) + Vector3(0, 4.7 + t * 0.9, 0)
	aims[CHASE].global_position = ppos + Vector3(0, 1.7 + t * 0.3, 0) - back * (1.5 + t * 3.0)

	# ---- DRIFT: swing to the outside of the slide, drop lower
	var right := Vector2(cos(yaw), -sin(yaw))
	var slide := vel.dot(right)
	var side := Vector3(right.x, 0, right.y) * clampf(slide * 0.55, -4.5, 4.5)
	offsets[DRIFT].global_position = ppos + back * 13.0 + Vector3(0, 4.4, 0) + side
	aims[DRIFT].global_position = ppos + Vector3(0, 1.5, 0) - back * 4.0 + side * 0.3

	# ---- BOOST: far back, low, stretched
	offsets[BOOST].global_position = ppos + back * (17.0 + t * 4.0) + Vector3(0, 4.6, 0)
	aims[BOOST].global_position = ppos + Vector3(0, 1.6, 0) - back * (7.0 + t * 4.0)

	# ---- preset selection
	var want := CHASE
	if manual >= 0:
		want = CHASE if manual == 0 else DRIFT
	elif bool(player.get("boosting")):
		want = BOOST
	elif bool(player.get("drifting")):
		want = DRIFT
	if want != mode:
		mode = want
		_activate(want)

	# ---- speed shake on the active camera
	var cam := current_camera()
	if cam:
		var target_shake := t * (0.12 if want == BOOST else (0.05 if want == DRIFT else 0.018))
		shake = lerpf(shake, target_shake, clampf(delta * 5.0, 0.0, 1.0))
		shake_phase += delta * 24.0
		cam.h_offset = sin(shake_phase * 1.7) * shake
		cam.v_offset = cos(shake_phase * 2.3) * shake * 0.7
		cam.rotation.z = sin(shake_phase * 0.9) * shake * 0.35
		cam.fov = lerpf(cam.fov, (75.0 if want == BOOST else (63.0 if want == DRIFT else 68.0)) + t * 2.0, clampf(delta * 3.0, 0.0, 1.0))
