extends Node3D
class_name ChaseCamera
## Third-person follow camera.
##
## Two layers:
##   1. **ChaseCamera** (this node) — yaw pivot, touch/keyboard orbit, shake and
##      FOV kick. It also exposes helpers the rest of the game calls:
##      `snap_to_target()`, `shake()`, `set_dash_mode()`, `camera`, `arm`.
##   2. **Camera rig** — either the built-in `SpringArm3D` rig (fallback, always
##      available) or a **Phantom Camera 3D** rig when the addon is installed
##      and `use_phantom_camera` is on. Phantom adds screen shake noise,
##      third-person collision and framed dead-zone follow for free, so it is
##      the default when present.
##
## The public API is identical either way, so gameplay code never branches.

signal yaw_changed(yaw: float)

const DEFAULT_DIST := 9.2
const DEFAULT_PITCH := -34.0
const MIN_PITCH := -70.0
const MAX_PITCH := -12.0
const SENS := 0.16
const FOV_BASE := 62.0
const FOV_DASH := 74.0
const TARGET_LIFT := 1.15

## When true and the addon exists, the Phantom Camera rig is used.
@export var use_phantom_camera := true

var yaw := 0.0
var pitch := DEFAULT_PITCH
var dist := DEFAULT_DIST
var camera: Camera3D
var arm: SpringArm3D
var pitch_node: Node3D
var target: Node3D
## True when the active rig is Phantom Camera; false for the built-in rig.
var using_phantom := false

var _want_fov := FOV_BASE
var _shake := 0.0
var _touch_index := -1
## Phantom Camera nodes (created at runtime, only when the addon exists).
var _host: Node = null
var _pcam: Node = null


func _ready() -> void:
	pitch_node = Node3D.new()
	pitch_node.name = "Pitch"
	add_child(pitch_node)
	# Defer one frame so the camera rig is built with the whole scene in the
	# tree (Phantom Camera needs a valid camera transform when its PCam goes
	# active; building earlier floods the log and can leave the camera at
	# the origin).
	_build_rig.call_deferred()


func _build_rig() -> void:
	if camera != null:
		return
	using_phantom = _try_build_phantom()
	if not using_phantom:
		_build_spring_rig()
	pitch_node.rotation_degrees.x = pitch
	if using_phantom and _pcam_anchor:
		_pcam_anchor.position = Vector3(0, 0, dist)
	elif arm:
		arm.spring_length = dist


# ------------------------------------------------------------------ rigs
## Builds the Phantom Camera rig. Returns false when the addon is not present,
## in which case the caller falls back to the SpringArm rig.
func _try_build_phantom() -> bool:
	# The rig is assembled by `_assemble()` once this node is inside the tree:
	# PhantomCameraHost reads camera_3d.global_transform the moment a PCam goes
	# active, and that throws (spamming errors every frame) for nodes that have
	# not entered the tree yet.
	if not is_inside_tree():
		return false
	if not use_phantom_camera:
		return false
	# NOTE: ClassDB.class_exists() is false for these — Phantom Camera's classes
	# are GDScript `class_name`s, not engine classes — so probe the scripts.
	const HOST_PATH := "res://addons/phantom_camera/scripts/phantom_camera_host/phantom_camera_host.gd"
	const PCAM_PATH := "res://addons/phantom_camera/scripts/phantom_camera/phantom_camera_3d.gd"
	if not ResourceLoader.exists(HOST_PATH) or not ResourceLoader.exists(PCAM_PATH):
		return false
	var host_script := load(HOST_PATH) as Script
	var pcam_script := load(PCAM_PATH) as Script
	if host_script == null or pcam_script == null:
		return false

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = FOV_BASE
	camera.near = 0.25
	camera.far = 600.0
	pitch_node.add_child(camera)
	camera.current = true

	# PhantomCameraHost must be a CHILD of the Camera3D it drives (it resolves
	# its camera from `get_parent()`), and everything must already be inside
	# the tree before a PCam goes active.
	var host: Node = host_script.new() as Node
	host.name = "PhantomCameraHost"
	camera.add_child(host)
	_host = host

	# The PCam itself *is* the camera anchor: it lives `dist` metres behind the
	# pivot in the yaw/pitch frame and looks back down -Z at the crab, so
	# FollowMode.NONE + its own transform reproduces the classic chase view
	# while the host still gives us smooth activation tweens.
	var pcam: Node = pcam_script.new() as Node
	pcam.name = "PhantomCamera"
	pitch_node.add_child(pcam)
	_pcam = pcam
	pcam.set("follow_mode", 0)   # FollowMode.NONE — our transform is the truth
	pcam.set("look_at_mode", 0)  # LookAtMode.NONE
	pcam.set("priority", 10)
	pcam.set("tween_duration", 0.25)
	if pcam is Node3D:
		(pcam as Node3D).position = Vector3(0, 0, dist)
		(pcam as Node3D).rotation = Vector3.ZERO

	camera.current = true
	return true


var _pcam_anchor: Node3D = null


## Built-in fallback: yaw → pitch → SpringArm3D → Camera3D.
func _build_spring_rig() -> void:
	arm = SpringArm3D.new()
	arm.name = "Arm"
	arm.spring_length = 0.1  # grows to `dist` once a target exists
	arm.margin = 0.35
	arm.collision_mask = 4  # layer 3 only: palms & tall blockers
	arm.shape = SphereShape3D.new()
	(arm.shape as SphereShape3D).radius = 0.55
	pitch_node.add_child(arm)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = FOV_BASE
	camera.near = 0.25
	camera.far = 600.0
	camera.current = true
	arm.add_child(camera)


# ------------------------------------------------------------------ api
func set_target(node: Node3D) -> void:
	target = node


func _follow_point() -> Vector3:
	if target and is_instance_valid(target):
		return target.global_position + Vector3(0, TARGET_LIFT, 0)
	return global_position


func _physics_process(delta: float) -> void:
	if camera == null:
		# rig still being built on the first frame
		return
	if target and is_instance_valid(target):
		var want := _follow_point()
		global_position = global_position.lerp(want, clampf(delta * 9.0, 0.0, 1.0))

	# keyboard / gamepad rotation
	var axis := _cam_axis()
	if absf(axis) > 0.01:
		yaw -= axis * delta * 110.0
		yaw_changed.emit(yaw)
	rotation.y = deg_to_rad(yaw)
	pitch_node.rotation_degrees.x = pitch

	if using_phantom:
		if _pcam is Node3D and is_instance_valid(_pcam):
			(_pcam as Node3D).position = Vector3(0, 0, dist)
	elif arm != null and is_instance_valid(arm):
		arm.spring_length = lerpf(arm.spring_length, dist, clampf(delta * 5.0, 0.0, 1.0))

	camera.fov = lerpf(camera.fov, _want_fov, clampf(delta * 6.0, 0.0, 1.0))

	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.2)
		var s := _shake * 0.35
		camera.h_offset = randf_range(-s, s)
		camera.v_offset = randf_range(-s, s)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	snap_to_target()


## Position the camera instantly (after a respawn or stage load).
func snap_to_target() -> void:
	if target and is_instance_valid(target):
		global_position = _follow_point()


func set_dash_mode(on: bool) -> void:
	_want_fov = FOV_DASH if on else FOV_BASE


func shake(amount := 0.5) -> void:
	_shake = maxf(_shake, amount)


## Rotate toward a world point (used by "aim at goal" transitions).
func look_towards(point: Vector3) -> void:
	var d := point - global_position
	yaw = rad_to_deg(atan2(-d.x, -d.z))


## Distance from the camera to the crab — HUD uses it for the guide arrow.
func distance_to_point(point: Vector3) -> float:
	return camera.global_position.distance_to(point)


## Keyboard/gamepad orbit, tolerant of projects where the actions are absent.
func _cam_axis() -> float:
	var a := 0.0
	if InputMap.has_action("cam_left") and InputMap.has_action("cam_right"):
		a = Input.get_axis("cam_left", "cam_right")
	if absf(a) < 0.01:
		a = Input.get_axis("ui_left", "ui_right") if InputMap.has_action("ui_left") else 0.0
	return a


# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	# Right half of the screen orbits; the left half belongs to the joystick.
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var right_half := t.position.x > get_viewport().get_visible_rect().size.x * 0.5
		if t.pressed and right_half and _touch_index == -1:
			_touch_index = t.index
			get_viewport().set_input_as_handled()
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			yaw -= d.relative.x * SENS
			var inv := -1.0 if GameSettings.invert_camera else 1.0
			pitch = clampf(pitch - d.relative.y * SENS * inv, MIN_PITCH, MAX_PITCH)
			yaw_changed.emit(yaw)
			get_viewport().set_input_as_handled()
