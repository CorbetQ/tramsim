extends SceneTree
## Full depot duty, using the same service creation and driving commands as the game.
const Pilot := preload("res://tests/mission_test_driver.gd")
const Checkpoint := preload("res://src/modes/station_checkpoint.gd")
const STOPS := ["Terra Botanica", "Plateau Mayenne", "Bois du Roy", "Acacias", "St-Gilles", "Bascule", "Avrillé-Ardenne"]
const COMMUTATIONS := ["0:Acacias:aps", "0:Bascule:overhead", "1:Bascule:aps", "1:Acacias:overhead"]

var failures := 0
var commutations: Array[String] = []

func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else:
		failures += 1
		printerr("ECHEC: ", message)

func _init() -> void:
	OS.set_environment("TRAMSIM_EDITION", "angers")
	var mission := MissionCatalog.angers_depot_roundtrip()
	check(not mission.is_empty() and MissionCatalog.for_city("angers").any(func(m): return m.id == mission.id),
		"service accessible dans le catalogue Angers")
	if mission.is_empty():
		quit(1)
		return
	var vehicle := VehicleLibrary.for_fleet(StockCatalog.find(mission.recommended_variant), {"source_id": "angers"})
	var session := MissionCatalog.create_session(mission, vehicle)
	check(session != null and session.interlocking.error.is_empty(), "itinéraire de départ tracé")
	if session == null or not session.interlocking.error.is_empty():
		quit(1)
		return
	_run_duty(session, mission, vehicle)
	session.close()
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)

func _run_duty(session: MissionSession, mission: Dictionary, vehicle: VehicleProfile) -> void:
	check(session.phys.profile.variant_id == "angers__citadis_x05" and session.edge_id == "osm:917129931:0"
		and session.direction == 1 and session.depot_phase() == "prepare" and not session.pantograph_up,
		"Citadis 305 froid sur la voie de remisage, dans le sens de la sortie")
	check(roundi(session.speed_limit() * 3.6) == 15, "limite de manœuvre à 15 km/h")
	check(not session.set_doors(true).is_empty() and not session.reverse().is_empty()
		and not session.lower_pantograph().is_empty(), "pas de portes voyageurs ni de retournement ou coupure au départ de la voie")
	check(not session.set_power_mode("overhead").is_empty(), "mise sous tension refusée sans frein demandé")
	var origin := session.offset
	for tick in 10: session.tick(0.1, 1.0)
	check(not session.power_ok and is_equal_approx(session.offset, origin), "traction bloquée pantographe abaissé")
	session.tick(0.1, -0.75)
	check(session.set_power_mode("overhead").is_empty() and session.pantograph_up and not session.power_ok,
		"levée du pantographe avec frein serré, avant preuve du contact")
	session.tick(0.1, 1.0)
	check(not session.power_ok and is_equal_approx(session.offset, origin), "traction bloquée pendant l’établissement du contact")
	for tick in 10: session.tick(0.1, -0.75)
	check(session.power_ok and session.depot_phase() == "exit", "contact LAC établi et départ autorisé")
	var ai := AiTrams.create(session, "angers", float(mission.start_hour))
	check(ai.lines.has("A") and not ai.trams.is_empty(), "trafic normalement réparti sur le réseau")
	var weather := WeatherState.new()
	weather.configure(str(mission.weather))
	var options := {"max_t": 1850.0, "weather": weather, "additional_stop": _additional_stop}

	options.stop_when = func(s: MissionSession): return s.next_station == STOPS.size() - 1 and s.doors_open
	Pilot.drive(session, options)
	check(session.depot_phase() == "line" and session.achieved.has("left_depot") and session.doors_open,
		"sortie du dépôt et desserte jusqu’au quai d’Avrillé-Ardenne")
	if session.finished: return
	var snapshot: Variant = JSON.parse_string(JSON.stringify(Checkpoint.capture(session)))
	var resumed := MissionCatalog.create_session(mission, vehicle)
	check(snapshot is Dictionary and Checkpoint.restore(resumed, snapshot) and resumed.depot_phase() == "line"
		and resumed.next_station == STOPS.size() - 1 and resumed.doors_open,
		"reprise du même service en fin de desserte, portes ouvertes")
	resumed.close()
	options.stop_when = func(s: MissionSession): return s.interlocking.can_reverse(s)
	Pilot.drive(session, options)
	check(session.interlocking.can_reverse(session) and session.achieved.has("alighted") and session.phys.passengers == 0
		and session.next_station == STOPS.size() and session.doors_locked(), "débarquement avant le repère de retournement")
	if not session.interlocking.can_reverse(session): return
	session.phys.passengers = 1
	check(not session.reverse().is_empty() and session.interlocking.legs_done == 0, "retour bloqué avec un voyageur")
	session.phys.passengers = 0
	var nose := session.offset
	check(session.reverse().is_empty() and session.depot_phase() == "return" and session.interlocking.legs_done == 1
		and session.direction == -1 and is_equal_approx(nose - session.offset, session.phys.profile.length_m),
		"changement réel de cabine et tracé du retour")

	options.stop_when = func(s: MissionSession): return s.depot_phase() == "park"
	Pilot.drive(session, options)
	check(commutations == COMMUTATIONS, "quatre commutations réalisées aux quais équipés dans le bon sens")
	check(session.depot_phase() == "park" and not session.finished and session.edge_id == mission.target.edge
		and session.direction == -1 and session.doors_locked() and session.pantograph_up,
		"remisage à vide sur la voie prévue, pantographe encore levé")
	if session.depot_phase() != "park": return
	for tick in 3: session.tick(0.1, 0.0)
	check(not session.lower_pantograph().is_empty() and session.pantograph_up, "coupure refusée sans frein demandé")
	session.tick(0.1, -0.75)
	check(session.lower_pantograph().is_empty() and not session.pantograph_up and not session.finished,
		"abaissement du pantographe et attente de la confirmation")
	for tick in 10: session.tick(0.1, -0.75)
	var report := session.debrief()
	check(session.finished and session.depot_phase() == "secured" and not session.power_ok and report.success
		and report.stops.map(func(st): return st.name) == STOPS
		and report.objectives.all(func(objective): return objective.done and not objective.failed),
		"service complet réussi, rame sécurisée et sept arrêts desservis")
	print("RAYMOND_PERRON|", snappedf(session.time_s, 0.1), "|", report.score, "|", session.offset, "|", commutations)

func _additional_stop(session: MissionSession) -> float:
	var cue := session.depot_power_change()
	if cue.is_empty(): return INF
	for change in session.mission.power_changes:
		var station: Dictionary = session.net.stations[int(change.station)]
		if int(change.leg) != session.interlocking.legs_done or str(change.mode) != cue.mode or str(station.name) != cue.station: continue
		var distance := session.dist_to_point(str(station.edge), float(station.offset), 400.0)
		if distance < -4.0: return INF
		if absf(distance) < 6.0 and session.phys.speed < 0.1 and cue.available and cue.distance == 0.0:
			if session.set_power_mode(str(cue.mode)).is_empty():
				commutations.append("%d:%s:%s" % [session.interlocking.legs_done, cue.station, cue.mode])
		return distance
	return INF
