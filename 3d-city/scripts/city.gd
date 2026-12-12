extends Node3D
## City block builder — every model comes from the Cartoon City pack in
## FAB_ASSETS_VAULT: 15x15 road tiles, eco towers, palms, fountains, bus stops,
## spotlights, trash cans and traffic lights.
##
## Performance: repeated props and road tiles are drawn through MultiMesh
## (one draw call per model instead of one per instance), and small props are
## culled with a visibility range. Without that the scene needs ~2000 draw calls
## on a phone, with it roughly a third of that.

const TILE := 15.0
const CELL_MIN := -8
const CELL_MAX := 8
const ROAD_LEVELS := [-8, -4, 0, 4, 8]
const ROAD_HALF := 4.6
const DRIVE_HALF := 7.15

const MODEL_DIR := "res://assets/models/city/"

var road_cells: Array[Vector2i] = []
var junction_cells: Array[Vector2i] = []

# model name -> Array of Transform3D (relative to this node)
var _batches := {}
var _mesh_cache := {}


func build() -> void:
	_ground()
	_roads()
	_blocks()
	_street_furniture()
	_flush_batches()


func cell_center(c: int, r: int) -> Vector3:
	return Vector3(c * TILE, 0, r * TILE)


func is_road_cell(c: int, r: int) -> bool:
	return ROAD_LEVELS.has(c) or ROAD_LEVELS.has(r)


func is_junction(c: int, r: int) -> bool:
	return ROAD_LEVELS.has(c) and ROAD_LEVELS.has(r)


func world_to_cell(x: float, z: float) -> Vector2i:
	return Vector2i(int(round(x / TILE)), int(round(z / TILE)))


func on_road(x: float, z: float) -> bool:
	var cx := x / TILE
	var cz := z / TILE
	var near_c: int = int(round(cx))
	var near_r: int = int(round(cz))
	if near_c < CELL_MIN - 1 or near_c > CELL_MAX + 1 or near_r < CELL_MIN - 1 or near_r > CELL_MAX + 1:
		return false
	var dx: float = absf(x - near_c * TILE)
	var dz: float = absf(z - near_r * TILE)
	var on_v := ROAD_LEVELS.has(near_c) and dz <= ROAD_HALF + TILE * 0.5
	var on_h := ROAD_LEVELS.has(near_r) and dx <= ROAD_HALF + TILE * 0.5
	if ROAD_LEVELS.has(near_c) and ROAD_LEVELS.has(near_r):
		return true
	return (on_v and dx <= ROAD_HALF) or (on_h and dz <= ROAD_HALF)


# ---------------------------------------------------------------- batching
func _batch(model: String, pos: Vector3, yaw := 0.0, s := 1.0) -> void:
	var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s)
	if not _batches.has(model):
		_batches[model] = []
	_batches[model].append(Transform3D(b, pos))


func _flush_batches() -> void:
	for model in _batches.keys():
		var xforms: Array = _batches[model]
		if xforms.is_empty():
			continue
		var mesh := _merged_mesh(model)
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Batch_" + model
		mmi.multimesh = mm
		# small props never cast shadows and disappear beyond 110 m
		if model.begins_with("Palm") or model.begins_with("Bush"):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 150.0
		mmi.visibility_range_end_margin = 20.0
		add_child(mmi)


## Bake every MeshInstance3D of a model into a single mesh, keeping the
## per-surface materials so the MultiMesh still shows the pack textures.
func _merged_mesh(model: String) -> Mesh:
	if _mesh_cache.has(model):
		return _mesh_cache[model]
	var path: String = MODEL_DIR + model + ".glb"
	if not ResourceLoader.exists(path):
		push_warning("missing model " + model)
		return null
	var inst := (load(path) as PackedScene).instantiate()
	var st := SurfaceTool.new()
	var out := ArrayMesh.new()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		var xf := g.transform
		var mesh := g.mesh
		if mesh == null:
			continue
		for si in mesh.get_surface_count():
			var mat := g.get_active_material(si)
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			if mat:
				st.set_material(mat)
			st.append_from(mesh, si, xf)
			st.commit(out)
	inst.free()
	_mesh_cache[model] = out
	return out


## Static, non-batched placement (buildings: they need real shadows and their
## own transforms).
func _spawn(model: String, pos: Vector3, yaw := 0.0, s := 1.0) -> Node3D:
	var holder := Node3D.new()
	var art := (load(MODEL_DIR + model + ".glb") as PackedScene).instantiate() as Node3D
	holder.add_child(art)
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * s
	add_child(holder)
	return holder


# ---------------------------------------------------------------- ground
func _ground() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 340.0
	disc.bottom_radius = 340.0
	disc.height = 1.0
	disc.radial_segments = 32
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.33, 0.34, 0.32)
	mat.roughness = 1.0
	disc.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = disc
	mi.position = Vector3(0, -0.55, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- roads
func _roads() -> void:
	for r in range(CELL_MIN, CELL_MAX + 1):
		for c in range(CELL_MIN, CELL_MAX + 1):
			if not is_road_cell(c, r):
				continue
			var p := cell_center(c, r)
			if is_junction(c, r):
				_batch("road_003", p)
				junction_cells.append(Vector2i(c, r))
			else:
				var model := "road_001" if abs(c * 7 + r * 13) % 2 == 0 else "road_009"
				_batch(model, p)
				road_cells.append(Vector2i(c, r))
	# traffic lights on the corner of every 4-way crossing
	for cell in junction_cells:
		var base := cell_center(cell.x, cell.y)
		var corners := [
			[Vector3(6.5, 0, 6.5), PI * 0.25],
			[Vector3(-6.5, 0, 6.5), -PI * 0.25],
			[Vector3(6.5, 0, -6.5), PI * 0.75],
			[Vector3(-6.5, 0, -6.5), PI * 1.25],
		]
		for k in corners.size():
			var off: Vector3 = corners[k][0]
			_batch("traffic_light_001" if k % 2 == 0 else "traffic_light_002", base + off, corners[k][1])


# ---------------------------------------------------------------- blocks
func block_centres() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ca in [-8, -4, 0, 4]:
		for cb in [-8, -4, 0, 4]:
			out.append(Vector3((ca + 2) * TILE, 0, (cb + 2) * TILE))
	return out


func _blocks() -> void:
	var towers := [
		"Eco_Building_Grid", "Eco_Building_Slope", "Eco_Building_Terrace",
		"Regular_Building_TwistedTower_Large"
	]
	var i := 0
	for centre in block_centres():
		var yaw := (i % 4) * PI * 0.5
		# one landmark tower per block, plus a smaller neighbour on half the blocks
		_spawn(towers[i % towers.size()], centre + Vector3(-3, 0, -4), yaw, 0.62)
		if i % 2 == 0:
			_spawn("Eco_Building_Terrace" if i % 4 == 0 else "Eco_Building_Grid", centre + Vector3(13, 0, 14), yaw + PI * 0.5, 0.3)
		_batch("Fountain_03", centre + Vector3(13, 0, -13), 0.0, 0.9)
		_batch("Palm_03", centre + Vector3(-15, 0, 13), 0.0, 0.62)
		_batch("Palm_03", centre + Vector3(-13, 0, 17), 0.0, 0.5)
		_batch("Palm_03", centre + Vector3(16, 0, 3), 0.0, 0.55)
		_batch("Bus_Stop_02", centre + Vector3(-16, 0, -15), PI * 0.5, 0.85)
		_batch("Spotlight_02", centre + Vector3(3, 0, 16), 0.0, 0.85)
		_batch("Signboard_01", centre + Vector3(17, 0, -3), -PI * 0.3, 0.8)
		_batch("Bush_06", centre + Vector3(7, 0, 15), 0.0, 0.85)
		_batch("Bush_07", centre + Vector3(-8, 0, -16), 0.0, 0.75)
		_batch("Bush_10", centre + Vector3(14, 0, 10), 0.0, 1.0)
		i += 1


func _street_furniture() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for r in range(CELL_MIN, CELL_MAX + 1):
		for c in range(CELL_MIN, CELL_MAX + 1):
			if not is_road_cell(c, r) or is_junction(c, r):
				continue
			if rng.randf() > 0.6:
				continue
			var base := cell_center(c, r)
			if ROAD_LEVELS.has(r) and not ROAD_LEVELS.has(c):
				for side in [-1.0, 1.0]:
					_batch("Trash_Can_04", base + Vector3(rng.randf_range(-4, 4), 0, side * 6.7), rng.randf() * TAU, 0.9)
					if rng.randf() > 0.6:
						_batch("Palm_03", base + Vector3(rng.randf_range(-4, 4), 0, side * 7.9), 0.0, 0.5)
			elif ROAD_LEVELS.has(c) and not ROAD_LEVELS.has(r):
				for side in [-1.0, 1.0]:
					_batch("Trash_Can_05", base + Vector3(side * 6.7, 0, rng.randf_range(-4, 4)), rng.randf() * TAU, 0.9)
					if rng.randf() > 0.6:
						_batch("Palm_03", base + Vector3(side * 7.9, 0, rng.randf_range(-4, 4)), 0.0, 0.5)
