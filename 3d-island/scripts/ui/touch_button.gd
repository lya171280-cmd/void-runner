extends Control
class_name TouchActionButton
## Multitouch-safe action button (jump / dash).
##
## Godot's `Button` tracks a single mouse pointer, so holding the joystick
## while tapping jump used to swallow the tap. This control claims its own
## touch index and reports edges, so joystick + jump + dash all work at once.

signal pressed_edge
signal released_edge

@export var action := "jump":
	set(v):
		action = v
		_refresh()
@export var glyph := "▲":
	set(v):
		glyph = v
		if _glyph:
			_glyph.text = v
		if is_inside_tree():
			queue_redraw()
@export var caption := "قفز":
	set(v):
		caption = v
		if _label:
			_label.text = v
@export var accent := Color(0.24, 0.78, 0.45):
	set(v):
		accent = v
		if is_inside_tree():
			queue_redraw()
@export var radius := 96.0:
	set(v):
		radius = v
		if is_inside_tree():
			custom_minimum_size = Vector2(v * 2.0, v * 2.0)
			pivot_offset = custom_minimum_size * 0.5
			queue_redraw()

var held := false

var _touch_index := -1
var _press := 0.0
var _hover := 0.0
var _label: Label
var _glyph: Label
var _cooldown := 0.0
var _icon: TextureRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(radius * 2.0, radius * 2.0)
	pivot_offset = custom_minimum_size * 0.5
	_label = Label.new()
	_label.text = caption
	_label.label_settings = UITheme.label_settings(26, UITheme.C_WHITE, 6)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_glyph = Label.new()
	_glyph.text = glyph
	_glyph.label_settings = UITheme.label_settings(46, UITheme.C_WHITE, 6)
	_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glyph)
	_refresh()


func _refresh() -> void:
	queue_redraw()


## 0..1 — shown as a pie sweep so the dash cooldown is readable at a glance.
func set_cooldown(t: float) -> void:
	_cooldown = clampf(t, 0.0, 1.0)
	queue_redraw()


func press_virtual() -> void:
	## Used by the on-screen test probe / keyboard mirror.
	if held:
		return
	held = true
	pressed_edge.emit()


func release_virtual() -> void:
	if not held:
		return
	held = false
	released_edge.emit()


## Global input: multitouch means several controls receive the same event
## stream, so this button claims only the touch that starts inside its rect.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1:
			if get_global_rect().has_point(t.position):
				_touch_index = t.index
				press_virtual()
				scale_to(0.92)
				get_viewport().set_input_as_handled()
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
			release_virtual()
			scale_to(1.0)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.button_index == MOUSE_BUTTON_LEFT:
			if m.pressed:
				if not get_global_rect().has_point(m.position):
					return
				press_virtual()
				scale_to(0.92)
			else:
				release_virtual()
				scale_to(1.0)


func scale_to(target: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(target, target), 0.07)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_touch_index = -1
		if held:
			release_virtual()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	# soft shadow
	draw_circle(c + Vector2(0, 6), r, Color(0, 0, 0, 0.22))
	# body
	var body := accent
	if held:
		body = accent.darkened(0.18)
	draw_circle(c, r, Color(body.r, body.g, body.b, 0.9))
	# inner glass highlight
	draw_circle(c - Vector2(0, r * 0.22), r * 0.78, Color(1, 1, 1, 0.10))
	# rim
	draw_arc(c, r - 2.0, 0.0, TAU, 64, Color(1, 1, 1, 0.55), 4.0, true)
	# cooldown wedge
	if _cooldown > 0.001:
		draw_circle(c, r, Color(0.02, 0.06, 0.12, 0.55))
		var pts := PackedVector2Array([c])
		var steps := 32
		for i in steps + 1:
			var a := -PI * 0.5 + TAU * _cooldown * float(i) / float(steps)
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 2.0))
		if pts.size() > 2:
			draw_colored_polygon(pts, Color(1, 1, 1, 0.14))


func _process(delta: float) -> void:
	if _label == null:
		return
	# lay out the glyph above the caption, both centred
	var r := minf(size.x, size.y) * 0.5
	_glyph.size = Vector2(size.x, r * 1.1)
	_glyph.position = Vector2(0, r * 0.28)
	_label.size = Vector2(size.x, 34)
	_label.position = Vector2(0, r * 1.30)
	if _hover > 0.0:
		_hover = maxf(0.0, _hover - delta * 3.0)
		queue_redraw()
