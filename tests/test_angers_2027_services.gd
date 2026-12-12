extends SceneTree
const Career := preload("res://src/modes/angers_career.gd")
const Checkpoint := preload("res://src/modes/station_checkpoint.gd")
const Pilot := preload("res://tests/mission_test_driver.gd")
const CAMPUS_STOPS := ["Belle-Beille Campus", "Beaussier", "La Barre", "Patton", "Élysée", "Farcy", "Le Quai"]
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

func check_campus_service(m: Dictionary, s: MissionSession) -> void:
	check(s.phys.profile.variant_id == "angers__citadis_x05", "Citadis 305 affecté au service " + str(m.id))
	check(s.stops.map(func(st): return st.name) == CAMPUS_STOPS, "ordre des sept stations " + str(m.id))
	var sides := {}
	for station in s.stops:
		for leg in s.interlocking.path:
			if leg[0] == station.edge:
				sides[station.name] = s.net.boarding_side(station, int(leg[1]))
				break
	check(sides.size() == CAMPUS_STOPS.size(), "les sept quais sont sur l’itinéraire réservé")
	var campus_side := str(sides.get(CAMPUS_STOPS[0], ""))
	var opposite := "left" if campus_side == "right" else "right"
	check(campus_side in ["left", "right"] and not s.set_doors(true, opposite).is_empty() and not s.doors_open,
		"côté opposé au quai refusé à Belle-Beille Campus")
	var released := {}
	var on_departure := func(event_kind: String, _message: String):
		if event_kind == "departure": released[s.stops[s.next_station].name] = s.door_side
	s.event.connect(on_departure)
	var traffic := AiTrams.create(s, "angers", float(m.start_hour))
	check(traffic.lines.B.legs[0].stops.size() > CAMPUS_STOPS.size(), "l’IA conserve la ligne B entière")
	var weather := WeatherState.new()
	weather.configure(str(m.weather))
	Pilot.drive(s, {"max_t": 1000.0, "weather": weather})
	var result := s.debrief()
	check(s.finished and result.success and result.stops.map(func(st): return st.name) == CAMPUS_STOPS,
		"service intégral, arrêts et horaires validés " + str(m.id))
	check(released == sides, "cycle de portes du côté des sept quais " + str(m.id))
	check(s.achieved.has("alighted") and s.phys.passengers == 0 and s.doors_locked() and s.phys.speed < 0.1,
		"terminus Le Quai : voyageurs descendus et rame immobilisée " + str(m.id))
	print("CAMPUS_SERVICE|", m.id, "|", snappedf(s.time_s, 0.1), "|", result.get("score", 0), "|", result.stops)
	s.event.disconnect(on_departure)
	s.close()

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
	var campus := MissionCatalog.angers_campus_quai()
	check(campus.size() == 2, "service Campus – Le Quai de jour et de nuit")
	var campus_ids := campus.map(func(m): return m.id)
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
		if s.interlocking.error.is_empty() and m.id in campus_ids:
			check_campus_service(m, s)
		elif s.interlocking.error.is_empty():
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
