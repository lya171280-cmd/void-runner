extends Node2D
## Game — the arena: spawning, waves, boss, power-ups, score, screen shake, HUD.

signal game_over

const VW := 960.0   # UI design box
const VH := 540.0
const SAFE_TOP := 118.0   # keep the action clear of the HUD + notch area
const SAFE_BOTTOM := 26.0
const EDGE_SCROLL := 44.0

var player: Node2D
var stars: Starfield
var camera: Camera2D
var bounds := Rect2(0, 0, 960, 540)


func arena() -> Rect2:
	## Real playfield in screen space: full width of the device, inside the safe top/bottom.
	var vp := get_viewport().get_visible_rect().size
	return Rect2(0, SAFE_TOP, vp.x, maxf(240.0, vp.y - SAFE_TOP - SAFE_BOTTOM))
var hud: CanvasLayer
var rng := RandomNumberGenerator.new()

var wave: int = 1
var running: bool = false
var wave_active: bool = false
var spawn_t: float = 0.0
var wave_t: float = 0.0
var to_spawn: int = 0
var spawn_gap: float = 1.0
var spawn_pool: Array[String] = []
var boss_alive: bool = false
var shake: float = 0.0
var shake_offset: Vector2 = Vector2.ZERO
var time_scale: float = 1.0
var powerup_t: float = 0.0
var elapsed: float = 0.0
var banner_t: float = 0.0
var gem_t: float = 0.0

# HUD nodes
var hud_layer: CanvasLayer
var score_label: Label
var wave_label: Label
var combo_label: Label
var shield_label: Label
var rapid_label: Label
var triple_label: Label
var lives_box: HBoxContainer
var bombs_box: HBoxContainer
var banner_label: Label
var sub_banner: Label
var banner_panel: PanelContainer
var edge_arrows: Array = []
var boss_bar_bg: ColorRect
var boss_bar: ColorRect
var boss_label: Label
var powerup_bar: HBoxContainer
var fps_label: Label
var bomb_btn: Button
# touch controls
var pad_center: Vector2 = Vector2.ZERO
var knob_pos: Vector2 = Vector2.ZERO
var knob: TextureRect
var pad_touch_id: int = -1
var pad_vec: Vector2 = Vector2.ZERO
var stick_mode: bool = true
const PAD_RADIUS := 62.0


func _input(event: InputEvent) -> void:
	## Virtual thumb-stick: the ship follows the stick offset instead of the finger.
	if not GameState.ios or not stick_mode or player == null or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and pad_touch_id < 0 and _in_pad_zone(st.position):
			pad_touch_id = st.index
			_set_pad(st.position)
		elif not st.pressed and st.index == pad_touch_id:
			pad_touch_id = -1
			pad_vec = Vector2.ZERO
			player.set("drag_active", false)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == pad_touch_id:
			_set_pad(sd.position)


func _in_pad_zone(p: Vector2) -> bool:
	var vp := get_viewport().get_visible_rect().size
	return p.x < vp.x * 0.55 and p.y > arena().position.y + 20.0


func _set_pad(finger: Vector2) -> void:
	var d := (finger - pad_center) / PAD_RADIUS
	pad_vec = d.limit_length(1.0)
	if knob:
		knob_pos = pad_center + pad_vec * PAD_RADIUS - knob.size * 0.5
		knob.position = knob_pos
	if player and is_instance_valid(player):
		player.set("stick", pad_vec)
		player.set("drag_active", false)


func _ready() -> void:
	add_to_group("main")
	rng.randomize()
	_build()
	start()


func _build() -> void:
	stars = Starfield.new()
	add_child(stars)

	var vp_size := get_viewport().get_visible_rect().size
	camera = Camera2D.new()
	camera.position = vp_size * 0.5
	camera.zoom = Vector2(1.0, 1.0)
	camera.ignore_rotation = true
	add_child(camera)

	player = load("res://scenes/player.tscn").instantiate()
	var vp := get_viewport().get_visible_rect().size
	player.position = Vector2(vp.x * 0.5, vp.y * 0.78)
	add_child(player)
	player.died.connect(_on_player_died)
	player.stats_changed.connect(_refresh_stats)

	_build_hud()


# ------------------------------------------------------------------ HUD
func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	var top := HBoxContainer.new()
	top.position = Vector2(18, 12)
	top.size = Vector2(get_viewport().get_visible_rect().size.x - 36, 60)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", -2)
	top.add_child(left)
	var score_title := Assets.label(GameState.tr2("score"), 15, Assets.palette["cyan"])
	left.add_child(score_title)
	score_label = Assets.label("0", 34, Color.WHITE, true)
	left.add_child(score_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(center)
	wave_label = Assets.label("", 20, Assets.palette["yellow"], true)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	center.add_child(wave_label)
	combo_label = Assets.label("", 17, Assets.palette["pink"], true)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	center.add_child(combo_label)

	# lives + bombs (right, using Kenney life icons)
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	top.add_child(right)
	lives_box = HBoxContainer.new()
	lives_box.add_theme_constant_override("separation", 2)
	right.add_child(lives_box)
	bombs_box = HBoxContainer.new()
	bombs_box.add_theme_constant_override("separation", 2)
	right.add_child(bombs_box)

	# status chips (shield/rapid/triple)
	var chips := HBoxContainer.new()
	chips.position = Vector2(18, 78)
	chips.add_theme_constant_override("separation", 10)
	root.add_child(chips)
	shield_label = _chip(chips, "ui/pu_shield.png" if false else "pu_shield.png", Assets.palette["cyan"])
	rapid_label = _chip(chips, "pu_rapid.png", Assets.palette["green"])
	triple_label = _chip(chips, "pu_triple.png", Assets.palette["yellow"])

	# power-up legend (bottom-left) — desktop only, phones get the live chips above
	powerup_bar = HBoxContainer.new()
	if GameState.ios:
		powerup_bar.visible = false
	powerup_bar.position = Vector2(18, get_viewport().get_visible_rect().size.y - 54)
	powerup_bar.add_theme_constant_override("separation", 4)
	root.add_child(powerup_bar)
	for n in ["pu_shield.png", "pu_rapid.png", "pu_triple.png", "pu_life.png", "badge_bolt.png"]:
		var ic := TextureRect.new()
		ic.texture = Assets.t(n)
		ic.custom_minimum_size = Vector2(30, 30)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color(1, 1, 1, 0.75)
		powerup_bar.add_child(ic)

	# boss health bar
	boss_bar_bg = ColorRect.new()
	boss_bar_bg.color = Color(0, 0, 0, 0.6)
	boss_bar_bg.size = Vector2(520, 16)
	var vpw := get_viewport().get_visible_rect().size.x
	boss_bar_bg.position = Vector2((vpw - 520) * 0.5, 96)
	boss_bar_bg.visible = false
	root.add_child(boss_bar_bg)
	boss_bar = ColorRect.new()
	boss_bar.color = Assets.palette["pink"]
	boss_bar.size = Vector2(520, 16)
	boss_bar.position = boss_bar_bg.position
	boss_bar.visible = false
	root.add_child(boss_bar)
	boss_label = Assets.label(GameState.tr2("boss"), 18, Color.WHITE, true)
	boss_label.position = Vector2((vpw - 520) * 0.5, 68)
	boss_label.size = Vector2(520, 24)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.visible = false
	root.add_child(boss_label)

	# big centered banner
	banner_panel = PanelContainer.new()
	var sb := Assets.panel_style(Color(0.05, 0.08, 0.2, 0.72), Assets.palette["cyan"])
	banner_panel.add_theme_stylebox_override("panel", sb)
	banner_panel.position = Vector2((vpw - 640) * 0.5, 150)
	banner_panel.size = Vector2(640, 100)
	banner_panel.modulate.a = 0.0
	root.add_child(banner_panel)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_panel.add_child(bv)
	banner_label = Assets.label("", 40, Color.WHITE, true)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(banner_label)
	sub_banner = Assets.label("", 20, Assets.palette["cyan"])
	sub_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(sub_banner)

	# pause button (bottom-right, touch friendly)
	var pause_btn := Button.new()
	pause_btn.text = "II"
	var vp2 := get_viewport().get_visible_rect().size
	pause_btn.position = Vector2(vp2.x - 62, vp2.y - 62)
	pause_btn.custom_minimum_size = Vector2(48, 44)
	pause_btn.size = Vector2(48, 44)
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.add_theme_font_size_override("font_size", 20)
	var main_node := get_parent()
	if main_node != null and main_node.has_method("pause_game"):
		pause_btn.pressed.connect(main_node.pause_game)
	root.add_child(pause_btn)

	# ---- touch controls (phones): thumb pad bottom-left, bomb bottom-right
	if GameState.ios:
		var pad_holder := Control.new()
		pad_holder.name = "TouchPad"
		pad_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(pad_holder)

		var base := TextureRect.new()
		base.texture = Assets.t("shield_ring.png")
		base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		base.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		base.size = Vector2(168, 168)
		base.position = Vector2(12, vp2.y - 194)
		base.modulate = Color(0.45, 0.9, 1.0, 0.42)
		base.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad_holder.add_child(base)

		knob = TextureRect.new()
		knob.texture = Assets.glow(Color("8ff6ff"), 1.0)
		knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		knob.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		knob.size = Vector2(62, 62)
		knob.modulate = Color(1, 1, 1, 0.75)
		knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad_holder.add_child(knob)
		pad_center = base.position + base.size * 0.5
		knob_pos = pad_center - knob.size * 0.5
		knob.position = knob_pos

		bomb_btn = Button.new()
		bomb_btn.text = "BOMB"
		bomb_btn.custom_minimum_size = Vector2(100, 78)
		bomb_btn.size = Vector2(100, 78)
		bomb_btn.position = Vector2(vp2.x - 168, vp2.y - 108)
		bomb_btn.focus_mode = Control.FOCUS_NONE
		bomb_btn.add_theme_font_size_override("font_size", 17)
		bomb_btn.modulate = Color(1, 1, 1, 0.85)
		bomb_btn.pressed.connect(func() -> void:
			if player and is_instance_valid(player) and player.has_method("use_bomb"):
				if player.use_bomb():
					_refresh_stats()
		)
		root.add_child(bomb_btn)

	# off-screen enemy indicators
	for i in 9:
		var arrow := Sprite2D.new()
		arrow.texture = Assets.t("fx_star1.png")
		arrow.z_index = 40
		arrow.visible = false
		add_child(arrow)
		edge_arrows.append(arrow)


func _chip(parent: Node, icon: String, color: Color) -> Label:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 4)
	parent.add_child(holder)
	var ic := TextureRect.new()
	ic.texture = Assets.t(icon)
	ic.custom_minimum_size = Vector2(26, 26)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	holder.add_child(ic)
	var l := Assets.label("", 17, color, true)
	holder.add_child(l)
	holder.visible = false
	return l


func _refresh_stats() -> void:
	if player == null or not is_instance_valid(player):
		return
	for c in lives_box.get_children():
		c.queue_free()
	var shown := mini(player.lives, 5)
	for i in shown:
		var ic := TextureRect.new()
		ic.texture = Assets.t("ui/life.png")
		ic.custom_minimum_size = Vector2(30, 24)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lives_box.add_child(ic)
	if player.lives > 5:
		var more := Assets.label("x" + str(player.lives), 18, Color.WHITE, true)
		lives_box.add_child(more)
	for c in bombs_box.get_children():
		c.queue_free()
	for i in mini(player.bombs, 5):
		var ic := TextureRect.new()
		ic.texture = Assets.t("badge_bolt.png")
		ic.custom_minimum_size = Vector2(24, 24)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bombs_box.add_child(ic)


# ------------------------------------------------------------------ lifecycle
func start() -> void:
	GameState.reset_run()
	wave = 1
	elapsed = 0.0
	running = true
	stars.set_intensity(1.0)
	_refresh_stats()
	_hud_refresh()
	set_banner(GameState.tr2("wave") + " 1", GameState.tr2("level") + " 1", 1.6)
	_start_wave(1)
	Sfx.play_music("music_game")


func _start_wave(n: int) -> void:
	wave = n
	GameState.wave = n
	wave_active = true
	wave_t = 0.0
	boss_alive = false
	spawn_t = 0.6
	to_spawn = 0
	spawn_pool.clear()
	_build_wave_pool(n)
	if n % 5 == 0:
		_spawn_boss(n)
	else:
		to_spawn = 6 + n * 2
	spawn_gap = maxf(0.34, 1.05 - n * 0.055)
	stars.set_intensity(1.0 + n * 0.03)
	_hud_refresh()


func _build_wave_pool(n: int) -> void:
	var avail: Array[String] = ["scout"]
	if n >= 2:
		avail.append("fighter")
	if n >= 3:
		avail.append("darter")
	if n >= 4:
		avail.append("meteor")
	if n >= 5:
		avail.append("heavy")
	if n >= 6:
		avail.append("bomber")
	if n >= 8:
		avail.append("heavy")
		avail.append("bomber")
	spawn_pool = avail


func _spawn_boss(n: int) -> void:
	boss_alive = true
	var e: Enemy = Enemy.make("boss")
	e.wave_scale = 1.0 + (n - 5) * 0.12
	e.hp = int(90 * (1.0 + (n - 5) * 0.45))
	e.max_hp = e.hp
	e.score_value = 3000 + n * 400
	e.texture_name = "boss_core.png" if n % 10 == 5 else "boss_battleship.png"
	e.position = Vector2(arena().get_center().x, -110)
	add_child(e)
	var l: Label = boss_label
	l.visible = true
	boss_bar.visible = true
	boss_bar_bg.visible = true
	boss_bar.scale.x = 1.0
	Sfx.play("warp", -2.0)
	Sfx.play_music("music_start", 0.3, false)
	set_banner(GameState.tr2("warning"), GameState.tr2("boss"), 1.8)


func _on_enemy_killed(e: Enemy) -> void:
	if not running:
		return
	GameState.kills += 1
	var type_key := e.kind
	GameState.enemies_killed_by_type[type_key] = int(GameState.enemies_killed_by_type.get(type_key, 0)) + 1
	GameState.bump_combo()
	var gain := int(e.score_value * GameState.combo_multiplier())
	GameState.add_score(gain)
	Fx.float_text(self, e.global_position, "+%d" % gain, Assets.palette["yellow"], 17, 46.0, 0.75)
	Sfx.play("hit_metal", -12.0, 1.2, 0.2)
	if e.is_boss:
		boss_alive = false
		boss_label.visible = false
		boss_bar.visible = false
		boss_bar_bg.visible = false
		_hitstop(0.22)
		shake = 18.0
		Sfx.play("explosion_big_2", -1.0)
		for i in 7:
			var p := Pickup.make(["shield", "rapid", "triple", "life", "bomb", "gem", "gem"][i])
			p.position = e.global_position + Vector2(rng.randf_range(-90, 90), rng.randf_range(-40, 60))
			add_child(p)
		# victory lap: clean up bullets
		for b in get_tree().get_nodes_in_group("enemy_shots"):
			b.queue_free()
		_wave_cleared()
		return
	# drops
	var roll := rng.randf()
	if roll < 0.06:
		_drop_powerup(e.global_position)
	elif roll < 0.34:
		var gems := 1 + (1 if e.max_hp >= 6 else 0)
		for i in gems:
			var p := Pickup.make("gem")
			p.value = 20 + e.score_value / 12
			p.position = e.global_position + Vector2(rng.randf_range(-16, 16), rng.randf_range(-8, 8))
			add_child(p)
	if e.kind == "meteor" and rng.randf() < 0.5:
		Sfx.play("explosion_low", -12.0)
	_hud_refresh()
	_check_wave_done()


func _check_wave_done() -> void:
	if not wave_active:
		return
	if get_tree().get_nodes_in_group("enemies").size() == 0 and to_spawn <= 0:
		_wave_cleared()


func _wave_cleared() -> void:
	if not wave_active:
		return
	wave_active = false
	var bonus := 200 * wave + GameState.picked_powerups * 50
	GameState.add_score(bonus)
	Sfx.play("ui_confirm", -6.0)
	set_banner(GameState.tr2("wave_clear"), "+" + str(bonus) + "  " + GameState.tr2("wave_bonus"), 1.8)
	_hud_refresh()
	await get_tree().create_timer(2.2).timeout
	if not running:
		return
	if player and player.lives > 0 and rng.randf() < 0.5:
		_drop_powerup(Vector2(rng.randf_range(arena().position.x + 60, arena().end.x - 60), -30))
	_start_wave(wave + 1)


func _drop_powerup(pos: Vector2) -> void:
	var kinds := ["shield", "rapid", "triple"]
	if player and player.lives < 3:
		kinds.append("life")
	if player and player.bombs < 3:
		kinds.append("bomb")
	if rng.randf() < 0.3:
		kinds.append("life")
	var p := Pickup.make(kinds[rng.randi() % kinds.size()])
	p.position = pos
	add_child(p)


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	if not running:
		return
	GameState.tick_combo(delta)
	elapsed += delta
	_update_shake(delta)
	_update_edges()
	_update_banner(delta)
	_hud_refresh()

	if not wave_active:
		return
	wave_t += delta
	if player == null or not is_instance_valid(player) or not player.alive:
		return

	if to_spawn > 0:
		spawn_t -= delta
		if spawn_t <= 0.0:
			spawn_t = spawn_gap * rng.randf_range(0.75, 1.25)
			to_spawn -= 1
			_spawn_enemy()

	powerup_t -= delta
	if powerup_t <= 0.0:
		powerup_t = rng.randf_range(14.0, 24.0)
		_drop_powerup(Vector2(rng.randf_range(arena().position.x + 60, arena().end.x - 60), -30))

	# enemies can leave the screen without being shot - still finish the wave
	if not boss_alive and to_spawn <= 0 and get_tree().get_nodes_in_group("enemies").size() == 0:
		_check_wave_done()


func _spawn_enemy() -> void:
	var kind := spawn_pool[rng.randi() % spawn_pool.size()]
	if kind == "heavy" and rng.randf() < 0.5:
		kind = "fighter"
	var e: Enemy = Enemy.make(kind)
	e.wave_scale = 1.0 + (wave - 1) * 0.05
	e.hp = int(ceil(e.hp * (1.0 + (wave - 1) * 0.13)))
	e.max_hp = e.hp
	match kind:
		"scout":
			e.texture_name = ["enemy_scout.png", "ext_ship_04.png", "simple_enemy.png"][rng.randi() % 3]
		"fighter":
			e.texture_name = ["enemy_fighter.png", "ufo_blue.png", "ufo_green.png"][rng.randi() % 3]
		"heavy":
			e.texture_name = ["enemy_heavy.png", "ufo_red.png", "ufo_yellow.png"][rng.randi() % 3]
		"darter":
			e.texture_name = ["enemy_darter.png", "ufo_green.png"][rng.randi() % 2]
		"bomber":
			e.texture_name = ["enemy_fighter.png", "ext_ship_05.png"][rng.randi() % 2]
		"meteor":
			e.texture_name = Assets.pick(Assets.METEORS)
			e.bullet_texture = ""
	var ar := arena()
	e.position = Vector2(rng.randf_range(ar.position.x + 50, ar.end.x - 50), -60)
	add_child(e)


func _hitstop(amount: float) -> void:
	# brief slow-mo flourish
	Engine.time_scale = 0.25
	await get_tree().create_timer(amount * 0.25, true, false, true).timeout
	Engine.time_scale = 1.0


func _update_shake(delta: float) -> void:
	if shake > 0.05:
		shake = maxf(0.0, shake - delta * 42.0)
		shake_offset = Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake))
	else:
		shake = 0.0
		shake_offset = Vector2.ZERO
	if camera:
		camera.offset = shake_offset


func add_shake(amount: float) -> void:
	shake = maxf(shake, amount)


func _update_edges() -> void:
	# point at enemies that are still above the screen
	var i := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Node2D
		if en == null or not is_instance_valid(en):
			continue
		if en.position.y < 22 and i < edge_arrows.size():
			var a := edge_arrows[i] as Sprite2D
			a.visible = true
			a.position = Vector2(clampf(en.position.x, 18, get_viewport().get_visible_rect().size.x - 18), 100)
			a.scale = Vector2.ONE * 0.07 * (1.0 + 0.15 * sin(elapsed * 9.0))
			a.modulate = Color(1, 0.4, 0.45, 0.8)
			i += 1
	for j in range(i, edge_arrows.size()):
		edge_arrows[j].visible = false
	if boss_alive:
		for e2 in get_tree().get_nodes_in_group("enemies"):
			var en2 := e2 as Enemy
			if en2.is_boss:
				var ratio := clampf(float(en2.hp) / float(maxf(1, en2.max_hp)), 0.0, 1.0)
				boss_bar.size.x = 520.0 * ratio
				boss_bar.color = Assets.palette["pink"].lerp(Assets.palette["yellow"], 1.0 - ratio)


func _update_banner(delta: float) -> void:
	if banner_t > 0.0:
		banner_t -= delta
		var a := 1.0 if banner_t > 0.6 else clampf(banner_t / 0.6, 0.0, 1.0)
		banner_panel.modulate.a = a
	else:
		banner_panel.modulate.a = maxf(0.0, banner_panel.modulate.a - delta * 4.0)


func set_banner(title: String, sub: String, time: float) -> void:
	banner_label.text = title
	sub_banner.text = sub
	banner_t = time
	banner_panel.modulate.a = 1.0
	var tw := create_tween()
	banner_panel.scale = Vector2(0.85, 0.85)
	banner_panel.pivot_offset = Vector2(320, 50)
	tw.tween_property(banner_panel, "scale", Vector2.ONE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _hud_refresh() -> void:
	if score_label == null:
		return
	score_label.text = _fmt(GameState.score)
	wave_label.text = GameState.tr2("wave") + " " + str(wave)
	if GameState.combo >= 2:
		combo_label.text = "x%.1f  " % GameState.combo_multiplier() + GameState.tr2("combo") + " " + str(GameState.combo)
	else:
		combo_label.text = ""
	if player and is_instance_valid(player):
		var sh: float = player.shield_time
		var rp: float = player.rapid_time
		var tp: float = player.triple_time
		_set_chip(shield_label, sh, Assets.palette["cyan"], "shield")
		_set_chip(rapid_label, rp, Assets.palette["green"], "rapid")
		_set_chip(triple_label, tp, Assets.palette["yellow"], "triple")


func _set_chip(label: Label, time_left: float, color: Color, key: String) -> void:
	var holder := label.get_parent() as CanvasItem
	holder.visible = time_left > 0.0
	if time_left > 0.0:
		label.text = GameState.tr2(key) + " " + str(int(ceil(time_left)))
		label.add_theme_color_override("font_color", color)


func _fmt(v: int) -> String:
	var s := str(v)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out


# ------------------------------------------------------------------ player events
func _on_player_died() -> void:
	if not running:
		return
	running = false
	Engine.time_scale = 1.0
	set_banner(GameState.tr2("game_over"), "", 999.0)
	Sfx.stop_music(0.4)
	Sfx.play("explosion_big_2", -2.0)
	Sfx.play_music("music_gameover", 0.2, false)
	shake = 26.0
	GameState.commit_run()
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_callback(func() -> void:
		game_over.emit()
	)
