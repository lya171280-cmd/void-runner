extends Area3D
class_name RollingCoconut
## Rolling hazard: patrols between two points, knocks the crab back on contact.
## Broadcasts `hit_player(pos)` so the game can subtract time and shake the cam.

signal hit_player(pos: Vector3)

@export var speed := 4.2
@export var damage_time := 2.0
@export var knockback := 7.0

var point_a := Vector3.ZERO
var point_b := Vector3.ZERO
var _t := 0.0
var _dir := 1.0
var _cd := 0.0
var _art: Node3D


func setup(a: Vector3, b: Vector3, spd := 4.2) -> void:
	point_a = a
	point_b = b
	speed = spd


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.0
	shape.shape = sph
	add_child(shape)

	_art = Node3D.new()
	add_child(_art)
	var nut := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.62
	sm.height = 1.24
	sm.radial_segments = 14
	sm.rings = 8
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.33, 0.21, 0.12)
	m.roughness = 0.9
	sm.material = m
	nut.mesh = sm
	nut.position.y = 0.62
	_art.add_child(nut)
	# three dark "eyes" on top — the classic coconut cue, and they let the
	# player see which way the nut is spinning
	for i in 3:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.13
		em.height = 0.10
		var emat := StandardMaterial3D.new()
		emat.albedo_color = Color(0.12, 0.08, 0.05)
		em.material = emat
		eye.mesh = em
		var ea := TAU * float(i) / 3.0
		eye.position = Vector3(cos(ea) * 0.30, 1.14, sin(ea) * 0.30)
		_art.add_child(eye)

	# two contrasting husk stripes so the roll direction is readable
	for i in 2:
		var band := MeshInstance3D.new()
		var bm := TorusMesh.new()
		bm.inner_radius = 0.60
		bm.outer_radius = 0.66
		bm.rings = 18
		bm.ring_segments = 6
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.52, 0.36, 0.20)
		bmat.roughness = 0.95
		bm.material = bmat
		band.mesh = bm
		band.position.y = 0.62
		band.rotation.x = PI * 0.5
		band.rotation.z = float(i) * PI * 0.5
		_art.add_child(band)


func _physics_process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	var span := point_b - point_a
	var length := span.length()
	if length < 0.1:
		return
	_t += delta * speed * _dir / length
	if _t > 1.0:
		_t = 1.0
		_dir = -1.0
	elif _t < 0.0:
		_t = 0.0
		_dir = 1.0
	var pos := point_a.lerp(point_b, _t)
	pos.y = maxf(pos.y, 0.0)
	global_position = pos
	if _art:
		_art.rotation.x -= delta * speed / 0.62
		# bob slightly so it feels like it is rolling over sand
		_art.position.y = absf(sin(_t * PI * 8.0)) * 0.06

	for body in get_overlapping_bodies():
		if _cd > 0.0:
			break
		if body is CharacterBody3D:
			var p := body as CharacterBody3D
			var away := (p.global_position - global_position)
			away.y = 0
			if away.length() < 0.01:
				away = Vector3.FORWARD
			p.velocity = away.normalized() * knockback + Vector3(0, 5.5, 0)
			_cd = 0.6
			hit_player.emit(global_position)
