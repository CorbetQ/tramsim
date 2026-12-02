class_name PassengerWalkPad
extends Control
## A thumb owns this pad until release; other fingers remain available for looking.
## Coordinates match PassengerController.walk: negative Y is forward.
signal movement_changed(value: Vector2)

const DEAD_ZONE := 0.12
const NO_FINGER := -2
const MOUSE_FINGER := -1
var value := Vector2.ZERO
var active_finger := NO_FINGER

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(128, 128)
	tooltip_text = "Marcher · glissez avec un doigt ; utilisez l’autre pour regarder"
	accessibility_name = "Déplacement du passager"
	accessibility_description = "Glissez pour marcher. Le clavier ZQSD ou WASD permet aussi de se déplacer."

func reset() -> void:
	active_finger = NO_FINGER
	_set_value(Vector2.ZERO)

func _input(event: InputEvent) -> void:
	# A release can be consumed by a button or happen outside the pad.
	if event is InputEventScreenTouch and not event.pressed and event.index == active_finger:
		reset()
	elif event is InputEventScreenDrag and event.index == active_finger:
		_put(get_global_transform_with_canvas().affine_inverse() * event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and active_finger == MOUSE_FINGER:
		reset()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and active_finger == NO_FINGER:
			active_finger = event.index
			_put(event.position)
		elif not event.pressed and event.index == active_finger:
			reset()
		accept_event()
	elif event is InputEventScreenDrag and event.index == active_finger:
		_put(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != -1:
		if event.pressed and active_finger == NO_FINGER:
			active_finger = MOUSE_FINGER
			_put(event.position)
		elif not event.pressed and active_finger == MOUSE_FINGER:
			reset()
		accept_event()
	elif event is InputEventMouseMotion and event.device != -1 and active_finger == MOUSE_FINGER:
		_put(event.position)
		accept_event()

func _put(point: Vector2) -> void:
	var radius := maxf(minf(size.x, size.y) * 0.38, 1.0)
	var direction := ((point - size * 0.5) / radius).limit_length()
	var strength := direction.length()
	if strength <= DEAD_ZONE:
		_set_value(Vector2.ZERO)
	else:
		_set_value(direction.normalized() * inverse_lerp(DEAD_ZONE, 1.0, strength))

func _set_value(next: Vector2) -> void:
	if value.is_equal_approx(next): return
	value = next
	movement_changed.emit(value)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		reset()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5
	draw_circle(center, radius, Color(UiTheme.SURFACE, 0.82))
	draw_arc(center, radius - 1.0, 0.0, TAU, 48, Color(UiTheme.TEXT, 0.35), 2.0, true)
	draw_circle(center + value * radius * 0.5, radius * 0.29, Color(UiTheme.ACCENT, 0.9))
