class_name VirtualStick
extends Control
## Analog virtual joystick, multitouch-safe.
##
## Owns exactly one touch index (the first one inside its zone), so the thumb
## can hold a direction while the other fingers press jump / dash. Output is a
## normalised Vector2 in screen space (x right, y down) with a radial dead zone
## and an exponentially eased magnitude for fine control near the centre.

signal moved(vec: Vector2)
signal released

@export var base_radius := 120.0:
	set(v):
		base_radius = v
		custom_minimum_size = Vector2(v * 2.2, v * 2.2)
		queue_redraw()
@export var knob_radius := 52.0
@export var dead_zone := 0.16
@export var dead_zone_visual := 0.12

var output := Vector2.ZERO

var _touch_index := -1
var _center := Vector2.ZERO
var _knob := Vector2.ZERO
var _active := false
var _pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(base_radius * 2.2, base_radius * 2.2)
	set_process(true)


func _center_of() -> Vector2:
	return size * 0.5


## Where the knob is drawn: follows the thumb while dragging from anywhere in
## the zone, snaps back to the middle when released.
func _draw_center() -> Vector2:
	if _active:
		return get_global_transform_with_canvas().affine_inverse() * _center
	return _center_of()


## The stick listens globally and claims the first touch that lands anywhere
## over its half of the screen (a floating stick feels much better on phones
## than a fixed 240px circle).
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1:
			if get_global_rect().has_point(t.position):
				_touch_index = t.index
				_active = true
				_center = t.position
				_knob = Vector2.ZERO
				queue_redraw()
				get_viewport().set_input_as_handled()
		elif not t.pressed and t.index == _touch_index:
			_end_touch()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			_set_knob_from(d.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.button_index == MOUSE_BUTTON_LEFT:
			if m.pressed and _touch_index == -1:
				if get_global_rect().has_point(m.position):
					_touch_index = -2
					_active = true
					_center = m.position
					_knob = Vector2.ZERO
					queue_redraw()
			elif not m.pressed and _touch_index == -2:
				_end_touch()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _touch_index == -2 and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_set_knob_from(mm.position)


func _end_touch() -> void:
	_touch_index = -1
	_active = false
	_knob = Vector2.ZERO
	output = Vector2.ZERO
	moved.emit(Vector2.ZERO)
	released.emit()
	queue_redraw()


func _set_knob_from(pos: Vector2) -> void:
	var delta := pos - _center
	var max_r := base_radius
	if delta.length() > max_r:
		delta = delta.normalized() * max_r
	_knob = delta
	var raw := delta / max_r
	var mag := raw.length()
	var out := Vector2.ZERO
	if mag > dead_zone:
		# rescale so the dead zone does not eat the outer range, then ease
		var norm := (mag - dead_zone) / (1.0 - dead_zone)
		out = raw.normalized() * (norm * norm * (3.0 - 2.0 * norm))
	output = out
	moved.emit(output)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_end_touch()


func _draw() -> void:
	var c := _draw_center()
	var r := base_radius
	# base plate
	draw_circle(c, r, Color(0.03, 0.10, 0.17, 0.42))
	draw_arc(c, r, 0.0, TAU, 72, Color(1, 1, 1, 0.45), 5.0, true)
	# dead-zone hint
	draw_arc(c, r * dead_zone_visual, 0.0, TAU, 40, Color(1, 1, 1, 0.18), 2.0, true)
	# 8 direction ticks
	for i in 8:
		var a := TAU * float(i) / 8.0
		var inner := c + Vector2(cos(a), sin(a)) * (r * 0.72)
		var outer := c + Vector2(cos(a), sin(a)) * (r * 0.9)
		draw_line(inner, outer, Color(1, 1, 1, 0.20), 3.0, true)
	# knob
	var kc := c + _knob
	var tint := Color(1.0, 0.88, 0.55, 0.95) if _active else Color(1, 0.95, 0.85, 0.72)
	draw_circle(kc + Vector2(0, 4), knob_radius, Color(0, 0, 0, 0.22))
	draw_circle(kc, knob_radius, tint)
	draw_circle(kc - Vector2(0, knob_radius * 0.3), knob_radius * 0.62, Color(1, 1, 1, 0.22))
