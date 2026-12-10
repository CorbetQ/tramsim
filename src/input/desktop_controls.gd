extends RefCounted
## Physical keys allow AZERTY/QWERTY aliases. Button indices follow Godot's controller mapping.
const KEYS := {
	"traction":[KEY_W, KEY_Z, KEY_UP], "brake":[KEY_S, KEY_DOWN], "neutral":[KEY_X],
	"emergency":[KEY_SPACE], "doors":[KEY_O], "horn":[KEY_K], "camera":[KEY_C],
	"map":[KEY_M, KEY_A], "pantograph":[KEY_P], "reverser":[KEY_V], "sand":[KEY_B],
	"headlights":[KEY_H], "saloon_lights":[KEY_J], "wiper":[KEY_E], "mirrors":[KEY_N], "autopilot":[KEY_L],
	"hud":[KEY_I], "rerail":[KEY_R], "traffic":[KEY_T]
}
const BUTTONS := {
	"traction":JOY_BUTTON_DPAD_UP, "brake":JOY_BUTTON_DPAD_DOWN, "neutral":JOY_BUTTON_DPAD_LEFT,
	"emergency":JOY_BUTTON_X, "doors":JOY_BUTTON_A, "horn":JOY_BUTTON_B,
	"camera":JOY_BUTTON_Y, "map":JOY_BUTTON_BACK, "pantograph":JOY_BUTTON_RIGHT_SHOULDER
}
const LABELS := {
	"traction":"Traction +", "brake":"Freinage +", "neutral":"Neutre", "emergency":"Frein d’urgence",
	"doors":"Portes", "horn":"Gong", "camera":"Changer de vue", "map":"Plan",
	"pantograph":"Alimentation", "reverser":"Changement de cabine", "sand":"Sablage",
	"headlights":"Phares", "saloon_lights":"Éclairage voyageurs", "wiper":"Essuie-glace", "mirrors":"Rétroviseurs",
	"autopilot":"Pilote automatique", "hud":"Affichage cabine", "rerail":"Remise sur voie", "traffic":"Trafic"
}

static func values(settings: Dictionary, kind: String, action: String) -> Array:
	var custom: Dictionary = settings.get("desktop_controls", {}).get(kind, {})
	if custom.has(action): return [int(custom[action])]
	if kind == "keys": return KEYS.get(action, [])
	return [BUTTONS[action]] if BUTTONS.has(action) else []

static func action_for(settings: Dictionary, kind: String, code: int) -> String:
	for action in KEYS:
		if code in values(settings, kind, action): return action
	return ""

static func assign(settings: Dictionary, action: String, kind: String, code: int) -> String:
	if not KEYS.has(action) or kind not in ["keys", "buttons"]: return "Commande inconnue."
	if kind == "keys" and code in [KEY_ESCAPE, KEY_F1, KEY_F11]: return "Cette touche est réservée."
	var other := action_for(settings, kind, code)
	if other != "" and other != action: return "Déjà affecté à « %s »." % LABELS[other]
	var profile: Dictionary = settings.get("desktop_controls", {})
	var custom: Dictionary = profile.get(kind, {})
	custom[action] = code
	profile[kind] = custom
	settings.desktop_controls = profile
	return ""

static func device_key(device: int) -> String:
	if device not in Input.get_connected_joypads(): return ""
	var guid := Input.get_joy_guid(device)
	return guid if guid != "" else Input.get_joy_name(device)

static func lever(settings: Dictionary, event: InputEventJoypadMotion) -> Variant:
	var axis: Dictionary = settings.get("desktop_controls", {}).get("lever", {})
	if event.axis != int(axis.get("axis", -1)) or device_key(event.device) != str(axis.get("device", "")): return null
	var value := clampf(event.axis_value * float(axis.get("sign", 1.0)), -1.0, 1.0)
	const DEADZONE := 0.1
	return signf(value) * maxf(0.0, absf(value) - DEADZONE) / (1.0 - DEADZONE)
