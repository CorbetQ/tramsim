extends SceneTree
## Run from an empty directory against the exported PCK, never the source tree:
## godot --headless --main-pack out.pck -s /absolute/tools/edition/verify_export.gd

func _init() -> void:
	var errors: Array[String] = []
	var manifest = _json("res://data/editions/embedded.json", errors)
	if manifest.get("edition") != "angers" or not manifest.get("offline", false):
		errors.append("Missing offline Angers manifest")
	var index = _json("res://data/index.json", errors)
	var lines: Array = []
	for entry in index.get("networks", []):
		if entry.get("city") != "Angers": errors.append("Foreign city in exported catalogue")
		lines.append(str(entry.get("line", "")).to_upper())
		if not FileAccess.file_exists(str(entry.get("path", ""))): errors.append("Missing exported line")
	for line in ["A", "B", "C"]:
		if not line in lines: errors.append("Missing Angers line " + line)
	var stock = _json("res://data/rolling_stock/variants/index.json", errors)
	var variants: Array = []
	for entry in stock.get("entries", []):
		variants.append(str(entry.get("id", "")))
		if bool(entry.get("fictional", true)) != (entry.get("id") == "angers__concept_citadis_405"):
			errors.append("Incorrect real/concept classification: " + str(entry.get("id")))
	variants.sort()
	if variants != ["angers__citadis_302", "angers__citadis_x05", "angers__concept_citadis_405"]:
		errors.append("Expected the Angers 302, 305 and the study 405")
	var parts = _json("res://data/rolling_stock/parts_manifest.json", errors)
	if parts.get("kits", {}).size() != 2 or not parts.get("variants", {}).has_all(["angers__citadis_302", "angers__citadis_x05"]):
		errors.append("Unexpected modular kit manifest")
	for path in ["res://docs/refonte-visuelle/budgets.json", "res://assets/models/rolling_stock/farcy_2027/manifest.json", "res://data/angers_map_3d/index.json", "res://data/free/angers.json", "res://data/scenes/angers.bin", "res://data/scenes/angers_ground.bin", "res://data/missions/angers.json", "res://data/missions/angers_2027.json", "res://data/station_models/angers.json"]:
		if not FileAccess.file_exists(path): errors.append("Missing local runtime data: " + path)
	for path in ["res://data/free/nantes.json", "res://data/scenes/nantes.bin", "res://tram_parts/compositions/nantes_x05.json", "res://data/packs/plan.json", "res://data/sources/nantes_tram_train.json", "res://data/rolling_stock/plans/flexity_marseille.json"]:
		if FileAccess.file_exists(path): errors.append("Foreign/downloadable data found: " + path)
	# JSON and raw geometry must retain their exact source bytes in the pack.
	var verified := 0
	for row in manifest.get("files", []):
		var path := "res://" + str(row.get("path", ""))
		if path.ends_with(".bin") or path.ends_with(".json"):
			if FileAccess.get_sha256(path) != str(row.get("sha256", "")):
				errors.append("Exported data hash mismatch: " + path)
			verified += 1
	# Binary Godot scenes can be reserialized by the exporter. Check their runtime
	# paths and open examples of each map layer from the distributed pack.
	var layers := {"city": 0, "rail": 0, "shared": 0}
	for row in manifest.get("files", []):
		var path := str(row.get("path", ""))
		if not path.begins_with("data/angers_map_3d/"): continue
		var layer := path.get_slice("/", 2)
		if not layers.has(layer) or path.get_extension() not in ["scn", "res"]: continue
		var resource := "res://" + path
		if not ResourceLoader.exists(resource):
			errors.append("Missing baked map resource " + path)
		elif int(layers[layer]) == 0 and ResourceLoader.load(resource) == null:
			errors.append("Could not load baked map resource " + path)
		layers[layer] += 1
	var map := _json("res://data/angers_map_3d/index.json", errors)
	var rail_count := 0
	for count in map.get("rail_sectors", {}).values(): rail_count += int(count)
	if int(layers.city) != int(map.get("city_tiles", -1)) or int(layers.rail) != rail_count:
		errors.append("Incomplete city tiles or rail sectors: " + str(layers))
	for layer in layers:
		if int(layers[layer]) == 0: errors.append("Baked map layer is empty: " + str(layer))
	var stock_manifest := _json("res://assets/models/rolling_stock/farcy_2027/manifest.json", errors)
	for id in variants:
		var variant: Dictionary = stock_manifest.get("variants", {}).get(id, {})
		var folder := "res://assets/models/rolling_stock/" + str(variant.get("dir", "")) + "/"
		for lod in ["LOD0", "LOD1", "LOD2", "LOD3"]:
			var file := str(variant.get("lods", {}).get(lod, {}).get("file", ""))
			if file.is_empty() or not ResourceLoader.exists(folder + file):
				errors.append("Missing playable Farcy model: " + str(id) + " " + lod)
	print("BAKED_ANGERS|", layers)
	for error in errors: printerr("ECHEC exported Angers: ", error)
	print("ANGERS_EXPORT|", "passed" if errors.is_empty() else "failed", "|", verified, " data hashes|", variants)
	quit(0 if errors.is_empty() else 1)

func _json(path: String, errors: Array[String]) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("Missing " + path)
		return {}
	var value = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not value is Dictionary:
		errors.append("Invalid JSON " + path)
		return {}
	return value
