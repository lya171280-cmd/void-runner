class_name Pickup
extends Area2D
## Falling power-up / gem. kind: shield | rapid | triple | life | bomb | gem

var kind: String = "shield"
var texture_name: String = "pu_shield.png"
var value: int = 50
var color: Color = Color("5ff3ff")
var speed: float = 110.0
var magnet: bool = false
var _t: float = 0.0
var _base_scale: Vector2 = Vector2.ONE
var sprite: Sprite2D


func _ready() -> void:
	monitoring = true
	monitorable = true
	collision_layer = 16
	collision_mask = 1
	z_index = 15
	_t = randf() * 4.0
	sprite = Sprite2D.new()
	if texture_name != "":
		sprite.texture = Assets.t(texture_name)
		var sz := sprite.texture.get_size()
		var target := 36.0
		var f := target / maxf(1.0, maxf(sz.x, sz.y))
		sprite.scale = Vector2(f, f)
	_base_scale = sprite.scale
	add_child(sprite)
	var halo := Sprite2D.new()
	halo.texture = Assets.glow(color, 0.9)
	halo.scale = Vector2.ONE * 0.5
	halo.z_index = -1
	add_child(halo)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 26.0 if kind != "gem" else 20.0
	shape.shape = circle
	add_child(shape)
	add_to_group("pickups")
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_t += delta
	if magnet:
		var p := get_tree().get_first_node_in_group("player") as Node2D
		if p and is_instance_valid(p):
			var to := p.global_position - global_position
			if to.length() < 170.0:
				position += to.normalized() * 420.0 * delta
	if kind != "gem":
		position.y += speed * 0.35 * delta
	if sprite:
		sprite.rotation = sin(_t * 2.2) * 0.3
		var pulse := 1.0 + sin(_t * 5.0) * 0.07
		sprite.scale = _base_scale * pulse
		sprite.modulate = Color.WHITE.lerp(color.lightened(0.45), 0.25 + 0.2 * sin(_t * 7.0))
	if position.y > get_viewport_rect().size.y + 70:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if not body.has_method("give_powerup"):
		return
	if kind == "gem":
		GameState.add_score(value)
		Sfx.play("pickup", -14.0, 1.45, 0.12)
		Fx.float_text(get_parent(), global_position, "+%d" % value, color, 15, 28.0, 0.55)
	else:
		body.give_powerup(kind)
		Sfx.play("pickup", -3.0)
		Fx.ring(get_parent(), global_position, color, 90.0, 4.0, 0.4)
		var key := kind if kind != "bomb" else "bomb"
		Fx.float_text(get_parent(), global_position - Vector2(0, 26), GameState.tr2(key), color, 18, 42.0, 0.9)
		GameState.picked_powerups += 1
	queue_free()


static func make(kind_: String) -> Pickup:
	var p := Pickup.new()
	p.kind = kind_
	match kind_:
		"gem":
			p.texture_name = "simple_star_small.png"
			p.color = Assets.palette["yellow"]
			p.value = 25
			p.magnet = true
			p.speed = 0.0
		"shield":
			p.texture_name = "pu_shield.png"
			p.color = Assets.palette["cyan"]
		"rapid":
			p.texture_name = "pu_rapid.png"
			p.color = Assets.palette["green"]
		"triple":
			p.texture_name = "pu_triple.png"
			p.color = Assets.palette["yellow"]
		"life":
			p.texture_name = "pu_life.png"
			p.color = Assets.palette["pink"]
		"bomb":
			p.texture_name = "badge_bolt.png"
			p.color = Assets.palette["orange"]
		_:
			p.texture_name = "pu_blue.png"
	return p
