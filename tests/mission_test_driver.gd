extends RefCounted

## Conducteur automatique : courbe de freinage vers le prochain point d'arrêt (quai, cible,
## point de retournement, fin d'autorisation, obstacle), portes, pantographe, sablage.
static func drive(s: MissionSession, opts: Dictionary = {}) -> void:
	var dt := 0.1
	var door_t := 0.0
	var max_t := float(opts.get("max_t", 4000.0))
	var stop_when: Callable = opts.get("stop_when", Callable())
	var additional_stop: Callable = opts.get("additional_stop", Callable())
	var powered_once := false
	while not s.finished and s.time_s < max_t:
		if stop_when.is_valid() and stop_when.call(s): break
		var v := s.phys.speed
		var goal := INF
		var stop_dist := INF
		var st: Dictionary = s.stops[s.next_station] if s.next_station < s.stops.size() else {}
		if not st.is_empty() and not s.served:
			stop_dist = s.dist_to_point(str(st.edge), float(st.offset), 3000.0)
			if stop_dist != INF and stop_dist > -4.0: goal = stop_dist
		elif s.served and s.next_station + 1 < s.stops.size():
			var nx: Dictionary = s.stops[s.next_station + 1]
			var dn := s.dist_to_point(str(nx.edge), float(nx.offset), 3000.0)
			if dn != INF and dn > 5.0: goal = dn
		elif st.is_empty() and not s.target.is_empty():
			var dtg := s.dist_to_point(str(s.target.edge), float(s.target.offset), 3000.0)
			if dtg != INF: goal = dtg
		var il := s.interlocking
		if additional_stop.is_valid(): goal = minf(goal, float(additional_stop.call(s)))
		if il.awaiting_reverse() and (st.is_empty() or s.served or stop_dist == INF):
			var dr := s.dist_to_point(str(il.leg_end.edge), float(il.leg_end.offset), 3000.0)
			if dr != INF: goal = minf(goal, dr)
		if not il.authority.is_empty():
			var da := s.dist_to_point(str(il.authority.edge), float(il.authority.offset), 3000.0)
			if da != INF: goal = minf(goal, da - 3.0)
		if not bool(opts.get("ignore_obstacle", false)):
			for ob in s.events.of_kind("obstacle"):
				if str(ob.state) != "cleared":
					var d := s.dist_to_point(str(ob.edge), float(ob.offset), 600.0)
					if d != INF and d > 0.0: goal = minf(goal, d - 40.0)
		var dec := 0.35 if not s.events.of_kind("leaves").is_empty() else 0.6
		dec = clampf(dec + 9.81 * minf(s.net.grade_at(s.edge_id, s.offset) * s.direction, 0.0), 0.15, dec)
		var lim := s.speed_limit()
		if not bool(opts.get("flood_fast", false)):
			for rest in [s.next_restriction(400.0), s.events.next_restriction(s, 400.0)]:
				if not rest.is_empty(): lim = minf(lim, sqrt(pow(float(rest.limit), 2) + 2.0 * dec * maxf(float(rest.distance) - 5.0, 0.0)))
		else: lim = maxf(lim, 8.0) if s.speed_limit() < 3.0 else lim
		var vmax := minf(lim - 0.6, sqrt(maxf(0.0, 2.0 * dec * (goal - 1.0)))) if goal != INF else lim - 0.6
		var notch := 1.0 if v < vmax - 0.3 else (-1.0 if v > vmax + 0.3 else 0.0)
		if goal != INF and goal < 2.0: notch = -1.0
		# Mise sous tension / réarmement du pantographe.
		if not s.pantograph_up and v < 0.1 and s.power_mode == "overhead" and s.power_transition_left <= 0.0:
			var fault := false
			for f in s.events.of_kind("pantograph_fault"): fault = fault or str(f.state) == "fault"
			if not fault: s.set_power_mode("overhead")
		if not s.power_ok and v < 0.1 and s.power_transition_left <= 0.0 and s.pantograph_up == (s.power_mode == "overhead"):
			var here := s.events.filter_supplies(s, s.net.supplies_at(s.edge_id, s.offset))
			for mode in s.available_power_modes():
				if mode in here and mode != s.power_mode: s.set_power_mode(mode); break
		s.set_sanding(s.phys.adhesion < 0.1 and (notch < 0.0 or s.phys.wheel_slip))
		# Retournement.
		if il.awaiting_reverse() and il.can_reverse(s): s.reverse()
		# Desserte.
		if not st.is_empty():
			var at_platform := not s._station_here().is_empty()
			if v < 0.05 and at_platform and (stop_dist == INF or absf(stop_dist) < 6.0 or s.served):
				if not s.doors_open and not s.served:
					s.set_doors(true); door_t = 0.0
				elif s.doors_open:
					door_t += dt
					var free_time := bool(st.get("free_time", false))
					var ready: bool = door_t > maxf(s.dwell_left, 5.0) and (free_time or s.time_s >= s.schedule[s.next_station] + 2.0)
					if bool(st.get("alight_all", false)) and s.phys.passengers > 0 and not bool(opts.get("leave_with_pax", false)): ready = false
					if bool(opts.get("leave_with_pax", false)) and bool(st.get("alight_all", false)) and door_t > 1.0: ready = true
					if ready: s.set_doors(false)
			if s.served and not s.doors_open: notch = 1.0 if v < vmax else notch
			elif s.doors_open: notch = -0.75
		if OS.get_environment("MISSION_TRACE") != "" and roundi(s.time_s / dt) % 200 == 0:
			print("  t=%d %s@%.1f d%d v=%.1f lim=%.1f goal=%.1f next=%s served=%s doors=%s pow=%s pax=%d il=%d/%d auth=%s err=%s" % [s.time_s, s.edge_id, s.offset, s.direction, v, s.speed_limit(), goal, str(st.get("name", "-")), s.served, s.doors_open, s.power_ok, s.phys.passengers, il.pos, il.path.size(), str(il.authority), il.error])
		if opts.has("weather"):
			opts.weather.step(dt)
			opts.weather.apply_to(s)
		s.tick(dt, notch)
		if opts.has("stats"): opts.stats["min_adhesion"] = minf(float(opts.stats.get("min_adhesion", 1.0)), s.phys.adhesion)
