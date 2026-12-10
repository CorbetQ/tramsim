extends SceneTree
## Real Farcy approach in each direction, packaged sounds and mix transitions.
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL|", label)
	else:
		print("PASS|", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var clips: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TramAudio.DIR + "angers_2027/announcements.json"))
	var net := NetworkLoader.new()
	net.load_file("res://data/networks/angers_b.json")
	var count := 0
	for station in net.stations:
		if station.name != "Farcy": continue
		var segment: Array = station.stop_area.segments[0]
		var timetable: Array[float] = [120.0]
		var service := MissionSession.new(net, VehicleLibrary.citadis_302(), segment[0], segment[1] - 250.0, timetable, 35)
		service.stops = [station]
		service.phys.speed = 7.0
		var audio := TramAudio.new(null, null, "citadis_302", "angers__citadis_302")
		var captions: Array[String] = []
		audio.announcement.connect(func(text: String): captions.append(text))
		root.add_child(audio)
		audio.update(service, 0.3, false, false, false, .3, 0.8)
		check(captions.is_empty(), "pas d'annonce hors zone " + station.stop_id)
		service.offset += 140.0
		audio.update(service, 0.3, false, false, true, .3, 0.8)
		check(captions.is_empty(), "la pause ne consomme pas l'annonce")
		audio.update(service, 0.3, false, false, false, .3, 0.8)
		check(captions == ["Prochain arrêt, Farcy."], "déclenchement réel " + station.stop_id)
		check(audio.shots.get("pa", 0) == 1 and audio.players.pa.p2.playing, "voix française en lecture")
		for i in 12: audio.update(service, 0.3, false, false, false, .25, 0.8)
		check(captions.size() == 1, "une seule annonce par approche")
		check(audio.state.loop_gains.rain > .7 and audio.players.rain.p2.bus == audio.cabin_bus, "pluie extérieure filtrée en cabine")
		for i in 24: audio.update_state({"listener_mode":"exterior", "rain":.8, "underground":true, "passing":.6}, .25)
		check(audio.state.loop_gains.rain < .002 and audio.state.loop_gains.passing > .55, "abri et sonorisation du trafic")
		audio.voice_enabled = false
		audio._announce_station("Élysée")
		check(audio.shots.get("pa", 0) == 1 and captions.back() == "Prochain arrêt, Élysée.", "sous-titres seuls")
		audio.subtitles_enabled = false
		audio.voice_enabled = true
		audio._announce_station("Le Quai")
		check(audio.shots.get("pa", 0) == 2 and captions.size() == 2, "annonces seules")
		service.finished = true
		audio.update(service, 0.0, false, false, false, .1)
		check(audio.active_voice_count() == 0, "fin du service")
		await _release_audio(audio)
		net.graph.release(service.edge_id, service.train_id)
		count += 1
	check(count == 2, "les deux sens de Farcy")
	var covered := true
	for line_id in ["a", "b", "c"]:
		var other_net := NetworkLoader.new()
		other_net.load_file("res://data/networks/angers_%s.json" % line_id)
		for st in other_net.stations:
			covered = covered and clips.has(st.name)
	for filename in clips.values():
		var stream := TramAudio.stream_path(TramAudio.DIR + "angers_2027/" + str(filename), false)
		covered = covered and stream != null and stream.get_length() > .5
	check(covered and clips.size() == 42, "42 noms/flux des lignes A, B et C")
	var stop: Dictionary
	for st in net.stations:
		if st.name == "Farcy":
			stop = st
			break
	var segment: Array = stop.stop_area.segments[0]
	var free := FreeSession.new(net, VehicleLibrary.citadis_302(), segment[0], segment[1] - 110.0)
	free.phys.speed = 8.0
	var view := LineView.new()
	view.net = net
	view.geometric = true
	root.add_child(view)
	var audio := TramAudio.new(view, null, "citadis_302", "angers__citadis_302")
	root.add_child(audio)
	var traffic := AiTrams.new()
	var opposite: Dictionary
	for st in net.stations:
		if st.name == "Farcy" and st.stop_id != stop.stop_id:
			opposite = st
			break
	var own_position := view.pos3(free.edge_id, free.offset)
	var closest := INF
	var other_offset := 0.0
	for metre in range(0, 220, 2):
		var separation := view.pos3(opposite.edge, metre).distance_to(own_position)
		if separation < closest:
			closest = separation
			other_offset = metre
	var other := AiTram.new(net, VehicleLibrary.citadis_302(), "audio-croisement", "B", opposite.edge,
		other_offset, [opposite.edge], [1])
	other.phys.speed = 10.0
	traffic.trams.append(other)
	audio.update(free, .2, false, false, false, .25, 0.0, traffic)
	check(audio.shots.get("pa", 0) == 1, "annonce de la station en avant en conduite libre")
	check(audio.state.passing > .8 and closest < 12.0, "croisement sur les deux voies cartographiées")
	other.offset += 160.0
	audio.update(free, .2, false, false, false, .3, 0.0, traffic)
	check(audio.state.passing == 0.0, "extinction de la source éloignée")
	await _release_audio(audio)
	view.free()
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--record":
		await _record_approach(free, args[1])
	# Let deferred 3D players and pending mixer releases drain before shutdown.
	await process_frame
	await create_timer(0.15).timeout
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)

func _release_audio(audio: TramAudio) -> void:
	# A 3D voice is submitted on the physics tick following play(). Let that
	# tick complete, then drain the mixer's stop queue before freeing its buses.
	await physics_frame
	await physics_frame
	audio.stop_all()
	await create_timer(0.20).timeout
	audio.queue_free()
	await process_frame
	await process_frame

## Optional, clocked real-mixer capture. The default functional check writes nothing.
func _record_approach(service: MissionSession, output: String) -> void:
	if AudioServer.get_driver_name() == "Dummy":
		check(false, "le pilote ALSA est requis pour la capture")
		return
	var audio := TramAudio.new(null, null, "citadis_302", "angers__citadis_302")
	root.add_child(audio)
	var recorder := AudioEffectRecord.new()
	recorder.format = AudioStreamWAV.FORMAT_16_BITS
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, recorder)
	recorder.set_recording_active(true)
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 5000:
		await process_frame
		audio.update(service, .2, false, false, false, root.get_process_delta_time(), .8)
	recorder.set_recording_active(false)
	var recording := recorder.get_recording()
	AudioServer.remove_bus_effect(0, slot)
	check(recording != null and recording.get_length() > 4.0 and recording.save_to_wav(output) == OK,
		"capture réelle Master " + AudioServer.get_driver_name())
	await _release_audio(audio)
