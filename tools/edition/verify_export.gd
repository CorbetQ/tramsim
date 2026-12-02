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
		if entry.get("fictional", true): errors.append("Fictional rolling stock exported")
	variants.sort()
	if variants != ["angers__citadis_302", "angers__citadis_x05"]:
		errors.append("Expected exactly the two authentic Angers variants")
	var parts = _json("res://data/rolling_stock/parts_manifest.json", errors)
	if parts.get("kits", {}).size() != 2 or parts.get("variants", {}).size() != 2:
		errors.append("Unexpected modular kit manifest")
	for path in ["res://data/free/angers.json", "res://data/scenes/angers.bin", "res://data/scenes/angers_ground.bin", "res://data/missions/angers.json", "res://data/station_models/angers.json"]:
		if not FileAccess.file_exists(path): errors.append("Missing local runtime data: " + path)
	for path in ["res://data/free/nantes.json", "res://data/scenes/nantes.bin", "res://tram_parts/compositions/nantes_x05.json", "res://data/packs/plan.json"]:
		if FileAccess.file_exists(path): errors.append("Foreign/downloadable data found: " + path)
	# JSON and raw geometry must retain their exact source bytes in the pack.
	var verified := 0
	for row in manifest.get("files", []):
		var path := "res://" + str(row.get("path", ""))
		if path.ends_with(".bin") or path.ends_with(".json"):
			if FileAccess.get_sha256(path) != str(row.get("sha256", "")):
				errors.append("Exported data hash mismatch: " + path)
			verified += 1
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
