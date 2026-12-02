extends SceneTree
## Captures reproductibles des vraies scènes angevines (ni image IA ni scène de substitution).
## Usage : godot --path . -s tests/audit/angers_twin_shots.gd -- <sortie> [mobile]
## Le mode « mobile » rend le contenu Mobile sur le pilote disponible : aucun FPS Android n'en est déduit.
var output := "build/angers-visual"
var mobile := false
var records: Array = []

func _init() -> void:
	_run.call_deferred()

func _station(main, name_: String) -> Dictionary:
	for station in main.net.stations:
		if StationIdentityView.key(str(station.name)) == StationIdentityView.key(name_): return station
	return {}

func _place(main, station: Dictionary, hour: float) -> Vector3:
	var edge := str(station.edge)
	main.session.edge_id = edge; main.session.route.assign([edge])
	main.session.offset = clampf(float(station.offset), 0.1, float(main.net.graph.edges[edge].length) - 0.1)
	main.session.initialize_power()
	main.view._rig_fresh = true
	main.hour0 = hour - main.session.time_s / 3600.0; main.view.set_hour(hour)
	await process_frame
	var position: Vector3 = main.view.pos3(edge, main.session.offset)
	if main.view.city != null:
		if not await CityScene.prepare_region(main.view.city, position):
			printerr("Chargement du secteur incomplet : ", station.name)
			quit(1)
	if main.view.has_method("warm_track_sectors"): main.view.warm_track_sectors(position)
	return position

func _capture(main, camera: Camera3D, name_: String, station: Dictionary) -> void:
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := output.path_join(name_ + ".png")
	image.save_png(path)
	var histogram: Dictionary = load("res://tests/test_render_budgets.gd").histogram(image)
	var record := {"id": name_, "station": str(station.name), "renderer": VisualEffects.renderer(),
		"content_profile": "mobile" if mobile else "pc", "size_px": [image.get_width(), image.get_height()],
		"texture_profile": PbrMaterials.profile,
		"camera": [camera.global_position.x, camera.global_position.y, camera.global_position.z],
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"histogram": histogram, "image": name_ + ".png"}
	records.append(record)
	print("ANGERS_SHOT|%s|draws=%d|tris=%d|luma=%.3f" % [name_, record.draw_calls, record.triangles, histogram.luma])

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Un affichage réel ou virtuel est requis pour capturer le rendu."); quit(1); return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: output = args[0]
	mobile = "mobile" in args.slice(1)
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	DayNight.low_quality = mobile
	var main = load("res://src/ui/main.tscn").instantiate(); root.add_child(main)
	await process_frame
	main.save.settings.tutorial_done = true; main.save.settings.traffic = false
	main.net_path = "res://data/networks/angers_c.json"; main.free_mode = false
	var network := NetworkLoader.new(); network.load_file(main.net_path)
	main.vehicle = VehicleLibrary.for_fleet(StockCatalog.find("angers__citadis_x05"), network.meta)
	main.mission = network.missions()[0]; main._start(); main.paused = true
	for child in main.get_children():
		if child is Control or child is CanvasLayer: child.visible = false
	if mobile:
		VisualEffects.apply_profile("mobile", main.view.day_night.env, main.view.day_night.sun, root, VisualEffects.renderer())
		PbrMaterials.set_profile("mobile")
	else:
		# Même en rendu logiciel Compatibility, exercer le contenu de texture PC (2048² / anti-répétition).
		# Les effets propres à Forward+ ne sont pas simulés ni revendiqués.
		PbrMaterials.set_profile("high")
	var camera := Camera3D.new(); camera.fov = 58.0; camera.far = 4000
	main.add_child(camera); camera.make_current()
	var errors := 0
	for requested in ["Ralliement", "Foch - Maison Bleue", "Les Gares"]:
		var station := _station(main, requested)
		if station.is_empty():
			printerr("Station absente : ", requested); errors += 1; continue
		var position := await _place(main, station, 14.0)
		var edge := str(station.edge); var offset := float(station.offset)
		var length_: float = main.net.graph.edges[edge].length
		var direction: Vector3 = main.view.pos3(edge, minf(offset + 4, length_)) - main.view.pos3(edge, maxf(offset - 4, 0))
		direction.y = 0; direction = direction.normalized()
		var side := direction.cross(Vector3.UP)
		var key := StationIdentityView.key(requested).replace(" ", "_")
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE; camera.fov = 58
		camera.global_position = position - direction * 24 + side * 4.5 + Vector3.UP * 1.7
		camera.look_at(position + direction * 40 + Vector3.UP * 2.5, Vector3.UP)
		await _capture(main, camera, key + "_ground_day", station)
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL; camera.size = 135
		camera.global_position = position + Vector3.UP * 150
		camera.look_at(position, Vector3.FORWARD)
		await _capture(main, camera, key + "_aerial_day", station)
		if requested == "Foch - Maison Bleue":
			await _place(main, station, 22.0)
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE; camera.fov = 58
			camera.global_position = position - direction * 24 + side * 4.5 + Vector3.UP * 1.7
			camera.look_at(position + direction * 40 + Vector3.UP * 2.5, Vector3.UP)
			await _capture(main, camera, key + "_ground_night", station)
	var report := FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"description": "Actual TramSim game scene, fixed camera poses. Content profile is independent of the renderer; no physical-device FPS claim.", "shots": records}, "  "))
	main.queue_free(); await process_frame; await process_frame
	StockHD.reset_cache()
	quit(1 if errors else 0)
