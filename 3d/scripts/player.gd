class_name Player3D
extends Node
## player.gd — rover steering, aiming, firing and damage.
## Attached as a Node script wrapper; the actual CharacterBody3D is `rig`.

var rig: CharacterBody3D
var main: Node
var speed := 9.0
var accel := 42.0
var fire_cd := 0.0
var fire_rate := 0.18
var alive := true
var invuln := 0.0
var triple := 0.0
var rapid := 0.0
var shield := 0.0
var bob_t := 0.0


func _process(delta: float) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	if not alive or main == null:
		return
	var moving: Vector3 = (main.get("move_input") as Vector3) if main != null else Vector3.ZERO
	# turret aims at the nearest living enemy (feels good on a phone: no manual aim)
	var aim := Vector3(0, 0, -1)
	var best: Node = null
	var best_d := 1e9
	for e in main.get("enemies"):
		if e == null or not is_instance_valid(e):
			continue
		if e.get("dead") == true:
			continue
		var eb: Variant = e.get("rig_node")
		if eb == null or not is_instance_valid(eb):
			continue
		var d: float = rig.global_position.distance_to(eb.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best:
		var bb: Variant = best.get("rig_node")
		aim = ((bb as Node3D).global_position - rig.global_position)
		aim.y = 0.0
		aim = aim.normalized()
		rig.set_meta("aim", aim)
	var gun := rig.get_node_or_null("Gun") as Node3D
	if gun:
		var target_y := atan2(-aim.x, -aim.z)
		gun.rotation.y = lerp_angle(gun.rotation.y, target_y, delta * 12.0)

	fire_cd -= delta
	var want_fire: bool = bool(main.get("running")) or Input.is_action_pressed("fire")
	if want_fire and fire_cd <= 0.0:
		fire_cd = fire_rate * (0.55 if rapid > 0.0 else 1.0)
		_shoot(aim)
	invuln = maxf(0.0, invuln - delta)
	triple = maxf(0.0, triple - delta)
	rapid = maxf(0.0, rapid - delta)
	shield = maxf(0.0, shield - delta)
	# hover bob + a bit of tilt when steering
	bob_t += delta
	var body := rig.get_node_or_null("Body") as Node3D
	if body:
		body.position.y = sin(bob_t * 3.0) * 0.06
		body.rotation.z = lerpf(body.rotation.z, -moving.x * 0.12, delta * 6.0)
		body.rotation.x = lerpf(body.rotation.x, moving.z * 0.10, delta * 6.0)
	# damage blink
	if body:
		var vis := true
		if invuln > 0.0:
			vis = fmod(bob_t * 14.0, 1.0) > 0.35
		body.visible = vis


func _shoot(dir: Vector3) -> void:
	if main == null:
		return
	var origin: Vector3 = rig.global_position + Vector3(0, 1.3, 0) + dir * 1.2
	var spread := 0.0
	var count := 1
	if triple > 0.0:
		count = 3
	for i in count:
		if count > 1:
			spread = lerpf(-0.18, 0.18, float(i) / float(count - 1))
		var d := dir.rotated(Vector3.UP, spread)
		main.call("spawn_shot", origin, d * 34.0, true)
	main.call("play_sfx", "shoot_player", 0.12)


func hit(amount: int = 1) -> void:
	if not alive or invuln > 0.0:
		return
	if shield > 0.0:
		shield = 0.0
		invuln = 0.8
		main.call("flash_screen", Color(0.3, 0.9, 1.0))
		return
	invuln = 1.4
	main.call("player_damaged", amount)
