extends SceneTree
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)

func _init() -> void:
	_run.call_deferred()

## Distance to the first actual triangle, from just outside the frontage.
func _depth(mesh_: Mesh, x: float, y: float) -> float:
	var vertices := mesh_.get_faces()
	var start := Vector3(x, y, 1.0)
	var closest := INF
	for i in range(0, vertices.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(start, Vector3.FORWARD, vertices[i], vertices[i + 1], vertices[i + 2])
		if hit != null: closest = minf(closest, start.distance_to(hit))
	return closest

func _run() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/station_models/angers.json"))
	var model: Dictionary
	for site in doc.stations:
		if site.id == "foch-haras": model = site.landmarks[0]
	check(model.get("source_building_key") == "0,-7:237", "emprise IGN de la façade du boulevard")
	var view := LineView.new()
	view.net = NetworkLoader.new()
	view.net.load_file("res://data/networks/angers_a.json")
	var identity := StationIdentityView.new()
	identity.setup(view, "angers")
	var owner := Node3D.new()
	root.add_child(owner)
	var left := identity._point(model.footprint[1])
	var right := identity._point(model.footprint[0])
	var width_ := right.distance_to(left)
	OS.set_environment("TRAMSIM_EDITION", "angers")
	for mobile in [false, true]:
		DayNight.low_quality = mobile
		identity._landmark(owner, model)
		var house := owner.get_node_or_null("HarasTroisTravees") as Node3D
		check(house != null, "modèle identifié dans le chemin de construction de station")
		if not house: quit(1); return
		var facade: MeshInstance3D = house.get_node("Maconnerie")
		var frames: MeshInstance3D = house.get_node("Ouvertures")
		var fine: MeshInstance3D = house.get_node("MenuiseriesEtFers")
		var a := house.to_global(Vector3.ZERO)
		var b := house.to_global(Vector3(width_, 0, 0))
		check(Vector2(a.x, a.z).distance_to(left) < .003 and Vector2(b.x, b.z).distance_to(right) < .003, "façade alignée sur les deux angles géographiques")
		check(absf(_depth(facade.mesh, width_ * .34, 4.77) - 1.0) < .01, "trumeau maçonné entre les travées")
		var recessed := true
		for i in 3:
			var x := width_ * (.18 + .32 * i) + .21
			var glass_depth := _depth(frames.mesh, x, 4.77)
			recessed = recessed and glass_depth > 1.12 and glass_depth < 1.27 and _depth(facade.mesh, x, 4.77) > glass_depth
		check(recessed, "trois ouvertures en creux avec vitrage en retrait")
		check(fine.visibility_range_end == (65.0 if mobile else 105.0) and facade.visibility_range_end == 520.0, "LOD de menuiserie indépendant du volume lointain")
		var tris := 0
		for child: MeshInstance3D in house.get_children(): tris += child.mesh.get_faces().size() / 3
		check(house.get_child_count() == 4 and tris < 7000, "quatre maillages groupés, %d triangles rapprochés" % tris)
		house.free()
	OS.set_environment("TRAMSIM_EDITION", "france")
	identity._landmark(owner, model)
	check(not owner.has_node("HarasTroisTravees") and owner.get_child_count() > 0, "construction historique conservée en édition France")
	owner.free(); identity.free(); view.free()
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
