extends SceneTree
const Map := preload("res://src/rendering/angers_map_resources.gd")

func _init() -> void:
	_run.call_deferred()

func _gare_has_flush_shoulder(city: CityScene) -> bool:
	var edge := Map.instance(Map.track_path("angers_libre","osm:119081042:0"))
	var mesh := edge.get_node("Plateforme") as MeshInstance3D
	var arrays := mesh.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var joined := false
	for i in positions.size():
		if tags[i].x != TrackView.BED_FINISH_U or tags[i].y < 2.: continue
		var point := mesh.transform*positions[i]
		if Vector2(point.x,point.z).distance_to(Vector2(-102.96,-2255.28)) > 1.: continue
		if absf(point.y-city.height_at(point)) <= .012: joined = true; break
	edge.free()
	return joined

func _run() -> void:
	OS.set_environment("TRAMSIM_EDITION", "angers")
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Map.ROOT + "/index.json"))
	var failures: Array[String] = []
	var geometry := 0
	for entry: Dictionary in index.files:
		var path := "res://" + str(entry.path)
		var resource := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
		if resource == null:
			failures.append(path)
		elif path.ends_with(".scn"):
			var packed := resource as PackedScene
			if packed == null or not packed.can_instantiate(): failures.append(path)
			else: geometry += 1
	var city := CityScene.new()
	root.add_child(city)
	if not city.open("angers", index.origin_lat_lon) or not city.baked_map:
		failures.append("runtime city loading")
	for key: Vector2i in city.table:
		if not ResourceLoader.exists(Map.tile_path(key)): failures.append(str(key))
	# Fixed geographic references protect the sparse atlas and permit distinct
	# mission coordinate origins without changing the location of crossings.
	var surfaces := CityScene.AngersStreetSurfaces
	var rail_finish := Materials.angers_rail()
	var axes := rail_finish.get_shader_parameter("road_axes") as Texture2D
	if axes == null:
		failures.append("Angers road displacement field missing from installed assets")
	else:
		var pixels := axes.get_image()
		var frame: Vector4 = rail_finish.get_shader_parameter("road_axis_grid")
		# Pixel centres on a surveyed 4 m service road east of Les Gares.
		# The rail-only bridge must be outside any wheel-wear footprint.
		for landmark in [[Vector2(-54,-2270), .20,.35], [Vector2(-54,-2274),1.6,1.9],
				[Vector2(-98,-2298),4.2,4.3]]:
			var pos: Vector2 = landmark[0]
			var texel := Vector2i(((pos-Vector2(frame.x,frame.y))/frame.z).floor())
			var sample := pixels.get_pixelv(texel)
			var ratio := ((Vector2(sample.r,sample.a)*2.-Vector2.ONE)*frame.w).length()
			if ratio < landmark[1] or ratio > landmark[2]: failures.append("IGN road displacement " + str(pos))
	var groups := rail_finish.get_shader_parameter("paint_groups") as Texture2D
	if groups == null:
		failures.append("Angers crossing geometry lookup missing")
	else:
		var pixels := groups.get_image()
		# One original 4.7 x 3 m crossing and a neighbouring 5.2 x 3 m
		# crossing form this street mouth south of the railway bridge.
		var cells := (rail_finish.get_shader_parameter("street_index") as Texture2D).get_image()
		var first: Vector2 = rail_finish.get_shader_parameter("street_first_cell")
		var slot := cells.get_pixelv(Vector2i(-5,-95)-Vector2i(first))
		var group := Vector2i(slot.r8*24,slot.g8)
		var primary := pixels.get_pixelv(group+Vector2i.RIGHT)
		var secondary := pixels.get_pixelv(group+Vector2i(3,0))
		if primary.b8 != 47 or primary.a8 != 30 or secondary.b8 != 52 or secondary.a8 != 30:
			failures.append("Les Gares vector road markings")
	if not surfaces.paved_at(Vector2(-532.0, -5374.4)):
		failures.append("Hauts de Saint-Aubin crossing registration")
	if not surfaces.paved_at(Vector2(-1107.03, -5687.16)) or surfaces.paved_at(Vector2(-1113.5, -5700.5)):
		failures.append("Raymond-Perron asphalt apron and concrete stabling strips")
	if surfaces.paved_at(Vector2(-3738.0, -3794.0)):
		failures.append("non-crossing roadway beside Belle-Beille Campus")
	for point in [Vector2(-3553.0, -3744.0), Vector2(-3554.7, -3740.9), Vector2(-3555.4, -3737.0)]:
		if not surfaces.paved_at(point):
			failures.append("Notre-Dame-du-Lac pedestrian crossing " + str(point))
	if surfaces.paved_at(Vector2(-3559.0, -3741.0)):
		failures.append("Notre-Dame-du-Lac grass outside of pedestrian crossing")
	if city.track_nature_at(Vector3(2044.0, 0.0, -4948.0)) != TrackView.BED_GRASS:
		failures.append("Monplaisir turf continuity")
	if surfaces.paved_at(Vector2(-9000.0, -9000.0)):
		failures.append("street atlas outside its coverage")
	if not _gare_has_flush_shoulder(city): failures.append("Les Gares flush crossing shoulder")
	if city.table.size() != int(index.city_tiles): failures.append("urban tile count")
	city.free()
	for item in failures: printerr("Missing map resource: ", item)
	print("BAKED_MAP|", geometry, " scenes|", index.city_tiles, " tiles|errors=", failures.size())
	quit(0 if failures.is_empty() else 1)
