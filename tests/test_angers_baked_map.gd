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
	var blocks := {}
	for key: Vector2i in city.table:
		var block := CityScene._ortho_block(key)
		var local_tile := key - block * 4
		if not Rect2i(0, 0, 4, 4).has_point(local_tile): failures.append("ortho lookup " + str(key))
		if not blocks.has(block):
			var image := CityScene._load_block(key)
			if image == null or image.get_size() != Vector2(3208, 3208):
				failures.append("ortho image " + str(block))
			blocks[block] = true
		if not ResourceLoader.exists(Map.tile_path(key)): failures.append(str(key))
	if city.table.size() != int(index.city_tiles): failures.append("urban tile count")
	city.free()
	for item in failures: printerr("Missing map resource: ", item)
	print("BAKED_MAP|", geometry, " scenes|", index.city_tiles, " tiles|errors=", failures.size())
	quit(0 if failures.is_empty() else 1)
