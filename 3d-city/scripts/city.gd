extends Node3D
## City block builder — everything here comes from the Cartoon City pack in
## FAB_ASSETS_VAULT: 15x15 road tiles, eco towers, palms, fountains, bus stops,
## spotlights, trash cans and traffic lights.
##
## Grid: 9 x 9 cells, cell 0 = world origin. Avenues on rows/cols 0, 4, 8.
## Blocks between them are filled with towers, palms and street props.

const TILE := 15.0
const CELL_MIN := -8
const CELL_MAX := 8
const AVENUE_STEP := 4
const ROAD_LEVELS := [-8, -4, 0, 4, 8]
const ROAD_HALF := 4.6          # drivable half-width from the road centre line
const CURB := 7.0               # beyond this it is sidewalk / block interior

var road_cells: Array[Vector2i] = []
var junction_cells: Array[Vector2i] = []


func build() -> void:
	_ground()
	_roads()
	_blocks()
	_street_furniture()
	_mark_junctions()


func cell_center(c: int, r: int) -> Vector3:
	return Vector3(c * TILE, 0, r * TILE)


func is_road_cell(c: int, r: int) -> bool:
	return ROAD_LEVELS.has(c) or ROAD_LEVELS.has(r)


func is_junction(c: int, r: int) -> bool:
	return ROAD_LEVELS.has(c) and ROAD_LEVELS.has(r)


func world_to_cell(x: float, z: float) -> Vector2i:
	return Vector2i(int(round(x / TILE)), int(round(z / TILE)))


func on_road(x: float, z: float) -> bool:
	## true while the point is inside the asphalt (not on the pavement)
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


# ---------------------------------------------------------------- ground
func _ground() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 340.0
	disc.bottom_radius = 340.0
	disc.height = 1.0
	disc.radial_segments = 48
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.33, 0.34, 0.32)
	mat.roughness = 1.0
	disc.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = disc
	mi.position = Vector3(0, -0.55, 0)
	add_child(mi)


# ---------------------------------------------------------------- roads
func _spawn(model: String, pos: Vector3, yaw := 0.0, s := 1.0) -> Node3D:
	var holder := Node3D.new()
	var art := (load("res://assets/models/city/%s.glb" % model) as PackedScene).instantiate() as Node3D
	holder.add_child(art)
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * s
	add_child(holder)
	return holder


func _roads() -> void:
	# plain asphalt tiles for junctions, striped tiles for straights
	for r in range(CELL_MIN, CELL_MAX + 1):
		for c in range(CELL_MIN, CELL_MAX + 1):
			if not is_road_cell(c, r):
				continue
			var p := cell_center(c, r)
			if is_junction(c, r):
				_spawn("road_003", p)
				junction_cells.append(Vector2i(c, r))
			else:
				var model := "road_001" if rng_pick(c, r) % 2 == 0 else "road_009"
				_spawn(model, p)
				road_cells.append(Vector2i(c, r))


func rng_pick(a: int, b: int) -> int:
	return abs(a * 7 + b * 13)


func _mark_junctions() -> void:
	# traffic lights on the four corners of every 4-way crossing
	var yaw := 0.0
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
			yaw = corners[k][1]
			_spawn("traffic_light_001" if k % 2 == 0 else "traffic_light_002", base + off, yaw)


# ---------------------------------------------------------------- blocks
const BLOCK_HALF := 20.0        # buildings stay inside this radius of a block centre
const DRIVE_HALF := 7.15         # asphalt + pavement the car may use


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
		_spawn(towers[i % towers.size()], centre + Vector3(-3, 0, -4), yaw, 0.62)
		_spawn(towers[(i + 1) % towers.size()], centre + Vector3(11, 0, 12), yaw + PI * 0.5, 0.34)
		# plaza dressing, all kept inside the block so it never juts into the lanes
		_spawn("Fountain_03", centre + Vector3(13, 0, -13), 0.0, 0.9)
		_spawn("Palm_03", centre + Vector3(-15, 0, 13), 0.0, 0.62)
		_spawn("Palm_03", centre + Vector3(-13, 0, 17), 0.0, 0.5)
		_spawn("Palm_03", centre + Vector3(16, 0, 3), 0.0, 0.55)
		_spawn("Bus_Stop_02", centre + Vector3(-16, 0, -15), PI * 0.5, 0.85)
		_spawn("Spotlight_02", centre + Vector3(3, 0, 16), 0.0, 0.85)
		_spawn("Signboard_01", centre + Vector3(17, 0, -3), -PI * 0.3, 0.8)
		_spawn("Bush_06", centre + Vector3(7, 0, 15), 0.0, 0.85)
		_spawn("Bush_07", centre + Vector3(-8, 0, -16), 0.0, 0.75)
		_spawn("Bush_10", centre + Vector3(14, 0, 10), 0.0, 1.0)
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
					_spawn("Trash_Can_04", base + Vector3(rng.randf_range(-4, 4), 0, side * 6.7), rng.randf() * TAU, 0.9)
					if rng.randf() > 0.6:
						_spawn("Palm_03", base + Vector3(rng.randf_range(-4, 4), 0, side * 7.9), 0.0, 0.5)
			elif ROAD_LEVELS.has(c) and not ROAD_LEVELS.has(r):
				for side in [-1.0, 1.0]:
					_spawn("Trash_Can_05", base + Vector3(side * 6.7, 0, rng.randf_range(-4, 4)), rng.randf() * TAU, 0.9)
					if rng.randf() > 0.6:
						_spawn("Palm_03", base + Vector3(side * 7.9, 0, rng.randf_range(-4, 4)), 0.0, 0.5)
