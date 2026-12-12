extends SceneTree
var fails := 0
func check(ok: bool, message: String) -> void:
	if not ok:fails+=1;printerr("ECHEC: ",message)
	else:print("ok: ",message)
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var mode := PassengerMode.new();root.add_child(mode);mode.set_process(false)
	check(mode.start("Angers","res://data/free/angers.json",12,200,true),"passenger starts on existing city network")
	mode.set_process(false)
	check_platforms(mode)
	check(mode.ai!=null and not mode.ai.trams.is_empty(),"actual AI services available")
	mode.hour=23.99;mode.time_rate_hours_per_second=1;mode._process(.02)
	check(mode.hour<.02,"passenger day/night clock wraps midnight")
	mode.hour=12;mode.time_rate_hours_per_second=0
	if mode.ai==null or mode.ai.trams.is_empty():mode.queue_free();quit(1);return
	var t: AiTram=mode.ai.trams[0]
	mode.view.ai_view.forced_detail=t.train_id
	mode.view.ai_view.sync(mode.view,mode.ai,mode.view.pos3(t.edge_id,t.offset),.01)
	var rig: TramModel.Rig=mode.view.ai_view.rigs[t.train_id]
	var module_index := -1
	var door_z := 0.0
	for i in rig.door_centres.size():
		if not rig.door_centres[i].is_empty():
			module_index = i; door_z = rig.door_centres[i][0]; break
	check(module_index>=0,"boardable door found in actual family plan")
	var at := Vector3(rig.body_half_width, rig.floor_height + PassengerController.EYE, door_z)
	t.phys.velocity=0;t.doors_open=true;t.driver.state="dwell";t.driver.dwell_left=100
	rig.set_doors(true,"right");rig.snap()
	mode.walker.position=rig.modules[module_index].global_transform*(Vector3(-at.x,at.y,at.z)-Vector3(.5,0,0))
	mode.interact();check(mode.walker.train_id=="","closed opposite-side door cannot be used")
	mode.walker.position=rig.modules[module_index].global_transform*(at+Vector3(.5,0,0))
	mode.interact()
	var original_rig := rig
	rig=mode.view.ai_view.rigs[t.train_id]
	check(mode.walker.train_id==t.train_id,"boards actual stationary AI through open door")
	check(rig.modules[module_index].has_node("PassengerInterior"),"interior generated lazily on boarding")
	check(is_instance_valid(mode.onboard_audio),"boarded train uses existing family audio engine")
	check(mode.onboard_audio.variant_id==t.phys.profile.variant_id,"onboard sound identifies the occupied variant before ready")
	check(mode.onboard_audio.resolved_listener_mode()=="passenger","salon sound is distinct from driver cabin sound")
	check(mode.onboard_audio.source_modules==rig.modules,"onboard emitters follow the occupied articulated modules")
	mode._refresh_actions(t)
	check(mode.action.text=="Descendre" and not mode.action.disabled,"boarding changes the action to available alighting")
	var interior := rig.modules[module_index].get_node("PassengerInterior")
	if rig.hd != null and rig.hd.entry.get("farcy", false):
		check(rig == original_rig and rig.hd.entry.has("seats"), "boarding reuses the authored Angers saloon")
	else:
		if CitadisMeshy.key_for(t.phys.profile.variant_id)!="":
			check(str(interior.get_meta("reference_profile",""))==CitadisMeshy.key_for(t.phys.profile.variant_id),"actual boarded service uses exact Meshy interior profile")
		check(not interior.find_children("*","MultiMeshInstance3D",true,false).is_empty(),"interior objects batched instead of individual draw nodes")
		check(int(interior.get_meta("batched_draw_groups", 0))<int(interior.get_meta("unbatched_meshes", 0)),"batching reduces interior draw groups")
	var seats: Array=interior.get_meta("seats",[])
	check(not seats.is_empty(),"usable passenger seats exist")
	if not seats.is_empty():
		mode.walker.position=rig.modules[module_index].global_transform*(seats[0]+Vector3(0,.5,0))
		mode.toggle_seat();check(mode.walker.seated,"passenger takes a nearby modeled seat")
		mode._refresh_actions(t);check(mode.seat_button.text=="Se lever","seated passenger sees the contextual stand action")
		mode._process(.01);mode.toggle_seat();check(not mode.walker.seated,"passenger stands back into aisle")
	mode._process(.01)
	mode.walker.yaw=PI;mode.touch_move=Vector2.UP
	var distance_before := mode.walker.ride_distance
	mode._process(.1);mode.touch_move=Vector2.ZERO
	check(mode.walker.ride_distance>distance_before,"walking forward while looking rearwards moves toward rear")
	var ride_before := mode.walker.position
	t.doors_open=false;t.phys.velocity=3
	mode._process(.1)
	check(mode.walker.position.distance_to(ride_before)>.01,"passenger is carried by real moving articulated rig")
	mode.interact();check(mode.walker.train_id==t.train_id,"cannot alight from moving tram")
	t.phys.velocity=0;t.doors_open=true;t.driver.state="dwell";t.driver.dwell_left=100
	mode.walker.ride_distance=rig.module_starts[module_index]+rig.module_lengths[module_index]*.5+door_z
	mode.walker.lateral=0
	mode._process(.01);rig.set_doors(true,"both");rig.snap()
	mode.interact();check(mode.walker.train_id=="","can alight after actual session stops and doors open")
	check(mode.onboard_audio==null,"alighting releases onboard audio")
	var camera := mode.view.cam;camera.position=Vector3(0,2,0);camera.rotation=Vector3.ZERO
	check(AiTramView.potentially_visible(camera,Vector3(0,2,-20),2),"frustum keeps visible tram")
	check(not AiTramView.potentially_visible(camera,Vector3(0,2,20),2),"frustum rejects tram behind camera")
	check(AiTramView.potentially_visible(camera,Vector3(0,2,1),3),"frustum preserves train containing viewer")
	if DisplayServer.get_name()!="headless":
		# Capture actual occupied/foot states, rather than leaving the HUD stale after a camera pose.
		mode.interact();mode._process(.001)
		check(mode.walker.train_id==t.train_id,"rendered interior capture is actually aboard the service")
		var effects := VisualEffects.new();mode.view.add_child(effects);effects.setup(mode.view,"cinematic")
		mode.view.cam.position=rig.modules[module_index].global_transform*Vector3(0,rig.floor_height+PassengerController.EYE,0)
		mode.view.cam.global_basis=rig.modules[module_index].global_basis*Basis(Vector3.UP,PI)
		TramInterior.show(rig,true)
		for i in 8:await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.cache/next")
		root.get_texture().get_image().save_png("res://.cache/next/passenger-interior.png")
		mode.walker.ride_distance=rig.module_starts[module_index]+rig.module_lengths[module_index]*.5+door_z
		mode._process(.001);rig.set_doors(true,"both");rig.snap();mode.interact();mode._process(.001)
		check(mode.walker.train_id=="","rendered exterior capture is actually on foot")
		var at_station := mode.view.pos3(t.edge_id,t.offset)
		mode.view.cam.position=at_station+Vector3(5,2.3,8)
		mode.view.cam.look_at(at_station+Vector3(0,1.2,-15))
		if mode.view.city:
			mode.view.city.radius=200
			check(await CityScene.prepare_region(mode.view.city, mode.view.cam.position), "passenger exterior scenery preparation completes")
		mode.weather.rain=.85;mode.weather.fog=.15;mode.weather.wetness=.7
		mode.view.day_night.set_hour(18.5);mode.weather_view.apply(mode.weather,mode.view)
		for i in 12:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.cache/next/passenger-rain.png")
	mode.leave()
	mode.queue_free();await process_frame;await CityScene.drain_background_jobs(self)
	# The fast headless scenario advances many simulation ticks in one engine
	# frame. Stopped Ogg streams are released by the asynchronous mixer.
	await create_timer(.12).timeout
	StockHD.reset_cache()
	print("TOTAL_ECHECS|",fails);quit(1 if fails else 0)

func check_platforms(mode: PassengerMode) -> void:
	var by_way := {}
	for pf in mode.net.meta.platforms:
		var polygon := PackedVector2Array()
		for q in pf.pts: polygon.append(Vector2(q[0], q[1]))
		by_way[int(pf.osm_way)] = polygon
	var station_count := 0
	var all_inside := true
	var all_on_deck := true
	var faces_track := true
	var opposite_platforms := false
	var first_heading := Vector2.ZERO
	var edges := {}
	for station in mode.net.stations:
		if not edges.has(station.name): edges[station.name] = mode.net.edge_info[station.edge].pts
	check(mode.walker.position.is_equal_approx(mode.places[0].pos + Vector3.UP * PassengerController.EYE), "initial passenger stands at eye height on the mapped platform")
	for place in mode.places:
		if place.kind != "station": continue
		station_count += 1
		var point: Vector3 = place.pos
		var profile: Dictionary = mode.view.station_identity.by_name[StationIdentityView.key(place.name)]
		var inside := false
		for way in profile.platform_ways:
			inside = inside or Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), by_way[int(way)])
		all_inside = all_inside and inside
		all_on_deck = all_on_deck and is_equal_approx(mode._platforms.deck_height(point, 0.01), point.y)
		mode._land_on_foot(point)
		var heading := Vector2(-mode.view.cam.basis.z.x, -mode.view.cam.basis.z.z)
		var origin := Vector2(point.x, point.z)
		var track: PackedVector2Array = edges[place.name]
		faces_track = faces_track and track_distance(origin + heading * 0.25, track) < track_distance(origin, track)
		if first_heading.is_zero_approx(): first_heading = heading
		else: opposite_platforms = opposite_platforms or first_heading.dot(heading) < -0.8
	check(faces_track and opposite_platforms, "on opposite-facing platforms the arriving camera looks towards the corresponding track")
	check(station_count == 42 and all_inside, "all 42 Angers passenger destinations fall inside their own rendered platform")
	check(all_on_deck, "all station landings stand on the platform surface in the network data")
	for place in mode.places:
		if place.name != "Les Gares": continue
		mode.go_to(place.pos)
		check(mode.walker.position.is_equal_approx(place.pos + Vector3.UP * PassengerController.EYE), "station picker lands on the Les Gares bridge platform")
		check(is_nan(mode._platforms.deck_height(place.pos - Vector3.UP * 4.0, PassengerController.MAX_STEP_M)), "lower-level walkers are not snapped onto an overhead platform")

	mode.walker.look(Vector2(111,50))
	var manual_yaw := mode.walker.yaw
	var manual_pitch := mode.walker.pitch
	mode._process(0.001)
	check(is_equal_approx(mode.walker.yaw, manual_yaw) and is_equal_approx(mode.walker.pitch, manual_pitch), "looking around after arrival keeps the passenger camera under manual control")
	for place in mode.places:
		if place.kind != "monument": continue
		mode.go_to(place.pos)
		check(is_equal_approx(mode.walker.yaw, manual_yaw) and is_equal_approx(mode.walker.pitch, manual_pitch), "monument destinations preserve the passenger view")
		break

	var local := PassengerMode.PlatformSurfaces.new()
	local.build([{"osm_way": 1, "pts": [[-5,0],[5,0],[5,4],[-5,4]], "y": [2,3,3,2], "height_m": 0.3}])
	check(is_equal_approx(local.deck_height(Vector3(-2,2.6,2), 0.1), 2.6), "walking floor interpolates the platform across a negative cell coordinate")
	check(is_nan(local.deck_height(Vector3(-2,2.6,-1), 0.4)), "step beside the mapped polygon retains terrain height")

func track_distance(point: Vector2, track: PackedVector2Array) -> float:
	var distance := INF
	for i in range(1, track.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(point, track[i - 1], track[i])
		distance = minf(distance, point.distance_squared_to(nearest))
	return distance
