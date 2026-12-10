extends RefCounted
## Reprise à l’arrêt au quai. Les réservations sont recalculées sur le graphe actuel.
const FLAGS := ["doors_open", "served", "door_cycle_done", "pantograph_up"]
const COUNTERS := ["dwell_left", "door_lock_left", "_departure_time", "_board_acc", "_alight_acc", "power_transition_left", "sand_left_s", "time_s", "overspeed_s", "last_stop_error_m", "peak_service_decel", "harsh_braking_s"]

static func capture(s: MissionSession) -> Dictionary:
	if s.finished or s.phys.speed > 0.05 or s._station_here().is_empty(): return {}
	var state := {}
	for key in FLAGS + COUNTERS: state[key] = s.get(key)
	var out := {
		"version": 1, "vehicle": s.phys.profile.id, "service": _service_key(s),
		"edge": s.edge_id, "offset": s.offset, "direction": s.direction,
		"fingerprint": SaveResume.edge_fingerprint(s.net, s.edge_id),
		"route": s.route.duplicate(), "route_dir": s.route_dir.duplicate(),
		"progress": s.next_station, "visited": s.visited.duplicate(), "state": state,
		"door_side": s.door_side, "power_mode": s.power_mode, "passengers": s.phys.passengers,
		"scored": s.scorer.stops.duplicate(true), "achieved": s.achieved.duplicate()
	}
	if s.events != null:
		out["events"] = {"items":s.events.items.duplicate(true), "flags":s.events.flags.duplicate(),
			"flood_overspeed_s":s.events.flood_overspeed_s, "slide_s":s.events.slide_s, "slip_s":s.events.slip_s}
	if s.interlocking != null:
		var il := s.interlocking
		out["interlocking"] = {"path":il.path.duplicate(true), "pos":il.pos, "next_wp":il.next_wp, "legs_done":il.legs_done}
	return out

static func _service_key(s: MissionSession) -> String:
	var keys := PackedStringArray([str(s.net.meta.get("id","")), str(s.mission.get("id",""))])
	for i in s.stops.size(): keys.append("%s@%.2f" % [s.stops[i].get("stop_id", s.stops[i].name), s.schedule[i] if i < s.schedule.size() else -1.0])
	return "|".join(keys).sha256_text()

static func _number(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(float(x))

static func restore(s: MissionSession, point: Dictionary) -> bool:
	if point.get("version") != 1 or point.get("vehicle") != s.phys.profile.id or point.get("service") != _service_key(s): return false
	var edge := str(point.get("edge",""))
	if not s.net.graph.edges.has(edge) or point.get("fingerprint") != SaveResume.edge_fingerprint(s.net, edge): return false
	var offset: Variant = point.get("offset")
	if not _number(offset) or offset < 0 or offset > s.net.graph.edges[edge].length: return false
	var progress := int(point.get("progress",-1))
	if progress < 0 or progress >= s.stops.size(): return false
	var next: Dictionary = s.stops[progress]
	if not s.net.station_contains(next, edge, offset):
		if next.has("stop_area") or str(next.edge) != edge or absf(next.offset-offset) > s.STOP_TOLERANCE_M: return false
	var direction := int(point.get("direction",0))
	if direction not in [-1,1] or not point.get("route") is Array or not point.get("route_dir") is Array: return false
	if point.route.is_empty() or point.route.size() != point.route_dir.size() or point.route[-1] != edge or int(point.route_dir[-1]) != direction: return false
	for i in point.route.size():
		if not s.net.graph.edges.has(str(point.route[i])) or int(point.route_dir[i]) not in [-1,1]: return false
	var state: Variant = point.get("state")
	if not state is Dictionary or point.get("door_side") not in ["left","right","both"] or point.get("power_mode") not in s.available_power_modes(): return false
	for key in FLAGS:
		if not state.get(key) is bool: return false
	for key in COUNTERS:
		if not _number(state.get(key)): return false
	if not point.get("scored") is Array or not point.get("visited") is Dictionary or not point.get("achieved") is Dictionary: return false
	for result in point.scored:
		if not result is Dictionary or not result.get("name") is String or int(result.get("result",-1)) not in [0,1,2,3]: return false
	if not _number(point.get("passengers")): return false
	var events: Dictionary = {}
	if s.events != null:
		if not point.get("events") is Dictionary: return false
		events = point.events
		if not events.get("items") is Array or events.items.size() != s.events.items.size() or not events.get("flags") is Dictionary: return false
		for i in events.items.size():
			if not events.items[i] is Dictionary or events.items[i].get("kind") != s.events.items[i].kind: return false
		for key in ["flood_overspeed_s","slide_s","slip_s"]:
			if not _number(events.get(key)): return false
	var il := s.interlocking
	var route_state: Dictionary = {}
	if il != null:
		if not point.get("interlocking") is Dictionary: return false
		route_state = point.interlocking
		if not route_state.get("path") is Array: return false
		var pos := int(route_state.get("pos",-1))
		var wp := int(route_state.get("next_wp",0))
		if pos < 0 or pos >= route_state.path.size() or wp < 1 or wp > il.waypoints.size() or int(route_state.get("legs_done",-1)) < 0: return false
		for row in route_state.path:
			if not row is Array or row.size() != 2 or not s.net.graph.edges.has(str(row[0])) or int(row[1]) not in [-1,1]: return false
		if route_state.path[pos][0] != edge or int(route_state.path[pos][1]) != direction: return false
		il.release_all()
	for old in s.route: s.net.graph.release(old,s.train_id)
	s.edge_id = edge; s.offset = float(offset); s.direction = direction
	s.route.assign(point.route); s.route_dir.clear()
	for value in point.route_dir: s.route_dir.append(int(value))
	for occupied in s.route: s.net.graph.occupy(occupied,s.train_id)
	s.next_station = progress; s.visited = point.visited.duplicate()
	for key in FLAGS: s.set(key,bool(state[key]))
	for key in COUNTERS: s.set(key,float(state[key]))
	s.power_mode = str(point.power_mode); s.door_side = str(point.door_side)
	s.phys.passengers = clampi(int(point.passengers),0,s.phys.profile.capacity)
	s.achieved = point.achieved.duplicate(); s.scorer.stops.assign(point.scored.duplicate(true))
	if s.events != null:
		s.events.items = events.items.duplicate(true); s.events.flags = events.flags.duplicate()
		for key in ["flood_overspeed_s","slide_s","slip_s"]: s.events.set(key,float(events[key]))
	if il != null:
		il.path = []
		for row in route_state.path: il.path.append([str(row[0]),int(row[1])])
		il.pos = int(route_state.pos)
		il.next_wp = int(route_state.next_wp); il.legs_done = int(route_state.legs_done)
		il.leg_end = il.waypoints[il.next_wp-1]
		il.reserved_to = il.pos-1; il.released_to = il.pos; il.granted_to = il.pos-1; il.locked.clear()
		il.update(s)
	s._update_power("")
	return true
