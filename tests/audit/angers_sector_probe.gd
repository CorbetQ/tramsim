extends SceneTree
## Microbenchmark du classement spatial sur les emprises du réseau physique livré.
## Les conteneurs vides isolent la sélection CPU de la construction GPU des voies.
const SAMPLES := 1800

class SectorProbe extends LineView:
	func _ensure_track_sector(id: String) -> void:
		if _track_nodes.has(id): return
		var holder := Node3D.new()
		sectors[id].add_child(holder)
		_track_nodes[id] = holder

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var network := NetworkLoader.new()
	var errors := network.load_file("res://data/free/angers.json")
	if not errors.is_empty():
		printerr(errors)
		quit(1)
		return
	var view := SectorProbe.new()
	view.stream_tracks = true
	view.track_activation_budget_usec = 2000000
	root.add_child(view)
	for id in network.edge_info:
		var info: Dictionary = network.edge_info[id]
		var points: PackedVector2Array = info.pts
		var bounds := AABB(Vector3(points[0].x, info.ys[0], points[0].y), Vector3.ZERO)
		for j in points.size():
			bounds = bounds.expand(Vector3(points[j].x, info.ys[j], points[j].y))
		view.sector_bounds[id] = bounds.grow(12.0)
		var sector := Node3D.new()
		view.add_child(sector)
		view.sectors[id] = sector
	var start := Vector3.ZERO
	for station in network.stations:
		if str(station.name).to_lower().contains("ralliement"):
			var rail_point := network.point_on(station.edge, station.offset)
			start = Vector3(rail_point.p.x, rail_point.y, rail_point.p.y)
			view._priority_track = station.edge
			break
	if view._priority_track.is_empty():
		printerr("Station du Ralliement introuvable")
		quit(1)
		return
	for phase in ["stop", "move"]:
		var checksum := 0
		var costs := PackedInt64Array()
		for i in SAMPLES:
			var center := start if phase == "stop" else start + Vector3(0.20 * i, 0, 0.1 * i)
			var before := Time.get_ticks_usec()
			checksum += view.update_sectors(center)
			costs.append(Time.get_ticks_usec() - before)
		costs.sort()
		print("ANGERS_RAIL_BENCH|", phase, "|sectors=", view.sectors.size(), "|calls=", SAMPLES,
			"|p50_us=", costs[SAMPLES / 2], "|p95_us=", costs[int(SAMPLES * 0.95)],
			"|sum_visible=", checksum, "|metrics=", view.track_stream_metrics())
	view.queue_free()
	await process_frame
	quit(0)
