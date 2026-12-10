extends SceneTree
## Exercise the same station data and door/supply commands used by the driver.
var failures := 0

func check(passed: bool, description: String) -> void:
	if not passed:
		printerr("ECHEC: ", description)
		failures += 1
	else:
		print("ok: ", description)

func _init() -> void:
	var net := NetworkLoader.new()
	check(net.load_file("res://data/free/angers.json").is_empty(), "Réseau d'Angers chargé")
	var quays := net.stations.filter(func(s): return str(s.name) == "Farcy")
	check(quays.size() == 2, "Les deux quais de Farcy sont présents")
	for st: Dictionary in quays:
		var s := FreeSession.new(net, VehicleLibrary.citadis_302_hybride(), st.edge, st.offset, false)
		s.direction = int(st.direction)
		var side := net.boarding_side(st, s.direction)
		check(side == "right", "Quai latéral réel de Farcy %s dans le sens normal" % st.stop_id)
		check(net.boarding_side(st, -s.direction) == "left", "Quai à gauche avec la cabine opposée")
		check(not s.set_doors(true, "left").is_empty() and not s.doors_open, "Côté opposé refusé")
		check(s.set_doors(true).is_empty() and s.doors_open and s.door_side == side, "Autorisation automatique côté quai")
		check(not s.reverse().is_empty(), "Changement de cabine bloqué pendant l'échange")
		s.tick(0.1, 1.0)
		check(s.phys.speed < 0.001, "Traction inhibée tant que les portes sont ouvertes")
		s.set_doors(false)
		s.tick(0.5, 1.0)
		check(not s.doors_locked() and s.phys.speed < 0.001, "Temporisation de preuve de fermeture")
		s.tick(MissionSession.DOOR_PROVING_S, -0.75)
		check(s.doors_locked(), "Portes verrouillées après fin de course")
		s.offset = 200.0
		check(not s.set_doors(true).is_empty() and not s.doors_open, "Ouverture hors quai refusée")
	var st: Dictionary = quays[0]
	var service := MissionSession.new(net, VehicleLibrary.citadis_302_hybride(), st.edge, st.offset, [0.0] as Array[float])
	service.stops = [st]
	service.events = MissionEvents.new([{"kind": "door_obstruction", "station": "Farcy", "clear_after_s": 2.0}])
	service.set_doors(true)
	check(not service.set_doors(false).is_empty() and service.doors_open, "Porte retenue à la première fermeture")
	for i in 30: service.tick(0.1, 1.0)
	check(not service.finished and service.doors_open and service.phys.speed < 0.001, "La rame attend une nouvelle commande après dégagement")
	check(service.set_doors(false).is_empty(), "Nouvelle fermeture acceptée")
	for i in 21: service.tick(0.1, -0.75)
	check(service.finished and service.events.flags.has("door_obstruction_cleared"), "Service terminé après le contrôle et le verrouillage")
	check(service.scorer.stops.size() == 1 and service.scorer.stops[0].has("stop_error_m"), "Écart au repère d'arrêt conservé")
	var physics := TrainPhysics.new(VehicleLibrary.citadis_302())
	physics.speed = 16.0
	physics.step(0.1, -0.7, 0)
	check(physics.electric_brake_n > 0 and physics.friction_brake_n >= 0, "Effort électrique au freinage en vitesse")
	physics.speed = 0.2
	physics.step(0.1, -0.7, 0)
	check(is_zero_approx(physics.electric_brake_n) and physics.friction_brake_n > 0, "Relais mécanique à l'arrêt")
	physics.speed = 12.0
	physics.power_available = false
	physics.step(0.1, -0.7, 0)
	check(is_zero_approx(physics.electric_brake_n) and physics.friction_brake_n > 0, "Freinage conservé sur coupure de ligne")
	# A short LAC / APS boundary with a collector still on the previous edge.
	var fixture := NetworkLoader.new()
	fixture.load_file("res://tests/fixtures/schema_test.json")
	fixture.meta.merge({"source_id": "angers", "geometry_kind": "physical", "platforms": []}, true)
	var contact := MissionSession.new(fixture, VehicleLibrary.citadis_302_hybride(), "e0", 884.0, [])
	contact.stops = []
	contact.route = ["e0", "e1"]
	contact.route_dir = [1, 1]
	contact.edge_id = "e1"
	contact.offset = 5.0
	check(contact.supplies_under_collector().has("overhead"), "Le nez est en APS mais le pantographe est encore sous la LAC")
	check(MissionEvents.train_in(contact, [["e0", 893.0, 895.0]]), "Une section courte sous une caisse intermédiaire est occupée")
	contact.offset = 28.0
	check(contact.supplies_under_collector() == PackedStringArray(["aps"]), "Le contact quitte la LAC après le franchissement de la limite")
	contact.tick(0.1, 1.0)
	check(not contact.power_ok and contact.phys.speed < 0.001, "Traction LAC coupée une fois le collecteur en APS")
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
