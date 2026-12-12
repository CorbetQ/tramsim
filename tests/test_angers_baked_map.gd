extends SceneTree
const Map := preload("res://src/rendering/angers_map_resources.gd")

func _init() -> void:
	_run.call_deferred()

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
	if city.table.size() != int(index.city_tiles): failures.append("urban tile count")
	city.free()
	for item in failures: printerr("Missing map resource: ", item)
	print("BAKED_MAP|", geometry, " scenes|", index.city_tiles, " tiles|errors=", failures.size())
	quit(0 if failures.is_empty() else 1)
