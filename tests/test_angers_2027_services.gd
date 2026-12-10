extends SceneTree
const Career := preload("res://src/modes/angers_career.gd")
const Checkpoint := preload("res://src/modes/station_checkpoint.gd")
const Pilot := preload("res://tests/mission_test_driver.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: print("OK ", message)
	else:
		printerr("ECHEC: ", message)
		failures += 1

func check_depot_clearance(net: NetworkLoader, depot: Dictionary, vehicle: Dictionary) -> void:
	var depot_edge := str(depot.edge)
	var direction := int(net.edge_info[depot_edge].get("preferred_direction", 0))
	if direction == 0: direction = 1
	var half_width := float(vehicle.width) * 0.5
	var obstacles: Array[PackedVector2Array] = []
	for polygon in depot.buildings + net.meta.platforms:
		var outline := PackedVector2Array()
		for coord in polygon.pts: outline.append(Vector2(coord[0],coord[1]))
		if outline.size() >= 3: obstacles.append(outline)
	var minimum_rail := INF
	var minimum_structure := INF
	for metre in range(ceili(float(vehicle.length)) + 1):
		var offset := float(depot.offset) - metre * direction
		var point: Vector2 = net.point_on(depot_edge, offset).p
		for edge in net.edge_info:
			if edge == depot_edge: continue
			var track: PackedVector2Array = net.edge_info[edge].pts
			for i in range(1,track.size()):
				minimum_rail = minf(minimum_rail,point.distance_to(Geometry2D.get_closest_point_to_segment(point,track[i-1],track[i])))
		for outline in obstacles:
			if Geometry2D.is_point_in_polygon(point,outline): minimum_structure = 0.0
			for i in outline.size():
				minimum_structure = minf(minimum_structure,point.distance_to(Geometry2D.get_closest_point_to_segment(point,outline[i-1],outline[i])))
	check(minimum_rail > half_width * 2.0 + 0.2, "entraxe sur toute la rame au dépôt : %.2f m" % minimum_rail)
	check(minimum_structure > half_width + 0.2, "distance de l’axe aux bâtiments et quais relevés : %.2f m" % minimum_structure)

func _init() -> void:
	OS.set_environment("TRAMSIM_EDITION","angers")
	var tasks := Career.lessons()
	check(tasks.size() == 6, "six qualifications")
	var history := [{"success":true}]
	Career.record(history,tasks[1].id)
	check(Career.earned(history).is_empty(), "ordre des qualifications")
	Career.record(history,tasks[0].id)
	history.append({"success": false})
	Career.record(history,tasks[1].id)
	check(Career.earned(history).size() == 1, "échec sans qualification")
	history.append({"success": true})
	Career.record(history,tasks[1].id)
	check(Career.earned(history).size() == 2, "cumul des qualifications réussies")
	var catalog := MissionCatalog.for_city("angers")
	for m in tasks:
		check(catalog.any(func(entry): return entry.id == m.id), "catalogue " + str(m.id))
		var v := VehicleLibrary.for_fleet(StockCatalog.find(m.recommended_variant), {"source_id":"angers"})
		var s := MissionCatalog.create_session(m,v)
		check(s != null and s.interlocking.error.is_empty(), "itinéraire " + str(m.id))
		if s == null or not s.interlocking.error.is_empty(): continue
		if m.get("guided",false):
			check(s.stops.map(func(st):return st.name) == ["Élysée","Farcy","Le Quai"], "sens vers Le Quai")
			check(not Career.guided_hint(s).is_empty(), "aide contextuelle de conduite")
			s.set_doors(true)
			s.tick(0.1,-0.75)
			var point: Dictionary = JSON.parse_string(JSON.stringify(Checkpoint.capture(s)))
			check(not point.is_empty(), "enregistrement à quai")
			var copy := MissionCatalog.create_session(m,v)
			check(Checkpoint.restore(copy, point), "reprise après aller-retour JSON")
			check(copy.doors_open and copy.door_side == s.door_side and is_equal_approx(copy.dwell_left, s.dwell_left) and copy.interlocking.path == s.interlocking.path, "portes, arrêt et réservation restaurés")
			var invalid := point.duplicate(true); invalid["fingerprint"] = "changed"
			check(not Checkpoint.restore(copy,invalid), "rejet d’une géométrie modifiée")
		if m.id == "angers_2027_pluie":
			check(s.stops.map(func(st):return st.name) == ["Le Quai","Farcy","Élysée","Patton"], "sens retour")
		var weather := WeatherState.new()
		weather.configure(str(m.weather))
		Pilot.drive(s, {"max_t":2300.0, "weather":weather})
		if m.weather == "rain": check(weather.wetness > 0.6, "rail mouillé pendant la conduite")
		var result := s.debrief()
		print(m.id, " ", s.next_station, "/", s.stops.size(), " t=", int(s.time_s), " ", result.reason, " ", result.stops)
		check(s.finished and result.success, "service réussi " + str(m.id))
	for m in catalog:
		if m.type != "service" or m.has("qualification"): continue
		var stock := VehicleLibrary.for_fleet(StockCatalog.find("angers__citadis_x05"), {"source_id":"angers"})
		var s := MissionCatalog.create_session(m,stock)
		check(s.interlocking.error.is_empty(), "itinéraire commercial " + str(m.id))
		if s.interlocking.error.is_empty():
			Pilot.drive(s, {"max_t":4800.0})
			var result := s.debrief()
			print("TRIP ", m.id, " ", s.next_station, "/", s.stops.size(), " ", s.stops[-1].name, " ", result.reason, " succès=", result.success)
			check(s.finished and result.success and s.next_station == s.stops.size() and s.stops[-1].name in m.title, "desserte du terminus annoncé " + str(m.id))
	var vehicle := StockCatalog.find(Career.CONCEPT)
	var net := NetworkLoader.new()
	net.load_file("res://data/free/angers.json")
	check(FreeStartCatalog.accommodates_angers_405(net,net.meta.depots[0]), "départ du concept au dépôt")
	check_depot_clearance(net,net.meta.depots[0],vehicle)
	check(not FreeStartCatalog.accommodates_angers_405(net,net.stations[0]), "aucun départ du 405 en station commerciale")
	check(not vehicle.is_empty() and vehicle.fictional and not StockCatalog.native_for(net.meta).any(func(v):return v.id == Career.CONCEPT), "405 réservé au libre")
	quit(1 if failures else 0)
