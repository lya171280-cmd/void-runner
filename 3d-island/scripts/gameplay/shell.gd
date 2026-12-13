class_name ShellPickup
extends Area3D
## A collectible shell: bobs, spins, sparkles, and can only be counted once.
##
## Counting is guarded by `_taken`, so two overlapping frames (or two bodies
## touching at the same time) can never award the shell twice — that was the
## cause of the 0/7 counter sometimes jumping or stalling.
##
## FIX (v1.2.1): the pickup sphere was a magnet. A 1.9 m radius around a shell
## that bobs ~0.85 m over the sand also swallowed the next island's shells and
## pulled them in through crates, so the crab collected things it never touched.
## Small shells now use a tight, centred sphere, while the larger crate-drop
## pickup keeps the generous radius on purpose (it must be grabbable while the
## crab is dashing past).

signal collected(shell: ShellPickup, global_pos: Vector3)

var _taken := false
var _bob := 0.0
var _base_y := 0.0
var _mesh: Node3D
var _spark: GPUParticles3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # player only
	monitoring = true
	monitorable = false
	_bob = randf() * TAU
	_build()


func _build() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.15
	shape.shape = sphere
	# centred on the shell's *visual* height (mesh bobs at ~0.95 m), so picking a
	# shell up means touching it — not merely walking near the sand below it
	shape.position = Vector3(0, 0.9, 0)
	add_child(shape)

	_mesh = Node3D.new()
	add_child(_mesh)

	# stylised shell built from primitives: keeps the poly budget tiny and the
	# silhouette readable from the game camera
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.62
	sm.height = 0.74
	sm.radial_segments = 14
	sm.rings = 8
	sm.is_hemisphere = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.66, 0.78)
	mat.roughness = 0.35
	mat.metallic = 0.1
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.62)
	mat.emission_energy_multiplier = 0.8
	mat.rim_enabled = true
	mat.rim = 0.6
	sm.material = mat
	body.mesh = sm
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.add_child(body)

	# ridges: all seven ribs in one MultiMesh = one draw call instead of seven
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.05, 0.46)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.84, 0.90)
	rm.roughness = 0.4
	bm.material = rm
	var ribs := MultiMesh.new()
	ribs.transform_format = MultiMesh.TRANSFORM_3D
	ribs.mesh = bm
	ribs.instance_count = 7
	for i in 7:
		var a := PI * float(i) / 6.0 - PI * 0.42
		var xf := Transform3D(
			Basis(Vector3.UP, a), Vector3(sin(a) * 0.26, 0.28 - absf(cos(a)) * 0.05, cos(a) * 0.26)
		)
		ribs.set_instance_transform(i, xf)
	var rib_node := MultiMeshInstance3D.new()
	rib_node.multimesh = ribs
	rib_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.add_child(rib_node)

	# a flat glow disc under the shell so it is findable on pale sand.
	# (A torus here rendered edge-on as a grey shard — it read as a glitch.)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.85
	dm.bottom_radius = 0.85
	dm.height = 0.02
	dm.radial_segments = 20
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.86, 0.6, 0.5)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.8, 0.45)
	gm.emission_energy_multiplier = 0.9
	dm.material = gm
	disc.mesh = dm
	disc.position.y = -0.95
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	_base_y = global_position.y


func _physics_process(delta: float) -> void:
	_bob += delta * 2.2
	if _mesh:
		_mesh.position.y = 0.95 + sin(_bob) * 0.20
		_mesh.rotation.y += delta * 1.9
		var s := 1.0 + sin(_bob * 2.0) * 0.04
		_mesh.scale = Vector3(s, 1.0 / s, s)


## Called by Game.gd through an area signal — safe to call repeatedly.
func take() -> bool:
	if _taken:
		return false
	_taken = true
	set_deferred("monitoring", false)
	collected.emit(self, global_position + Vector3(0, 0.9, 0))
	_pop()
	return true


func _pop() -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_mesh, "scale", Vector3(1.9, 1.9, 1.9), 0.18)
	tw.tween_property(_mesh, "position:y", 1.7, 0.18)
	tw.chain().tween_callback(queue_free)


func is_taken() -> bool:
	return _taken
