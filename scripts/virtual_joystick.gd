extends Control

signal changed(value: Vector2)

var active := false
var value := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(184.0, 184.0)
	queue_redraw()


func _draw() -> void:
	var center = size * 0.5
	var radius = minf(size.x, size.y) * 0.43
	draw_circle(center, radius, Color(0.035, 0.075, 0.085, 0.56))
	draw_arc(center, radius, 0.0, TAU, 64, Color(0.48, 0.76, 0.69, 0.42), 3.0, true)
	var knob_center = center + value * radius * 0.68
	draw_circle(knob_center, radius * 0.36, Color(0.24, 0.68, 0.58, 0.82))
	draw_arc(knob_center, radius * 0.36, 0.0, TAU, 48, Color(0.84, 0.96, 0.88, 0.8), 2.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			active = true
			_update_from_position(event.position)
		else:
			_release()
	elif event is InputEventScreenDrag and active:
		_update_from_position(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			active = true
			_update_from_position(event.position)
		else:
			_release()
	elif event is InputEventMouseMotion and active:
		_update_from_position(event.position)


func _update_from_position(local_position: Vector2) -> void:
	var center = size * 0.5
	var radius = minf(size.x, size.y) * 0.34
	value = ((local_position - center) / radius).limit_length(1.0)
	if value.length() < 0.12:
		value = Vector2.ZERO
	changed.emit(value)
	queue_redraw()


func _release() -> void:
	active = false
	value = Vector2.ZERO
	changed.emit(value)
	queue_redraw()
