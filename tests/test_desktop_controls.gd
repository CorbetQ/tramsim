extends SceneTree
const Controls := preload("res://src/input/desktop_controls.gd")
func _initialize() -> void:
	var prefs := {}
	assert(Controls.action_for(prefs,"keys",KEY_J) == "saloon_lights")
	assert(Controls.action_for(prefs,"keys",KEY_UP) == "traction")
	assert(Controls.action_for(prefs,"buttons",JOY_BUTTON_A) == "doors")
	assert(Controls.assign(prefs,"horn","keys",KEY_O) != "")
	assert(Controls.assign(prefs,"horn","keys",KEY_F1) != "")
	assert(Controls.assign(prefs,"horn","keys",KEY_G) == "")
	assert(Controls.action_for(prefs,"keys",KEY_K) == "")
	assert(Controls.action_for(JSON.parse_string(JSON.stringify(prefs)),"keys",KEY_G) == "horn")
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	assert(Controls.lever(prefs,event) == null)
	prefs.desktop_controls.lever = {"device":Controls.device_key(event.device),"axis":JOY_AXIS_LEFT_Y,"sign":-1}
	event.axis_value = -1
	assert(is_equal_approx(Controls.lever(prefs,event),1.0))
	event.axis_value = 0.05
	assert(is_zero_approx(Controls.lever(prefs,event)))
	event.axis = JOY_AXIS_RIGHT_X
	assert(Controls.lever(prefs,event) == null)
	print("Commandes PC : touches, manette, persistance et axe USB validés.")
	quit()
