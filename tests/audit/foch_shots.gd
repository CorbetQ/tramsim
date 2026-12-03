extends SceneTree
## Fixed geographic cameras. Run against both revisions with the same renderer and window size.
## godot --path . -s tests/audit/foch_shots.gd -- OUTPUT [mobile]

# Latitude, longitude, metres above local ground. The tram stays on line C for every pose.
const POSES := [
	{"id":"maison-bleue","station":"Foch-Maison Bleue","eye":[47.46929,-0.54920,2.1],"target":[47.46971,-0.54920,10.8],"hour":14.0,"fov":53.0,"offset":5.0},
	{"id":"mosaique","station":"Foch-Maison Bleue","eye":[47.46945,-0.54903,2.0],"target":[47.46967,-0.54920,19.5],"hour":14.0,"fov":52.0,"offset":5.0},
	{"id":"boulevard","station":"Foch-Maison Bleue","eye":[47.46844,-0.55018,14.0],"target":[47.46947,-0.54905,4.0],"hour":15.0,"fov":55.0,"offset":5.0},
	{"id":"facade-foch","station":"Foch-Maison Bleue","eye":[47.4688653,-0.5496139,2.45],"target":[47.4690484,-0.54989384,15.0],"hour":15.0,"fov":63.0,"offset":5.0},
	{"id":"arcades","station":"Foch-Maison Bleue","eye":[47.4690214,-0.5497641,2.30],"target":[47.4690484,-0.54989384,4.3],"hour":15.0,"fov":64.0,"offset":5.0},
	{"id":"haras","station":"Foch-Haras","eye":[47.4670478,-0.5524129,2.25],"target":[47.4669135,-0.5521245,5.5],"hour":15.0,"fov":45.0,"offset":5.0},
	{"id":"haras-quai","station":"Foch-Haras","eye":[47.46661,-0.55280,2.0],"target":[47.46685,-0.55229,4.2],"hour":16.0,"fov":60.0,"offset":25.0},
	{"id":"heure-bleue","station":"Foch-Maison Bleue","eye":[47.46929,-0.54920,2.1],"target":[47.46971,-0.54920,10.8],"hour":20.5,"fov":53.0,"offset":5.0},
	{"id":"foch-aerien","station":"Foch-Maison Bleue","eye":[47.46849,-0.54890,100.0],"target":[47.46913,-0.54958,0.0],"hour":14.0,"fov":60.0,"offset":13.0},
]
var game
var camera := Camera3D.new()
var measurements := []

func _init() -> void:
	_run.call_deferred()

func _world(llh: Array) -> Vector3:
	var xz: Vector2 = game.view.station_identity._point(llh)
	var position := Vector3(xz.x, 0.0, xz.y)
	position.y = game.view.ground_at(position) + float(llh[2])
	return position

func _shot(pose: Dictionary, directory: String) -> bool:
	var station := {}
	for s in game.net.stations:
		if StationIdentityView.key(s.name) == StationIdentityView.key(pose.station):
			station = s
			break
	if station.is_empty(): return false
	var edge := str(station.edge)
	game.session.edge_id = edge
	game.session.route.assign([edge])
	game.session.offset = clampf(pose.offset, 0, game.net.graph.edges[edge].length)
	game.session.initialize_power()
	game.view._rig_fresh = true
	game.hour0 = pose.hour - game.session.time_s / 3600.0
	game._process(0.016)
	var target := _world(pose.target)
	var eye := _world(pose.eye)
	camera.position = eye
	camera.fov = pose.fov
	camera.look_at(target, Vector3.UP)
	camera.make_current()
	root.disable_3d = true
	var loaded := await CityScene.prepare_region(game.view.city, target)
	root.disable_3d = false
	if not loaded: return false
	game.view.warm_track_sectors(target)
	game.view.update_sectors(target)
	for frame in 6: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.save_jpg(directory.path_join(str(pose.id)+".jpg"), 0.96) != OK: return false
	measurements.append({"pose":pose,"eye_m":[eye.x,eye.y,eye.z],"target_m":[target.x,target.y,target.z],
		"size":[img.get_width(),img.get_height()], "renderer":VisualEffects.renderer(),
		"textures":PbrMaterials.profile,"draws":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))})
	print("FOCH_SHOT|", pose.id, "|",measurements.back().draws, "|",measurements.back().primitives)
	return true

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Capture requires OUTPUT and a display"); quit(1); return
	var directory := ProjectSettings.globalize_path(args[0])
	if DirAccess.make_dir_recursive_absolute(directory) != OK: quit(1); return
	root.size = DisplayServer.window_get_size()
	var mobile := "mobile" in args.slice(1)
	DayNight.low_quality = mobile
	Engine.set_meta("tramsim_benchmark", true)
	Engine.set_meta("tramsim_benchmark_city", "Angers")
	game = load("res://src/ui/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.save.settings.tutorial_done = true
	game.save.settings.traffic = false
	game.net_path = "res://data/networks/angers_c.json"
	game.free_mode = false
	var deadline := Time.get_ticks_msec() + 120000
	while not game.city_preload.is_ready("Angers"):
		if not game.city_preload.error.is_empty() or Time.get_ticks_msec() >= deadline:
			printerr("City preparation failed: ", game.city_preload.error); quit(1); return
		await process_frame
	var network: NetworkLoader = game.city_preload.network(game.net_path)
	if network == null:
		printerr("Prepared line C unavailable"); quit(1); return
	game.vehicle = VehicleLibrary.for_fleet(StockCatalog.find("angers__citadis_x05"), network.meta)
	game.mission = network.missions()[0]
	game._start()
	game.paused = true
	game.external_cam = true
	game.set_process(false)
	for child in game.get_children():
		if child is Control or child is CanvasLayer: child.hide()
	if mobile:
		VisualEffects.apply_profile("mobile", game.view.day_night.env, game.view.day_night.sun, root, VisualEffects.renderer())
	PbrMaterials.set_profile("mobile" if mobile else "high")
	game.view.city.radius = 300
	game.add_child(camera)
	camera.far = 2200
	var ok := true
	var requested := OS.get_environment("FOCH_POSES").split(",", false)
	for pose in POSES:
		if not requested.is_empty() and not str(pose.id) in requested: continue
		if not await _shot(pose, directory):
			printerr("Incomplete capture: ", pose.id); ok = false; break
	if measurements.is_empty() or (not requested.is_empty() and measurements.size() != requested.size()):
		printerr("Incomplete pose selection: ", requested); ok = false
	var report := FileAccess.open(directory.path_join("measurements.json"), FileAccess.WRITE)
	if report: report.store_string(JSON.stringify(measurements, "  ")+"\n"); report.close()
	else: ok = false
	game.queue_free()
	await CityScene.drain_background_jobs(self)
	StockHD.reset_cache()
	quit(0 if ok else 1)
