extends SceneTree

var failures := PackedStringArray()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func windshield_height(shell: MeshInstance3D) -> float:
	var low := INF
	var high := -INF
	for surface in shell.mesh.get_surface_count():
		var glass := shell.mesh.surface_get_material(surface)
		if glass == null or not glass.resource_name.begins_with("Pare-brise feuillet"): continue
		var arrays := shell.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			# Isolate the front glazing from the cab side windows sharing its material.
			if points[i].z >= -1.0 or absf(normals[i].z) <= .67: continue
			low = minf(low, points[i].y)
			high = maxf(high, points[i].y)
	return high - low

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if OS.get_cmdline_user_args().has("--performance"): VisualEffects.prepare_content("performance")
	root.size = Vector2i(1280,720)
	var ids := ["angers__citadis_302", "angers__citadis_x05", "angers__concept_citadis_405"]
	for id in ids:
		var vehicle := StockCatalog.find(id)
		check(not vehicle.is_empty(), "Missing catalogue entry " + id)
		if vehicle.is_empty(): continue
		var livery := TramModel.livery_for({"id":"angers_b", "city":"Angers", "line":"B", "destination":"MONPLAISIR"}, vehicle)
		var rig := TramModel.build_rig(livery)
		var errors := StockHD.check(id, rig, true)
		check(errors.is_empty(), id + ": " + str(errors))
		if rig.hd == null:
			check(false, "Rendering fallback " + id)
			for module in rig.modules: module.free()
			continue
		var hd: StockHD.HD = rig.hd
		check(hd.entry.get("farcy", false), "Wrong model " + id)
		var container := Node3D.new()
		root.add_child(container)
		for module in rig.modules: container.add_child(module)
		rig.layout_straight()
		var front := StockHD.find(hd.lods[0][0], "module_00") as Node3D
		check(front != null and front.find_child("door_0_R*", true, false) != null, "Front door missing")
		# The imported body retains its original sampler and PBR materials.
		# Duplicating these surfaces turned the white nose black on Compatibility.
		var shell := front.find_child("body*", true, false) as MeshInstance3D
		check(shell != null and shell.mesh.get_surface_count() > 4, "Missing source body " + id)
		if shell != null:
			var measured_heights := {"angers__citadis_302":1.8322, "angers__citadis_x05":1.8465, "angers__concept_citadis_405":1.9025}
			check(absf(windshield_height(shell) - float(measured_heights[id])) < .02, "Windshield proportions " + id)
			for surface in shell.mesh.get_surface_count():
				check(shell.get_active_material(surface) == shell.mesh.surface_get_material(surface), "Altered source finish " + id)
		rig.set_doors(false)
		rig.set_pantograph(false)
		rig.snap()
		var closed: Array = []
		for door in hd.doors: closed.append(door.node.global_position)
		var pantograph: Node3D = hd.pantos[0].head
		var down := pantograph.global_position.y
		rig.set_doors(true, "left"); rig.set_pantograph(true); rig.snap()
		check(pantograph.global_position.y > down + 1.0, "Pantograph does not rise " + id)
		for i in hd.doors.size():
			var door: Dictionary = hd.doors[i]
			var delta: float = closed[i].distance_to(door.node.global_position)
			check(delta > .4 if door.side < 0 else delta < .001, "Wrong door displacement " + str(door.node.name))
		hd.update({"headlights":1.0, "interior":true, "wiper":true, "destination":"MONPLAISIR"}, .4)
		check(hd.energy("head_A") > 0 and hd.energy("tail_B") > 0 and hd.energy("interior") > 0, "Optics " + id)
		check(hd.saloon_lights.size() >= rig.modules.size() and hd.saloon_lights[0].visible and hd.cab_task_light.visible, "Salon and cab illumination " + id)
		check(hd.headlamp_glints.size() == 4 and hd.headlamp_glints[0].visible, "Night headlight lenses " + id)
		hd.update({"headlights":0.0, "interior":false, "wiper":true}, .1)
		check(not hd.saloon_lights[0].visible and not hd.cab_task_light.visible and not hd.headlamp_glints[0].visible, "Cabin and optics switch off " + id)
		check(hd.wipers.size() >= 2 and hd.wiper_angle() > 0, "Wiper linkage " + id)
		check(hd.signs.size() >= 2, "Dynamic destination " + id)
		var cab := hd.ensure_cab(rig)
		check(cab != null and cab.controls.size() >= CabActions.actions().size() and cab.camera_node != null, "Driver cab " + id)
		if id == "angers__citadis_x05":
			cab.update({"speed_kmh":32, "next_stop":"Le Quai", "signal":"Voie libre"}, .3)
			check(cab.screens.last.get("info", "").contains("Le Quai") and cab.screens.last.get("speed", "").contains("32 km/h"), "305 dashboard telemetry")
		hd.set_cab_visible(true)
		var camera := Camera3D.new()
		container.add_child(camera)
		camera.fov = 62
		camera.global_transform = cab.camera_transform()
		await process_frame
		for ctl in cab.controls:
			var point: Vector3 = ctl.node.global_transform * ctl.aabb.get_center()
			var screen := camera.unproject_position(point)
			check(not camera.is_position_behind(point) and root.get_visible_rect().has_point(screen), id + " control outside driver view " + str(ctl.action))
			check(cab.pick(camera, screen).get("action") == ctl.action, id + " control picking " + str(ctl.action))
		for level in 4:
			hd.set_lod(level)
			check(hd.lods[level][0].visible, "LOD hidden " + str(level))
		hd.set_lod(0)
		TramInterior.attach(rig, VehicleProfile.new())
		var seat_count := 0
		for module in rig.modules:
			seat_count += module.get_node("PassengerInterior").get_meta("seats").size()
		check(seat_count > 24, "Passenger seat anchors " + id)
		print(id, " modules=", rig.modules.size(), " triangles=", rig.triangles, " doors/side=", hd.entry.doors, " seats=", seat_count, " head_y=", pantograph.global_position.y)
		container.free()
	StockHD.reset_cache()
	print("Farcy stock failures: ", failures.size())
	quit(0 if failures.is_empty() else 1)
