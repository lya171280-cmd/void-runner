extends Node3D
class_name ChaseCamera
## Third-person follow camera with a SpringArm3D so it never clips through
## palms or the sea floor.
##
## Hierarchy (built in code):
##   ChaseCamera (this, yaw)
##     └ Pitch (pitch)
##         └ SpringArm3D (length, collision mask = layer 3)
##             └ Camera3D
##
## Swipe on the right half of the screen rotates yaw/pitch; the crab is always
## at the arm's origin so the camera can never lose it.

signal yaw_changed(yaw: float)

const DEFAULT_DIST := 9.2
const DEFAULT_PITCH := -34.0
const MIN_PITCH := -70.0
const MAX_PITCH := -12.0
const SENS := 0.16
const FOV_BASE := 62.0
const FOV_DASH := 74.0

var yaw := 0.0
var pitch := DEFAULT_PITCH
var dist := DEFAULT_DIST
var camera: Camera3D
var arm: SpringArm3D
var pitch_node: Node3D
var target: Node3D

var _want_fov := FOV_BASE
var _shake := 0.0
var _touch_index := -1
var _shaking: Array[Vector2] = []


func _ready() -> void:
	pitch_node = Node3D.new()
	pitch_node.name = "Pitch"
	add_child(pitch_node)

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

	pitch_node.rotation_degrees.x = pitch


func set_target(node: Node3D) -> void:
	target = node


func _physics_process(delta: float) -> void:
	if target and is_instance_valid(target):
		var want := target.global_position + Vector3(0, 1.15, 0)
		global_position = global_position.lerp(want, clampf(delta * 9.0, 0.0, 1.0))
	# keyboard / gamepad rotation
	var axis := Input.get_axis("cam_left", "cam_right")
	if absf(axis) > 0.01:
		yaw -= axis * delta * 110.0
		yaw_changed.emit(yaw)
	rotation.y = deg_to_rad(yaw)
	pitch_node.rotation_degrees.x = pitch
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
		global_position = target.global_position + Vector3(0, 1.15, 0)


func set_dash_mode(on: bool) -> void:
	_want_fov = FOV_DASH if on else FOV_BASE


func shake(amount := 0.5) -> void:
	_shake = maxf(_shake, amount)


## Rotate toward a world point (used by "aim at goal" transitions).
func look_towards(point: Vector3) -> void:
	var d := point - global_position
	yaw = rad_to_deg(atan2(-d.x, -d.z))


# ------------------------------------------------------------------ swipe
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		# right half of the screen only, so it never fights the joystick
		if t.pressed and _touch_index == -1 and t.position.x > vp.x * 0.5:
			if t.position.y < vp.y * 0.22:
				return  # leave the HUD strip alone
			_touch_index = t.index
			_shaking.clear()
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			yaw -= d.relative.x * SENS
			var inv := 1.0 if not GameSettings.invert_camera else -1.0
			pitch = clampf(pitch - d.relative.y * SENS * inv, MIN_PITCH, MAX_PITCH)
			yaw_changed.emit(yaw)
