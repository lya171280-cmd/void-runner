class_name Fx
extends RefCounted
## Fx — static helpers for explosions, hit flashes, trails, rings, floating text and shake.

static func frames(dir_name: String) -> Array:
	var out: Array = []
	for i in 60:
		var path := "res://art/sprites/%s/%02d.png" % [dir_name, i]
		if not ResourceLoader.exists(path):
			break
		out.append(load(path))
	return out


# ------------------------------------------------------------------ flipbook
static func flipbook(parent: Node, frame_list: Array, pos: Vector2, fps: float = 26.0,
		scale_mul: float = 1.0, tint: Color = Color.WHITE, spin: float = 0.0) -> Sprite2D:
	if parent == null or frame_list.is_empty():
		return null
	var s := Sprite2D.new()
	s.texture = frame_list[0]
	s.position = pos
	s.modulate = tint
	s.scale = Vector2.ONE * scale_mul
	parent.add_child(s)
	var anim := SpriteAnimator.new()
	anim.frames = frame_list
	anim.fps = fps
	anim.scale_mul = scale_mul
	anim.spin = spin
	s.add_child(anim)
	return s


# ------------------------------------------------------------------ effects
static func burst(parent: Node, pos: Vector2, color: Color, count: int = 12, speed: float = 260.0,
		size: float = 12.0, life: float = 0.7, tex_name: String = "particles/spark_01.png") -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var tex: Texture2D = Assets.t(tex_name)
	for i in count:
		var p := Sprite2D.new()
		p.texture = tex
		p.position = pos
		p.modulate = color
		var sc := size * randf_range(0.5, 1.5) / 128.0
		p.scale = Vector2(sc, sc)
		parent.add_child(p)
		var dir := Vector2.RIGHT.rotated(randf() * TAU)
		var dest := pos + dir * speed * randf_range(0.35, 1.0) * life
		var tw := p.create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "position", dest, life).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, life)
		tw.tween_property(p, "scale", Vector2.ZERO, life)
		tw.tween_property(p, "rotation", randf_range(-4.0, 4.0), life)
		tw.chain().tween_callback(p.queue_free)


static func flash(parent: Node, pos: Vector2, color: Color, size: float = 160.0, time: float = 0.25) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var s := Sprite2D.new()
	s.texture = Assets.glow(color, 1.0)
	s.position = pos
	s.scale = Vector2.ONE * size / 128.0
	parent.add_child(s)
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * size * 1.7 / 128.0, time)
	tw.tween_property(s, "modulate:a", 0.0, time)
	tw.chain().tween_callback(s.queue_free)


static func ring(parent: Node, pos: Vector2, color: Color, radius: float = 90.0, width: float = 6.0,
		time: float = 0.45) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var holder := Node2D.new()
	holder.position = pos
	parent.add_child(holder)
	var line := Line2D.new()
	line.width = width
	line.default_color = color
	line.closed = true
	var pts := PackedVector2Array()
	for i in 41:
		var a := TAU * float(i) / 40.0
		pts.append(Vector2(cos(a), sin(a)) * radius)
	line.points = pts
	line.scale = Vector2(0.15, 0.15)
	holder.add_child(line)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(line, "scale", Vector2(1.35, 1.35), time).set_ease(Tween.EASE_OUT)
	tw.tween_property(line, "width", 0.0, time)
	tw.tween_property(line, "modulate:a", 0.0, time)
	tw.chain().tween_callback(holder.queue_free)


static func float_text(parent: Node, pos: Vector2, text: String, color: Color = Color.WHITE,
		size_px: int = 20, rise: float = 46.0, time: float = 0.85) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var l := Assets.label(text, size_px, color, true)
	l.position = pos - Vector2(60, 0)
	l.size = Vector2(120, 30)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.z_index = 60
	parent.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", pos.y - rise, time).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, time).set_delay(time * 0.45)
	tw.chain().tween_callback(l.queue_free)


static func trail(parent: Node, pos: Vector2, color: Color, size_px: float = 10.0, time: float = 0.3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var s := Sprite2D.new()
	s.texture = Assets.glow(color, 1.3)
	s.position = pos
	s.scale = Vector2.ONE * size_px / 128.0
	parent.add_child(s)
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ZERO, time)
	tw.tween_property(s, "modulate:a", 0.0, time)
	tw.chain().tween_callback(s.queue_free)


# ------------------------------------------------------------------ animator
class SpriteAnimator extends Node:
	var frames: Array = []
	var fps: float = 26.0
	var scale_mul: float = 1.0
	var spin: float = 0.0
	var _acc: float = 0.0
	var _i: int = 0

	func _process(delta: float) -> void:
		var p := get_parent() as Sprite2D
		if p == null:
			return
		_acc += delta
		var step := 1.0 / maxf(1.0, fps)
		while _acc >= step:
			_acc -= step
			_i += 1
			if _i >= frames.size():
				_i = frames.size() - 1
				p.texture = frames[_i]
				_finish(p)
				return
			p.texture = frames[_i]
		if spin != 0.0:
			p.rotation += spin * delta

	func _finish(p: Sprite2D) -> void:
		var tw := p.create_tween()
		tw.tween_property(p, "modulate:a", 0.0, 0.12)
		tw.tween_callback(p.queue_free)
		queue_free()
