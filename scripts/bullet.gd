class_name Bullet
extends Area2D
## A single projectile. Friendly bullets hurt enemies, hostile bullets hurt the player.

var velocity: Vector2 = Vector2.ZERO
var damage: int = 1
var friendly: bool = true
var texture_name: String = "laser_player.png"
var glow_color: Color = Color("5ff3ff")
var scale_sprite: float = 0.6
var life: float = 4.0
var homing: float = 0.0
var pierce: int = 0
var wobble: float = 0.0

var _t: float = 0.0
var _base_speed: float = 1.0
var sprite: Sprite2D
var _hit: Array = []


func _ready() -> void:
	monitoring = true
	monitorable = true
	collision_layer = 4 if friendly else 8
	collision_mask = 2 if friendly else 1
	sprite = Sprite2D.new()
	sprite.texture = Assets.t(texture_name)
	var tex_size := sprite.texture.get_size()
	var target_len := 44.0 if friendly else 30.0
	var f := target_len / maxf(1.0, tex_size.y)
	sprite.scale = Vector2(f, f) * scale_sprite
	if texture_name.begins_with("shot_"):
		sprite.modulate = Color(glow_color.r * 1.5, glow_color.g * 1.5, glow_color.b * 1.5, 1.0)
	elif not friendly:
		sprite.rotation = PI  # enemy art points up -> flip to point down
	add_child(sprite)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 7.0 if friendly else 8.0
	shape.shape = circle
	add_child(shape)
	z_index = 20 if friendly else 19
	if friendly:
		add_to_group("player_shots")
	else:
		add_to_group("enemy_shots")
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_t += delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if homing > 0.0:
		var target := get_tree().get_first_node_in_group("player") as Node2D
		if target and is_instance_valid(target):
			var desired := (target.global_position - global_position).normalized() * _base_speed
			velocity = velocity.lerp(desired, clampf(homing * delta, 0.0, 1.0))
	if wobble > 0.0:
		velocity.x += sin(_t * 18.0) * wobble
	position += velocity * delta
	var r := get_viewport_rect().size
	if global_position.y < -70 or global_position.y > r.y + 70 or global_position.x < -110 or global_position.x > r.x + 110:
		queue_free()
		return
	if not friendly:
		rotation = velocity.angle() + PI / 2.0


func _on_area_entered(area: Area2D) -> void:
	if not friendly:
		return
	if area.has_method("take_damage") and not _hit.has(area):
		_hit.append(area)
		area.take_damage(damage, global_position)
		Fx.burst(get_parent(), global_position, glow_color, 4, 140.0, 8.0, 0.25)
		if pierce > 0:
			pierce -= 1
		else:
			queue_free()


func _on_body_entered(body: Node2D) -> void:
	if friendly:
		return
	if body.has_method("take_hit"):
		body.take_hit()
		queue_free()


static func make(texture_name_: String, pos: Vector2, vel: Vector2, is_friendly: bool,
		dmg: int = 1, color: Color = Color("5ff3ff")) -> Bullet:
	var b := Bullet.new()
	b.texture_name = texture_name_
	b.position = pos
	b.velocity = vel
	b.friendly = is_friendly
	b.damage = dmg
	b.glow_color = color
	b._base_speed = vel.length()
	return b
