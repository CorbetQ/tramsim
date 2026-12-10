class_name PassengerMode
extends ExploreMode
## Uses the real AI sessions and rendered articulated modules. No dummy moving vehicle.
const PlatformSurfaces := preload("res://src/modes/passenger_platforms.gd")
var _platforms := PlatformSurfaces.new()
var _arrival_yaws := {}
var walker := PassengerController.new()
var info: Label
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
	if not super.start(city_name,path,hour_,distance,with_trams):return false
	view.cam.near=.08
	view.cam.cull_mask=view.cam.cull_mask & ~TramInterior.EXTERIOR_LAYER
	var p: Vector3 = places[0].pos if not places.is_empty() else view.pos3(str(net.graph.edges.keys()[0]),0) + Vector3.RIGHT * 3.0
	_land_on_foot(p)
	return true

func _collect_places() -> void:
	super._collect_places()
	if str(net.meta.get("source_id", "")) != "angers":
		for place in places: place.pos += Vector3.RIGHT * 3.0
		return
	_platforms.build(net.meta.get("platforms", []))
	var station_ways := {}
	var station_edges := {}
	for station in net.stations:
		if station_ways.has(station.name): continue
		station_edges[station.name] = str(station.edge)
		var way := int(station.get("stop_area", {}).get("osm_way", 0))
		if way != 0:
			station_ways[station.name] = [way]
		elif view.station_identity:
			# Authored site profiles link alternate GTFS and OSM stop names.
			var profile: Dictionary = view.station_identity.by_name.get(StationIdentityView.key(station.name), {})
			station_ways[station.name] = profile.get("platform_ways", [])
	for place in places:
		var landing := _platforms.landing(station_ways.get(place.name, []), place.pos)
		if place.kind != "station" or not landing.is_finite():
			place.pos += Vector3.RIGHT * 3.0
			continue
		var point := Vector2(landing.x, landing.z)
		var boarding := Vector2(place.pos.x, place.pos.z)
		var track: PackedVector2Array = net.edge_info[station_edges[place.name]].pts
		for i in range(1, track.size()):
			var q := Geometry2D.get_closest_point_to_segment(point, track[i - 1], track[i])
			if q.distance_squared_to(point) < boarding.distance_squared_to(point): boarding = q
		var facing := boarding - point
		if not facing.is_zero_approx(): _arrival_yaws[landing] = atan2(-facing.x, -facing.y)
		place.pos = landing

func _land_on_foot(foot: Vector3) -> void:
	walker.position = _eye_at(foot)
	if _arrival_yaws.has(foot):
		walker.yaw = _arrival_yaws[foot]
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
	var row := HFlowContainer.new();v.add_child(row)
	action=_btn("Monter","tram",interact);action.name="passenger_interact";row.add_child(action)
	seat_button=_btn("S’asseoir","free",toggle_seat);seat_button.name="passenger_seat";row.add_child(seat_button)
	row.add_child(_btn("Stations","search",toggle_list));row.add_child(_btn("Accueil","home",leave))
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
	action.tooltip_text=("La rame doit être à l’arrêt, avec une porte ouverte à proximité" if aboard else "Approchez une porte ouverte d’une rame à l’arrêt") if not usable else action.text+" (E)"
	seat_button.text="Se lever" if walker.seated else "S’asseoir"
	seat_button.accessibility_name=seat_button.text
	seat_button.disabled=train==null
	seat_button.tooltip_text="S’asseoir près d’un siège ou se lever (F)" if train!=null else "Montez dans une rame pour vous asseoir"
	info.text=("À bord · ligne "+train.line+" · "+("assis" if walker.seated else "debout")) if train!=null else "À pied · approchez une porte ouverte à l’arrêt"
	if train!=null and not train.driver.station.is_empty():info.text+=" · "+str(train.driver.station.get("name",""))
	if train != null and _caption_time > 0.0: info.text = _announcement_text

func _btn(text_: String, icon_name: String, callback: Callable, kind: String = "normal") -> Button:
	var button := super._btn(text_,icon_name,callback,kind)
	button.icon=null;button.custom_minimum_size=Vector2(110,48)
	button.focus_mode=Control.FOCUS_ALL
	button.accessibility_name=text_
	return button

func toggle_list() -> void:
	_release_controls()
	super.toggle_list()
	_layout_passenger_ui()

func _release_controls() -> void:
	touch_move=Vector2.ZERO;_mouse_look=false;_look_finger=-1
	if is_instance_valid(walk_pad):walk_pad.reset()

func go_to(target: Vector3) -> void:
	if walker.train_id!="":return
	_land_on_foot(target)
	if view.city:
		view.city.cancel_streaming()
		view.city.update(walker.position, 0)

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

func _near_door() -> Dictionary:
	var best := {};var nearest := 2.7
	if ai==null:return best
	for t in ai.trams:
		if t.phys.speed>=.1 or not t.doors_open or not view.ai_view.rigs.has(t.train_id):continue
		var rig: TramModel.Rig=view.ai_view.rigs[t.train_id]
		var plan := TramModel.plan(rig.family)
		var defs: Array=plan.get("modules",[])
		for i in mini(defs.size(),rig.modules.size()):
			var length := float(rig.module_lengths[i])
			var scale := length/float(defs[i].length_m)
			for door in defs[i].get("doors",[]):
				for side in [-1,1]:
					if bool(plan.get("unidirectional",false)) and side<0:continue
					var openness := rig.door_t_right if side>0 else rig.door_t_left
					var local := Vector3(side*t.phys.profile.width_m*.5,float(plan.get("floor_m",.32))+PassengerController.EYE,float(door.z_m)*scale-length*.5)
					var at := rig.modules[i].global_transform*local
					var d := Vector2(at.x-walker.position.x,at.z-walker.position.z).length()
					if d<nearest and PassengerController.can_board(t.phys.speed,openness,d,at.y-walker.position.y):
						nearest=d;best={"train":t,"rig":rig,"module":i,"local":local,"outside":rig.modules[i].global_transform*(local+Vector3(side*1.0,0,0))}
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
		if is_instance_valid(onboard_audio):onboard_audio.queue_free()
		# Own the 3D anchor inside the audio node so alighting releases all voices.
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
	else:
		_candidate=_near_door()
		if _candidate.is_empty() or _candidate.train.train_id!=walker.train_id:return
		walker.position=_candidate.outside;walker.position.y=_walking_floor(walker.position)+PassengerController.EYE
		var look := view.cam.global_basis.get_euler();walker.yaw=look.y;walker.pitch=clampf(look.x,-1.2,1.2)
		TramInterior.show(_candidate.rig,false)
		if is_instance_valid(onboard_audio):onboard_audio.queue_free()
		onboard_audio=null
		walker.train_id="";walker.seated=false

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
		if is_instance_valid(onboard_audio):onboard_audio.queue_free()
		onboard_audio=null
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
		var floor_y := float(TramModel.plan(rig.family).get("floor_m",.32))
		var local := Vector3(walker.lateral,floor_y+(1.12 if walker.seated else PassengerController.EYE),walker.ride_distance-rig.module_starts[module_index]-rig.module_lengths[module_index]*.5)
		walker.position=rig.modules[module_index].global_transform*local
		view.cam.global_transform=rig.modules[module_index].global_transform*Transform3D(Basis.from_euler(Vector3(walker.pitch,walker.yaw,0)),local)
	if t==null:view.cam.position=walker.position;view.cam.rotation=Vector3(walker.pitch,walker.yaw,0)
	view.update_sectors(walker.position)
	if view.city:view.city.update(walker.position,1)
	view.day_night.set_hour(hour);view.day_night.set_ground(view.ground_at(walker.position))
	weather_view.apply(weather,view,t!=null)
	_candidate=_near_door();_refresh_actions(t)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var key: int = ev.physical_keycode if ev.physical_keycode!=0 else ev.keycode
		if get_viewport().gui_get_focus_owner() is LineEdit and key!=KEY_ESCAPE:return
		if key==KEY_ESCAPE:
			if is_instance_valid(_list_layer):toggle_list()
			else:leave()
		elif key==KEY_E:interact()
		elif key==KEY_F:toggle_seat()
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
