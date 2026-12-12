extends SceneTree
## Edition navigation uses the actual menu and asynchronous local data preparation.
var failures := 0

func check(condition: bool, message: String) -> void:
	if condition:print("ok: ",message)
	else:failures+=1;printerr("ECHEC: ",message)

func _initialize() -> void:
	root.disable_3d=true
	run.call_deferred()

func settle() -> void:
	for i in 6:await process_frame

func event(key: Key) -> InputEventKey:
	var e := InputEventKey.new();e.keycode=key;e.physical_keycode=key;e.pressed=true
	return e

func run() -> void:
	OS.set_environment("TRAMSIM_EDITION","angers")
	Engine.set_meta("tramsim_benchmark",true)
	Engine.set_meta("tramsim_benchmark_city","Angers")
	var main=load("res://src/ui/main.tscn").instantiate();root.add_child(main)
	main.save.settings.home_bg=false;main.save.settings.intro=false
	var deadline := Time.get_ticks_msec()+30000
	while not main._ready_for_launch("Angers") and Time.get_ticks_msec()<deadline:await process_frame
	check(main._ready_for_launch("Angers"),"Angers prepares from installed local data")
	for dimensions in [Vector2i(640,360),Vector2i(800,450),Vector2i(1280,720)]:
		root.size=dimensions;UiLayout.configure(root);await settle()
		main.menu_page="home";main._build_menu();await settle()
		for spec in [["card_drive","Conduire"],["card_passenger","Voyager"],["card_explore","Explorer"]]:
			var button := main.find_child(str(spec[0]),true,false) as Button
			check(button!=null and button.get_meta("title","")==spec[1],"%s primary action %s" % [dimensions,spec[1]])
			if button:
				check(button.focus_mode==Control.FOCUS_ALL and button.accessibility_name==spec[1],"%s keyboard and accessibility label" % spec[1])
		check(main.find_child("card_free",true,false)==null and main.find_child("card_catalogue",true,false)==null,"free driving and catalogue no longer duplicate primary actions")
		var catalogue := main.find_child("catalogue_secondary",true,false) as Button
		check(catalogue!=null and catalogue.size.y>=48,"catalogue and livery editor remain accessible as a secondary action")
		var depot_duty := main.find_child("launch_angers_2027_raymond_perron", true, false) as Button
		check(depot_duty != null and depot_duty.is_visible_in_tree() and depot_duty.size.y >= 48,
			"Raymond-Perron can be launched directly from the Angers home")
		if catalogue:
			catalogue.grab_focus()
			check(not main._menu_key(KEY_ENTER,event(KEY_ENTER)),"Enter is delivered to the focused control instead of starting driving")
			catalogue.release_focus()
		var drive := main.find_child("card_drive",true,false) as Button
		if drive:drive.pressed.emit()
		await settle()
		check(main.menu_page=="setup" and main._menu.picker==null,"Angers driving setup removes the redundant city picker")
		check(main.find_child("edition_identity",true,false)!=null,"setup identifies the installed Angers network")
		check(main._menu.b_mis!=null and main._menu.b_free!=null,"mission and free driving remain available in setup")
		main._menu.b_free.button_pressed=true;await settle()
		var lines := main.find_child("line_choice",true,false) as TouchChoice
		var stops := main.find_child("stop_choice",true,false) as TouchChoice
		check(main.free_mode and lines!=null and stops!=null and stops.is_visible_in_tree(),"free mode retains line then stop selection")
		var depot := false
		if lines:
			for item in lines.items:
				if str(item.text).to_lower().contains("dépôt"):depot=true
		check(depot,"depot remains selectable alongside the lines")
		main._menu_key(KEY_SLASH,event(KEY_SLASH));await settle()
		check(lines!=null and is_instance_valid(lines.popup),"search shortcut opens the line choice when no city picker exists")
		if lines:lines.close_picker()
		main._menu.b_mis.button_pressed=true;await settle()
		check(not main.free_mode,"mission toggle remains functional")
		main._menu_key(KEY_ESCAPE,event(KEY_ESCAPE));await settle()
		check(main.menu_page=="home","Escape returns from setup to the Angers home")
	# France retains the original actions and the 1/2 driving shortcuts.
	OS.set_environment("TRAMSIM_EDITION","france")
	main.menu_city="Angers";main.menu_page="home";main._build_menu();await settle()
	check(main.find_child("card_mission",true,false)!=null and main.find_child("card_free",true,false)!=null,"France retains the original mission and free cards")
	check(main.find_child("card_catalogue",true,false)!=null,"France retains the original catalogue card")
	check(main.find_child("launch_angers_2027_raymond_perron", true, false) == null, "Raymond-Perron stays scoped to the Angers edition")
	main._menu_key(KEY_1,event(KEY_1));await settle()
	check(main.menu_page=="setup" and not main.free_mode and main._menu.picker!=null,"France key 1 opens mission setup with a city picker")
	main._menu_key(KEY_2,event(KEY_2));await settle()
	check(main.free_mode,"France key 2 still selects free driving")
	OS.set_environment("TRAMSIM_EDITION","angers")
	main.menu_city="Angers";main.menu_page="home";main._build_menu();await settle()
	# Go through the public catalogue hand-off for the 44 m design study.
	main.set_meta("catalogue_pick", {"family":"citadis_x05","variant_id":"angers__concept_citadis_405","city":"Angers",
		"path":"res://data/free/angers.json","free":true,"start":false})
	main._build_menu();await settle()
	var stock := main.find_child("vehicle_choice",true,false) as TouchChoice
	var stop := main.find_child("stop_choice",true,false) as TouchChoice
	check(stock != null and "405" in stock.get_item_text(stock.selected), "405 selected from its catalogue sheet")
	check(stop != null and "Raymond Perron" in stop.get_item_text(stop.selected), "405 starts on measured depot track")
	var depart := main._menu.go as Button
	check(not depart.disabled,"depot departure enabled")
	if not depart.disabled:
		depart.pressed.emit()
		var launch_timeout := Time.get_ticks_msec()+60000
		while main.free == null and Time.get_ticks_msec()<launch_timeout: await process_frame
		check(main.free != null and main.vehicle.variant_id == "angers__concept_citadis_405" and main.vehicle.length_m == 44.0 and main.free.edge_id == "osm:917129931:0" and not main.free.blocked, "44 m concept launches in the playable depot")
	main.menu_page="home";main._build_menu();await settle()
	var career := main.find_child("career",true,false) as Button
	check(career != null, "career reachable from home")
	if career:
		career.pressed.emit();await settle()
		var tutorial := main.find_child("mission_angers_2027_formation",true,false) as Button
		var rush := main.find_child("mission_angers_2027_pointe",true,false) as Button
		check(tutorial != null and not tutorial.disabled and rush != null and rush.disabled, "career unlock gates")
		if tutorial:
			tutorial.pressed.emit()
			var until := Time.get_ticks_msec()+60000
			while main.session == null and Time.get_ticks_msec()<until: await process_frame
			check(main.session != null and main.vehicle.variant_id == "angers__citadis_x05" and main.session.stops[0].name == "Élysée", "tutorial launches the actual 305 at Élysée")
			if main.session != null:
				main.session.set_doors(true)
				main.session.tick(0.1,-0.75)
				check(main._store_station_checkpoint(), "tutorial records a station checkpoint")
				main.menu_page = "home"; main._build_menu(); await settle()
				main._resume()
				until = Time.get_ticks_msec()+60000
				while main.session == null and Time.get_ticks_msec()<until: await process_frame
				check(main.session != null and main.session.doors_open and main.session.stops[main.session.next_station].name == "Élysée", "resume restores the driving session at the open platform doors")
	main.save.settings.tutorial_done = true
	main.save.settings.time_mode = 4
	for variant in [["angers_2027_campus_quai", 9.0], ["angers_2027_campus_quai_nuit", 22.5]]:
		main.menu_page = "home"; main._build_menu(); await settle()
		var direct := main.find_child("launch_" + str(variant[0]), true, false) as Button
		check(direct != null and not direct.disabled, "Campus dispatch available from home " + str(variant[0]))
		if direct == null: continue
		direct.pressed.emit()
		var until := Time.get_ticks_msec() + 60000
		while main.session == null and Time.get_ticks_msec() < until: await process_frame
		check(main.session != null and main.scenario.id == variant[0] and main.vehicle.variant_id == "angers__citadis_x05"
			and not main.external_cam and is_equal_approx(main.hour0, float(variant[1])) and main._time_speed() == 1.0,
			"correct 305 cab, route and time from home " + str(variant[0]))
		if main.session != null:
			main._doors()
			check(main.session.doors_open and main.session._station_here().name == "Belle-Beille Campus",
				"real platform door controls from the new launch " + str(variant[0]))
	main.menu_page = "home"; main._build_menu(); await settle()
	main.benchmark_simulation = true
	var duty := main.find_child("launch_angers_2027_raymond_perron", true, false) as Button
	check(duty != null, "Raymond-Perron mission is available without a qualification")
	if duty:
		duty.pressed.emit()
		var until := Time.get_ticks_msec() + 60000
		while main.session == null and Time.get_ticks_msec() < until: await process_frame
		var depot: MissionSession = main.session
		check(depot != null and main.scenario.id == "angers_2027_raymond_perron" and main.vehicle.variant_id == "angers__citadis_x05"
			and not main.external_cam and main.intro == null, "depot launches directly into the correct 305 cab")
		if depot != null:
			check(depot.depot_phase() == "prepare" and not depot.pantograph_up and not depot.power_ok and main.notch < 0,
				"depot starts cold and braked")
			await create_timer(0.35).timeout
			check(main.hud_sub.is_visible_in_tree() and main.hud_sub.size.y >= main.hud_sub.get_line_height()
				and "levez le pantographe" in main.hud_sub.text, "the preparation instruction is visible")
			depot.tick(0.1, main.notch)
			main._drive_command("pantograph")
			check(depot.pantograph_up and not depot.power_ok, "the driver's pantograph control starts proving contact")
			for i in 12: depot.tick(0.1, main.notch)
			check(depot.depot_phase() == "exit" and depot.power_ok and depot.phys.speed < 0.1,
				"traction is available after proving while the brake holds the tram")
	main.queue_free();await settle();await CityScene.drain_background_jobs(self)
	StockHD.reset_cache()
	Engine.remove_meta("tramsim_benchmark");Engine.remove_meta("tramsim_benchmark_city")
	print("TOTAL_ECHECS|",failures)
	quit(1 if failures else 0)
