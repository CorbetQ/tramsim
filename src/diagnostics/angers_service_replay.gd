extends SceneTree
## Offline simulation comparison for the x86-64 and ARM64 packages.
## Godot --headless --script res://src/diagnostics/angers_service_replay.gd
## Optionally append -- --expect=<digest> from a reference run.
## Writes only the result to stdout. Never opens a player profile.
const DT := 1.0 / 60.0
const SAMPLES := [0, 179, 239, 305, 599, 1079, 1440, 2339]
const VEHICLE := "angers__citadis_x05"
const CAMPUS_SERVICES := ["angers_2027_campus_quai", "angers_2027_campus_quai_nuit"]
const DEPOT_SERVICE := "angers_2027_raymond_perron"

func _initialize() -> void:
	run.call_deferred()

func _sample(s: MissionSession, frame: int) -> Dictionary:
	return {
		"frame": frame, "time_ms": roundi(s.time_s * 1000), "edge": s.edge_id,
		"offset_cm": roundi(s.offset * 100), "velocity_mm_s": roundi(s.phys.velocity * 1000),
		"passengers": s.phys.passengers, "doors_open": s.doors_open, "locked": s.doors_locked(),
		"door_side": s.door_side, "power_mode": s.power_mode, "powered": s.power_ok,
		"pantograph_up": s.pantograph_up,
		"next_stop": s.next_station,
	}

func _campus_starts(catalogue: Array, entry: Dictionary, failures: PackedStringArray) -> Array:
	var records: Array = []
	for id in CAMPUS_SERVICES:
		var index := catalogue.find_custom(func(m): return m.id == id)
		if index < 0:
			failures.append(id + ":catalogue")
			continue
		var mission: Dictionary = catalogue[index]
		var s := MissionCatalog.create_session(mission, VehicleLibrary.for_fleet(entry))
		if s == null or not s.interlocking.error.is_empty() or s.stops.size() != 7:
			failures.append(id + ":itinerary")
			continue
		var side := s.net.boarding_side(s.stops[0], s.direction)
		var open_error := s.set_doors(true, side)
		if not open_error.is_empty() or not s.doors_open or s.door_side != side:
			failures.append(id + ":platform_doors")
		s.tick(DT, 0.5)
		if s.phys.speed > 0.01 or s.doors_locked():
			failures.append(id + ":door_interlock")
		var doors_open := _sample(s, 1)
		var close_error := s.set_doors(false)
		if not close_error.is_empty() or s.doors_open or s.doors_locked():
			failures.append(id + ":door_proving")
		for frame in range(1, 150): s.tick(DT, -0.75)
		if not s.doors_locked() or s.finished:
			failures.append(id + ":departure")
		records.append({"id": id, "hour": mission.start_hour, "schedule": s.schedule,
			"stations": s.stops.map(func(st): return st.name),
			"doors_open": doors_open, "doors_proved": _sample(s, 150)})
	return records

func _depot_start(catalogue: Array, entry: Dictionary, failures: PackedStringArray) -> Dictionary:
	var index := catalogue.find_custom(func(m): return m.id == DEPOT_SERVICE)
	if index < 0:
		failures.append("depot:catalogue")
		return {}
	var mission: Dictionary = catalogue[index]
	var s := MissionCatalog.create_session(mission, VehicleLibrary.for_fleet(entry))
	if s == null or s.interlocking == null or not s.interlocking.error.is_empty():
		failures.append("depot:itinerary")
		return {}
	var depots: Array = s.net.meta.get("depots", [])
	if depots.is_empty():
		failures.append("depot:metadata")
		return {}
	var depot: Dictionary = depots.front()
	var start_edge := s.edge_id
	var start_offset := s.offset
	if start_edge != str(depot.edge) or not is_equal_approx(start_offset, float(depot.offset)):
		failures.append("depot:start_location")
	if s.pantograph_up or s.power_ok or s.phys.power_available or s.phys.passengers != 0 or s.depot_phase() != "prepare":
		failures.append("depot:cold_start")
	var cold := _sample(s, 0)
	const COLD_TICKS := 60
	for i in COLD_TICKS:
		s.tick(DT, 0.5)
	if s.finished or s.power_ok or s.phys.speed > 0.001 or absf(s.offset - start_offset) > 0.001:
		failures.append("depot:cold_traction")
	var held := _sample(s, COLD_TICKS)

	if s.set_power_mode("overhead").is_empty() or s.pantograph_up:
		failures.append("depot:brake_interlock")
	s.tick(DT, -0.75)
	const CONTACT_FRAME := COLD_TICKS + 1
	if not s.set_power_mode("overhead").is_empty() or not s.pantograph_up:
		failures.append("depot:raise_pantograph")
	var proving_ticks := roundi(MissionSession.POWER_SWITCH_SECONDS * 0.5 / DT)
	for i in proving_ticks:
		s.tick(DT, 0.5)
	if s.finished or s.power_ok or s.phys.speed > 0.001 or absf(s.offset - start_offset) > 0.001:
		failures.append("depot:power_proving")
	var proving := _sample(s, CONTACT_FRAME + proving_ticks)
	for i in range(proving_ticks, COLD_TICKS):
		s.tick(DT, -0.75)
	if not s.power_ok or not s.phys.power_available or s.depot_phase() != "exit":
		failures.append("depot:energized")
	var energized := _sample(s, CONTACT_FRAME + COLD_TICKS)

	const MOVING_TICKS := 180
	for i in MOVING_TICKS:
		s.tick(DT, 0.5)
	if s.finished or s.blocked or not s.power_ok or s.phys.speed < 0.25 or (s.offset - start_offset) * s.direction < 0.25:
		failures.append("depot:traction_available")
	var departing := _sample(s, CONTACT_FRAME + COLD_TICKS + MOVING_TICKS)
	return {"id": DEPOT_SERVICE, "cold": cold, "traction_held": held,
		"contact_proving": proving, "energized": energized, "departing": departing}

## The native CI invokes this from each signed EXE with its adjacent PCK. Headless
## verifies the configured defaults and profile policy without requiring an Adreno GPU.
func _check_windows_runtime(arch: String, failures: PackedStringArray) -> void:
	var arm := arch == "arm64"
	var actual_arch := Engine.get_architecture_name()
	var method := str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"))
	var driver := str(ProjectSettings.get_setting_with_override("rendering/rendering_device/driver"))
	var arm_pack := OS.has_feature("angers_arm64")
	var samples := int(ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/msaa_3d"))
	var shadows := int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))
	var fps_cap := int(ProjectSettings.get_setting_with_override("application/run/max_fps"))
	var profile := VisualEffects.auto_profile(method, RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, false)
	print("WINDOWS_RUNTIME|", actual_arch, "|", "angers_arm64" if arm_pack else "standard",
		"|", method, "|", driver, "|", profile, "|debug=", OS.is_debug_build(),
		"|msaa_setting=", samples, "|shadows=", shadows, "|fps_cap=", fps_cap)
	if arch not in ["arm64", "x64"] or not OS.has_feature("windows") or actual_arch != ("arm64" if arm else "x86_64"):
		failures.append("windows_runtime_architecture")
	if not OS.has_feature("angers_offline") or arm_pack != arm:
		failures.append("windows_runtime_pack")
	if method != "forward_plus" or driver != ("d3d12" if arm else "vulkan"):
		failures.append("windows_runtime_renderer")
	if samples != (0 if arm else 2) or shadows != (1024 if arm else 4096) or fps_cap != (60 if arm else 0):
		failures.append("windows_runtime_graphics_defaults")
	if profile != ("performance" if arm else "high"):
		failures.append("windows_runtime_integrated_profile")

func run() -> void:
	var failures := PackedStringArray()
	var mission: Dictionary = {}
	var catalogue := MissionCatalog.for_city("angers")
	for m in catalogue:
		if m.id == "angers_2027_formation":
			mission = m
			break
	var entry := StockCatalog.find(VEHICLE)
	if mission.is_empty() or entry.is_empty():
		printerr("ANGERS_REPLAY_ERROR|Formation ou Citadis 305 absent du paquet")
		quit(1)
		return
	var s := MissionCatalog.create_session(mission, VehicleLibrary.for_fleet(entry))
	if s == null or s.stops.size() != 3:
		printerr("ANGERS_REPLAY_ERROR|Session de formation incorrecte")
		quit(1)
		return
	var samples := []
	var wet := WeatherState.new()
	wet.configure("rain", 2027)
	# Cab commands are indexed by fixed simulation tick, independent of rendering or wall clock.
	for frame in 2340:
		if frame == 0 and not s.set_doors(true).is_empty(): failures.append("open")
		if frame == 180 and not s.set_doors(false).is_empty(): failures.append("close")
		var notch := 0.5 if frame < 1080 else -0.75
		wet.step(DT)
		wet.apply_to(s)
		s.tick(DT, notch)
		if frame in SAMPLES: samples.append(_sample(s, frame))
	if s.finished or samples[2].locked or samples[2].velocity_mm_s != 0:
		failures.append("door_interlock")
	if samples[5].velocity_mm_s <= 0 or samples[-1].velocity_mm_s != 0:
		failures.append("traction_braking")
	# Probe a real dual-supply station at standstill, in the same asset pack.
	var power_samples := []
	for st in s.net.stations:
		if st.name != "Foch-Maison Bleue": continue
		var point := FreeSession.new(s.net, s.phys.profile, st.edge, st.offset, false)
		var other := "aps" if point.power_mode == "overhead" else "overhead"
		if not point.set_power_mode(other).is_empty(): failures.append("switch")
		for frame in 42:
			point.tick(DT, -0.75)
			if frame in [0, 41]: power_samples.append(_sample(point, frame))
		if not point.power_ok: failures.append("contact")
		break
	if power_samples.size() != 2 or power_samples[0].powered: failures.append("transition")
	var campus := _campus_starts(catalogue, entry, failures)
	var depot := _depot_start(catalogue, entry, failures)
	var payload := {"version": 1, "time_step_hz": 60, "vehicle": VEHICLE,
		"schedule": s.schedule, "drive": samples, "supply": power_samples, "campus": campus, "depot": depot}
	var record := JSON.stringify(payload)
	var digest := record.sha256_text()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--windows-runtime="):
			_check_windows_runtime(arg.trim_prefix("--windows-runtime="), failures)
		if arg.begins_with("--expect=") and digest != arg.trim_prefix("--expect="): failures.append("digest")
	print("ANGERS_REPLAY_V1|", digest, "|", record)
	if not failures.is_empty(): printerr("ANGERS_REPLAY_ERROR|", ",".join(failures))
	quit(1 if not failures.is_empty() else 0)
