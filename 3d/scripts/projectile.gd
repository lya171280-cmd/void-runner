extends Area3D
## projectile.gd — laser bolt that flies straight and reports what it hits.

var velocity := Vector3.ZERO
var friendly := true
var damage := 1
var life := 3.2
var main: Node


func setup(main_ref: Node, pos: Vector3, vel: Vector3, is_friendly: bool, dmg: int = 1) -> void:
	main = main_ref
	position = pos
	velocity = vel
	friendly = is_friendly
	damage = dmg


func _ready() -> void:
	collision_layer = 8
	collision_mask = 2 if not friendly else 4
	monitoring = true
	monitorable = false
	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.45 if friendly else 0.55
	shape.shape = sph
	add_child(shape)
	area_entered.connect(_on_hit)
	body_entered.connect(_on_body)


func _physics_process(delta: float) -> void:
	position += velocity * delta
	life -= delta
	if life <= 0.0 or absf(position.x) > 40.0 or absf(position.z) > 40.0 or position.y < -4.0 or position.y > 30.0:
		queue_free()


func _on_hit(area: Area3D) -> void:
	pass


func _on_body(body: Node3D) -> void:
	if friendly:
		var ctrl = body.get_meta("enemy_ctl", null)
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.call("damage", damage, global_position)
			queue_free()
	else:
		if body == main.get("player"):
			main.call("player_hit", damage)
		queue_free()
