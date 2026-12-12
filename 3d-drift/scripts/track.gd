extends Node3D
## Valley circuit: a smooth closed centre line, asphalt ribbon with kerbs and
## lane markings, plus valley dressing (pines, rocks, fences, barriers, mountains).

const HALF_WIDTH := 8.5
const KERB := 1.1
const STEP := 1.5

var points: PackedVector3Array = PackedVector3Array()
var tangents: PackedVector3Array = PackedVector3Array()
var curvature: PackedFloat32Array = PackedFloat32Array()
var total_length := 0.0

const CTRL := [
	Vector2(0, -96), Vector2(4, -52), Vector2(18, -14), Vector2(46, 14),
	Vector2(84, 30), Vector2(122, 20), Vector2(146, -12), Vector2(148, -46),
	Vector2(128, -74), Vector2(96, -88), Vector2(60, -96), Vector2(28, -100),
]


func build() -> void:
	_make_centre_line()
	_make_ground()
	_road()
	_kerbs()
	_markings()
	_barriers()
	_valley()


func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _make_centre_line() -> void:
	var n := CTRL.size()
	var dense: Array[Vector2] = []
	for i in n:
		var p0: Vector2 = CTRL[(i - 1 + n) % n]
		var p1: Vector2 = CTRL[i]
		var p2: Vector2 = CTRL[(i + 1) % n]
		var p3: Vector2 = CTRL[(i + 2) % n]
		for s in 28:
			dense.append(_catmull(p0, p1, p2, p3, float(s) / 28.0))
	var carry := 0.0
	points.append(Vector3(dense[0].x, 0, dense[0].y))
	for i in range(1, dense.size() + 1):
		var a := dense[i - 1]
		var b := dense[i % dense.size()]
		var seg := a.distance_to(b)
		while carry + seg >= STEP:
			var t := (STEP - carry) / seg
			var p := a.lerp(b, t)
			points.append(Vector3(p.x, 0, p.y))
			a = p
			seg = a.distance_to(b)
			carry = 0.0
		carry += seg
	points.remove_at(points.size() - 1)
	var count := points.size()
	for i in count:
		tangents.append((points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized())
	for i in count:
		total_length += points[i].distance_to(points[(i + 1) % count])
	# curvature (how sharply the line bends), used to place kerbs / warnings
	for i in count:
		var a: Vector3 = tangents[(i - 2 + count) % count]
		var b: Vector3 = tangents[(i + 2) % count]
		curvature.append(a.angle_to(b))


func nearest_index(pos: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in points.size():
		var d := points[i].distance_squared_to(Vector3(pos.x, 0, pos.z))
		if d < bd:
			bd = d
			best = i
	return best


func offset_point(i: int, lateral: float) -> Vector3:
	var idx := i % points.size()
	var right := Vector3(tangents[idx].z, 0, -tangents[idx].x)
	return points[idx] + right * lateral


func _make_ground() -> void:
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 420.0
	disc.bottom_radius = 420.0
	disc.height = 1.4
	disc.radial_segments = 56
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.13, 0.21, 0.11)
	gm.roughness = 1.0
	disc.material = gm
	ground.mesh = disc
	ground.position = Vector3(72, -0.72, -50)
	add_child(ground)


func _ribbon(from_lat: float, to_lat: float, y: float, mat: Material, step := 1) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	var count := points.size()
	var run := 0.0
	for i in range(0, count + 1, step):
		var idx := i % count
		var right := Vector3(tangents[idx].z, 0, -tangents[idx].x)
		var a := points[idx] + right * from_lat + Vector3(0, y, 0)
		var b := points[idx] + right * to_lat + Vector3(0, y, 0)
		if i > 0:
			var prev := (i - step + count) % count
			var pr := Vector3(tangents[prev].z, 0, -tangents[prev].x)
			var pa := points[prev] + pr * from_lat + Vector3(0, y, 0)
			var pb := points[prev] + pr * to_lat + Vector3(0, y, 0)
			var v0 := run / 8.0
			var v1 := (run + STEP * step) / 8.0
			st.set_uv(Vector2(0, v0)); st.add_vertex(pa)
			st.set_uv(Vector2(1, v0)); st.add_vertex(pb)
			st.set_uv(Vector2(1, v1)); st.add_vertex(b)
			st.set_uv(Vector2(0, v0)); st.add_vertex(pa)
			st.set_uv(Vector2(1, v1)); st.add_vertex(b)
			st.set_uv(Vector2(0, v1)); st.add_vertex(a)
		run += STEP * step
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)


func _road() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.075, 0.08, 0.095)
	mat.roughness = 0.5
	mat.metallic = 0.2
	mat.metallic_specular = 0.75
	_ribbon(-HALF_WIDTH, HALF_WIDTH, 0.02, mat)


func _kerbs() -> void:
	var kerb := StandardMaterial3D.new()
	kerb.albedo_color = Color(0.82, 0.84, 0.87)
	_ribbon(-HALF_WIDTH - KERB, -HALF_WIDTH, 0.03, kerb)
	_ribbon(HALF_WIDTH, HALF_WIDTH + KERB, 0.03, kerb)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.80, 0.16, 0.18)
	_ribbon(-HALF_WIDTH - KERB * 0.45, -HALF_WIDTH, 0.035, red)
	_ribbon(HALF_WIDTH, HALF_WIDTH + KERB * 0.45, 0.035, red)


func _markings() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.95, 0.98)
	white.emission_enabled = true
	white.emission = Color(0.35, 0.35, 0.38)
	white.roughness = 0.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(white)
	var count := points.size()
	for i in range(0, count, 4):
		var nxt := (i + 1) % count
		var r0 := Vector3(tangents[i].z, 0, -tangents[i].x)
		var r1 := Vector3(tangents[nxt].z, 0, -tangents[nxt].x)
		for lat in [-2.6, 2.6]:
			var a: Vector3 = points[i] + r0 * lat + Vector3(0, 0.06, 0)
			var c: Vector3 = points[nxt] + r1 * lat + Vector3(0, 0.06, 0)
			var w0 := r0 * 0.16
			st.add_vertex(a - w0)
			st.add_vertex(c - r1 * 0.16)
			st.add_vertex(c + r1 * 0.16)
			st.add_vertex(a - w0)
			st.add_vertex(c + r1 * 0.16)
			st.add_vertex(a + w0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)


func _place(model: String, pos: Vector3, yaw: float, s: float, tint := Color(1, 1, 1)) -> Node3D:
	var holder := Node3D.new()
	if ResourceLoader.exists(model):
		var art := (load(model) as PackedScene).instantiate()
		var box := AABB()
		var first := true
		for mi in art.find_children("*", "MeshInstance3D", true, false):
			var g := mi as MeshInstance3D
			var b: AABB = g.transform * g.get_aabb()
			box = b if first else box.merge(b)
			first = false
		if not first:
			art.position.y = -box.position.y
		if tint != Color(1, 1, 1):
			for mi in art.find_children("*", "MeshInstance3D", true, false):
				var g2 := mi as MeshInstance3D
				var src := g2.get_active_material(0) as StandardMaterial3D
				var m := StandardMaterial3D.new()
				m.albedo_color = (src.albedo_color if src else Color(0.5, 0.5, 0.5)) * tint
				m.metallic = 0.1
				m.roughness = 0.6
				g2.material_override = m
		holder.add_child(art)
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * s
	add_child(holder)
	return holder


func _barriers() -> void:
	var count := points.size()
	for i in range(0, count, 5):
		for side in [-1.0, 1.0]:
			var p := offset_point(i, side * (HALF_WIDTH + KERB + 1.1))
			var yaw := atan2(tangents[i].x, tangents[i].z)
			var model := "res://assets/models/props/barrierWall.glb" if i % 20 == 0 else "res://assets/models/props/barrierRed.glb"
			_place(model, p, yaw, 5.6)


func _valley() -> void:
	var count := points.size()
	var env_models := [
		"res://assets/models/env/SM_Tree_01.fbx",
		"res://assets/models/env/SM_Fir_02.fbx",
		"res://assets/models/env/SM_Rock_10.fbx",
	]
	var tints := [Color(0.34, 0.55, 0.32), Color(0.20, 0.40, 0.28), Color(0.52, 0.52, 0.50)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in range(0, count, 3):
		for side in [-1.0, 1.0]:
			var lat: float = side * rng.randf_range(HALF_WIDTH + 9.0, HALF_WIDTH + 34.0)
			var p := offset_point(i, lat)
			var pick := rng.randi() % 3
			var s := rng.randf_range(0.75, 1.4)
			_place(env_models[pick], p, rng.randf() * TAU, s, tints[pick])
	# distant mountains: big low-poly rocks pushed far out
	for i in 26:
		var a := TAU * i / 26.0
		var p := Vector3(72, 0, -50) + Vector3(cos(a), 0, sin(a)) * rng.randf_range(210.0, 300.0)
		_place("res://assets/models/env/SM_Rock_10.fbx", p, rng.randf() * TAU, rng.randf_range(9.0, 17.0), Color(0.42, 0.48, 0.46))
	# fences along a couple of straights
	for i in range(0, count, 2):
		if curvature[i] < 0.05:
			var p := offset_point(i, -(HALF_WIDTH + 4.0))
			_place("res://assets/models/env/SM_Fence_01_A.fbx", p, atan2(tangents[i].x, tangents[i].z), 3.0, Color(0.5, 0.48, 0.42))
	# start / finish gantry
	_place("res://assets/models/props/flagCheckers.glb", offset_point(0, -(HALF_WIDTH + 2.5)), 0.0, 6.0)
	_place("res://assets/models/props/flagCheckers.glb", offset_point(0, HALF_WIDTH + 2.5), 0.0, 6.0)
	_place("res://assets/models/props/ramp.glb", offset_point(count / 3, 0.0), 0.0, 6.0)
