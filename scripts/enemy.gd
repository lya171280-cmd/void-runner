class_name Enemy
extends Area2D
## Enemy ship with movement patterns, shooting, damage flashes and death FX.
## "kind" decides stats; art is assigned by the spawner.

var kind: String = "scout"
var hp: int = 2
var max_hp: int = 2
var score_value: int = 100
var speed: float = 140.0
var texture_name: String = "enemy_scout.png"
var ship_color: Color = Color("ff5a5a")
var pattern: String = "dive"
var shoot_interval: float = 1.6
var bullet_speed: float = 300.0
var bullet_texture: String = "shot_enemy.png"
var bullet_damage: int = 1
var is_boss: bool = false
var contact_damage: int = 1
var gem_count: int = 0
var wave_scale: float = 1.0

var _t: float = 0.0
var _shoot_t: float = 0.0
var _seed: float = 0.0
var _flash: float = 0.0
var _base_x: float = 0.0
var _dead: bool = false
var _hp_bar: Node2D
var sprite: Sprite2D
var attachments: Array[Sprite2D] = []
var rotors: Array[Sprite2D] = []
var fire_points: Array[Node2D] = []
var _entered: bool = false


func _ready() -> void:
	_seed = randf() * TAU
	_t = 0.0
	monitoring = true
	monitorable = true
	collision_layer = 2
	collision_mask = 0
	z_index = 10
	_base_x = position.x
	sprite = Sprite2D.new()
	sprite.texture = Assets.t(texture_name)
	var target_h := 54.0
	var max_w := 104.0
	if is_boss:
		target_h = 150.0
		max_w = 300.0
	elif kind == "heavy":
		target_h = 44.0
	elif kind == "bomber":
		target_h = 60.0
		max_w = 110.0
	elif kind == "darter":
		target_h = 46.0
	elif kind == "meteor":
		target_h = 58.0
	var tsz := sprite.texture.get_size()
	var f: float = minf(target_h / maxf(1.0, tsz.y), max_w / maxf(1.0, tsz.x))
	sprite.scale = Vector2(f, f)
	add_child(sprite)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	var w: float = sprite.texture.get_width() * f
	var h: float = sprite.texture.get_height() * f
	circle.radius = maxf(16.0, minf(w, h) * 0.36)
	shape.shape = circle
	add_child(shape)
	var m1 := Node2D.new()
	m1.position = Vector2(0, h * 0.44)
	add_child(m1)
	fire_points.append(m1)
	var m2 := Node2D.new()
	m2.position = Vector2(-w * 0.28, target_h * 0.3)
	add_child(m2)
	fire_points.append(m2)
	var m3 := Node2D.new()
	m3.position = Vector2(w * 0.28, target_h * 0.3)
	add_child(m3)
	fire_points.append(m3)
	add_to_group("enemies")
	add_to_group("enemy")
	_shoot_t = randf_range(0.6, shoot_interval)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	if is_boss:
		_build_boss_parts(target_h, f)
	sprite.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(sprite, "modulate:a", 1.0, 0.22)
	if hp >= 6 or is_boss:
		_build_hp_bar(h, w)


func _build_boss_parts(h: float, f: float) -> void:
	# decorate the boss with Kenney modular space parts so it reads as a capital ship
	var glow := Sprite2D.new()
	glow.texture = Assets.glow(ship_color, 1.4)
	glow.scale = Vector2.ONE * (h * 1.5 / 128.0)
	glow.z_index = -2
	add_child(glow)
	var ring := Sprite2D.new()
	ring.texture = Assets.t("shield_ring.png")
	ring.scale = Vector2.ONE * (h * 1.25 / 128.0)
	ring.modulate = Color(ship_color.r, ship_color.g, ship_color.b, 0.45)
	add_child(ring)
	rotors.append(ring)
	var pods := ["badge_bolt.png", "pu_blue.png", "pu_red.png", "engine_big.png", "parts"]
	var offsets := [Vector2(-h * 0.62, 0), Vector2(h * 0.62, 0), Vector2(-h * 0.36, h * 0.12), Vector2(h * 0.36, h * 0.12)]
	for i in 4:
		var pod := Sprite2D.new()
		pod.texture = Assets.t(["pu_blue.png", "pu_red.png", "engine_big.png", "engine_big.png"][i])
		var target := h * 0.34
		var pf := target / maxf(1.0, maxf(pod.texture.get_size().x, pod.texture.get_size().y))
		pod.scale = Vector2(pf, pf)
		pod.position = offsets[i]
		pod.modulate = Color(1, 1, 1, 0.9)
		add_child(pod)
		attachments.append(pod)
		if i < 2:
			var fp := Node2D.new()
			fp.position = offsets[i] + Vector2(0, h * 0.18)
			add_child(fp)
			fire_points.append(fp)


func _build_hp_bar(h: float, w: float) -> void:
	_hp_bar = Node2D.new()
	var bar_w := minf(w * 0.92, 96.0)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.5)
	bg.size = Vector2(bar_w, 4)
	bg.position = Vector2(-bar_w * 0.5, h * 0.5 + 2)
	_hp_bar.add_child(bg)
	var fill := ColorRect.new()
	fill.name = "Fill"
	fill.color = ship_color
	fill.size = Vector2(bar_w, 4)
	fill.position = bg.position
	_hp_bar.add_child(fill)
	add_child(_hp_bar)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	var vp := get_viewport_rect().size
	var r := Vector2(vp)
	match pattern:
		"dive":
			position.y += speed * delta
			position.x = _base_x + sin(_t * 2.2 + _seed) * 46.0
		"sine":
			position.y += speed * 0.55 * delta
			position.x += cos(_t * 1.8 + _seed) * speed * 1.25 * delta
			if position.x < 40 or position.x > r.x - 40:
				position.x = clampf(position.x, 40, r.x - 40)
				position.y += 40.0
		"strafe":
			# enters, then patrols horizontally and dives occasionally
			if not _entered:
				position.y += speed * delta
				if position.y > 90 + fmod(_seed, 90.0):
					_entered = true
			else:
				position.x += sin(_t * 1.1 + _seed) * speed * delta
				position.y += sin(_t * 0.7 + _seed) * 26.0 * delta
		"hover":
			var target_y := 120.0 + sin(_t * 0.9 + _seed) * 34.0
			position.y = lerpf(position.y, target_y, delta * 1.6)
			position.x = _base_x + sin(_t * 1.4 + _seed) * 130.0
		"boss":
			if position.y < 150.0:
				position.y += speed * delta
			else:
				position.x = r.x * 0.5 + sin(_t * 0.55) * (r.x * 0.34)
				position.y = 150.0 + sin(_t * 1.1) * 16.0
		"zigzag":
			position.y += speed * delta
			position.x += cos(_t * 5.0) * speed * 0.9 * delta
		"drift":
			position.y += speed * delta
	rotation = sin(_t * 2.0 + _seed) * 0.12
	for rot in rotors:
		rot.rotation += delta * 0.8
	for a in attachments:
		a.position.y += sin(_t * 2.0 + _seed) * 0.06
	# sprite faces down for enemies that were authored upwards
	# shooting
	_shoot_t -= delta
	if _shoot_t <= 0.0 and position.y > 10 and position.y < r.y - 30:
		_shoot()
		_shoot_t = shoot_interval * randf_range(0.8, 1.25)
	if _flash > 0.0:
		_flash -= delta
		sprite.modulate = Color(2.2, 2.2, 2.2, 1.0)
	else:
		sprite.modulate = Color.WHITE
	if position.y > r.y + 90:
		queue_free()
	if position.x < -160 or position.x > r.x + 160:
		queue_free()


func _shoot() -> void:
	var target := get_tree().get_first_node_in_group("player") as Node2D
	if target == null or not is_instance_valid(target):
		return
	var origin: Vector2 = fire_points[0].global_position
	var aim: Vector2 = (target.global_position - origin).normalized()
	var count := 1
	if is_boss:
		count = 3
	elif kind == "heavy":
		count = 2
	for i in count:
		var spread := 0.0
		if count > 1:
			spread = lerpf(-0.26, 0.26, float(i) / float(count - 1))
		var dir := aim.rotated(spread)
		var bolt_color: Color = Assets.palette["red"] if bullet_texture == "shot_enemy.png" else ship_color
		var b: Bullet = Bullet.make(bullet_texture, origin, dir * bullet_speed * wave_scale,
			false, bullet_damage, bolt_color)
		b.scale_sprite = 0.75 if is_boss else 0.85
		get_parent().add_child(b)
	Sfx.play("shoot_enemy", -14.0, 1.0, 0.12)


func take_damage(amount: int, from: Vector2 = Vector2.ZERO) -> void:
	if _dead:
		return
	hp -= amount
	_flash = 0.07
	if _hp_bar != null:
		var fill := _hp_bar.get_node_or_null("Fill") as ColorRect
		if fill:
			fill.scale.x = clampf(float(hp) / float(max_hp), 0.0, 1.0)
			fill.size.x = _hp_bar.get_child(0).size.x * clampf(float(hp) / float(max_hp), 0.02, 1.0)
	if hp <= 0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	remove_from_group("enemies")
	set_deferred("monitorable", false)
	set_deferred("monitoring", false)
	Sfx.play("explosion_small" if not is_boss else "explosion_big", -8.0, 1.0, 0.1)
	var big := is_boss
	var f := Fx.frames("smoke")
	Fx.flipbook(get_parent(), f, global_position, 22.0, 1.6 if big else 0.9, Color(1, 0.85, 0.6, 0.95))
	Fx.flash(get_parent(), global_position, ship_color, 190.0 if big else 110.0, 0.3)
	Fx.burst(get_parent(), global_position, ship_color, 18 if big else 9, 340.0, 18.0, 0.65)
	if is_boss:
		Fx.ring(get_parent(), global_position, Assets.palette["orange"], 260.0, 8.0, 0.6)
		Fx.ring(get_parent(), global_position, Assets.palette["yellow"], 160.0, 5.0, 0.45)
		sprite.visible = false
		var tw := create_tween()
		tw.tween_interval(0.15)
		tw.tween_callback(queue_free)
	else:
		sprite.visible = false
		var tw2 := create_tween()
		tw2.tween_interval(0.02)
		tw2.tween_callback(queue_free)
	get_tree().call_group("main", "on_enemy_killed", self)


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player_shots"):
		return  # handled by the bullet


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("take_hit"):
		body.take_hit()
		# kamikaze: the collision destroys the attacker too, so one ship can never drain several lives
		if not _dead and not is_boss:
			take_damage(999, global_position)


static func make(kind_: String) -> Enemy:
	var e: Enemy = Enemy.new()
	e.kind = kind_
	e.configure()
	return e


func configure() -> void:
	match kind:
		"scout":
			hp = 2
			speed = 170.0
			score_value = 100
			pattern = "dive"
			shoot_interval = 2.2
			bullet_speed = 300.0
			ship_color = Color("ff5a5a")
		"fighter":
			hp = 3
			speed = 140.0
			score_value = 150
			pattern = "sine"
			shoot_interval = 1.8
			bullet_speed = 340.0
			ship_color = Color("b06cff")
		"heavy":
			hp = 6
			speed = 105.0
			score_value = 300
			pattern = "strafe"
			shoot_interval = 1.5
			bullet_speed = 300.0
			ship_color = Color("ffab2e")
		"darter":
			hp = 2
			speed = 250.0
			score_value = 120
			pattern = "zigzag"
			shoot_interval = 3.0
			bullet_speed = 380.0
			ship_color = Color("63ff9c")
		"bomber":
			hp = 7
			speed = 90.0
			score_value = 260
			pattern = "hover"
			shoot_interval = 1.5
			bullet_speed = 320.0
			ship_color = Color("ff4f9a")
			bullet_texture = "shot_enemy.png"
		"meteor":
			hp = 4
			speed = 170.0
			score_value = 80
			pattern = "drift"
			shoot_interval = 999.0
			ship_color = Color("c9a17a")
		"boss":
			hp = 90
			speed = 120.0
			score_value = 4000
			pattern = "boss"
			shoot_interval = 1.1
			bullet_speed = 330.0
			ship_color = Color("ff4f9a")
			is_boss = true
			bullet_texture = "shot_enemy.png"
	max_hp = hp
