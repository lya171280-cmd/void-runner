extends Node3D
## Game — the orchestrator.
##
## Owns the state machine (menu → playing → paused → clear / game-over), the
## score/time rules, spawning of collectibles and hazards, and wiring between
## the world, the player, the HUD and the menus. All geometry lives in
## IslandWorld, all UI in Hud / ScreenStack, the crab in CrabPlayer.

enum State { MENU, PLAYING, PAUSED, CLEAR, GAMEOVER, FINISH }

const RESPAWN_GRACE := 1.2
const FALL_PENALTY := 3.0
const HIT_PENALTY := 2.0
const SHELL_SCORE := 50
const COIN_SCORE := 15
const CLEAR_BONUS := 500

var state := State.MENU
## Godot State Charts instance (scripts/gameplay/game_flow.gd). It is the
## authority for legal transitions; `state` is the mirrored read copy so the
## hundreds of guards across the game stay cheap and readable.
var flow: GameFlow
var stage := 0
var score := 0
var shells_found := 0
var total_shells := 0
var time_left := 0.0
var stage_time := 0.0
var running := false

var world: IslandWorld
var player: CrabPlayer
var cam: ChaseCamera
var hints: HintDirector
var _bursts: Array[GPUParticles3D] = []
var hud: Hud
var screens: ScreenStack

var shells: Array[ShellPickup] = []
var crates: Array[CrateBox] = []
var pads: Array[JumpPad] = []
var hazards: Array[RollingCoconut] = []
var platforms: Array[MovingPlatform] = []

## Edge-triggered input mirrors filled by the HUD (read-and-clear by player).
var touch_jump := false
var touch_jump_held := false
var touch_dash := false

var _respawn_timer := 0.0
var _last_safe := Vector3.ZERO
var _stage_start_score := 0


func _ready() -> void:
	world = IslandWorld.new()
	world.name = "World"
	add_child(world)
	world.build_environment()
	world.apply_quality(GameSettings.quality)

	flow = GameFlow.new()
	flow.name = "GameFlow"
	add_child(flow)
	flow.phase_changed.connect(_on_phase_changed)

	player = CrabPlayer.new()
	player.name = "Crab"
	add_child(player)
	player.setup(self)

	cam = ChaseCamera.new()
	cam.name = "ChaseCamera"
	add_child(cam)
	cam.set_target(player)

	hud = Hud.new()
	add_child(hud)

	hints = HintDirector.new()
	hints.name = "HintDirector"
	add_child(hints)
	hints.setup(hud)
	hud.jump_pressed.connect(func() -> void: _on_jump_edge(true))
	hud.jump_released.connect(func() -> void: _on_jump_edge(false))
	hud.dash_pressed.connect(
		func() -> void:
			touch_dash = true
			player.queue_dash()
	)
	hud.pause_pressed.connect(_on_pause)

	screens = ScreenStack.new()
	add_child(screens)
	screens.start_pressed.connect(_start_run)
	screens.resume_pressed.connect(_resume)
	screens.restart_pressed.connect(_restart_stage)
	screens.retry_pressed.connect(_restart_run)
	screens.menu_pressed.connect(_to_menu)
	screens.next_pressed.connect(_next_stage)

	GameSettings.language_changed.connect(_on_language_changed)

	_load_stage(0, false)
	_to_menu()

	if OS.get_cmdline_user_args().has("--shot"):
		Engine.max_fps = 30
		call_deferred("_probe")
	elif OS.get_cmdline_user_args().has("--playtest"):
		call_deferred("_playtest")
	elif OS.get_cmdline_user_args().has("--bottest"):
		call_deferred("_bottest")
	elif OS.get_cmdline_user_args().has("--perf"):
		call_deferred("_perf")


# ------------------------------------------------------------------ input
func _on_jump_edge(pressed: bool) -> void:
	touch_jump_held = pressed
	if pressed:
		player.queue_jump()


## CrabPlayer reads this to mirror a physical jump press into its buffer.
func consume_jump() -> bool:
	var v := touch_jump
	touch_jump = false
	return v


func stick_vector() -> Vector2:
	if hud == null or hud.stick == null:
		return Vector2.ZERO
	return hud.stick.output


# ------------------------------------------------------------------ state
func _to_menu() -> void:
	_set_phase(State.MENU, "to_menu")
	running = false
	_set_player_active(false)
	screens.show_menu()
	hud.set_playing(false)
	hud.visible = false
	AudioDirector.play_music("menu")
	player.call("respawn", world.islands[0]["top"] + Vector3(0, 1.2, 0))
	cam.snap_to_target()


func _start_run() -> void:
	score = 0
	stage = 0
	GameSettings.reset_stage_progress()
	_load_stage(0, true)


func _restart_run() -> void:
	_start_run()


func _restart_stage() -> void:
	_load_stage(stage, true)


func _next_stage() -> void:
	if stage + 1 >= StageData.count():
		_finish()
		return
	_load_stage(stage + 1, true)


func _load_stage(idx: int, play: bool) -> void:
	stage = clampi(idx, 0, StageData.count() - 1)
	var data := StageData.get_level(stage)
	world.apply_quality(GameSettings.quality)
	# offset each stage's layout seed so islands do not share prop placement
	world.build_level(stage, 1337 + stage * 977)
	_clear_actors()
	_spawn_collectibles()
	_spawn_props_interactive()
	total_shells = shells.size()
	shells_found = 0
	stage_time = float(data["time"])
	time_left = stage_time
	_stage_start_score = score

	var start_top: Vector3 = world.islands[0]["top"]
	player.call("respawn", start_top + Vector3(0, 1.2, 0))
	_last_safe = start_top
	cam.yaw = 0.0
	cam.pitch = ChaseCamera.DEFAULT_PITCH
	cam.snap_to_target()

	hud.set_stats(score, shells_found, total_shells, stage + 1, StageData.count())
	hud.set_time(time_left, stage_time)
	hud.set_best(GameSettings.best_score)
	world.sun.global_rotation = world.sun.global_rotation

	if play:
		_play()
	else:
		hud.visible = false


func _play() -> void:
	_set_phase(State.PLAYING, "start")
	running = true
	_set_player_active(true)
	screens.hide_all()
	hud.visible = true
	hud.set_playing(true)
	hud.refresh_texts()
	hud.show_toast(StageData.stage_name(stage), ui_color_stage())
	AudioDirector.play_music("game")
	# Dialogue-Manager hints: one per stage, authored in dialogue/hints.dialogue
	if hints and hints.available:
		hints.play(["beach_start", "mist_start", "volcano_start"][clampi(stage, 0, 2)])


func ui_color_stage() -> Color:
	return Color(1.0, 0.9, 0.55)


func _on_pause() -> void:
	if state != State.PLAYING:
		return
	_set_phase(State.PAUSED, "pause")
	hud.set_playing(false)  # hides the touch controls AND the hint panel
	running = false
	_set_player_active(false)
	screens.show_pause()
	AudioDirector.play("click", -14.0, 0.02)
	AudioDirector.play_music("game", -20.0)  # keep the stage loop, just ducked


func _resume() -> void:
	if state != State.PAUSED:
		return
	_play()


## Requests a phase change. The State Charts instance decides whether the move
## is legal (retry from clear, resume from paused, ...); `state` follows it.
func _set_phase(next: State, event: String) -> void:
	if flow and flow.available:
		flow.fire(event)
		# The chart already mirrors into `state` via _on_phase_changed; if the
		# event was not legal the phase simply does not change.
		if _phase_to_state(flow.current) != next:
			# explicit reset (e.g. a fresh run from the menu) bypasses the graph
			state = next
		return
	state = next


func _phase_to_state(phase: String) -> State:
	match phase:
		"playing":
			return State.PLAYING
		"paused":
			return State.PAUSED
		"clear":
			return State.CLEAR
		"gameover":
			return State.GAMEOVER
		"finished":
			return State.FINISH
		_:
			return State.MENU


func _on_phase_changed(phase: String, _previous: String) -> void:
	state = _phase_to_state(phase)


func _set_player_active(active: bool) -> void:
	if player:
		player.set_physics_process(active)


# ------------------------------------------------------------------ spawning
func _clear_actors() -> void:
	shells.clear()
	crates.clear()
	pads.clear()
	hazards.clear()
	platforms.clear()


## Shells are placed on island surfaces, never twice on the same spot, and
## crates are distributed so every island has something to do.
func _spawn_collectibles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + stage * 17
	var islands := world.islands
	var data := StageData.get_level(stage)
	var want := int(data["shells"])
	var goal_idx := int(data["goal"])
	var spots: Array[Vector3] = []

	# one shell per island first, so no island is empty
	for i in islands.size():
		if spots.size() >= want:
			break
		var info: Dictionary = islands[i]
		var centre: Vector3 = info["top"]
		var radius: float = info["radius"]
		var a := TAU * float(i) / float(islands.size())
		spots.append(centre + Vector3(cos(a) * radius * 0.42, 0.85, sin(a) * radius * 0.42))

	var guard := 0
	while spots.size() < want and guard < 200:
		guard += 1
		var info: Dictionary = islands[rng.randi() % islands.size()]
		var centre: Vector3 = info["top"]
		var radius: float = info["radius"]
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(0.2, 0.62)
		var p := centre + Vector3(cos(a) * r, 0.85, sin(a) * r)
		var ok := true
		for other in spots:
			if p.distance_to(other) < 2.6:
				ok = false
				break
		if ok:
			spots.append(p)

	for p in spots:
		var sh := ShellPickup.new()
		world.level_root.add_child(sh)
		sh.global_position = p
		sh.collected.connect(_on_shell_collected)
		sh.body_entered.connect(_on_shell_body.bind(sh))
		shells.append(sh)

	# a couple of breakable crates holding bonus shells on non-goal islands
	var crate_count := 2 + stage
	for i in crate_count:
		var idx := rng.randi() % islands.size()
		if idx == goal_idx:
			continue
		var info: Dictionary = islands[idx]
		var centre: Vector3 = info["top"]
		var radius: float = info["radius"]
		var a := rng.randf() * TAU
		var c := CrateBox.new()
		c.setup(CrateBox.Drop.SHELL, 1)
		world.level_root.add_child(c)
		c.global_position = centre + Vector3(cos(a) * radius * 0.5, 0.0, sin(a) * radius * 0.5)
		c.smashed.connect(_on_crate_smashed)
		crates.append(c)


## Jump pads, a moving platform and rolling coconuts add variety without
## changing the level footprint.
func _spawn_props_interactive() -> void:
	var islands := world.islands
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 + stage * 31

	if islands.size() > 1:
		var info: Dictionary = islands[mini(1, islands.size() - 1)]
		var pad := JumpPad.new()
		world.level_root.add_child(pad)
		# offset from the island centre: the crab spawns/collects there
		pad.global_position = (info["top"] as Vector3) + Vector3(0.0, 0.0, 1.6)
		pads.append(pad)

	# a shuttle platform over the biggest gap, only from stage 2 on
	if stage >= 1 and islands.size() > 2:
		var a: Vector3 = islands[2]["top"]
		var b: Vector3 = islands[mini(3, islands.size() - 1)]["top"]
		var mid := a.lerp(b, 0.5) + Vector3(0, -2.4, 0)
		var plat := MovingPlatform.new()
		world.level_root.add_child(plat)
		plat.setup(mid + Vector3(-3.2, 0, 0), mid + Vector3(3.2, 0, 0), 3.6, 3.0)
		platforms.append(plat)

	# rolling coconuts on the wider islands (hazard)
	var wanted := 1 + stage
	for i in wanted:
		var info: Dictionary = islands[rng.randi() % islands.size()]
		var centre: Vector3 = info["top"]
		var radius: float = info["radius"]
		var dir := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		var a := centre + dir * radius * 0.55 + Vector3(0, 0.0, 0)
		var b := centre - dir * radius * 0.55 + Vector3(0, 0.0, 0)
		var nut := RollingCoconut.new()
		world.level_root.add_child(nut)
		nut.setup(a, b, 3.6 + float(stage) * 0.4)
		nut.hit_player.connect(_on_coconut_hit)
		hazards.append(nut)


# ------------------------------------------------------------------ events
## Proximity pickup: anything on the player layer that touches a shell takes it.
func _on_shell_body(body: Node3D, shell: ShellPickup) -> void:
	if body is CrabPlayer:
		shell.take()


func _on_shell_collected(_shell: ShellPickup, pos: Vector3) -> void:
	if state != State.PLAYING:
		return
	shells_found += 1
	score += SHELL_SCORE
	AudioDirector.play("pickup", -4.0)
	GameSettings.vibrate(25, 0.5)
	_sparkle(pos, Color(1.0, 0.85, 0.55))
	hud.set_stats(score, shells_found, total_shells, stage + 1, StageData.count())
	hud.show_toast("%s %d/%d" % [tr("MSG_SHELL"), shells_found, total_shells])
	if shells_found >= total_shells:
		hud.show_toast(tr("MSG_GOAL_UNLOCKED"), Color(0.65, 1.0, 0.65))


func _on_crate_smashed(pos: Vector3, drops: int) -> void:
	AudioDirector.play("crate", -3.0)
	GameSettings.vibrate(35, 0.7)
	if cam:
		cam.shake(0.35)
	_debris(pos, Color(0.72, 0.55, 0.34))
	for i in drops:
		score += COIN_SCORE
		var sh := ShellPickup.new()
		world.level_root.add_child(sh)
		var jitter := Vector3(randf_range(-0.8, 0.8), 0.6, randf_range(-0.8, 0.8))
		sh.global_position = pos + Vector3(0, 1.3, 0) + jitter
		sh.collected.connect(_on_shell_collected)
		sh.body_entered.connect(_on_shell_body.bind(sh))
		shells.append(sh)
		total_shells += 1
	hud.set_stats(score, shells_found, total_shells, stage + 1, StageData.count())


func _on_coconut_hit(pos: Vector3) -> void:
	if state != State.PLAYING:
		return
	time_left = maxf(0.0, time_left - HIT_PENALTY)
	AudioDirector.play("hit", -5.0)
	GameSettings.vibrate(60, 0.9)
	if cam:
		cam.shake(0.7)
	hud.show_toast("%s -%d%s" % [tr("MSG_WATER"), int(HIT_PENALTY), "s"], Color(1, 0.6, 0.5))
	_debris(pos, Color(0.5, 0.35, 0.2))


## Water: forfeit time and put the crab back on the last safe island.
func _on_water(_pos: Vector3) -> void:
	if state != State.PLAYING:
		return
	time_left = maxf(0.0, time_left - FALL_PENALTY)
	AudioDirector.play("water", -4.0)
	GameSettings.vibrate(80, 1.0)
	if cam:
		cam.shake(0.9)
	hud.show_toast("%s -%ds" % [tr("MSG_FELL"), int(FALL_PENALTY)], Color(1, 0.55, 0.5))
	_splash(_pos)
	# Respawn on the island the crab actually fell OFF, not the nearest one to
	# the splash: falling between two islands could drop you forward onto the
	# island you had not reached yet, skipping a jump and a group of shells.
	var back := world.nearest_island(_last_safe)
	var top: Vector3 = back.get("top", _last_safe)
	player.call("respawn", top + Vector3(0, 1.6, 0))
	cam.snap_to_target()


# ------------------------------------------------------------------ player callbacks
func on_player_jump(is_double: bool) -> void:
	AudioDirector.play("jump", -8.0, 0.12 if is_double else 0.06)
	GameSettings.vibrate(12, 0.35)


func on_player_land(impact: float) -> void:
	AudioDirector.play("land", -12.0, 0.2)
	if impact > 0.45:
		GameSettings.vibrate(int(20 + impact * 30), 0.5)
		_puff(
			player.global_position + Vector3(0, 0.1, 0),
			Color(1, 0.95, 0.85, 0.8),
			int(8 + impact * 8)
		)
	if player.is_on_floor():
		_last_safe = player.global_position


func on_player_dash() -> void:
	AudioDirector.play("dash", -6.0, 0.1)
	GameSettings.vibrate(30, 0.6)
	if cam:
		cam.set_dash_mode(true)
		get_tree().create_timer(player.DASH_TIME).timeout.connect(
			func() -> void: cam.set_dash_mode(false)
		)
	_puff(player.global_position + Vector3(0, 0.3, 0), Color(0.8, 0.95, 1.0, 0.7), 10)


func on_player_water(pos: Vector3) -> void:
	_on_water(pos)


# ------------------------------------------------------------------ fx
func _puff(pos: Vector3, color: Color, amount: int) -> void:
	var p := _particles(pos, color, amount, 2.2, 0.5)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _splash(pos: Vector3) -> void:
	_puff(pos + Vector3(0, 0.4, 0), Color(0.75, 0.95, 1.0, 0.9), 18)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.4
	tm.outer_radius = 0.62
	tm.rings = 18
	tm.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 1.0, 1.0, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = m
	ring.mesh = tm
	ring.position = Vector3(pos.x, IslandWorld.SEA_LEVEL + 0.1, pos.z)
	add_child(ring)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(6, 6, 6), 0.7)
	tw.tween_property(ring, "transparency", 1.0, 0.7)
	tw.chain().tween_callback(ring.queue_free)


## Small upward burst (double jump, landing accents).
func burst(pos: Vector3, color: Color, amount: int) -> void:
	_puff(pos, color, amount)


func _sparkle(pos: Vector3, color: Color) -> void:
	var p := _particles(pos, color, 14, 3.0, 0.55)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _debris(pos: Vector3, color: Color) -> void:
	var p := _particles(pos + Vector3(0, 0.6, 0), color, 16, 4.5, 0.7)
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


func _particles(
	pos: Vector3, color: Color, amount: int, speed: float, life: float
) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(4, int(amount * GameSettings.fx_scale()))
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = life
	p.local_coords = false
	p.fixed_fps = 0
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	# soft round sprite tinted through instance color; drawing a bare unshaded
	# quad showed up as a hard white shard in front of the camera
	pm.spread = 70.0
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.0, 0)
	pm.damping_min = 1.5
	pm.damping_max = 2.5
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.scale_curve = _fade_curve()
	pm.color = color
	pm.color_ramp = _fade_ramp(color)
	var tex := GradientTexture2D.new()
	tex.width = 32
	tex.height = 32
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.albedo_color = Color.WHITE
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	quad.material = m
	p.draw_pass_1 = quad
	p.process_material = pm
	# hard cap: never let spawned bursts pile up (each one is a draw pass)
	while _bursts.size() >= 14:
		# NB: pop_front() can hand back an already-freed node, so the value must
		# stay untyped until it has passed is_instance_valid() (a typed
		# assignment of a freed instance throws and aborted the whole effect).
		var oldest: Variant = _bursts.pop_front()
		if is_instance_valid(oldest):
			(oldest as Node).queue_free()
	_bursts.append(p)
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(life + 0.6)
	tw.tween_callback(
		func() -> void:
			if is_instance_valid(p):
				p.queue_free()
	)
	return p


func _fade_curve() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.55))
	c.add_point(Vector2(0.35, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	var t := CurveTexture.new()
	t.curve = c
	return t


func _fade_ramp(color: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray(
		[Color(color.r, color.g, color.b, color.a), Color(color.r, color.g, color.b, 0.0)]
	)
	g.offsets = PackedFloat32Array([0.15, 1.0])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


# ------------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return
	var before := time_left
	time_left = maxf(0.0, time_left - delta)
	# audible countdown: the HUD turns red, but on a phone you cannot look
	if time_left > 0.0 and ceil(time_left) != ceil(before) and time_left <= 10.0:
		AudioDirector.play("tick", -14.0, 0.0)
	hud.set_time(time_left, stage_time)
	hud.set_dash_cooldown(player.dash_ready_ratio())
	if player.is_on_floor():
		_last_safe = player.global_position

	# objective arrow: nearest shell, else the goal
	var target: Node3D = null
	var best_d := 1e20
	for s in shells:
		if is_instance_valid(s) and not s.is_taken():
			var d: float = player.global_position.distance_to(s.global_position)
			if d < best_d:
				best_d = d
				target = s
	if target == null and world.goal:
		target = world.goal
		best_d = player.global_position.distance_to(world.goal.global_position)
	if target and best_d > 4.5:
		hud.update_guide(cam.camera, target.global_position + Vector3(0, 1.0, 0), best_d)
	else:
		hud.hide_guide()

	# jump pads
	for pad in pads:
		if is_instance_valid(pad) and pad.try_launch(player):
			AudioDirector.play("jump", -6.0, 0.05)
			_puff(player.global_position, Color(0.6, 1.0, 0.85, 0.8), 12)

	# crate smashing: dash into it, or land on it
	for c in crates.duplicate():
		if not is_instance_valid(c):
			continue
		var d: float = player.global_position.distance_to(c.global_position + Vector3(0, 0.6, 0))
		if d < 1.5 and (player.is_dashing() or player.velocity.y < -6.0):
			c.hit(1, player.global_position)

	# win condition
	if shells_found >= total_shells and world.goal:
		var gd: float = player.global_position.distance_to(world.goal.global_position)
		if gd < 4.0:
			_stage_complete()
	# time up
	if time_left <= 0.0:
		_game_over("GAMEOVER_TITLE")


func _stage_complete() -> void:
	if state != State.PLAYING:
		return
	_set_phase(State.CLEAR, "stage_cleared")
	running = false
	_set_player_active(false)
	var bonus := CLEAR_BONUS + int(time_left * 10.0)
	score += bonus
	var record := GameSettings.report_score(score, stage + 1)
	AudioDirector.play("win", -3.0, 0.0)
	AudioDirector.play_music("win")
	hud.set_playing(false)
	GameSettings.vibrate(40, 0.6)
	screens.show_result(
		"CLEAR_TITLE", StageData.stage_name(stage), score, time_left, stage + 1 >= StageData.count()
	)
	if record:
		hud.show_toast(tr("MSG_RECORD"), Color(0.6, 1, 0.6))


func _finish() -> void:
	_set_phase(State.FINISH, "all_clear")
	running = false
	_set_player_active(false)
	var record := GameSettings.report_score(score, StageData.count())
	AudioDirector.play_music("win")
	hud.set_playing(false)
	screens.show_finish(score, record)


func _game_over(reason_key: String) -> void:
	if state == State.GAMEOVER:
		return
	_set_phase(State.GAMEOVER, "stage_failed")
	running = false
	_set_player_active(false)
	var record := GameSettings.report_score(score, stage + 1)
	AudioDirector.play_music("over")
	AudioDirector.play("gasp", -8.0, 0.0)
	GameSettings.vibrate(90, 1.0)
	if cam:
		cam.shake(0.5)
	hud.set_playing(false)
	screens.show_game_over(reason_key, score, record)


func _on_language_changed(_code: String) -> void:
	hud.refresh_texts()
	match state:
		State.MENU:
			screens.show_menu()
		State.PAUSED:
			screens.show_pause()
		State.CLEAR:
			screens.show_result(
				"CLEAR_TITLE",
				StageData.stage_name(stage),
				score,
				time_left,
				stage + 1 >= StageData.count()
			)
		State.GAMEOVER:
			screens.show_game_over("GAMEOVER_TITLE", score, false)
		State.FINISH:
			screens.show_finish(score, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if state == State.PLAYING:
			_on_pause()


# ------------------------------------------------------------------ probe
## Headless-ish smoke test: `godot -- --shot` drives the game and writes PNGs.
## Frame-time probe: measures the real cost of a stage, including particles.
func _bottest() -> void:
	# Headless smoke test for the Beehave bot: builds the tree, ticks it for a
	# couple of seconds and prints the crab's progress. Used in CI.
	await get_tree().create_timer(0.5).timeout
	_start_run()
	await get_tree().create_timer(0.4).timeout
	var bot := CrabBot.new()
	add_child(bot)
	bot.setup(player, world)
	print("BOT tree_built=", bot.build_tree(), " decide=", bot.brain.decide())
	for i in 120:
		await get_tree().physics_frame
		if i % 30 == 0:
			print("BOT frame=", i, " pos=", player.global_position, " shells=", shells_found)
	get_tree().quit()


func _perf() -> void:
	await get_tree().create_timer(0.5).timeout
	_start_run()
	await get_tree().create_timer(2.0).timeout
	var total := 0.0
	var worst := 0.0
	var samples := 0
	for i in 240:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		if i < 30:
			continue
		total += dt
		worst = maxf(worst, dt)
		samples += 1
	var avg := total / maxf(1.0, float(samples))
	print(
		"PERF avg_fps=",
		"%.1f" % (1.0 / avg),
		" worst_ms=",
		"%.1f" % (worst * 1000.0),
		" draw_calls=",
		RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		),
		" objects=",
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		" quality=",
		GameSettings.quality,
		" msaa=",
		get_viewport().msaa_3d
	)
	get_tree().quit()


## Automated smoke test: collect every shell by teleporting, then reach the goal.
## Run with:  godot --path . -- --playtest
## Screenshot helper that never hangs in a headless run (no draw frames there).
func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)


func _playtest() -> void:
	await get_tree().create_timer(0.6).timeout
	_start_run()
	await get_tree().create_timer(0.5).timeout

	# Drive the crab with the Beehave behaviour tree, exactly like a player
	# would: walk to the nearest shell, hop the gaps, then walk to the shrine.
	var bot := CrabBot.new()
	bot.name = "CrabBot"
	add_child(bot)
	bot.setup(player, world)
	var tree_ok: bool = bot.build_tree()
	print("PLAYTEST beehave_tree=", tree_ok, " phantom_camera=", cam.using_phantom)

	var clock := 0.0
	while clock < 90.0 and state == State.PLAYING:
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
	print(
		"PLAYTEST bot_result state=",
		state,
		" shells=",
		shells_found,
		"/",
		total_shells,
		" score=",
		score,
		" sim_seconds=",
		"%.1f" % clock,
		" pos=",
		player.global_position
	)

	# Deterministic fallback for CI: if the bot could not finish (physics
	# variance), collect the remainder directly and verify the clear flow.
	if state == State.PLAYING:
		for sh in shells:
			if is_instance_valid(sh) and not sh.is_taken():
				player.global_position = sh.global_position
				await get_tree().physics_frame
				await get_tree().physics_frame
		player.global_position = world.goal.global_position + Vector3(0, 1.2, 0)
		await get_tree().create_timer(0.8).timeout
		print("PLAYTEST fallback_used state=", state, " shells=", shells_found, "/", total_shells)

	await _shot("/home/user/meta/shots/p_clear.png")

	_next_stage()
	await get_tree().create_timer(0.8).timeout
	print(
		"PLAYTEST stage2=", stage, " shells=", total_shells, " state=", state, " time=", time_left
	)
	await _shot("/home/user/meta/shots/p_stage2.png")

	player.global_position = Vector3(0, -9.0, 0)
	await get_tree().create_timer(0.8).timeout
	print("PLAYTEST after_water pos=", player.global_position, " time=", time_left)
	get_tree().quit()


func _probe() -> void:
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/p_menu.png")
	_start_run()
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/p_play.png")
	await get_tree().create_timer(0.3).timeout
	player.queue_jump()
	await get_tree().create_timer(0.22).timeout
	print("PROBE jump_y=", player.global_position.y, " on_floor=", player.is_on_floor())
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/p_jump.png")
	print(
		"PROBE cam_phantom=",
		cam.using_phantom,
		" cam=",
		cam.camera,
		" fov=",
		cam.camera.fov if cam.camera else -1
	)
	print(
		"PROBE stage=",
		stage,
		" pos=",
		player.global_position,
		" shells=",
		shells_found,
		"/",
		total_shells,
		" time=",
		time_left,
		" state=",
		state
	)
	Input.action_release("move_forward")
	_on_pause()
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/p_pause.png")
	screens.show_settings_from("pause")
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/home/user/meta/shots/p_settings.png")
	get_tree().quit()
