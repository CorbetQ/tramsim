extends SceneTree
## Input is routed through the viewport: pad and camera must own separate fingers.
var failures := 0

func check(condition: bool, message: String) -> void:
	if condition:print("ok: ",message)
	else:failures+=1;printerr("ECHEC: ",message)

func touch(index: int, point: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index=index;event.position=point;event.pressed=pressed
	return event

func drag(index: int, point: Vector2, delta: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index=index;event.position=point;event.relative=delta
	return event

func _initialize() -> void:
	root.disable_3d=true
	run.call_deferred()

func run() -> void:
	Input.emulate_mouse_from_touch=false
	for dimensions in [Vector2i(640,360),Vector2i(800,450)]:
		root.size=dimensions
		root.content_scale_size=dimensions
		var mode := PassengerMode.new()
		mode.city="Angers";mode.force_touch_controls=true
		mode.safe_insets_override=Vector4(28,16,24,22)
		root.add_child(mode);mode.set_process(false);mode._build_ui()
		for i in 4:await process_frame
		var safe := Rect2(Vector2(28,16),Vector2(dimensions)-Vector2(52,38))
		check(safe.encloses(mode.walk_pad.get_global_rect()),"%s joystick respects all safe insets" % dimensions)
		check(safe.encloses(mode._passenger_panel.get_global_rect()),"%s passenger panel fits the safe viewport" % dimensions)
		check(safe.encloses(mode._touch_hint.get_global_rect()),"%s look hint respects the bottom and right safe insets" % dimensions)
		check(not mode.walk_pad.get_global_rect().intersects(mode._passenger_panel.get_global_rect()),"%s joystick leaves actions unobscured" % dimensions)
		check(mode.action.focus_mode==Control.FOCUS_ALL and mode.seat_button.focus_mode==Control.FOCUS_ALL,"passenger actions support keyboard focus")
		check(mode.action.text=="Monter" and mode.action.disabled,"unavailable boarding is contextual and explained")
		check(not mode.action.tooltip_text.is_empty(),"unavailable boarding explains the required conditions")
		var pad_center := mode.walk_pad.get_global_rect().get_center()
		var thumb := pad_center+Vector2(0,-40)
		Input.parse_input_event(touch(3,thumb,true));await process_frame
		check(mode.walk_pad.active_finger==3 and mode.touch_move.y<-.4,"left thumb owns forward movement")
		check(mode._look_finger==-1,"walking thumb does not capture the camera")
		var look_at := Vector2(dimensions.x-100,dimensions.y*.55)
		Input.parse_input_event(touch(7,look_at,true));await process_frame
		check(mode._look_finger==7,"second thumb independently owns camera look")
		var yaw_before := mode.walker.yaw
		Input.parse_input_event(drag(7,look_at+Vector2(32,-10),Vector2(32,-10)));await process_frame
		check(mode.walker.yaw<yaw_before and mode.touch_move.y<-.4,"looking preserves simultaneous forward movement")
		var yaw_after := mode.walker.yaw
		var outside := mode.action.get_global_rect().get_center()
		Input.parse_input_event(drag(3,outside,outside-thumb));await process_frame
		check(is_equal_approx(mode.walker.yaw,yaw_after),"walking finger cannot move the camera outside the pad")
		Input.parse_input_event(touch(3,outside,false));await process_frame
		check(mode.touch_move==Vector2.ZERO and mode.walk_pad.active_finger==PassengerWalkPad.NO_FINGER,"release over an action always stops movement")
		check(mode._look_finger==7,"walking release does not interrupt the look finger")
		Input.parse_input_event(touch(7,outside,false));await process_frame
		check(mode._look_finger==-1,"release over UI always releases camera ownership")
		Input.parse_input_event(touch(2,thumb,true));await process_frame
		mode._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(mode.touch_move==Vector2.ZERO and mode.walk_pad.active_finger==PassengerWalkPad.NO_FINGER,"focus loss resets every held touch")
		Input.parse_input_event(touch(2,thumb,false));await process_frame
		mode.queue_free();await process_frame
	var walker := PassengerController.new()
	walker.look_sensitivity=.001;walker.look(Vector2(20,0))
	check(is_equal_approx(walker.yaw,-.02),"look sensitivity is independent of movement and frame rate")
	walker.look(Vector2(0,100000))
	check(is_equal_approx(walker.pitch,-1.2),"camera pitch remains bounded")
	print("TOTAL_ECHECS|",failures)
	quit(1 if failures else 0)
