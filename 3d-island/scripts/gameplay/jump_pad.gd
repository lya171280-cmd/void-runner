class_name JumpPad
extends Area3D
## Launch pad: while the crab stands on it, it is thrown upward and forward.
## Cheaper and more reliable than a physics spring because it is triggered by
## the player itself (no rigid body involved).

signal launched(power: float)

@export var power := 13.5
@export var forward := 5.0
@export var cooldown := 1.4

var _cd := 0.0
var _ring: MeshInstance3D
var _chevrons: Array[MeshInstance3D] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.5
	cyl.height = 1.6
	shape.shape = cyl
	shape.position.y = 0.8
	add_child(shape)
	_build_visual()


func _build_visual() -> void:
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.35
	cm.bottom_radius = 1.55
	cm.height = 0.35
	cm.radial_segments = 16
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.30, 0.82, 0.62)
	m.emission_enabled = true
	m.emission = Color(0.35, 1.0, 0.75)
	m.emission_energy_multiplier = 1.1
	m.roughness = 0.3
	cm.material = m
	base.mesh = cm
	base.position.y = 0.16
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base)

	# upward chevrons so the pad reads as "this throws you up"
	for i in 3:
		var cone := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.34
		c.height = 0.34
		c.radial_segments = 10
		var m2 := StandardMaterial3D.new()
		m2.albedo_color = Color(0.92, 1.0, 0.96, 0.9)
		m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m2.emission_enabled = true
		m2.emission = Color(0.45, 1.0, 0.8)
		m2.emission_energy_multiplier = 1.2
		c.material = m2
		cone.mesh = c
		cone.position.y = 0.34 + float(i) * 0.42
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cone)
		_chevrons.append(cone)

	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 1.05
	tm.rings = 20
	tm.ring_segments = 5
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.85, 1.0, 0.95, 0.85)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.emission_enabled = true
	rmat.emission = Color(0.6, 1.0, 0.9)
	rmat.emission_energy_multiplier = 1.6
	tm.material = rmat
	_ring.mesh = tm
	_ring.rotation.x = PI * 0.5
	_ring.position.y = 0.5
	add_child(_ring)


func _process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	if _ring:
		var t := Time.get_ticks_msec() / 420.0
		_ring.position.y = 0.5 + sin(t) * 0.12
		var s := 1.0 + (0.12 if _cd > 0.0 else 0.0) * sin(t * 3.0)
		_ring.scale = Vector3(s, s, 1.0)
	for i in _chevrons.size():
		var off := fmod(Time.get_ticks_msec() / 620.0 + float(i) / float(_chevrons.size()), 1.0)
		var ch := _chevrons[i]
		ch.position.y = 0.30 + off * 1.15
		ch.scale = Vector3.ONE * (0.6 + 0.6 * (1.0 - off))
		ch.rotate_y(delta * 2.0)


func try_launch(body: Node3D) -> bool:
	if _cd > 0.0:
		return false
	if not (body is CharacterBody3D):
		return false
	var cb := body as CharacterBody3D
	# only fire when the crab is resting on the pad, never mid-flight
	if not cb.is_on_floor() or cb.global_position.y < global_position.y - 0.2:
		return false
	_cd = cooldown
	var p := body as CharacterBody3D
	var push := Vector3(p.velocity.x, 0, p.velocity.z).normalized() * forward
	if push.length() < 1.0:
		push = Vector3(0, 0, 0)
	p.velocity = Vector3(push.x, power, push.z)
	launched.emit(power)
	return true
