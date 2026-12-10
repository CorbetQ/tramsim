extends RefCounted
## Six travaux de conduite indépendants en mission, successifs dans le parcours de qualification.

const CONTENT := "res://data/missions/angers_2027.json"
const CONCEPT := "angers__concept_citadis_405"

static func lessons() -> Array:
	var document: Variant = CityDataStore.document(CONTENT)
	if not document is Dictionary: return []
	var result: Array = []
	for original in document.get("missions", []):
		var lesson: Dictionary = original.duplicate(true)
		lesson.city = "angers"
		result.append(lesson)
	return result

static func earned(results: Array) -> Dictionary:
	var completed := {}
	for result in results:
		if result is Dictionary and result.get("success", false) and result.has("qualification_id"):
			completed[str(result.qualification_id)] = true
	return completed

## Credit each qualification only after the previous duties have been passed.
static func record(results: Array, scenario_id: String) -> void:
	if results.is_empty() or not results.back().get("success", false): return
	var completed := earned(results)
	for lesson in lessons():
		if str(lesson.id) == scenario_id:
			results.back()["qualification_id"] = scenario_id
			return
		if not completed.has(lesson.id): return

static func guided_hint(s: MissionSession) -> String:
	if s.next_station >= s.stops.size(): return ""
	var stop: Dictionary = s.stops[s.next_station]
	if not s._station_here().is_empty():
		if s.phys.speed > 0.1: return "Freinez jusqu’à l’arrêt dans la zone de quai."
		if not s.served: return "À quai, ouvrez les portes côté voyageurs."
		if s.doors_open and s.dwell_left > 0.0: return "Échanges voyageurs · encore %d s" % ceili(s.dwell_left)
		if s.doors_open: return "Échanges terminés. Demandez la fermeture des portes."
		return "Vérifiez le signal, puis augmentez progressivement la traction."
	var distance := s.station_distance(stop)
	if distance >= 0 and distance < 130: return "Préparez le freinage pour %s." % stop.name
	return "Respectez la vitesse indiquée jusqu’à %s." % stop.name
