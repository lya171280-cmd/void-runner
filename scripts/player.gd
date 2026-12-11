extends CharacterBody2D
## Player ship — 8-way movement, auto/manual fire, shield, bombs, thruster FX.

signal died
signal stats_changed

const SPEED := 430.0
const MAX_LIVES := 5

var lives: int = 3
var bombs: int = 2
var shield_time: float = 0.0
var rapid_time: float = 0.0
var triple_time: float = 0.0
var invuln: float = 0.0
var fire_cd: float = 0.0
var alive: bool = true
var engine_t: float = 0.0
var bank: float = 0.0
var drag_active: bool = false
var stick: Vector2 = Vector2.ZERO  # virtual thumb-stick vector (-1..1)
var drag_target: Vector2 = Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite
@onready var shield_fx: Sprite2D = $Shield
@onready var engine_fx: Sprite2D = $Engine
@onready var hitbox: CollisionShape2D = $Hitbox
@onready var muzzle: Node2D = $Muzzle


func _ready() -> void:
	sprite.texture = Assets.t("player_ship.png")
	shield_fx.texture = Assets.t("shield_ring.png")
	engine_fx.texture = Assets.glow(Color("8be9ff"), 1.2)
	shield_fx.visible = false
	engine_fx.scale = Vector2(0.8, 0.8)
	invuln = 1.6  # brief spawn protection
	if GameState.ios:
		fire_cd = 1.0  # mobile: weapons come online right after the spawn blink
	add_to_group("player")


func _physics_process(delta: float) -> void:
	if not alive:
		return
	_tick_timers(delta)

	var dir := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	if GameState.ios and stick != Vector2.ZERO:
		dir = stick  # thumb-stick wins on phones
	if dir.length() > 1.0:
		dir = dir.normalized()
	if drag_active:
		var to_target := drag_target - global_position
		velocity = to_target * 14.0
		if to_target.length() > 4.0:
			velocity = velocity.limit_length(maxf(SPEED * 1.9, to_target.length() * 9.0))
	else:
		velocity = dir * SPEED
	move_and_slide()
	_clamp_to_screen()

	# banking / lean
	bank = lerpf(bank, dir.x * 0.28, delta * 10.0)
	sprite.rotation = bank

	# thruster flicker
	engine_t += delta
	var thrust: float = 1.0 + (0.55 if dir.y < 0 else 0.0)
	engine_fx.scale = Vector2(0.22, 0.5 + sin(engine_t * 26.0) * 0.06 + randf() * 0.08) * thrust
	engine_fx.position = Vector2(0, (sprite.texture.get_height() * 0.42))
	engine_fx.modulate = Color(0.75, 1.0, 1.0, 0.75)
	if randf() < 0.35:
		Fx.trail(get_parent(), global_position + Vector2(randf_range(-8, 8), 26), Color("5ff3ff"), 14.0, 0.28)

	# shooting
	fire_cd -= delta
	# phones auto-fire so the player only has to steer
	var want_fire := Input.is_action_pressed("shoot") or _touch_firing() or drag_active or GameState.ios
	if want_fire and fire_cd <= 0.0:
		_shoot()

	# bombs
	if Input.is_action_just_pressed("bomb"):
		use_bomb()

	if shield_time > 0.0:
		shield_fx.visible = true
		shield_fx.rotation += delta * 1.5
		var pulse := 1.0 + sin(engine_t * 6.0) * 0.04
		shield_fx.scale = Vector2(0.62, 0.62) * pulse
		shield_fx.modulate.a = 0.55 + 0.2 * sin(engine_t * 8.0)
		if shield_time < 2.0:
			shield_fx.modulate.a *= 0.5 + 0.5 * absf(sin(engine_t * 12.0))
	else:
		shield_fx.visible = false

	# invulnerability blink
	if invuln > 0.0:
		sprite.modulate.a = 0.35 + 0.65 * absf(sin(engine_t * 18.0))
	else:
		sprite.modulate.a = 1.0


func _touch_firing() -> bool:
	# on desktop the mouse also fires; on phones the drag gesture auto-fires instead
	if GameState.ios:
		return false
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _tick_timers(delta: float) -> void:
	shield_time = maxf(0.0, shield_time - delta)
	rapid_time = maxf(0.0, rapid_time - delta)
	triple_time = maxf(0.0, triple_time - delta)
	invuln = maxf(0.0, invuln - delta)


func _clamp_to_screen() -> void:
	var r := get_viewport_rect().size
	global_position.x = clampf(global_position.x, 34, r.x - 34)
	global_position.y = clampf(global_position.y, 128, r.y - 30)


func _shoot() -> void:
	var rate := 0.115 if rapid_time > 0.0 else 0.2
	fire_cd = rate
	var s := GameState.gameplay_scale
	var origin := to_global(muzzle.position)
	var color: Color = Assets.palette["cyan"]
	Sfx.play("shoot_player", -8.0, 1.0, 0.06)
	if triple_time > 0.0:
		_spawn_bullet(origin + Vector2(-18, 0), Vector2(-0.12, -1), s, "shot_player.png")
		_spawn_bullet(origin, Vector2(0, -1), s, "shot_player.png")
		_spawn_bullet(origin + Vector2(18, 0), Vector2(0.12, -1), s, "shot_player.png")
	else:
		_spawn_bullet(origin + Vector2(-11, 0), Vector2(0, -1), s, "shot_player.png")
		_spawn_bullet(origin + Vector2(11, 0), Vector2(0, -1), s, "shot_player.png")
	Fx.flash(get_parent(), origin, color, 26.0, 0.12)
	Fx.trail(get_parent(), origin, color, 22.0, 0.15)


func _spawn_bullet(pos: Vector2, dir: Vector2, s: float, tex_name: String) -> void:
	var b: Bullet = Bullet.make(tex_name, pos, dir.normalized() * 950.0 * s, true, 1, Assets.palette["cyan"])
	b.scale_sprite = 0.6 * s
	get_parent().add_child(b)


func use_bomb() -> bool:
	if bombs <= 0 or not alive:
		return false
	bombs -= 1
	Sfx.play("warp", -2.0)
	Sfx.play("explosion_low", -1.0)
	Fx.flash(get_parent(), global_position, Assets.palette["cyan"], 420.0, 0.5)
	Fx.ring(get_parent(), global_position, Assets.palette["cyan"], 520.0, 9.0, 0.55)
	Fx.ring(get_parent(), global_position, Assets.palette["white"], 300.0, 5.0, 0.4)
	invuln = maxf(invuln, 0.9)
	stats_changed.emit()
	return true


func take_hit() -> void:
	if not alive or invuln > 0.0:
		return
	if shield_time > 0.0:
		shield_time = 0.0
		invuln = 0.6
		Sfx.play("shield_hit", -3.0)
		Fx.ring(get_parent(), global_position, Assets.palette["cyan"], 110.0, 5.0, 0.35)
		Fx.burst(get_parent(), global_position, Assets.palette["cyan"], 14, 300.0, 16.0, 0.5)
		return
	lives -= 1
	stats_changed.emit()
	Sfx.play("explosion_big", -2.0)
	Sfx.play("hit_metal", -6.0)
	Fx.flash(get_parent(), global_position, Assets.palette["orange"], 260.0, 0.45)
	Fx.ring(get_parent(), global_position, Assets.palette["orange"], 150.0, 6.0, 0.4)
	Fx.burst(get_parent(), global_position, Assets.palette["orange"], 26, 420.0, 22.0, 0.9)
	_play_death_frames()
	if lives <= 0:
		alive = false
		set_physics_process(false)
		sprite.visible = false
		shield_fx.visible = false
		engine_fx.visible = false
		await get_tree().create_timer(0.5).timeout
		died.emit()
	else:
		invuln = 1.8
		shield_time = maxf(shield_time, 0.0)
		_respawn_fade()


func _play_death_frames() -> void:
	var f := Fx.frames("explosion")
	Fx.flipbook(get_parent(), f, global_position, 24.0, 1.1, Color(1, 0.9, 0.6, 0.9))


func _respawn_fade() -> void:
	sprite.modulate = Color(1, 1, 1, 0.2)
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 1.0, 0.5)


func heal() -> void:
	lives = mini(lives + 1, MAX_LIVES)
	stats_changed.emit()


func add_bomb() -> void:
	bombs += 1


func give_powerup(kind: String) -> void:
	match kind:
		"shield":
			shield_time = maxf(shield_time, 9.0)
			Sfx.play("shield_on", -3.0)
			Fx.ring(get_parent(), global_position, Assets.palette["cyan"], 120.0, 6.0, 0.45)
		"rapid":
			rapid_time = maxf(rapid_time, 9.0)
			Fx.ring(get_parent(), global_position, Assets.palette["green"], 120.0, 6.0, 0.45)
		"triple":
			triple_time = maxf(triple_time, 10.0)
			Fx.ring(get_parent(), global_position, Assets.palette["yellow"], 120.0, 6.0, 0.45)
		"life":
			heal()
			Fx.ring(get_parent(), global_position, Assets.palette["pink"], 120.0, 6.0, 0.45)
		"bomb":
			add_bomb()
			Fx.ring(get_parent(), global_position, Assets.palette["orange"], 120.0, 6.0, 0.45)
	stats_changed.emit()
