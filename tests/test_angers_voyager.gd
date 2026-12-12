extends SceneTree
## Exercise Voyager from its real menu entry and let the scheduled tram reach
## Les Gares. The test only advances time and walks as a passenger.
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if condition: print("ok: ", message)
	else:
		failures += 1
		printerr("ECHEC: ", message)

func _run() -> void:
	Engine.set_meta("tramsim_benchmark", true)
	Engine.set_meta("tramsim_benchmark_city", "Angers")
	var main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(main)
	main.save.settings.ai_trams = false # optional ambient traffic in Explorer
	main.save.settings.visual_profile = "performance"
	main._start_explore(true)
	var mode: PassengerMode = main.explore
	check(is_instance_valid(mode) and mode.ai != null, "Voyager runs tram services even with Explorer traffic disabled")
	check(not main._city_loading_layer.visible, "entering Voyager removes the main menu's loading overlay")
	if failures > 0: quit(1); return
	mode.set_process(false)
	var platforms := mode._place_options().filter(func(place): return place.name == "Les Gares")
	check(platforms.size() == 2 and platforms[0].stop != platforms[1].stop and platforms[0].label != platforms[1].label,
		"both Les Gares platforms have distinct directions in the station list")
	if failures > 0: quit(1); return
	mode._go_to_place(platforms[0])
	var stop := mode._selected_stop
	check(stop >= 0 and mode.net.stations[stop].name == "Les Gares", "the station list selects the real bridge platform")
	if failures > 0: quit(1); return
	var seconds := 0.0
	var arrival := mode.ai.upcoming_stop(stop)
	while not bool(arrival.get("boarding", false)) and seconds < 120.0:
		mode.ai.step(.05, mode._dummy)
		seconds += .05
		if int(round(seconds * 20.0)) % 10 == 0: arrival = mode.ai.upcoming_stop(stop)
	check(bool(arrival.get("boarding", false)), "an actual service stops and opens its doors at Les Gares")
	if failures > 0: quit(1); return
	print("VOYAGER_GARES|", arrival.train_id, "|", arrival.line, "|", arrival.destination, "|wait_s=", snappedf(seconds, .1))
	mode._face_arrival()
	check(not mode.find_tram.disabled and mode.service_info.text.contains(str(arrival.destination)), "the platform displays its arriving service and destination")
	for i in 32: mode._process(.1)
	var rig: TramModel.Rig = mode.view.ai_view.rigs.get(arrival.train_id)
	check(rig != null, "Repérer faces the rendered arriving train")
	if failures > 0: quit(1); return
	var target := _boarding_target(mode, rig)
	check(target.is_finite(), "an open door reaches the same deck the passenger is standing on")
	if failures > 0: quit(1); return
	for i in 180:
		if not mode._near_door().is_empty(): break
		var delta := target - mode.walker.position
		delta.y = 0.0
		var input := delta.limit_length(.14).rotated(Vector3.UP, -mode.walker.yaw) / .14
		mode.walker.walk(Vector2(input.x, input.z), .1, mode._walking_floor, mode._walking_clear)
	mode._process(.05)
	check(not mode.action.disabled, "walking along the platform enables the boarding action")
	mode.interact()
	check(mode.walker.train_id == arrival.train_id and is_instance_valid(mode.onboard_audio), "boarding enters the announced service")
	mode._process(.05)
	check(mode.stations_button.disabled, "station jumps are disabled during the ride")
	if failures == 0:
		var train := mode._train()
		var boarding_stop := train.driver.served
		var journey := 0.0
		while (not train.doors_open or train.driver.served == boarding_stop) and journey < 160.0:
			mode.ai.step(.05, mode._dummy)
			journey += .05
		check(train.doors_open and train.driver.served != boarding_stop, "the boarded tram continues to another station and opens its doors")
		if failures == 0:
			for i in 32: mode._process(.1)
			mode.interact()
			check(mode.walker.train_id.is_empty() and mode.onboard_audio == null, "alighting leaves the real service at its next stop")
			check(not is_nan(mode._platforms.deck_height(mode.walker.position - Vector3.UP * PassengerController.EYE, .05)), "alighting places the passenger on the destination platform")
	mode.leave()
	await CityScene.drain_background_jobs(self)
	main.queue_free()
	await CityScene.drain_background_jobs(self)
	StockHD.reset_cache()
	print("TOTAL_ECHECS|", failures)
	quit(0 if failures == 0 else 1)

func _boarding_target(mode: PassengerMode, rig: TramModel.Rig) -> Vector3:
	var target := Vector3.INF
	var nearest := INF
	for i in rig.door_centres.size():
		for side in rig.boarding_sides:
			if rig.door_side_t(side) <= .9: continue
			for z in rig.door_centres[i]:
				var foot := rig.modules[i].global_transform * Vector3(side * (rig.body_half_width + .7), rig.floor_height, z)
				var y := mode._platforms.deck_height(foot, 1.0)
				if is_nan(y): continue
				foot.y = y
				var distance := foot.distance_to(mode.walker.position)
				if distance < nearest:
					nearest = distance; target = foot
	return target
