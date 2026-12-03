extends SceneTree
## Capture the real passenger arrival and its geometric correction on the same station.
## godot --path . -s tests/audit/angers_passenger_shots.gd -- OUTPUT [STATION]

class ArrivalMarkers extends Control:
	var old_position: Vector2
	var landing: Vector2

	func _draw() -> void:
		draw_line(old_position, landing, Color.WHITE, 2.0, true)
		for point in [old_position, landing]:
			var is_new: bool = point == landing
			var color := Color("#28d5ab") if is_new else Color("#ff906e")
			var caption := "À quai" if is_new else "Ancien départ"
			draw_circle(point, 8.0, Color("#162431"))
			draw_circle(point, 5.0, color)
			var label_at: Vector2 = point + (Vector2(12, 24) if is_new else Vector2(12, -12))
			draw_string_outline(ThemeDB.fallback_font, label_at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 5, Color("#162431"))
			draw_string(ThemeDB.fallback_font, label_at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Capture requires a display and an output directory"); quit(1); return
	var target := args[1] if args.size() > 1 else "Allonneau-Dunant"
	var output := ProjectSettings.globalize_path(args[0])
	if DirAccess.make_dir_recursive_absolute(output) != OK: quit(1); return
	root.size = Vector2i(1280, 720)
	var mode := PassengerMode.new()
	root.add_child(mode)
	if not mode.start("Angers", "res://data/free/angers.json", 13.5, 225.0, false): quit(1); return
	mode.set_process(false)
	var station := {}
	for item in mode.net.stations:
		if item.name == target:
			station = item; break
	var current := Vector3.INF
	for place in mode.places:
		if place.kind == "station" and place.name == target:
			current = place.pos; break
	if station.is_empty() or not current.is_finite(): printerr("Unknown station: ", target); quit(1); return
	var old := mode.view.pos3(station.edge, station.offset) + Vector3.RIGHT * 3.0
	mode.go_to(current)
	mode.view.city.radius = 180.0
	mode.view.warm_track_sectors(current)
	mode.view.update_sectors(current)
	root.disable_3d = true
	var ready := await CityScene.prepare_region(mode.view.city, current)
	root.disable_3d = false
	if not ready: printerr("Incomplete station scenery: ", target); quit(1); return
	mode.view.cam.make_current()
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var filename := StationLayout.norm(target).replace(" ", "-")
	var first := root.get_texture().get_image().save_jpg(output.path_join(filename + "-passager.jpg"), 0.94)
	for child in mode.get_children():
		if child is Control: child.hide()
	var camera := Camera3D.new()
	mode.view.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 46.0
	camera.global_position = current + Vector3.UP * 115
	camera.look_at(current, Vector3.FORWARD)
	camera.make_current()
	await process_frame
	var markers := ArrivalMarkers.new()
	root.add_child(markers)
	markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	markers.old_position = camera.unproject_position(old)
	markers.landing = camera.unproject_position(current)
	markers.queue_redraw()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var aerial := root.get_texture().get_image().save_jpg(output.path_join(filename + "-aerien.jpg"), 0.94)
	print("PASSENGER_SHOTS|", target, "|from=", old, "|to=", current)
	mode.queue_free(); markers.queue_free()
	await CityScene.drain_background_jobs(self)
	quit(0 if first == OK and aerial == OK else 1)
