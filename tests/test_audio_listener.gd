extends SceneTree
## Listener identity, independently routed environments and shared real-reader budget.
const Budget := preload("res://src/audio/audio_voice_budget.gd")
var fails := 0
class AudioView:
	extends Node3D
	var family := "citadis_302"
	var livery := {"variant_id": "lemans__citadis_302"}
	var modules: Array = []

func _initialize() -> void: _run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok: fails += 1; printerr("FAIL|", message)
	else: print("PASS|", message)
func driving(extra: Dictionary = {}) -> Dictionary:
	var st := {"speed": 7.0, "notch": 0.6, "external": true, "power_ok": true, "pantograph_up": true}
	st.merge(extra, true); return st
func _run() -> void:
	Budget.limit_override = 24
	var view := AudioView.new(); root.add_child(view)
	var module := Node3D.new(); view.add_child(module); module.position = Vector3(12, 0, 9)
	var bell := AudioStreamPlayer.new(); root.add_child(bell)
	var audio := TramAudio.new(view, bell, "citadis_302", "angers__citadis_302")
	audio.source_modules.assign([module])
	check(audio.set_listener_mode("passenger"), "salon can be configured before _ready")
	root.add_child(audio)
	for i in 90: audio.update_state(driving(), 1.0 / 60.0)
	check(audio.variant_id == "angers__citadis_302", "explicit pre-ready variant wins over view livery")
	check(audio.sound_profile.bank == "rotterdam_citadis_traction", "approved 302 bank preserved")
	check(audio.state.listener_mode == "passenger" and not audio.external, "legacy exterior flag does not override salon")
	check(audio._active("motor") == audio.players.motor.p3, "salon sources use spatial readers")
	check(audio.anchor.global_position.is_equal_approx(module.global_position), "salon anchor follows actual occupied modules")
	check(audio.players.motor.p3.bus == audio.passenger_bus, "salon uses its own onboard route")
	check(AudioServer.get_bus_effect_count(AudioServer.get_bus_index(audio.passenger_bus)) == 0, "no invented salon filter or train signature")
	check(audio.players.ambience.p2.bus == audio.cabin_bus, "outside ambience is separated from onboard emitters")
	audio.set_listener_mode("driver")
	for i in 15: audio.update_state(driving({"external": false}), 1.0 / 60.0)
	check(audio._active("motor") == audio.players.motor.p2 and not audio.players.motor.p3.playing, "driver keeps the established 2D cabin mix")
	check(audio.players.motor.p2.bus == audio.cabin_bus, "driver cabin filter is retained")
	audio.set_listener_mode("exterior")
	for i in 15: audio.update_state(driving(), 1.0 / 60.0)
	check(audio._active("motor") == audio.players.motor.p3 and audio.players.motor.p3.bus == TramAudio.BUS, "exterior retains established spatial mix")
	var background: Array[TramAudio] = []
	for i in 3:
		var other := TramAudio.new(null, null, "citadis_x05", "angers__citadis_x05")
		other.voice_priority = 10
		root.add_child(other); background.append(other)
	check(background[0].cabin_bus != audio.cabin_bus, "simultaneous listeners have independent cabin buses")
	audio.update_state(driving({"external": false, "bridge": true}), .016)
	background[0].update_state(driving({"external": false, "underground": true}), .016)
	check(AudioServer.get_bus_send(AudioServer.get_bus_index(audio.cabin_bus)) == TramAudio.BRIDGE_BUS, "second listener cannot overwrite foreground bridge acoustics")
	check(AudioServer.get_bus_send(AudioServer.get_bus_index(background[0].cabin_bus)) == TramAudio.TUNNEL_BUS, "second listener independently keeps tunnel acoustics")
	var peak := 0
	var foreground_preserved := true
	for frame in 80:
		audio.update_state(driving({"external": frame % 2 == 0}), .016)
		for other in background: other.update_state(driving(), .016)
		for layer in audio.LOOPS:
			if float(audio.gain[layer]) > .002 and not audio._active(layer).playing: foreground_preserved = false
		if frame % 8 == 0:
			for key in ["joint", "door_open", "door_chime", "emergency"]: audio._shot(key)
			audio.gong()
		var real_count := audio.active_voice_count()
		for other in background: real_count += other.active_voice_count()
		peak = maxi(peak, real_count)
		if real_count > Budget.limit(): check(false, "actual readers exceeded global limit"); break
		if frame % 8 == 0: await process_frame # Drain audio commands during accelerated stress.
	check(peak <= 24 and Budget.active_count() <= 24, "24-voice mobile envelope includes multiple trains, gong and view fades")
	check(foreground_preserved, "global pressure preserves every active foreground loop")
	audio._shot("emergency")
	check(audio._active("emergency").playing, "foreground emergency wins over background readers")
	var ui := UiAudio.new(); root.add_child(ui); ui.play("confirm")
	check(Budget.active_count() <= 24, "UI confirmations share the same admission budget")
	audio.update_state(driving({"paused": true}), .016)
	check(audio.active_voice_count() == 0, "paused listeners release active mixer capacity")
	for other in background: other.update_state(driving(), .1)
	audio.update_state(driving(), .016)
	check(Budget.active_count() <= 24 and audio._active("motor").playing, "resume re-admits foreground readers without exceeding capacity")
	audio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	audio.update_state(driving(), .016)
	check(audio.is_paused and audio.active_voice_count() == 0, "focus loss stays silent despite session updates")
	audio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	audio.update_state(driving({"paused": true}), .016)
	check(audio.is_paused, "focus return preserves manual pause")
	audio.update_state(driving(), .016)
	check(not audio.is_paused and Budget.active_count() <= 24, "focus return resumes only from an unpaused session state")
	Budget.limit_override = 32
	var desktop_peak := 0
	for frame in 20:
		audio.update_state(driving({"external": frame % 2 == 0}), .016)
		for other in background: other.update_state(driving(), .016)
		desktop_peak = maxi(desktop_peak, Budget.active_count())
		if frame % 8 == 0: await process_frame
	check(desktop_peak > 24 and desktop_peak <= 32, "desktop admits additional sources within its actual 32-voice limit")
	var owned_cabin := background[0].cabin_bus
	var owned_salon := audio.passenger_bus
	audio.stop_all()
	for other in background: other.stop_all()
	await process_frame
	audio.stop_all(); audio.queue_free(); ui.queue_free(); view.queue_free(); bell.queue_free()
	for other in background: other.queue_free()
	await process_frame; await process_frame
	check(Budget.active_count() == 0, "teardown removes every reserved voice")
	check(AudioServer.get_bus_index(owned_cabin) == -1 and AudioServer.get_bus_index(owned_salon) == -1, "teardown removes per-listener buses")
	Budget.limit_override = 0
	check(Budget.limit() == (24 if OS.has_feature("mobile") else 32), "production device budgets are 24 mobile and 32 desktop")
	print("GLOBAL_VOICE_PEAK|", peak)
	print("DESKTOP_VOICE_PEAK|", desktop_peak)
	print("TOTAL_ECHECS|", fails)
	await create_timer(.1).timeout
	quit(1 if fails else 0)
