extends SceneTree
## Capture the real simulation in the original metric Blender perspectives.
## godot --path . -s tests/audit/angers_farcy_comparison.gd -- OUTPUT {302|305|405|quais}

const FLEETS := {"302":"angers__citadis_302", "305":"angers__citadis_x05", "405":"angers__concept_citadis_405"}
const CAMERA_DATA := "res://tests/audit/angers_farcy_cameras.json"
var view := LineView.new()
var camera := Camera3D.new()
var net := NetworkLoader.new()
var session: FreeSession
var output: String
var weather := WeatherView.new()
var measurements: Array[Dictionary] = []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		printerr("Capture requires OUTPUT, 302/305/405/quais and a display")
		quit(1)
		return
	output = ProjectSettings.globalize_path(args[0])
	var tag := str(args[1])
	var model := "305" if tag == "quais" else tag
	if not FLEETS.has(model) or DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	OS.set_environment("TRAMSIM_EDITION", "angers")
	root.disable_3d = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	PbrMaterials.set_profile("high")
	net.load_file("res://data/free/angers.json")
	var vehicle := VehicleLibrary.for_fleet(StockCatalog.find(FLEETS[model]), net.meta)
	var station: Dictionary
	for s in net.stations:
		if str(s.stop_id) == "2FARC": station = s
	if station.is_empty():
		printerr("Missing Farcy stop")
		quit(1)
		return
	root.add_child(view)
	view.stream_tracks = true
	view.build(net, station.edge, vehicle)
	view.headlights_full = true
	root.add_child(camera)
	view.add_child(weather)
	session = FreeSession.new(net, vehicle, station.edge, float(station.offset), false)
	session.offset += session.direction * vehicle.length_m * 0.5
	view.update_from(session, true)
	if not view.baked_infrastructure or view.city == null or view.rig.hd == null or not view.rig.hd.entry.get("farcy", false):
		printerr("The offline Angers map and Farcy stock are required")
		quit(1)
		return
	view.city.radius = 350.0
	view.set_hour(14.0)
	var ok := true
	if tag == "quais":
		for id in ["elysee", "farcy", "le-quai"]:
			if not _selected("quai_" + str(id)): continue
			if not await _quay(id):
				ok = false
				break
	else:
		var poses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMERA_DATA))
		var center := view.modules[view.modules.size() / 2].global_position
		ok = await _warm(center)
		for id in poses:
			if not ok or not str(id).begins_with(tag + "_") or not _selected(id): continue
			ok = await _train(id, poses[id])
	var report := FileAccess.open(output.path_join(tag + ".json"), FileAccess.WRITE)
	if report != null:
		report.store_string(JSON.stringify(measurements, "  ") + "\n")
		report.close()
	else: ok = false
	root.disable_3d = true
	view.queue_free()
	await CityScene.drain_background_jobs(self)
	StockHD.reset_cache()
	quit(0 if ok and not measurements.is_empty() else 1)

func _selected(id: String) -> bool:
	var poses := OS.get_environment("ANGERS_FARCY_POSES").split(",", false)
	return poses.is_empty() or id in poses

func _warm(center: Vector3) -> bool:
	root.disable_3d = true
	if not await CityScene.prepare_region(view.city, center):
		printerr("Incomplete city coverage at ", center)
		return false
	view.warm_track_sectors(center)
	view.update_sectors(center)
	return true

func _quay(id: String) -> bool:
	var center: Vector2 = view.station_identity._baked_centers[id]
	if not await _warm(Vector3(center.x, 0, center.y)): return false
	var holder: Node3D = view.station_identity.owners[id]
	var shelters := holder.find_children("AbriIrigo_*", "Node3D", false, false)
	if shelters.is_empty(): return false
	view.rig.hd.set_lod(0)
	var shelter := shelters[shelters.size() - 1 if id == "le-quai" else 0] as Node3D
	var frame := shelter.global_transform.orthonormalized()
	camera.position = frame * (Vector3(-8.1, 2.8, -4.1) if id == "le-quai" else Vector3(-6.25, 1.67, -1.55))
	camera.look_at(frame * Vector3(0.7, 1.27, -0.07))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.set_perspective(58, 0.07, 1500)
	return await _capture("quai_" + id, Vector2i(1440, 941), 14.0)

func _from_blender(value: Array) -> Vector3:
	return Vector3(-float(value[1]), float(value[2]), -float(value[0]))

func _train(id: String, pose: Dictionary) -> bool:
	root.disable_3d = true
	var hour := 22.0 if id.ends_with("_nuit") else 14.0
	view.set_hour(hour)
	var cab := id.ends_with("_cab")
	if cab:
		var upcoming := session.next_station_ahead()
		view.cab_data = {"speed_kmh": session.phys.speed * 3.6, "limit_kmh": session.speed_limit() * 3.6,
			"next_stop": str(upcoming.get("name", "—")), "distance_m": session.station_distance(upcoming) if not upcoming.is_empty() else -1.0,
			"lamps":{"doors":session.doors_open, "panto":session.pantograph_up, "power":session.power_ok, "headlights":view.headlights_full}}
	view.update_from(session, not cab)
	if not cab: view.rig.hd.set_lod(0)
	var rig := view.rig
	var behind := clampf(rig.length * 0.5 - float(pose.eye[0]), 0.0, rig.length)
	var index := view.modules.size() - 1
	for i in view.modules.size():
		if behind <= rig.module_starts[i] + rig.module_lengths[i]:
			index = i
			break
	var local_center := -rig.length * 0.5 + rig.module_starts[index] + rig.module_lengths[index] * 0.5
	var frame := view.modules[index].global_transform.orthonormalized()
	camera.global_position = frame * (_from_blender(pose.eye) - Vector3.BACK * local_center)
	var direction := frame.basis * _from_blender(pose.forward)
	camera.look_at(camera.position + direction, frame.basis * _from_blender(pose.up))
	var znear := 0.055
	var width := znear * float(pose.sensor_width_mm) / float(pose.lens_mm)
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.set_frustum(width, Vector2(pose.shift_x, pose.shift_y) * width, znear, 1800)
	return await _capture(id, Vector2i(pose.size[0], pose.size[1]), hour)

func _capture(id: String, dimensions: Vector2i, hour: float) -> bool:
	root.size = dimensions
	camera.make_current()
	# Lighting assignments use the active driving camera, including free views.
	view.cam.global_transform = camera.global_transform
	var sky := WeatherState.new()
	# Match the wet rails in the Cycles night exposures after a passing shower.
	if id.ends_with("_nuit"):
		sky.configure("rain")
		sky.step(600.0)
		sky.set_preset("clear")
		sky.step(90.0)
	weather.wet = clampf(sky.wetness * 1.15, 0, 1)
	weather.apply(sky, view)
	view.night_lights._scan()
	view.night_lights._process(2.1)
	root.disable_3d = false
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != dimensions or image.save_png(output.path_join(id + ".png")) != OK:
		printerr("Incomplete image ", id)
		return false
	var eye := camera.global_position
	measurements.append({"id":id, "size":[dimensions.x, dimensions.y], "hour":hour,
		"eye":[eye.x, eye.y, eye.z], "backend":RenderingServer.get_current_rendering_method(),
		"gpu":RenderingServer.get_video_adapter_name(), "pbr":PbrMaterials.profile, "wet":weather.wet,
		"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))})
	print("ANGERS_FARCY_CAPTURE|", id, "|", dimensions)
	return true
