extends Node3D
## Shell: a bright tracer sphere that travels straight and checks hits manually
## (cheap and deterministic — no physics bodies needed at this scale).

var velocity := Vector3.ZERO
var damage := 1.0
var life := 2.4
var owner_tank: Node3D
var team := 0          # 0 = player, 1 = enemy
var radius := 0.9
var trail: Array[Node3D] = []


func setup(dir: Vector3, speed: float, dmg: float, from: Node3D, p_team: int, color: Color) -> void:
	velocity = dir.normalized() * speed
	damage = dmg
	owner_tank = from
	team = p_team
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	sm.radial_segments = 8
	sm.rings = 4
	body.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	body.material_override = mat
	add_child(body)
	var light := OmniLight3D.new()
	light.light_energy = 1.4
	light.omni_range = 5.0
	light.light_color = color
	add_child(light)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var step := velocity * delta
	global_position += step
	var raw: Variant = get_parent().get("tanks")
	if raw == null:
		return
	for t in (raw as Array):
		if t == null or not is_instance_valid(t) or not t.alive:
			continue
		if t == owner_tank:
			continue
		var tm: Variant = t.get("team")
		if tm != null and int(tm) == team:
			continue
		var d := Vector3(t.global_position.x, global_position.y, t.global_position.z).distance_to(t.global_position + Vector3(0, 1, 0))
		if Vector2(global_position.x - t.global_position.x, global_position.z - t.global_position.z).length() < float(t.get("radius", 2.2)) + radius:
			t.call("take_damage", damage, global_position)
			queue_free()
			return
