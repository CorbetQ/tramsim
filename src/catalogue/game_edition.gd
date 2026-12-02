class_name GameEdition
extends RefCounted
## One edition contract for catalogue and export; the France sources remain intact.
## TRAMSIM_EDITION=france is used by the original regression suites in the source tree.
const SETTING := "tramsim/edition"
static var _profiles: Dictionary = {}

static func id() -> String:
	var requested := OS.get_environment("TRAMSIM_EDITION")
	if requested.is_empty(): requested = str(ProjectSettings.get_setting(SETTING, "france"))
	return requested if requested in ["angers", "france"] else "angers"

static func profile() -> Dictionary:
	var key := id()
	if key == "france": return {}
	if not _profiles.has(key):
		var path := "res://data/editions/%s.json" % key
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_profiles[key] = data if data is Dictionary else {}
	return _profiles[key]

static func restricted() -> bool:
	return id() != "france"

static func offline() -> bool:
	return restricted() and bool(profile().get("offline", false))

static func title() -> String:
	return str(profile().get("name", "Tram Sim France"))

static func allows_city(city: String) -> bool:
	return not restricted() or city in profile().get("cities", []) or city in profile().get("city_ids", [])

static func allows_network(entry: Dictionary) -> bool:
	if not restricted(): return true
	var key := str(entry.get("id", str(entry.get("path", "")).get_file().get_basename())).get_slice("_", 0)
	return allows_city(str(entry.get("city", ""))) and key in profile().get("city_ids", [])

static func allows_path(path: String) -> bool:
	if not restricted(): return true
	if not path.begins_with("res://data/") or not path.ends_with(".json"): return false
	if path.contains("..") or not path.get_base_dir() in ["res://data/networks", "res://data/free"]: return false
	var key := path.get_file().get_basename().get_slice("_", 0)
	return key in profile().get("city_ids", [])

static func allows_stock(variant: String) -> bool:
	return not restricted() or variant in profile().get("variants", [])

static func networks(entries: Array) -> Array:
	return entries.filter(allows_network) if restricted() else entries

static func stocks(entries: Array) -> Array:
	return entries.filter(func(e): return allows_stock(str(e.get("id", "")))) if restricted() else entries

## Explicit local copy/import; never loads/migrates the source through a writing API.
## Foreign history and unknown fields survive even when their network isn't shipped.
static func import_save(source: String, destination: String = SaveGame.DEFAULT_PATH) -> Dictionary:
	if ProjectSettings.globalize_path(source) == ProjectSettings.globalize_path(destination):
		return {"ok": false, "message": "Choisissez une autre sauvegarde ; le fichier actuel est conservé."}
	var f := FileAccess.open(source, FileAccess.READ)
	if f == null or f.get_length() > 32 * 1024 * 1024:
		return {"ok": false, "message": "Sauvegarde inaccessible ou trop volumineuse."}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not parsed is Dictionary: return {"ok": false, "message": "Sauvegarde JSON illisible ; aucun fichier modifié."}
	var candidate := SaveGame.migrate(parsed)
	if not candidate.get("ok", false): return candidate
	var existing := SaveGame.load_checked(destination)
	if not existing.ok: return existing
	var data: Dictionary = candidate.data.duplicate(true)
	var seen := {}
	for result in data.results: seen[JSON.stringify(result)] = true
	for result in existing.data.results:
		var key := JSON.stringify(result)
		if not seen.has(key): data.results.append(result); seen[key] = true
	data.migration_log.append({"id": "angers-local-copy", "source_sha256": FileAccess.get_sha256(source)})
	if not SaveGame.save_data(data, destination): return {"ok": false, "message": SaveGame.last_write_error}
	return {"ok": true, "data": data, "message": "Copie importée. Le fichier d’origine et l’historique sont conservés."}
