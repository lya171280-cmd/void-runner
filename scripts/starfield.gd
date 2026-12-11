class_name Starfield
extends Node2D
## Parallax starfield + drifting planets/stations + nebula glows. Kenney sprites & backgrounds.

const VW := 960.0
const VH := 540.0

var scroll_speed: float = 1.0
var layers: Array = []
var big_decor: Array = []
var nebulas: Array = []
var _spawn_t: float = 0.0
var _t: float = 0.0
var _w: float = VW
var _h: float = VH
var bg: Sprite2D
var bg2: Sprite2D
var dim: ColorRect


func fit_to(vp: Vector2) -> void:
	## Stretch the whole backdrop to whatever aspect ratio the device has.
	_w = maxf(vp.x, VW)
	_h = maxf(vp.y, VH)
	if not is_inside_tree():
		return
	if bg:
		var bw := maxf(1.0, bg.texture.get_width())
		var bh := maxf(1.0, bg.texture.get_height())
		var bs := maxf(_w / bw, _h / bh)
		bg.scale = Vector2(bs, bs)
	if bg2:
		var bw2 := maxf(1.0, bg2.texture.get_width())
		var bs2 := maxf(_w / bw2, _h / bw2) * 1.4
		bg2.scale = Vector2(bs2, bs2)
	if dim:
		dim.size = Vector2(_w, _h)


func _ready() -> void:
	z_index = -100
	var vp := get_viewport_rect().size
	fit_to(vp)
	bg = Sprite2D.new()
	var bgtex := Assets.t("bg_dark.png")
	bg.texture = bgtex
	bg.centered = false
	var bs := maxf(_w / maxf(1.0, bgtex.get_width()), _h / maxf(1.0, bgtex.get_height()))
	bg.scale = Vector2(bs, bs)
	bg.modulate = Color(0.7, 0.75, 1.0)
	bg.z_index = -100
	add_child(bg)
	bg2 = Sprite2D.new()
	bg2.texture = Assets.t("bg_purple.png")
	bg2.centered = false
	bg2.scale = Vector2(bs * 1.4, bs * 1.4)
	bg2.modulate = Color(1, 1, 1, 0.14)
	bg2.position = Vector2(-120, -80)
	bg2.z_index = -99
	add_child(bg2)

	# colour wash so the backdrop matches the arcade palette
	dim = ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.16, 0.55)
	dim.size = Vector2(_w, _h)
	dim.z_index = -98
	add_child(dim)

	# nebula glows (pure GradientTexture, no shader)
	for i in 5:
		var n := Sprite2D.new()
		var col: Color = [Color("2f8bff"), Color("b06cff"), Color("ff4f9a"), Color("5ff3ff"), Color("ffab2e")][i]
		n.texture = Assets.glow(col, 2.0)
		n.scale = Vector2.ONE * randf_range(4.0, 7.5)
		n.position = Vector2(randf() * _w, randf() * _h)
		n.modulate = Color(1, 1, 1, 0.14)
		n.z_index = -98
		add_child(n)
		nebulas.append({"node": n, "drift": randf_range(3.0, 9.0), "spin": randf_range(-0.05, 0.05)})

	# three parallax star layers built from Kenney particle stars
	_make_layer(120, 12.0, 0.55, 0.35)
	_make_layer(80, 26.0, 0.8, 0.55)
	_make_layer(46, 46.0, 1.0, 0.9)

	# drifting planets + stations in the far background
	for i in 2:
		_add_decor(true)
	_add_decor(false)
	_spawn_decor_loop()
	fit_to(get_viewport_rect().size)  # second pass: dim/bg exist only now


func _make_layer(count: int, size_px: float, speed: float, alpha: float) -> void:
	var holder := Node2D.new()
	holder.z_index = -90
	add_child(holder)
	var stars: Array = []
	var texs := ["particles/star_01.png", "particles/star_02.png", "particles/star_03.png", "particles/star_04.png"]
	for i in count:
		var s := Sprite2D.new()
		s.texture = Assets.t(texs[i % texs.size()])
		var f := size_px / 512.0
		s.scale = Vector2(f, f)
		s.position = Vector2(randf() * _w, randf() * _h)
		s.modulate = Color(1, 1, 1, alpha * randf_range(0.5, 1.0))
		holder.add_child(s)
		stars.append(s)
	layers.append({"holder": holder, "stars": stars, "speed": speed, "alpha": alpha, "size": size_px})


func _add_decor(is_planet: bool) -> void:
	var s := Sprite2D.new()
	var tex_path := ""
	if is_planet:
		tex_path = Assets.pick(Assets.PLANETS)
	else:
		tex_path = Assets.pick(Assets.STATIONS)
	s.texture = Assets.t(tex_path)
	var sz := s.texture.get_size()
	var target := randf_range(110.0, 260.0) if is_planet else randf_range(90.0, 170.0)
	var f := target / maxf(1.0, maxf(sz.x, sz.y))
	s.scale = Vector2(f, f)
	s.position = Vector2(randf_range(-80, _w + 80), -randf_range(200, _h))
	s.modulate = Color(1, 1, 1, 0.34 if is_planet else 0.4)
	s.z_index = -95
	add_child(s)
	big_decor.append({"node": s, "speed": randf_range(6.0, 16.0), "spin": randf_range(-0.06, 0.06) if not is_planet else 0.02})


func _process(delta: float) -> void:
	_t += delta
	# the browser canvas can resize after _ready (mobile rotation / scaling): keep the backdrop full-bleed
	var vp_now := get_viewport_rect().size
	if absf(vp_now.x - _w) > 1.0 or absf(vp_now.y - _h) > 1.0:
		fit_to(vp_now)

	var spd := 150.0 * scroll_speed
	for layer in layers:
		var stars: Array = layer["stars"]
		var v: float = spd * float(layer["speed"])
		for s in stars:
			var st := s as Sprite2D
			st.position.y += v * delta
			if st.position.y > _h + 40:
				st.position.y = -40.0
				st.position.x = randf() * _w
				st.modulate.a = float(layer["alpha"]) * randf_range(0.4, 1.0)
	for d in big_decor:
		var st := d["node"] as Sprite2D
		st.position.y += float(d["speed"]) * 1.4 * scroll_speed * delta
		st.rotation += float(d["spin"]) * delta
		if st.position.y > _h + 320:
			st.position = Vector2(randf_range(-60, _w + 60), -randf_range(180, 420))
			st.texture = Assets.t(Assets.pick(Assets.PLANETS) if randf() > 0.4 else Assets.pick(Assets.STATIONS))
			var f2 := randf_range(90.0, 250.0) / maxf(1.0, maxf(st.texture.get_width(), st.texture.get_height()))
			st.scale = Vector2(f2, f2)
	for n in nebulas:
		var nn := n["node"] as Sprite2D
		nn.position.y += float(n["drift"]) * delta
		nn.rotation += float(n["spin"]) * delta
		if nn.position.y > _h + 400:
			nn.position.y = -400.0
			nn.position.x = randf() * _w
	if bg:
		bg.position.y = fmod(bg.position.y + 14.0 * scroll_speed * delta, 256.0)
	if bg2:
		bg2.position.y = fmod(bg2.position.y + 5.0 * scroll_speed * delta, 256.0)


func _spawn_decor_loop() -> void:
	# occasionally swap a planet around so the backdrop never repeats too long
	var timer := Timer.new()
	timer.wait_time = 9.0
	timer.timeout.connect(func() -> void:
		if big_decor.size() > 0 and randf() > 0.5:
			var d: Dictionary = big_decor[randi() % big_decor.size()]
			var st := d["node"] as Sprite2D
			st.texture = Assets.t(Assets.pick(Assets.PLANETS))
			var f2 := randf_range(110.0, 240.0) / maxf(1.0, maxf(st.texture.get_width(), st.texture.get_height()))
			st.scale = Vector2(f2, f2)
	)
	add_child(timer)
	timer.start()


func set_intensity(v: float) -> void:
	scroll_speed = v
