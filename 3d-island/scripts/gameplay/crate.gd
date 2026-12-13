class_name CrateBox
extends StaticBody3D
## Breakable wooden crate. Dash or jump-land hard on it to smash it; it drops a
## shell (or coins) and leaves a short-lived debris puff.

signal smashed(global_pos: Vector3, drops: int)

enum Drop { SHELL, COINS }

@export var drop := Drop.SHELL
@export var drops := 1
@export var hit_points := 1

var _hp := 1
var _broken := false
var _art: Node3D


func setup(kind: int, count: int) -> void:
	drop = kind
	drops = count
	_hp = hit_points


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_hp = hit_points
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.25, 1.25, 1.25)
	shape.shape = box
	shape.position.y = 0.62
	add_child(shape)

	_art = (
		(load("res://assets/models/props/SM_Island_Crate.glb") as PackedScene).instantiate()
		as Node3D
	)
	_art.scale = Vector3.ONE * 1.35
	add_child(_art)


## Shoves the crate a little (walking into it) without damaging it. Clamped to
## the island so crates never drift into the sea during a chase.
func push(dir: Vector3, strength := 0.22, island_limit := 0.0) -> void:
	if _broken:
		return
	var step := Vector3(dir.x, 0, dir.z).limit_length(1.0) * strength
	if island_limit > 0.0:
		var home := get_meta("home", global_position) as Vector3
		var next := global_position + step
		if Vector2(next.x - home.x, next.z - home.z).length() > island_limit:
			return
	global_position += step
	if _art:
		_art.rotation.z = step.length() * 0.6


## Called by the player when it dashes into / stomps the crate.
func hit(damage := 1, from_pos := Vector3.ZERO) -> void:
	if _broken:
		return
	_hp -= damage
	# shove the crate away from whatever hit it, so the impact reads even
	# before it breaks (uses the attacker position the caller already passes)
	if from_pos != Vector3.ZERO:
		push(global_position - from_pos, 0.16)
	# nudge and wobble so a hit always reads
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art, "scale", Vector3(1.5, 1.2, 1.5), 0.08)
	tw.chain().tween_property(_art, "scale", Vector3.ONE * 1.35, 0.14)
	if _hp <= 0:
		_break()


func _break() -> void:
	_broken = true
	collision_layer = 0
	smashed.emit(global_position, drops)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art, "scale", Vector3(0.05, 0.05, 0.05), 0.18)
	tw.tween_property(_art, "rotation:y", _art.rotation.y + 2.4, 0.18)
	tw.chain().tween_callback(queue_free)
