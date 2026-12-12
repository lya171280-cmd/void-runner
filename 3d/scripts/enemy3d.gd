extends Node
## enemy3d.gd — hostile craft and asteroids that chase, shoot and die.
## Instantiate one node per enemy as a child of the world.

var main: Node
var rig: CharacterBody3D
var kind := "speeder"
var hp := 2
var speed := 6.0
var turn := 3.0
var fire_cd := 2.5
var fire_interval := 2.2
var score_value := 100
var dead := false
var t := 0.0
var _fire_t := 0.0
var _body: Node3D
var key := "speedA"
var rig_node: CharacterBody3D
var _bank := 0.0


func setup(main_ref: Node, rig_ref: CharacterBody3D, kind_name: String, key: String, pos: Vector3) -> void:
	main = main_ref
	rig = rig_ref
	kind = kind_name
	t = randf() * 6.0
	_fire_t = randf_range(0.8, 2.4)
	match kind:
		"drone":
			hp = 2; speed = 7.5; turn = 2.6; fire_interval = 2.6; score_value = 100
		"speeder":
			hp = 3; speed = 9.5; turn = 1.7; fire_interval = 3.2; score_value = 150
		"alien":
			hp = 2; speed = 6.0; turn = 3.4; fire_interval = 2.0; score_value = 200
		"asteroid":
			hp = 4; speed = 5.0; turn = 0.4; fire_interval = 999.0; score_value = 80
		"raider":
			hp = 6; speed = 7.0; turn = 1.2; fire_interval = 1.6; score_value = 320
	rig_node.position = pos
	rig_node.collision_layer = 4
	rig_node.collision_mask = 1




func _ready() -> void:
	set_process(true)


func _physics_process(delta: float) -> void:
	if dead or main == null:
		return
	t += delta
	var target_pos: Vector3 = rig.global_position
	var to := target_pos - rig_node.global_position
	to.y = 0.0
	var dir := to.normalized()
	# add a little orbit so enemies do not stack on one line
	var side := dir.cross(Vector3.UP) * sin(t * 1.3 + float(get_index())) * 0.45
	var heading := (dir + side).normalized()
	rig_node.velocity = heading * speed
	rig_node.move_and_slide()
	rig_node.global_position.y = 1.0 + sin(t * 2.2) * 0.22

	# face the player (+ banking)
	var want := atan2(heading.x, heading.z)
	rig_node.rotation.y = lerp_angle(rig_node.rotation.y, want, delta * turn)
	if _body:
		_body.rotation.z = lerp_angle(_body.rotation.z, -heading.dot(Vector3.RIGHT) * 0.25, delta * 4.0)
		_body.rotation.x = sin(t * 3.0) * 0.04

	# shoot
	_fire_t -= delta
	if _fire_t <= 0.0 and kind != "asteroid" and rig_node.global_position.distance_to(target_pos) < 22.0:
		_fire_t = fire_interval * randf_range(0.8, 1.25)
		var aim := (target_pos + Vector3(0, 0.8, 0) - rig_node.global_position).normalized()
		main.call("spawn_shot", rig_node.global_position + Vector3(0, 0.6, 0), aim * 17.0, false)

	# touching the rover hurts it
	if rig_node.global_position.distance_to(target_pos) < 1.9:
		main.call("player_bumped", self)


func damage(amount: int, from: Vector3) -> void:
	if dead:
		return
	hp -= amount
	_flash()
	if hp <= 0:
		die(from)
	else:
		main.call("spawn_hit", rig_node.global_position)


func _flash() -> void:
	if _body == null:
		return
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		for mi in _body.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
			if m:
				m.emission_enabled = true
				m.emission_energy_multiplier = 2.5 * v
	, 1.0, 0.0, 0.18)


func die(from: Vector3 = Vector3.ZERO) -> void:
	if dead:
		return
	dead = true
	main.call("enemy_killed", self, from)
	queue_free()


func attach_body(body: Node3D) -> void:
	_body = body
