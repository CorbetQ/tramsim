extends SceneTree
var failures := 0
func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)
func _initialize() -> void: _run.call_deferred()
func mesh_vertices(node: Node) -> int:
	var result := 0
	for child in [node] + node.find_children("*", "MeshInstance3D", true, false):
		if not child is MeshInstance3D: continue
		if child.mesh == null: continue
		for i in child.mesh.get_surface_count(): result += child.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size()
	return result
func _run() -> void:
	var network := NetworkLoader.new()
	var edges: Array = []
	for i in 6:
		edges.append({"id": "e%d" % i, "from": "n%d" % i, "to": "n%d" % (i + 1), "length": 300.0,
			"pts": [[i * 300.0, 0.0], [(i + 1) * 300.0, 0.0]], "y": [0.0, 0.0], "physical": true, "supply": "overhead"})
	check(network.load_data({"schema": 1, "id": "stream_test", "city": "Test", "nodes": ["n0", "n1", "n2", "n3", "n4", "n5", "n6"], "edges": edges, "stations": [], "signals": []}).is_empty(), "réseau de contrôle continu valide")
	var original := JSON.stringify(network.meta)
	var eager := LineView.new(); eager.stream_tracks = false; eager.authored_stations = false
	root.add_child(eager); eager.build(network, "e0")
	var streamed := LineView.new(); streamed.stream_tracks = true; streamed.authored_stations = false
	streamed.view_distance = 100.0; root.add_child(streamed); streamed.build(network, "e0")
	# The original sector also receives persistent signal geometry afterwards.
	# Compare its original track/LAC prefix, excluding these unrelated signals.
	var expected := 0
	for i in streamed._track_nodes.e0.get_child_count(): expected += mesh_vertices(eager.sectors.e0.get_child(i))
	check(streamed._track_nodes.size() == 1, "seule la voie de départ construite immédiatement")
	print("LINE_GEOMETRY|expected=", expected, "|streamed=", mesh_vertices(streamed._track_nodes.e0))
	check(mesh_vertices(streamed._track_nodes.e0) == expected, "mêmes vrais maillages de rail et LAC que le constructeur historique")
	var near := Vector3(150, 0, 0)
	streamed.warm_track_sectors(near)
	check(streamed._track_nodes.size() < network.graph.edges.size(), "voies éloignées non résidentes")
	streamed._priority_track = "e5"
	streamed.update_sectors(Vector3(1650, 0, 0))
	await process_frame
	check(not streamed._track_nodes.has("e0"), "anciens maillages réellement retirés et libérés")
	check(streamed._track_nodes.has("e5"), "voie courante chargée en priorité après déplacement")
	streamed._priority_track = "e0"
	streamed.warm_track_sectors(near)
	check(mesh_vertices(streamed._track_nodes.e0) == expected, "retour arrière reconstruit une géométrie identique")
	check(JSON.stringify(network.meta) == original, "graphe, alimentation et géométrie de simulation inchangés")
	var metrics := streamed.track_stream_metrics()
	check(metrics.evictions > 0 and metrics.builds > 1 and metrics.max_build_usec > 0, "coût d'activation et évictions réellement mesurés")
	print("LINE_STREAM|", JSON.stringify(metrics))
	# A one-edge budget must still drain the queue at a standstill. A new
	# priority may arrive from a switch even if the camera never moves.
	streamed._priority_track = ""
	streamed.update_sectors(Vector3(4000, 0, 0))
	streamed.track_activation_budget_usec = 0
	streamed.view_distance = 200
	var junction := Vector3(750, 0, 0)
	streamed._priority_track = "e3"
	streamed.update_sectors(junction)
	check(streamed._track_nodes.keys() == ["e3"], "la voie demandée passe en premier avec un budget d'une seule arête")
	var scans: int = streamed.track_stream_metrics().sector_scans
	streamed.update_sectors(junction)
	check(streamed._track_nodes.size() == 2 and streamed.track_stream_metrics().sector_scans == scans, "à l'arrêt la file progresse sans nouveau balayage")
	streamed._priority_track = "e1"
	streamed.update_sectors(junction)
	check(streamed._track_nodes.has("e1") and streamed.track_stream_metrics().sector_scans > scans, "changement de voie prioritaire sans déplacement")
	scans = streamed.track_stream_metrics().sector_scans
	for i in 120: streamed.update_sectors(junction)
	check(streamed.track_stream_metrics().sector_scans == scans, "120 images immobiles réutilisent le classement exact")

	streamed.view_distance = 100.0
	eager.view_distance = streamed.view_distance
	streamed.track_activation_budget_usec = 5000000
	var resident := streamed._track_nodes.duplicate()
	var matches := true
	# Enter and leave exactly at the inclusive visibility/prefetch thresholds,
	# the exclusive retirement threshold, and the same points in reverse.
	for x in [750.0, 412.01, 412.0, 411.99, 561.99, 562.0, 562.01, 722.0, 722.01, 721.99, 562.0, 412.0, 410.0]:
		var center := Vector3(x, 0, 0)
		var count := streamed.update_sectors(center)
		matches = matches and count == eager.update_sectors(center)
		for id in streamed.sectors:
			var distance := streamed._sector_distance(id, center)
			if distance <= 250.0: resident[id] = true
			elif distance > 410.0 and id != streamed._priority_track: resident.erase(id)
			if streamed.sectors[id].visible != eager.sectors[id].visible or resident.has(id) != streamed._track_nodes.has(id):
				matches = false
	check(matches, "mêmes secteurs visibles, préchargés et retirés aux limites et en marche arrière")
	var last := Vector3(410, 0, 0)
	streamed.view_distance = 480.0; eager.view_distance = 480.0
	check(streamed.update_sectors(last) == eager.update_sectors(last), "distance d'affichage modifiée à position constante")
	streamed.warm_track_sectors(Vector3(1700, 0, 0))
	check(streamed._track_nodes.has("e5"), "préparation explicite hors caméra")
	streamed.update_sectors(last)
	check(not streamed._track_nodes.has("e5"), "reprise après préparation explicite recalcule les évictions")
	eager.queue_free(); streamed.queue_free(); await process_frame; await process_frame
	print("TOTAL_ECHECS|", failures); quit(1 if failures else 0)
