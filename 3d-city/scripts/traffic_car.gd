extends Node3D
## AI traffic that drives along the avenue lanes and turns at junctions.
## Simple waypoint following on the road grid — no pathfinding needed.

var main: Node3D
var art: Node3D
var pos := Vector2.ZERO
var yaw := 0.0
var speed := 9.0
var target := Vector2.ZERO
var cell := Vector2i.ZERO
var dir := Vector2i(0, 1)
var lane := 3.6
var wait := 0.0
var hit_cd := 0.0
var wheels: Array[Node3D] = []
var spin := 0.0


func setup(p_main: Node3D, model: String, start_cell: Vector2i, p_dir: Vector2i, tint: Color) -> void:
	main = p_main
	art = (load("res://assets/models/city/%s.glb" % model) as PackedScene).instantiate() as Node3D
	add_child(art)
	for mi in art.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		var src := g.get_active_material(0) as StandardMaterial3D
		var m := StandardMaterial3D.new()
		m.albedo_texture = src.albedo_texture if src else null
		m.albedo_color = tint
		m.roughness = 0.4
		m.metallic = 0.3
		g.material_override = m
		if str(g.name).to_lower().contains("wheel"):
			wheels.append(g)
	cell = start_cell
	dir = p_dir
	speed = randf_range(7.0, 11.5)
	_pick_next()


func _pick_next() -> void:
	# continue straight unless the next cell leaves the avenues, then turn
	var options: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if d == -dir:
			continue
		var n: Vector2i = cell + d
		if abs(n.x) > 4 or abs(n.y) > 4:
			continue
		var grid: Node3D = main.get("city")
		if grid.call("is_road_cell", n.x, n.y):
			options.append(d)
	if options.is_empty():
		dir = -dir
	else:
		# prefer straight, occasionally turn
		var straight: Vector2i = dir
		if options.has(straight) and randf() > 0.25:
			dir = straight
		else:
			dir = options[randi() % options.size()]
	cell += dir
	var c: Vector3 = main.get("city").call("cell_center", cell.x, cell.y)
	var side := Vector2(-dir.y, dir.x)
	target = Vector2(c.x, c.z) + side * lane


func _physics_process(delta: float) -> void:
	if main == null:
		return
	if not bool(main.get("running")):
		return
	var to := target - pos
	if to.length() < 1.4:
		_pick_next()
		to = target - pos
	var want := to.normalized()
	var want_yaw := atan2(want.x, want.y)
	var d := wrapf(want_yaw - yaw, -PI, PI)
	yaw += clampf(d, -2.2 * delta, 2.2 * delta)
	var turn_penalty := 1.0 - clampf(absf(d) / 1.4, 0.0, 0.55)
	pos += Vector2(sin(yaw), cos(yaw)) * speed * turn_penalty * delta
	global_position = Vector3(pos.x, 0.02, pos.y)
	rotation.y = yaw
	spin += speed * delta
	for w in wheels:
		w.rotate_x(spin * 0.4)
	# knock the player away gently on contact (with a cooldown so impulses
	# cannot stack up while the two bodies stay overlapped)
	hit_cd = maxf(0.0, hit_cd - delta)
	var player = main.get("player")
	if player and is_instance_valid(player):
		var away: Vector2 = player.get("pos") - pos
		if away.length() < 3.2 and hit_cd <= 0.0:
			hit_cd = 1.4
			main.call("on_traffic_hit", global_position, away.normalized())
