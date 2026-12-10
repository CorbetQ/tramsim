class_name NetworkLoader
extends RefCounted
## Charge un réseau JSON versionné en TrackGraph + métadonnées de voie.

const SCHEMA := 1

var graph := TrackGraph.new()
var meta: Dictionary = {}
var edge_info: Dictionary = {}   # id -> {limit_ms, grade, curve_radius}
var stations: Array[Dictionary] = []
var signals: Array[Dictionary] = []
var supplies: Array = []

## Retourne la liste des erreurs (vide = OK).
func load_file(path: String) -> PackedStringArray:
	graph = TrackGraph.new()
	meta = {}; edge_info.clear(); stations.clear(); signals.clear(); supplies.clear()
	if not FileAccess.file_exists(path): return PackedStringArray(["fichier introuvable: " + path])
	var data: Variant = CityDataStore.document(path)
	if not data is Dictionary: return PackedStringArray(["JSON invalide: " + path])
	return load_data(data.duplicate(true))

func load_data(data: Dictionary) -> PackedStringArray:
	graph = TrackGraph.new()
	meta = {}; edge_info.clear(); stations.clear(); signals.clear(); supplies.clear()
	var errs := PackedStringArray()
	if int(data.get("schema", 0)) != SCHEMA:
		errs.append("schéma non supporté")
	meta = data
	if not meta.has("crossings"):   # carrefours route×voie réels exportés par l'import du décor
		var cr: Array = _crossings().get(str(meta.get("id", "")), [])
		if not cr.is_empty(): meta["crossings"] = cr
	var nodes: Array = data.get("nodes", [])
	for e in data.get("edges", []):
		if not (e.from in nodes and e.to in nodes):
			errs.append("nœud inconnu sur l'arête " + e.id)
		graph.add_edge(e.id, e.from, e.to, float(e.length), int(e.get("from_side", 1)), int(e.get("to_side", -1)))
		var lim := float(e.get("limit_kmh", 50)) / 3.6
		if e.has("curve_radius"):
			lim = minf(lim, TrainPhysics.curve_speed_limit(float(e.curve_radius)))
		var sup := str(e.get("supply", data.get("supply", "overhead")))
		for zone in e.get("supply_zones", []):
			if not str(zone[2]) in supplies: supplies.append(str(zone[2]))
		if not sup in supplies:
			supplies.append(sup)
		var zones: Array = []
		for z in e.get("limits", []):
			zones.append([float(z[0]), float(z[1]), float(z[2]) / 3.6])
		var pts: PackedVector2Array = []
		for q in e.get("pts", []):
			pts.append(Vector2(float(q[0]), float(q[1])))
		var arc := PackedFloat64Array([0.0])
		for i in range(1, pts.size()): arc.append(arc[-1] + pts[i - 1].distance_to(pts[i]))
		var ys := PackedFloat32Array()
		for v in e.get("y", []): ys.append(float(v))
		if ys.size() != pts.size(): ys = PackedFloat32Array()
		edge_info[e.id] = {"limit_ms": lim, "zones": zones, "grade": float(e.get("grade", 0.0)), "supply": sup, "pts": pts, "raw": bool(e.get("raw", false)),
			"supply_zones": e.get("supply_zones", []), "power_overlaps": e.get("power_overlaps", []), "preferred_direction": int(e.get("preferred_direction", 1 if e.get("source", {}).get("oneway", "") == "yes" else 0)), "physical": bool(e.get("physical", false)), "structure_left": bool(e.get("structure_left", true)), "structure_right": bool(e.get("structure_right", true)),
			"gauge_mm": int(e.get("gauge_mm", 1435)), "service": str(e.get("service", "")), "name": str(e.get("name", "")), "source": e.get("source", {}),
			"arc": arc, "ys": ys, "bridge": e.get("bridge", []), "tunnel": e.get("tunnel", []), "trench": e.get("trench", [])}
	_derive_curve_limits()
	for s in data.get("stations", []):
		if not graph.edges.has(s.edge):
			errs.append("station sur arête inconnue: " + s.name)
		elif float(s.offset) > graph.edges[s.edge].length:
			errs.append("station hors arête: " + s.name)
		stations.append(s)
	for s in data.get("signals", []):
		if not graph.edges.has(s.edge):
			errs.append("signal sur arête inconnue")
		signals.append(s.duplicate())
	errs.append_array(graph.validate())
	return errs

## Limite (m/s) en un point : limite de l'arête, réduite par les zones de courbe.
func limit_at(edge_id: String, offset: float) -> float:
	var info: Dictionary = edge_info[edge_id]
	var v: float = info.limit_ms
	for z in info.zones:
		if offset >= z[0] and offset <= z[1]:
			v = minf(v, z[2])
	return v

## Missions horaires décrites dans le fichier réseau (issues du GTFS).
func missions() -> Array:
	return meta.get("missions", [])

func has_geometry() -> bool:
	for id in edge_info:
		if edge_info[id].pts.size() >= 2:
			return true
	return false

## Position (x, z en mètres) et cap le long de la polyligne de l'arête.
func point_on(edge_id: String, offset: float) -> Dictionary:
	var pts: PackedVector2Array = edge_info[edge_id].pts
	var L: float = graph.edges[edge_id].length
	if pts.size() < 2:
		return {"p": pts[0] if pts.size() > 0 else Vector2.ZERO, "dir": Vector2.RIGHT, "y": 0.0, "grade": 0.0}
	var arc: PackedFloat64Array = edge_info[edge_id].arc
	var total: float = arc[-1]
	var s := clampf(offset, 0.0, L) * (total / L if L > 0.0 else 1.0)
	var i := clampi(arc.bsearch(s) - 1, 0, pts.size() - 2)
	var seg: float = arc[i + 1] - arc[i]
	var u := 0.0 if seg < 0.00001 else clampf((s - arc[i]) / seg, 0.0, 1.0)
	var dir := TrackGraph.smooth_dir(pts, arc, s)
	var ys: PackedFloat32Array = edge_info[edge_id].get("ys", PackedFloat32Array())
	var y := 0.0; var g := 0.0
	if ys.size() == pts.size():
		y = lerpf(ys[i], ys[i + 1], u)
		g = (ys[i + 1] - ys[i]) / seg if seg > 0.01 else 0.0
	return {"p": pts[i].lerp(pts[i + 1], u), "dir": dir, "y": y, "grade": g}

## Pente locale (+ = montée dans le sens de l'arête), moyennée sur ~20 m ; pente moyenne de l'arête sans profil.
func grade_at(edge_id: String, offset: float) -> float:
	var info: Dictionary = edge_info[edge_id]
	if (info.get("ys", PackedFloat32Array()) as PackedFloat32Array).size() < 2: return float(info.get("grade", 0.0))
	var L: float = graph.edges[edge_id].length
	var a := clampf(offset - 10.0, 0.0, L); var b := clampf(offset + 10.0, 0.0, L)
	if b - a < 1.0: return float(point_on(edge_id, offset).grade)
	return (float(point_on(edge_id, b).y) - float(point_on(edge_id, a).y)) / (b - a)

## Altitude de l'axe de la voie (m, relative à "alt0" du réseau).
func height_at(edge_id: String, offset: float) -> float:
	return float(point_on(edge_id, offset).y)

## Vrai si l'abscisse est dans un des intervalles [s0, s1, ...] de la liste.
static func in_spans(spans: Array, offset: float) -> bool:
	for sp in spans:
		if offset >= float(sp[0]) and offset <= float(sp[1]): return true
	return false

## Mode réel de la section, indépendant du pantographe choisi par le conducteur.
func supply_at(edge_id: String, offset: float) -> String:
	var info: Dictionary = edge_info[edge_id]
	for zone in info.get("supply_zones", []):
		if offset >= float(zone[0]) and offset < float(zone[1]): return str(zone[2])
	return str(info.supply)

## Infrastructure simultanément disponible dans une station de transition.
## supply_at garde le profil d'origine pour connaître le mode de sortie.
func supplies_at(edge_id: String, offset: float) -> PackedStringArray:
	if in_spans(edge_info[edge_id].get("power_overlaps", []), offset):
		return PackedStringArray(["overhead", "aps"])
	return PackedStringArray([supply_at(edge_id, offset)])

func station_contains(station: Dictionary, edge_id: String, offset: float) -> bool:
	var segments: Array = station.get("stop_area", {}).get("segments", [])
	if segments.is_empty():
		return station.edge == edge_id and absf(float(station.offset) - offset) <= MissionSession.STOP_TOLERANCE_M
	for segment in segments:
		if str(segment[0]) == edge_id and offset >= float(segment[1]) and offset <= float(segment[2]): return true
	return false

## Side of the mapped platform relative to the active driver's forward direction.
## stop_area.osm_way disambiguates two nearby quays serving opposite directions.
func boarding_side(station: Dictionary, travel_direction: int) -> String:
	var reference := point_on(str(station.edge), float(station.offset))
	var pos: Vector2 = reference.p
	var forward: Vector2 = reference.dir * travel_direction
	var way := int(station.get("stop_area", {}).get("osm_way", -1))
	var best_distance := INF
	var side := ""
	for platform in meta.get("platforms", []):
		if way >= 0:
			if int(platform.get("osm_way", -2)) != way: continue
		elif str(platform.get("name", "")) != str(station.name):
			continue
		var points: Array = platform.get("pts", [])
		for i in points.size():
			var a: Array = points[i]
			var b: Array = points[(i + 1) % points.size()]
			var va := Vector2(a[0], a[1])
			var vb := Vector2(b[0], b[1])
			if va.is_equal_approx(vb): continue
			var foot := Geometry2D.get_closest_point_to_segment(pos, va, vb)
			var delta := foot - pos
			var lateral := forward.cross(delta)
			if absf(lateral) < 0.02 or delta.length_squared() >= best_distance: continue
			best_distance = delta.length_squared()
			side = "right" if lateral > 0.0 else "left"
	if not side.is_empty(): return side
	var fallback := str(station.get("doors", "right"))
	if fallback == "both" or travel_direction == int(station.get("direction", 1)): return fallback
	return "left" if fallback == "right" else "right"

## Rayon circonscrit sur une fenêtre de 16 m : évite de mesurer le bruit
## centimétrique des points OSM comme une courbe. Les restrictions restent locales.
func _derive_curve_limits() -> void:
	for id in graph.edges:
		var length_: float = graph.edges[id].length
		if edge_info[id].pts.size() < 3: continue
		var step_ := 4.0
		var at := 4.0
		while at < length_ - 2.0:
			var a: Vector2 = point_on(id, maxf(0.0, at - 8.0)).p
			var b: Vector2 = point_on(id, at).p
			var c: Vector2 = point_on(id, minf(length_, at + 8.0)).p
			var cross_ := absf((b - a).cross(c - a))
			if cross_ > 0.05:
				var radius := a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (2.0 * cross_)
				var limit_ := floorf(TrainPhysics.curve_speed_limit(maxf(radius, 8.0)) * 3.6 / 5.0) * 5.0 / 3.6
				if limit_ < edge_info[id].limit_ms:
					edge_info[id].zones.append([maxf(0.0, at - 8.0), minf(length_, at + 8.0), maxf(5.0 / 3.6, limit_)])
			at += step_

## Rayon de raccordement estimé au nœud, pour les petits arcs OSM découpés
## en plusieurs ways. Seule la branche sélectionnée est prise en compte.
func junction_limit(edge_id: String, direction_: int) -> float:
	var step_: Array = graph.next_step(edge_id, direction_)
	if step_.is_empty() or str(step_[0]) == "": return INF
	var other := str(step_[0]); var other_dir := int(step_[1])
	var length_: float = graph.edges[edge_id].length
	var other_length: float = graph.edges[other].length
	var current_end := length_ if direction_ > 0 else 0.0
	var next_start := 0.0 if other_dir > 0 else other_length
	var a: Vector2 = point_on(edge_id, current_end).dir * direction_
	var b: Vector2 = point_on(other, next_start).dir * other_dir
	var angle := acos(clampf(a.dot(b), -1.0, 1.0))
	if angle < deg_to_rad(5.0): return INF
	var radius := minf(10.0, minf(length_, other_length) * 0.5) / maxf(tan(angle * 0.5), 0.01)
	return maxf(5.0, floorf(TrainPhysics.curve_speed_limit(maxf(8.0, radius)) * 3.6 / 5.0) * 5.0) / 3.6

static var _crossings_cache: Dictionary = {}
static func _crossings() -> Dictionary:
	if _crossings_cache.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/crossings.json")) if FileAccess.file_exists("res://data/crossings.json") else null
		_crossings_cache = (d.get("networks", {}) if d is Dictionary else {})
		if _crossings_cache.is_empty(): _crossings_cache = {"": []}
	return _crossings_cache
