extends Node3D
## Builds the circuit: a smooth closed centre line, an asphalt ribbon with kerbs,
## plus all the Kenney racing props (barriers, grandstands, tents, billboards, lamps, trees).

const HALF_WIDTH := 7.0
const SAMPLE_STEP := 1.6
const KERB := 0.9

var points: PackedVector3Array = PackedVector3Array()   # centre line, y = 0
var tangents: PackedVector3Array = PackedVector3Array() # normalised forward
var total_length := 0.0

const CTRL := [
	Vector2(0, -78), Vector2(2, -40), Vector2(10, -8), Vector2(28, 20),
	Vector2(56, 38), Vector2(86, 44), Vector2(110, 28), Vector2(118, 0),
	Vector2(112, -30), Vector2(92, -56), Vector2(62, -72), Vector2(30, -80),
]


func build() -> void:
	_make_centre_line()
	_make_road()
	_make_kerbs()
	_make_markings()
	_make_barriers()
	_make_scenery()


# --------------------------------------------------------------- centre line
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
		for s in 24:
			dense.append(_catmull(p0, p1, p2, p3, float(s) / 24.0))
	# resample at a constant step so barriers / props are evenly spaced
	var acc := 0.0
	var carry := 0.0
	points.append(Vector3(dense[0].x, 0, dense[0].y))
	for i in range(1, dense.size() + 1):
		var a := dense[i - 1]
		var b := dense[i % dense.size()]
		var seg := a.distance_to(b)
		while carry + seg >= SAMPLE_STEP:
			var t := (SAMPLE_STEP - carry) / seg
			var p := a.lerp(b, t)
			points.append(Vector3(p.x, 0, p.y))
			a = p
			seg = a.distance_to(b)
			carry = 0.0
		carry += seg
	points.remove_at(points.size() - 1)
	# tangents
	var count := points.size()
	for i in count:
		var fwd := (points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized()
		tangents.append(fwd)
	for i in count:
		total_length += points[i].distance_to(points[(i + 1) % count])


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


# --------------------------------------------------------------- road mesh
func _ribbon(from_lat: float, to_lat: float, y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	var count := points.size()
	var run := 0.0
	for i in range(count + 1):
		var idx := i % count
		var right := Vector3(tangents[idx].z, 0, -tangents[idx].x)
		var a := points[idx] + right * from_lat + Vector3(0, y, 0)
		var b := points[idx] + right * to_lat + Vector3(0, y, 0)
		if i > 0:
			var prev := (i - 1) % count
			var pr := Vector3(tangents[prev].z, 0, -tangents[prev].x)
			var pa := points[prev] + pr * from_lat + Vector3(0, y, 0)
			var pb := points[prev] + pr * to_lat + Vector3(0, y, 0)
			var v0 := run / 6.0
			var v1 := (run + SAMPLE_STEP) / 6.0
			st.set_uv(Vector2(0, v0)); st.add_vertex(pa)
			st.set_uv(Vector2(1, v0)); st.add_vertex(pb)
			st.set_uv(Vector2(1, v1)); st.add_vertex(b)
			st.set_uv(Vector2(0, v0)); st.add_vertex(pa)
			st.set_uv(Vector2(1, v1)); st.add_vertex(b)
			st.set_uv(Vector2(0, v1)); st.add_vertex(a)
		run += SAMPLE_STEP
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)


func _make_road() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.055, 0.065, 0.085)
	mat.roughness = 0.55
	mat.metallic = 0.15
	mat.metallic_specular = 0.7
	mat.metallic = 0.0
	_ribbon(-HALF_WIDTH, HALF_WIDTH, 0.02, mat)
	# grass apron under everything (a big flat ring is enough: disc)
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 320.0
	disc.bottom_radius = 320.0
	disc.height = 1.2
	disc.radial_segments = 48
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.10, 0.22, 0.14)
	gmat.roughness = 1.0
	disc.material = gmat
	ground.mesh = disc
	ground.position = Vector3(55, -0.62, -20)
	add_child(ground)


func _make_kerbs() -> void:
	var kerb := StandardMaterial3D.new()
	kerb.albedo_color = Color(0.80, 0.82, 0.86)
	kerb.roughness = 0.7
	_ribbon(-HALF_WIDTH - KERB, -HALF_WIDTH, 0.03, kerb)
	_ribbon(HALF_WIDTH, HALF_WIDTH + KERB, 0.03, kerb)
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.85, 0.16, 0.18)
	stripe.roughness = 0.7
	_ribbon(-HALF_WIDTH - KERB * 0.45, -HALF_WIDTH, 0.035, stripe)
	_ribbon(HALF_WIDTH, HALF_WIDTH + KERB * 0.45, 0.035, stripe)


func _make_markings() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(1.0, 1.0, 1.0)
	white.emission_enabled = true
	white.emission = Color(0.55, 0.55, 0.6)
	white.emission_energy_multiplier = 0.4
	white.roughness = 0.6
	white.metallic = 0.1
	var count := points.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(white)
	for i in range(0, count, 4):
		var nxt := (i + 1) % count
		var r0 := Vector3(tangents[i].z, 0, -tangents[i].x)
		var r1 := Vector3(tangents[nxt].z, 0, -tangents[nxt].x)
		for lat in [-2.4, 2.4]:
			var a: Vector3 = points[i] + r0 * lat + Vector3(0, 0.06, 0)
			var c: Vector3 = points[nxt] + r1 * lat + Vector3(0, 0.06, 0)
			var w0 := r0 * 0.14
			st.add_vertex(a - w0)
			st.add_vertex(c - r1 * 0.12)
			st.add_vertex(c + r1 * 0.12)
			st.add_vertex(a - w0)
			st.add_vertex(c + r1 * 0.12)
			st.add_vertex(a + w0)
			# second half of the dash so it reads as a broken line
			var a2: Vector3 = points[(i + 2) % count] + Vector3(tangents[(i + 2) % count].z, 0, -tangents[(i + 2) % count].x) * lat + Vector3(0, 0.06, 0)
			var r2 := Vector3(tangents[(i + 2) % count].z, 0, -tangents[(i + 2) % count].x)
			st.add_vertex(a2 - r2 * 0.12)
			st.add_vertex(c - r1 * 0.12)
			st.add_vertex(c + r1 * 0.12)
			st.add_vertex(a2 - r2 * 0.12)
			st.add_vertex(c + r1 * 0.12)
			st.add_vertex(a2 + r2 * 0.12)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)


# --------------------------------------------------------------- props
func _put(path: String, pos: Vector3, yaw: float, s: float) -> Node3D:
	var holder := Node3D.new()
	var art := (load(path) as PackedScene).instantiate() as Node3D
	# Kenney glbs are authored in a 0.25-unit grid with an offset pivot; normalise it.
	var box := AABB()
	var first := true
	for mi in art.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		var b: AABB = g.transform * g.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		art.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	holder.add_child(art)
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * s
	add_child(holder)
	return holder


func _make_barriers() -> void:
	var count := points.size()
	var path := "res://assets/models/racing/barrierRed.glb"
	var wall := "res://assets/models/racing/barrierWall.glb"
	for i in range(0, count, 4):
		for side in [-1.0, 1.0]:
			var p := offset_point(i, side * (HALF_WIDTH + KERB + 0.9))
			var yaw := atan2(tangents[i].x, tangents[i].z)
			if i % 12 == 0:
				_put(wall, p, yaw, 5.2)
			else:
				_put(path, p, yaw, 5.2)


func _make_scenery() -> void:
	var count := points.size()
	var grand := "res://assets/models/racing/grandStand.glb"
	var tent := "res://assets/models/racing/tent.glb"
	var bill := "res://assets/models/racing/billboard.glb"
	var lamp := "res://assets/models/racing/lightPostLarge.glb"
	var tree = "res://assets/models/racing/treeLarge.glb"
	var flag := "res://assets/models/racing/flagCheckers.glb"
	var pylon := "res://assets/models/racing/pylon.glb"

	for i in range(0, count, 4):
		for side in [-1.0, 1.0]:
			var base := offset_point(i, side * (HALF_WIDTH + 9.0))
			var yaw := atan2(tangents[i].x, tangents[i].z)
			var kind := (i / 4 + (0 if side < 0 else 3)) % 6
			match kind:
				0:
					_put(tree, base, yaw + randf(), 3.4)
				1:
					_put(tree, base * 1.02, yaw + randf(), 2.2)
				2:
					_put(lamp, base, yaw, 5.0)
				3:
					_put(pylon, base, 0.0, 4.0)
				4:
					_put(tent, offset_point(i, side * (HALF_WIDTH + 20.0)), yaw, 6.0)
				5:
					_put(bill, offset_point(i, side * (HALF_WIDTH + 18.0)), yaw, 5.0)

	# start / finish straight dressing
	_put(grand, offset_point(0, -(HALF_WIDTH + 16.0)), 0.0, 9.0)
	_put(grand, offset_point(2, HALF_WIDTH + 16.0), PI, 9.0)
	_put(flag, offset_point(0, -(HALF_WIDTH + 3.5)), 0.0, 5.0)
	_put(flag, offset_point(0, HALF_WIDTH + 3.5), 0.0, 5.0)
	_put("res://assets/models/racing/overheadLights.glb", points[0] + Vector3(0, 6.0, 0), 0.0, 8.0)
	# a couple of parked cars for life
	_put("res://assets/models/car/sedan-sports.glb", offset_point(3, -(HALF_WIDTH + 12.0)), 1.2, 1.6)
	_put("res://assets/models/car/suv.glb", offset_point(4, -(HALF_WIDTH + 12.0)), 1.4, 1.6)
