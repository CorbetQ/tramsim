extends AcceptDialog
const Controls := preload("res://src/input/desktop_controls.gd")
var settings: Dictionary
var selection := OptionButton.new()
var info := Label.new()
var keyboard := Button.new()
var controller := Button.new()
var axis := Button.new()
var listening := ""

func _ready() -> void:
	title = "Commandes de conduite"
	exclusive = true
	get_ok_button().text = "Fermer"
	confirmed.connect(queue_free)
	close_requested.connect(queue_free)
	canceled.connect(queue_free)
	var box := VBoxContainer.new()
	add_child(box)
	for action in Controls.KEYS: selection.add_item(Controls.LABELS[action])
	box.add_child(selection)
	selection.item_selected.connect(func(_i): _refresh())
	for pair in [[keyboard,"keys"], [controller,"buttons"], [axis,"lever"]]:
		box.add_child(pair[0])
		pair[0].pressed.connect(_listen.bind(pair[1]))
	var reset := Button.new()
	reset.text = "Rétablir les commandes par défaut"
	reset.pressed.connect(func(): settings.erase("desktop_controls"); _refresh())
	box.add_child(reset)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	window_input.connect(_capture)
	_refresh()

func _action() -> String:
	return Controls.KEYS.keys()[selection.selected]

func _refresh() -> void:
	listening = ""
	var names := PackedStringArray()
	for key in Controls.values(settings, "keys", _action()):
		names.append(OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(key)))
	keyboard.text = "Clavier · " + " / ".join(names)
	var buttons := Controls.values(settings, "buttons", _action())
	controller.text = "Manette · " + ("bouton %s" % buttons[0] if not buttons.is_empty() else "affecter un bouton")
	var lever: Dictionary = settings.get("desktop_controls", {}).get("lever", {})
	axis.text = "Manipulateur USB · " + ("axe %s" % lever.axis if lever.has("axis") else "affecter un axe centré")
	info.text = "Choisissez une commande puis son entrée."

func _listen(kind: String) -> void:
	listening = kind
	info.text = "Depuis le neutre, poussez le manipulateur vers la traction." if kind == "lever" else "Appuyez sur la touche ou le bouton à affecter."

func _capture(event: InputEvent) -> void:
	if listening.is_empty(): return
	var error := ""
	if listening == "lever" and event is InputEventJoypadMotion and absf(event.axis_value) > 0.55:
		var profile: Dictionary = settings.get("desktop_controls", {})
		profile.lever = {"axis":event.axis, "device":Controls.device_key(event.device), "sign":signf(event.axis_value)}
		settings.desktop_controls = profile
	elif listening == "keys" and event is InputEventKey and event.pressed and not event.echo:
		error = Controls.assign(settings, _action(), listening, event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	elif listening == "buttons" and event is InputEventJoypadButton and event.pressed:
		error = Controls.assign(settings, _action(), listening, event.button_index)
	else: return
	set_input_as_handled()
	_refresh()
	if not error.is_empty(): info.text = error
