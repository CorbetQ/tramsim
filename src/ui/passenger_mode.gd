class_name PassengerMode
extends ExploreMode
## Uses the real AI sessions and rendered articulated modules. No dummy moving vehicle.
const PlatformSurfaces := preload("res://src/modes/passenger_platforms.gd")
var _platforms := PlatformSurfaces.new()
var _arrival_yaws := {}
var _stop_positions: Dictionary = {} # index dans net.stations -> position sur le quai
var _stops_by_name: Dictionary = {}
var _selected_stop := -1
var _arrival: Dictionary = {}
var _arrival_refresh := 0.0
const PLATFORM_GUIDANCE_RANGE_M := 85.0
var walker := PassengerController.new()
var info: Label
var service_info: Label
var find_tram: Button
var stations_button: Button
var action: Button
var seat_button: Button
var touch_move := Vector2.ZERO
var walk_pad: PassengerWalkPad
var _passenger_panel: PanelContainer
var _touch_hint: Label
## Tests and embedded views may supply logical safe insets without a physical cutout.
var safe_insets_override := Vector4(-1, -1, -1, -1)
var force_touch_controls := false
var _look_finger := -1
var _mouse_look := false
var _candidate: Dictionary = {}
var onboard_audio: TramAudio
var voice_enabled := true
var subtitles_enabled := true
var _announcement_text := ""
var _caption_time := 0.0
var time_rate_hours_per_second := 0.0

func start(city_name: String, path: String, hour_: float, distance: float = 400.0, with_trams: bool = true) -> bool:
	passenger_dispatch = GameEdition.restricted() and city_name == "Angers"
	if not super.start(city_name,path,hour_,distance,with_trams):return false
	view.ai_view.match_train_profile = passenger_dispatch
	view.cam.near=.08
	view.cam.cull_mask=view.cam.cull_mask & ~TramInterior.EXTERIOR_LAYER
	var p: Vector3 = places[0].pos if not places.is_empty() else view.pos3(str(net.graph.edges.keys()[0]),0) + Vector3.RIGHT * 3.0
	_enter_platform(p, _stop_at_landing(p))
	return true

func _collect_places() -> void:
	super._collect_places()
	if str(net.meta.get("source_id", "")) != "angers":
		for place in places: place.pos += Vector3.RIGHT * 3.0
		return
	_platforms.build(net.meta.get("platforms", []))
	_stop_positions.clear(); _stops_by_name.clear(); _arrival_yaws.clear()
	for i in net.stations.size():
		var station: Dictionary = net.stations[i]
		if not net.graph.edges.has(station.edge): continue
		var ways: Array = []
		var way := int(station.get("stop_area", {}).get("osm_way", 0))
		if way != 0:
			ways = [way]
		elif view.station_identity:
			# Authored site profiles link alternate GTFS and OSM stop names.
			var profile: Dictionary = view.station_identity.by_name.get(StationIdentityView.key(station.name), {})
			ways = profile.get("platform_ways", [])
		var marker := view.pos3(station.edge, float(station.offset))
		var landing := _platforms.landing(ways, marker)
		if not landing.is_finite(): continue
		var point := Vector2(landing.x, landing.z)
		var boarding := Vector2(marker.x, marker.z)
		var track: PackedVector2Array = net.edge_info[station.edge].pts
		for j in range(1, track.size()):
			var q := Geometry2D.get_closest_point_to_segment(point, track[j - 1], track[j])
			if q.distance_squared_to(point) < boarding.distance_squared_to(point): boarding = q
		var facing := boarding - point
		if not facing.is_zero_approx(): _arrival_yaws[i] = atan2(-facing.x, -facing.y)
		_stop_positions[i] = landing
		if not _stops_by_name.has(station.name): _stops_by_name[station.name] = []
		_stops_by_name[station.name].append(i)
	for place in places:
		var stops: Array = _stops_by_name.get(place.name, []) if place.kind == "station" else []
		if stops.is_empty(): place.pos += Vector3.RIGHT * 3.0
		else: place.pos = _stop_positions[stops[0]]

func _stop_at_landing(foot: Vector3) -> int:
	for index in _stop_positions:
		if foot == _stop_positions[index]: return int(index)
	return -1

func _land_on_foot(foot: Vector3) -> void:
	_land_at_stop(foot, _stop_at_landing(foot))

func _land_at_stop(foot: Vector3, index: int) -> void:
	walker.position = _eye_at(foot)
	if _arrival_yaws.has(index):
		walker.yaw = _arrival_yaws[index]
		walker.pitch = 0.0
	view.cam.position = walker.position
	view.cam.rotation = Vector3(walker.pitch, walker.yaw, 0.0)

func _walking_floor(eye: Vector3) -> float:
	var floor_y := _platforms.deck_height(eye - Vector3.UP * PassengerController.EYE, PassengerController.MAX_STEP_M)
	return view.ground_at(eye) if is_nan(floor_y) else floor_y

func _eye_at(foot: Vector3) -> Vector3:
	var eye := foot + Vector3.UP * PassengerController.EYE
	eye.y = _walking_floor(eye) + PassengerController.EYE
	return eye

func _build_ui() -> void:
	name = "passenger"
	var top := _panel();top.name="passenger_bar";add_child(top)
	_passenger_panel=top
	var v := VBoxContainer.new();top.add_child(v)
	v.add_child(UiTheme.label_("PASSAGER · "+city,UiTheme.SIZE_BODY,UiTheme.TEXT,true))
	info=UiTheme.label_("Marchez jusqu’à une porte ouverte",UiTheme.SIZE_SMALL,UiTheme.TEXT);v.add_child(info)
	if passenger_dispatch:
		var arrivals := HBoxContainer.new()
		arrivals.add_theme_constant_override("separation", 8); v.add_child(arrivals)
		service_info = UiTheme.label_("", UiTheme.SIZE_SMALL, UiTheme.INFO, true)
		service_info.name = "passenger_next_tram"
		service_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		service_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		service_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrivals.add_child(service_info)
		find_tram = _btn("Repérer", "camera", _face_arrival)
		find_tram.name = "passenger_find_tram"
		find_tram.accessibility_name = "Regarder vers la prochaine rame"
		find_tram.tooltip_text = "Orientez la caméra vers la rame (R)"
		find_tram.disabled = true
		arrivals.add_child(find_tram)
	var row := HFlowContainer.new();v.add_child(row)
	action=_btn("Monter","tram",interact);action.name="passenger_interact";row.add_child(action)
	seat_button=_btn("S’asseoir","free",toggle_seat);seat_button.name="passenger_seat";row.add_child(seat_button)
	stations_button = _btn("Stations","search",toggle_list); stations_button.name = "passenger_stations"
	row.add_child(stations_button); row.add_child(_btn("Accueil","home",leave))
	walk_pad=PassengerWalkPad.new();walk_pad.name="passenger_walk_pad"
	walk_pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	walk_pad.movement_changed.connect(func(value: Vector2): touch_move=value)
	add_child(walk_pad)
	_touch_hint=UiTheme.label_("Glissez à droite pour regarder",UiTheme.SIZE_SMALL,UiTheme.TEXT)
	_touch_hint.name="passenger_look_hint";_touch_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_touch_hint.clip_text=true;_touch_hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_touch_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_touch_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT);add_child(_touch_hint)
	if not resized.is_connected(_layout_passenger_ui):resized.connect(_layout_passenger_ui)
	_layout_passenger_ui()
	_refresh_actions(null)

func _safe_insets() -> Vector4:
	return safe_insets_override if safe_insets_override.x >= 0 else UiLayout.safe_insets(self)

func _layout_passenger_ui() -> void:
	if not is_instance_valid(_passenger_panel):return
	var safe := _safe_insets()
	var viewport := get_viewport_rect().size
	var available := maxf(240.0,viewport.x-safe.x-safe.z-28)
	_passenger_panel.position=Vector2(14+safe.x,14+safe.y)
	_passenger_panel.custom_minimum_size.x=minf(560,available)
	_passenger_panel.size.x=minf(560,available)
	info.custom_minimum_size.x=0;info.clip_text=true
	info.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var touch := force_touch_controls or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or UiLayout.compact(self)
	walk_pad.visible=touch
	var pad_size := 128.0 if viewport.y<500 else 160.0
	walk_pad.offset_left=16+safe.x;walk_pad.offset_right=16+safe.x+pad_size
	walk_pad.offset_top=-16-safe.w-pad_size;walk_pad.offset_bottom=-16-safe.w
	_touch_hint.visible=touch
	_touch_hint.offset_left=-minf(310,viewport.x*.48)-safe.z-16
	_touch_hint.offset_right=-16-safe.z
	_touch_hint.offset_top=-48-safe.w;_touch_hint.offset_bottom=-16-safe.w
	if is_instance_valid(_list_layer):_list_layer.offset_top=_passenger_panel.position.y+_passenger_panel.size.y+8

func _refresh_actions(train: AiTram) -> void:
	if not is_instance_valid(action):return
	var aboard := not walker.train_id.is_empty()
	var usable := not _candidate.is_empty()
	if aboard and usable:usable=str(_candidate.train.train_id)==walker.train_id
	action.text="Descendre" if aboard else "Monter"
	action.accessibility_name=action.text
	action.disabled=not usable
	action.tooltip_text=("Levez-vous et approchez une porte ouverte pour descendre" if aboard else "Approchez une porte ouverte d’une rame à l’arrêt") if not usable else action.text+" (E)"
	seat_button.text="Se lever" if walker.seated else "S’asseoir"
	seat_button.accessibility_name=seat_button.text
	seat_button.disabled=train==null
	seat_button.tooltip_text="S’asseoir près d’un siège ou se lever (F)" if train!=null else "Montez dans une rame pour vous asseoir"
	stations_button.disabled = aboard
	stations_button.tooltip_text = "Descendez de la rame pour changer de station" if aboard else "Choisir une station (L)"
	if train != null:
		info.text = "À bord · ligne %s · %s" % [train.line, "assis" if walker.seated else "debout"]
	else:
		info.text = "Porte ouverte · Montez avec E" if usable else "À pied · ZQSD / WASD · clic droit pour regarder"
	if train!=null and not train.driver.station.is_empty():info.text+=" · "+str(train.driver.station.get("name",""))
	if train != null and _caption_time > 0.0: info.text = _announcement_text

func _btn(text_: String, icon_name: String, callback: Callable, kind: String = "normal") -> Button:
	var button := super._btn(text_,icon_name,callback,kind)
	button.icon=null;button.custom_minimum_size=Vector2(110,48)
	button.focus_mode=Control.FOCUS_ALL
	button.accessibility_name=text_
	return button

func toggle_list() -> void:
	if not walker.train_id.is_empty() and not is_instance_valid(_list_layer): return
	_release_controls()
	super.toggle_list()
	_layout_passenger_ui()

func _release_controls() -> void:
	touch_move=Vector2.ZERO;_mouse_look=false;_look_finger=-1
	if is_instance_valid(walk_pad):walk_pad.reset()

func _place_options() -> Array:
	if not passenger_dispatch or ai == null: return super._place_options()
	var directions := {}
	for line in ai.lines:
		for leg in ai.lines[line].legs:
			var stops: Array = leg.stops
			var destination: String = net.stations[int(stops[-1][0])].name
			for stop in stops.slice(0, -1):
				var index := int(stop[0])
				if not directions.has(index): directions[index] = PackedStringArray()
				var label := "%s vers %s" % [line, destination]
				if not label in directions[index]: directions[index].append(label)
	var options: Array = []
	for place in places:
		var stops: Array = _stops_by_name.get(place.name, []) if place.kind == "station" else []
		if stops.is_empty():
			options.append(place)
			continue
		for i in stops.size():
			var index: int = stops[i]
			var services: PackedStringArray = directions.get(index, PackedStringArray())
			var direction := " / ".join(services) if not services.is_empty() else "Sens %d" % (i + 1)
			options.append({"name": place.name, "kind": place.kind, "pos": _stop_positions[index],
				"stop": index, "label": "%s · %s" % [place.name, direction]})
	return options

func _go_to_place(place: Dictionary) -> void:
	_go_to_platform(place.pos, int(place.get("stop", _stop_at_landing(place.pos))))

func go_to(target: Vector3) -> void:
	_go_to_platform(target, _stop_at_landing(target))

func _go_to_platform(target: Vector3, index: int) -> void:
	if walker.train_id!="":return
	_enter_platform(target, index)
	if view.city:
		view.city.cancel_streaming()
		view.city.update(walker.position, 0)

func _enter_platform(foot: Vector3, index: int = -1) -> void:
	_selected_stop = index
	_land_at_stop(foot, _selected_stop)
	if passenger_dispatch and ai != null: ai.focus_passenger_stop(_selected_stop)
	_refresh_arrival()

func _refresh_arrival() -> void:
	if not is_instance_valid(service_info): return
	_arrival = {}
	var on_foot := walker.train_id.is_empty()
	service_info.get_parent().visible = on_foot
	if not on_foot: return
	find_tram.disabled = true
	if _selected_stop < 0 or walker.position.distance_to(_stop_positions[_selected_stop]) > PLATFORM_GUIDANCE_RANGE_M:
		service_info.text = "Choisissez un quai dans Stations"
		return
	var station: Dictionary = net.stations[_selected_stop]
	if ai == null:
		service_info.text = "%s · Aucune rame en service" % station.name
		return
	_arrival = ai.upcoming_stop(_selected_stop)
	if _arrival.is_empty():
		service_info.text = "%s · En attente d'une rame" % station.name
		return
	var status := "À quai"
	if bool(_arrival.get("boarding", false)): status = "À quai · portes ouvertes"
	elif not bool(_arrival.get("at_platform", false)):
		var seconds := maxi(5, ceili(float(_arrival.eta_s) / 5.0) * 5)
		status = "env. %d s" % seconds if seconds < 90 else "env. %d min" % roundi(float(seconds) / 60.0)
	service_info.text = "%s · %s vers %s · %s" % [station.name, _arrival.line, _arrival.destination, status]
	find_tram.disabled = false

func _face_arrival() -> void:
	if not walker.train_id.is_empty(): return
	_refresh_arrival()
	if _arrival.is_empty() or ai == null: return
	for train in ai.trams:
		if train.train_id != _arrival.train_id: continue
		var target := view.body_point(train, train.phys.profile.length_m * .5)
		var delta := target - walker.position
		if Vector2(delta.x, delta.z).length_squared() < .01: return
		walker.yaw = atan2(-delta.x, -delta.z)
		walker.pitch = 0.0
		view.cam.rotation = Vector3(0, walker.yaw, 0)
		return

func _walking_clear(a: Vector3,b: Vector3) -> bool:
	if ai!=null:
		for train in ai.trams:
			if not view.ai_view.rigs.has(train.train_id):continue
			var rig: TramModel.Rig=view.ai_view.rigs[train.train_id]
			for i in rig.modules.size():
				var local := rig.modules[i].global_transform.affine_inverse()*b
				if absf(local.x)<train.phys.profile.width_m*.5+.25 and absf(local.z)<rig.module_lengths[i]*.5+.25 and local.y>0 and local.y<3.5:return false
	if view.city==null:return true
	var city_scene := view.city
	var scale_x := float(city_scene.get("_x_scale"))
	var local_a := Vector3((a.x-city_scene.position.x)/scale_x,a.y,a.z-city_scene.position.z)
	var local_b := Vector3((b.x-city_scene.position.x)/scale_x,b.y,b.z-city_scene.position.z)
	for offset in [Vector3.ZERO,Vector3(.25,0,0),Vector3(0,0,.25),Vector3(-.25,0,0),Vector3(0,0,-.25)]:
		if city_scene.camera_clear(local_a+offset,local_b+offset)<.9999:return false
	return true

func _train() -> AiTram:
	if ai!=null:
		for t in ai.trams:
			if t.train_id==walker.train_id:return t
	return null

func _release_onboard_audio() -> void:
	if is_instance_valid(onboard_audio):
		onboard_audio.stop_all()
		onboard_audio.queue_free()
	onboard_audio = null

func leave() -> void:
	_release_onboard_audio()
	super.leave()

func _near_door() -> Dictionary:
	var best := {}
	var nearest := 2.7
	if ai == null or walker.seated: return best
	var aboard := not walker.train_id.is_empty()
	for t in ai.trams:
		if aboard and t.train_id != walker.train_id: continue
		if t.phys.speed >= .1 or not t.doors_open or not view.ai_view.rigs.has(t.train_id): continue
		var rig: TramModel.Rig = view.ai_view.rigs[t.train_id]
		for i in rig.door_centres.size():
			if rig.door_centres[i].is_empty(): continue
			var transform := rig.modules[i].global_transform
			var local_eye := transform.affine_inverse() * walker.position
			for side in rig.boarding_sides:
				if not aboard and local_eye.x * side < rig.body_half_width - .15: continue
				var openness := rig.door_side_t(side)
				if openness <= .9: continue
				for z in rig.door_centres[i]:
					var local := Vector3(side * rig.body_half_width, rig.floor_height + PassengerController.EYE, z)
					var at := transform * local
					var d := Vector2(at.x - walker.position.x, at.z - walker.position.z).length()
					if d < nearest and PassengerController.can_board(t.phys.speed, openness, d, at.y - walker.position.y):
						nearest = d
						best = {"train": t, "rig": rig, "module": i, "local": local,
							"outside": transform * (local + Vector3(side * .70, 0, 0))}
	return best

func interact() -> void:
	if walker.train_id=="":
		_candidate=_near_door()
		if _candidate.is_empty():return
		var t: AiTram=_candidate.train
		var rig := view.ai_view.ensure_passenger_rig(view,t)
		var look := (rig.modules[int(_candidate.module)].global_basis.inverse()*view.cam.global_basis).get_euler()
		walker.yaw=look.y;walker.pitch=clampf(look.x,-1.2,1.2)
		TramInterior.attach(rig,t.phys.profile)
		TramInterior.show(rig,true)
		_release_onboard_audio()
		# Start a passenger listener only while the matching train is occupied.
		onboard_audio=TramAudio.new(view,null,rig.family,t.phys.profile.variant_id)
		onboard_audio.source_modules.assign(rig.modules)
		onboard_audio.set_listener_mode("passenger")
		onboard_audio.voice_enabled = voice_enabled
		onboard_audio.subtitles_enabled = subtitles_enabled
		_caption_time = 0.0
		onboard_audio.announcement.connect(func(text: String):
			_announcement_text = text
			_caption_time = 4.0
		)
		add_child(onboard_audio)
		walker.train_id=t.train_id;walker.ride_distance=rig.module_starts[int(_candidate.module)]+float(_candidate.local.z)+rig.module_lengths[int(_candidate.module)]*.5
		walker.lateral=0;walker.seated=false
		# Keep the actual occupied session from arbitrary anti-deadlock retirement.
		t.wait_s=0
		if passenger_dispatch: ai.focus_passenger_stop(-1)
	else:
		_candidate=_near_door()
		if _candidate.is_empty() or _candidate.train.train_id!=walker.train_id:return
		walker.position=_candidate.outside;walker.position.y=_walking_floor(walker.position)+PassengerController.EYE
		var look := view.cam.global_basis.get_euler();walker.yaw=look.y;walker.pitch=clampf(look.x,-1.2,1.2)
		TramInterior.show(_candidate.rig,false)
		_release_onboard_audio()
		walker.train_id="";walker.seated=false
		if passenger_dispatch:
			var alighted: AiTram = _candidate.train
			_selected_stop = net.stations.find(alighted.driver.station)
			if not _stop_positions.has(_selected_stop): _selected_stop = -1
			ai.focus_passenger_stop(_selected_stop)
	_refresh_arrival()

func toggle_seat() -> void:
	var t := _train()
	if t==null or not view.ai_view.rigs.has(t.train_id):return
	if walker.seated:walker.seated=false;walker.lateral=0;return
	var rig: TramModel.Rig=view.ai_view.rigs[t.train_id]
	var best_distance := 1.6;var best := {};var seat_at := Vector3.ZERO
	for i in rig.modules.size():
		var root := rig.modules[i].get_node_or_null("PassengerInterior")
		if root==null:continue
		for local in root.get_meta("seats",[]):
			var at: Vector3=rig.modules[i].global_transform*local
			var distance := at.distance_to(walker.position)
			if distance<best_distance:best_distance=distance;best={"module":i};seat_at=local
	if best.is_empty():return
	walker.seated=true;walker.lateral=seat_at.x
	walker.ride_distance=rig.module_starts[int(best.module)]+rig.module_lengths[int(best.module)]*.5+seat_at.z

func _process(dt: float) -> void:
	if view==null:return
	dt=minf(dt,.1)
	hour=fposmod(hour+dt*time_rate_hours_per_second,24.0)
	weather.step(dt)
	var browsing := is_instance_valid(_list_layer)
	var movement := Vector2.ZERO if browsing else touch_move
	if not browsing and not get_viewport().gui_get_focus_owner() is LineEdit:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_Z):movement.y-=1
		if Input.is_physical_key_pressed(KEY_S):movement.y+=1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_Q):movement.x-=1
		if Input.is_physical_key_pressed(KEY_D):movement.x+=1
	var t := _train()
	if walker.train_id!="" and t==null:
		walker.train_id="";walker.seated=false;walker.position.y=_walking_floor(walker.position)+PassengerController.EYE
		_release_onboard_audio()
	if ai!=null:
		for tram_ai in ai.trams:weather.apply_to(tram_ai)
		if t!=null:t.wait_s=0
		ai.focus=Vector2(walker.position.x,walker.position.z);ai.step(dt,_dummy)
		view.ai_view.forced_detail=walker.train_id
		view.ai_view.sync(view,ai,walker.position,dt)
	t=_train()
	_caption_time = maxf(0.0, _caption_time - dt)
	if t != null and is_instance_valid(onboard_audio):
		onboard_audio.update(t, t.driver.cran*.25, false, false, false, dt, 0.0 if weather.preset == "snow" else weather.rain, ai)
	if t==null:walker.walk(movement,dt,_walking_floor,_walking_clear)
	elif view.ai_view.rigs.has(t.train_id):
		var rig: TramModel.Rig=view.ai_view.rigs[t.train_id]
		if not walker.seated:
			var relative_move := Vector3(movement.x,0,movement.y).limit_length().rotated(Vector3.UP,walker.yaw)
			walker.ride_distance=clampf(walker.ride_distance+relative_move.z*1.1*dt,2.0,rig.length-2.0)
			walker.lateral=clampf(walker.lateral+relative_move.x*dt,-.26,.26)
		var module_index := 0
		for i in rig.modules.size():
			if walker.ride_distance>=rig.module_starts[i]:module_index=i
		var local := Vector3(walker.lateral,rig.floor_height+(1.12 if walker.seated else PassengerController.EYE),walker.ride_distance-rig.module_starts[module_index]-rig.module_lengths[module_index]*.5)
		walker.position=rig.modules[module_index].global_transform*local
		view.cam.global_transform=rig.modules[module_index].global_transform*Transform3D(Basis.from_euler(Vector3(walker.pitch,walker.yaw,0)),local)
	if t==null:view.cam.position=walker.position;view.cam.rotation=Vector3(walker.pitch,walker.yaw,0)
	view.update_sectors(walker.position)
	if view.city:view.city.update(walker.position,1)
	view.day_night.set_hour(hour);view.day_night.set_ground(view.ground_at(walker.position))
	weather_view.apply(weather,view,t!=null)
	_candidate=_near_door();_refresh_actions(t)
	_arrival_refresh -= dt
	if _arrival_refresh <= 0.0:
		_arrival_refresh = .25
		_refresh_arrival()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var key: int = ev.physical_keycode if ev.physical_keycode!=0 else ev.keycode
		if get_viewport().gui_get_focus_owner() is LineEdit and key!=KEY_ESCAPE:return
		if key==KEY_ESCAPE:
			if is_instance_valid(_list_layer):toggle_list()
			else:leave()
		elif key==KEY_E:interact()
		elif key==KEY_F:toggle_seat()
		elif key==KEY_L:toggle_list()
		elif key==KEY_R:_face_arrival()
	elif ev is InputEventMouseButton and ev.device!=-1 and ev.button_index==MOUSE_BUTTON_RIGHT:_mouse_look=ev.pressed
	elif ev is InputEventMouseMotion and ev.device!=-1 and _mouse_look:walker.look(ev.relative)
	elif ev is InputEventScreenTouch:
		if ev.pressed and _look_finger<0:_look_finger=ev.index
		elif not ev.pressed and ev.index==_look_finger:_look_finger=-1
	elif ev is InputEventScreenDrag and ev.index==_look_finger:walker.look(ev.relative)

func _input(ev: InputEvent) -> void:
	# Always release the looking finger, including releases consumed by a UI button.
	if ev is InputEventScreenTouch and not ev.pressed and ev.index==_look_finger:_look_finger=-1
	elif ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_RIGHT and not ev.pressed:_mouse_look=false

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_release_controls()
