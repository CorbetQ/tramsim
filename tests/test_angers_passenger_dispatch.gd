extends SceneTree
## Real platform approaches after entering Voyage and selecting another station.

var failures := 0

func _init() -> void:
	OS.set_environment("TRAMSIM_EDITION", "angers")
	var net := NetworkLoader.new()
	if not net.load_file("res://data/free/angers.json").is_empty():
		quit(1)
		return
	NormalRouting.initialize(net)
	var edge := str(net.graph.edges.keys()[0])
	var dummy := MissionSession.new(net, VehicleLibrary.default_for(net.meta), edge, 0.0, [] as Array[float], 0)
	net.graph.release(edge, dummy.train_id)
	dummy.train_id = "EXPLORER"
	var dispatcher := AiTrams.create(dummy, "angers", 15.0, 10, 0.0, true)
	# Exact directions on the shared A/C platforms, plus an intervening B/C stop.
	for spec in [["2LGAR", 65.0], ["1FARC", 115.0], ["1LGAR", 85.0], ["1BBCA", 40.0], ["2MONP", 40.0]]:
		var station_index := _index(net, str(spec[0]))
		_wait_for_train(dispatcher, station_index, float(spec[1]))
		dispatcher.focus_passenger_stop(-1)
		for i in 150: dispatcher.step(0.1, dummy)
	check(dispatcher.collisions == 0, "circulation des rames sans collision")
	dummy.close()
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)

func _index(net: NetworkLoader, stop_id: String) -> int:
	for i in net.stations.size():
		if str(net.stations[i].get("stop_id", "")) == stop_id: return i
	return -1

func _wait_for_train(dispatcher: AiTrams, station_index: int, maximum_wait: float) -> void:
	check(station_index >= 0, "quai directionnel dans le graphe")
	if station_index < 0: return
	var station: Dictionary = dispatcher.net.stations[station_index]
	dispatcher.focus = dispatcher.net.point_on(str(station.edge), float(station.offset)).p
	dispatcher.focus_passenger_stop(station_index)
	var approach := dispatcher.upcoming_stop(station_index)
	check(not approach.is_empty() and str(approach.line) in station.lines and not str(approach.destination).is_empty(),
		"%s · approche d’une rame de la bonne ligne" % station.stop_id)
	var count := dispatcher.trams.size()
	dispatcher.focus_passenger_stop(station_index)
	check(dispatcher.trams.size() == count and count <= dispatcher.cap, "%s · resélection sans doublon" % station.stop_id)

	var elapsed := 0.0
	while elapsed < maximum_wait:
		dispatcher.step(0.1)
		elapsed += 0.1
		var arrival := dispatcher.upcoming_stop(station_index)
		if arrival.is_empty() or not arrival.boarding: continue
		var train: AiTram
		for candidate in dispatcher.trams:
			if candidate.train_id == arrival.train_id:
				train = candidate
				break
		check(train != null and train.doors_open and train.phys.speed < 0.1
			and dispatcher.net.station_contains(station, train.edge_id, train.offset)
			and dispatcher.net.graph.edges[train.edge_id].occupied_by == train.train_id,
			"%s · portes ouvertes sur le quai sélectionné après %.1f s" % [station.stop_id, elapsed])
		return
	check(false, "%s · aucune rame à quai en %.0f s" % [station.stop_id, maximum_wait])

func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else:
		failures += 1
		printerr("ECHEC: ", message)
