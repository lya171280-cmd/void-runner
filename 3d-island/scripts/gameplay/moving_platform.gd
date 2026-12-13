extends AnimatableBody3D
class_name MovingPlatform
## Floating platform that shuttles between two points. AnimatableBody3D moves
## the crab correctly because its motion is kinematic (sync_to_physics).

signal arrived(which: int)

var point_a := Vector3.ZERO
var point_b := Vector3.ZERO
var duration := 4.0
var _t := 0.0
var _dir := 1.0
var _pause := 0.0


func setup(a: Vector3, b: Vector3, dur := 4.0, w := 3.2) -> void:
	point_a = a
	point_b = b
	duration = maxf(0.6, dur)
	global_position = a
	_build(w)


func _build(w: float) -> void:
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, 0.5, w)
	shape.shape = box
	add_child(shape)

	var top := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, 0.5, w)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.96, 0.86, 0.62)
	m.roughness = 0.9
	bm.material = m
	top.mesh = bm
	top.position.y = -0.25
	add_child(top)

	# rope / vine hanging under it, sells the "floating" look
	var rope := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.08
	cm.bottom_radius = 0.02
	cm.height = 6.0
	cm.radial_segments = 6
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.55, 0.42, 0.28)
	cm.material = rm
	rope.mesh = cm
	rope.position.y = -3.4
	add_child(rope)


func _physics_process(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		return
	_t += delta * _dir / duration
	if _t >= 1.0:
		_t = 1.0
		_dir = -1.0
		_pause = 0.4
		arrived.emit(1)
	elif _t <= 0.0:
		_t = 0.0
		_dir = 1.0
		_pause = 0.4
		arrived.emit(0)
	var e := _t * _t * (3.0 - 2.0 * _t)  # smoothstep for a soft turn-around
	global_position = point_a.lerp(point_b, e)


## Remaining time until this platform's next turn (for UI hints / tests).
func phase() -> float:
	return _t
