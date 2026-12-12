extends Node3D
## AI kart: follows the centre line with a lateral offset, eases off in corners,
## and nudges the player when close.

var main: Node3D
var art: Node3D
var speed := 0.0
var base_speed := 26.0
var target_idx := 0
var lateral := 0.0
var lateral_wobble := 0.0
var track_idx := 0
var laps := 0
var progress := 0.0
var finished := false
var finished_time := 0.0
var name_tag: Label3D


func setup(p_main: Node3D, model_path: String, s: float, start_idx: int, lat: float, skill: float) -> void:
	main = p_main
	var holder := Node3D.new()
	art = (load(model_path) as PackedScene).instantiate() as Node3D
	art.scale = Vector3.ONE * s
	holder.add_child(art)
	add_child(holder)
	art = holder
	main.call("_fix_kart_materials", holder, Color(1, 1, 1))
	target_idx = start_idx
	lateral = lat
	lateral_wobble = randf() * TAU
	base_speed = skill
	name_tag = Label3D.new()
	name_tag.text = "AI"
	name_tag.font_size = 48
	name_tag.pixel_size = 0.012
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.modulate = Color(1, 1, 1, 0.65)
	name_tag.outline_size = 12
	name_tag.position = Vector3(0, 2.2, 0)
	add_child(name_tag)


func reset(pos: Vector3, yaw: float, idx: int) -> void:
	global_position = pos
	rotation = Vector3(0, yaw, 0)
	speed = 0.0
	track_idx = idx
	target_idx = idx
	laps = 0
	progress = 0.0
	finished = false


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var running: bool = main.get("running")
	if not running or finished:
		speed = lerpf(speed, 0.0, delta * 4.0)
		if not running:
			return
	# aim a little further down the road than the closest point
	var tr = main.track
	var pts: PackedVector3Array = tr.points
	var count := pts.size()
	var look := int(clampf(speed * 0.6, 3.0, 12.0))
	var tgt_idx := (target_idx + look) % count
	lateral_wobble += delta * 0.6
	var lat := lateral + sin(lateral_wobble) * 1.4
	var right := Vector3(tr.tangents[tgt_idx].z, 0, -tr.tangents[tgt_idx].x)
	var target: Vector3 = pts[tgt_idx] + right * lat
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	var desired_yaw := atan2(-to.x, -to.z)
	var diff := wrapf(desired_yaw - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -2.4 * delta, 2.4 * delta)

	# corner awareness: compare heading to the local tangent, brake if needed
	var tangent: Vector3 = tr.tangents[tr.nearest_index(global_position)]
	var fwd := -global_transform.basis.z
	var align := fwd.dot(tangent)
	var target_speed := base_speed * clampf(0.45 + align * 0.75, 0.45, 1.12)
	if absf(diff) > 1.2:
		target_speed *= 0.35
	speed = move_toward(speed, target_speed, 14.0 * delta)
	global_position += fwd * speed * delta
	global_position.y = lerpf(global_position.y, float(main.track_height(global_position)), delta * 12.0)
	if dist < 2.0:
		target_idx = (target_idx + 1) % count

	track_idx = tr.nearest_index(global_position)
	main.rival_moved(self, track_idx, speed * delta)

	# push the player aside if we touch them
	var pk: Node3D = main.player_kart
	if pk and is_instance_valid(pk):
		var away := global_position - pk.global_position
		away.y = 0
		if away.length() < 3.0 and not pk.finished:
			pk.global_position += away.normalized() * delta * 6.0

	art.rotation.z = lerpf(art.rotation.z, -clampf(diff, -1.0, 1.0) * 0.06, delta * 5.0)
