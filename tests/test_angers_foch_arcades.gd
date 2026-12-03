extends SceneTree

var failures := 0

func _init() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("ECHEC: ", message)
	else:
		print("ok: ", message)

func _depth(mesh_: Mesh, x: float, y: float) -> float:
	var nearest := INF
	var eye := Vector3(x, y, 1)
	var faces := mesh_.get_faces()
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(eye, Vector3.FORWARD, faces[i], faces[i + 1], faces[i + 2])
		if hit != null: nearest = minf(nearest, eye.distance_to(hit))
	return nearest

func _run() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/station_models/angers.json"))
	var profile: Dictionary
	for site in doc.stations:
		if site.id == "foch-maison-bleue": profile = site.duplicate(true)
	# Exercise the station build hook, isolating the supplemental footprint.
	for key in ["furniture", "landmarks", "surfaces", "canopies"]: profile[key] = []
	for network in ["a", "c"]:
		var view := LineView.new()
		view.net = NetworkLoader.new()
		view.net.load_file("res://data/networks/angers_%s.json" % network)
		var identity := StationIdentityView.new()
		identity.setup(view, "angers")
		identity._profiles = [profile]
		identity.data = {} # depot is outside the evaluation area
		root.add_child(identity)
		for edition in ["france", "angers"]:
			OS.set_environment("TRAMSIM_EDITION", edition)
			DayNight.low_quality = network == "c"
			identity.build_sites()
			var model := identity.get_node_or_null("foch-maison-bleue/GalerieFaceAuQuai") as Node3D
			if edition == "france":
				_check(model == null, "édition France conservée")
				continue
			_check(model != null and model.get_meta("source_building_key") == "0,-8:519", "emprise attendue dans la station de la ligne %s" % network)
			if not model: quit(1); return
			var body: MeshInstance3D = model.get_node("BetonEtBalcons")
			var glass: MeshInstance3D = model.get_node("BaiesEtVitrines")
			var iron: MeshInstance3D = model.get_node("Barreaudages")
			var front := model.to_global(Vector3.ZERO)
			var left := identity._point([47.4689912395, -0.5499749561])
			var right := identity._point([47.4691054532, -0.5498127276])
			var edge := model.to_global(Vector3(17.6105, 0, 0))
			_check(Vector2(front.x, front.z).distance_to(left) < .003 and Vector2(edge.x, edge.z).distance_to(right) < .025, "deux angles du front de la tuile")
			_check(absf(body.mesh.get_aabb().end.y - 34.3) < .005, "hauteur de la tuile conservée")
			var shop_depth := _depth(glass.mesh, 4.0, 2.4)
			_check(shop_depth > 2.9 and shop_depth < 3.1 and _depth(body.mesh, 4.0, 2.4) > shop_depth, "galerie ouverte devant la vitrine")
			var balcony_depth := _depth(glass.mesh, 3.5, 16.1)
			_check(balcony_depth > 2.2 and balcony_depth < 2.4, "vitrage haut en retrait du nez de balcon")
			_check(body.visibility_range_end == 520 and iron.visibility_range_end == (70 if network == "c" else 125), "LOD du barreaudage")
			var faces := body.mesh.get_faces().size() + glass.mesh.get_faces().size() + iron.mesh.get_faces().size()
			_check(model.get_child_count() == 3 and faces / 3 < 2100, "trois lots, %d triangles" % (faces / 3))
		identity.free()
		view.free()
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
