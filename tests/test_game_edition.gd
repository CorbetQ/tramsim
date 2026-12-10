extends SceneTree
var failures := 0
func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)
func _initialize() -> void: _run.call_deferred()
func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(data)); f.close()
func _run() -> void:
	OS.set_environment("TRAMSIM_EDITION", "angers")
	check(GameEdition.offline(), "édition Angers hors ligne")
	check(NetworkRegistry.cities() == PackedStringArray(["Angers"]), "une seule ville exposée")
	var lines := NetworkRegistry.entries()
	check(lines.size() == 3, "les trois lignes A/B/C restent disponibles")
	for line in lines: check(GameEdition.allows_path(str(line.path)), "ligne locale valide " + str(line.id))
	var fleet := StockCatalog.entries()
	check(fleet.size() == 3, "trois variantes éditables")
	check(fleet.filter(func(e): return not e.fictional and e.network == "angers").size() == 2, "deux rames commerciales")
	var concept := StockCatalog.find("angers__concept_citadis_405")
	check(concept.get("fictional",false) and concept.get("width") == 2.65 and concept.get("length") == 44.0, "405 d’étude identifiable avec son gabarit")
	check(StockCatalog.find("nantes__citadis_x05_nantes").is_empty(), "aucune rame étrangère exposée")
	var controller = load("res://src/ui/main.gd").new()
	var meta := {"source_id": "angers", "id": "angers_a", "city": "Angers"}
	for legacy_id in ["citadis_402_aps", "translohr", "citadis_dualis", "tango_express"]:
		var restored: VehicleProfile = controller._vehicle_by_id(legacy_id, meta)
		check(GameEdition.allows_stock(restored.variant_id), "reprise ancienne rame absente limitée aux modèles embarqués : " + legacy_id)
	check(controller._vehicle_by_id("angers__citadis_x05", meta).variant_id == "angers__citadis_x05", "reprise exacte du 305 conservée")
	controller.free()
	check(StockCatalog.targets().size() == 1, "une destination de catalogue")
	check(MissionCatalog.for_city("angers").size() > 0 and MissionCatalog.for_city("nantes").is_empty(), "missions filtrées sans supprimer les sources")
	check(CityPacks.sources().is_empty() and CityPacks.needed(["angers"]).is_empty(), "aucune URL ni dépendance commune à télécharger")
	check(CityPacks.ensure("angers") == "", "réseau Angers embarqué utilisable")
	check(CityPacks.ensure("nantes") != "", "réseau hors édition refusé")
	var preload_ := CityPreload.new(); root.add_child(preload_)
	check(not preload_.allow_download and not preload_.download(), "préchargeur sans accès réseau implicite")
	preload_.queue_free(); await process_frame
	var source := "user://edition-source.json"; var destination := "user://edition-copy.json"
	for suffix in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(destination + suffix)
	var old := SaveGame.default_data(); old.results = [{"network": "nantes", "success": true}]
	old["future_extension"] = {"keep": true}; old.version = 1
	_write(source, old)
	var source_hash := FileAccess.get_sha256(source)
	var previous := SaveGame.default_data(); previous.results = [{"network": "angers", "success": true}]
	check(SaveGame.save_data(previous, destination), "sauvegarde édition existante préparée")
	var imported := GameEdition.import_save(source, destination)
	check(imported.get("ok", false), "import local avec migration")
	check(FileAccess.get_sha256(source) == source_hash, "original importé inchangé")
	check(imported.data.results.size() == 2 and imported.data.future_extension.keep, "historiques des deux éditions et champs inconnus conservés")
	check(FileAccess.file_exists(destination + ".bak"), "copie précédente conservée")
	var current_hash := FileAccess.get_sha256(destination)
	_write(source, {"version": 999})
	check(not GameEdition.import_save(source, destination).get("ok", false), "import version future refusé")
	check(FileAccess.get_sha256(destination) == current_hash, "refus non destructif")
	check(not GameEdition.import_save(destination, destination).get("ok", false), "auto-import refusé")
	for file in [source, destination, destination + ".bak", destination + ".tmp"]: DirAccess.remove_absolute(file)
	OS.set_environment("TRAMSIM_EDITION", "france")
	check(NetworkRegistry.cities().size() > 20 and StockCatalog.entries().size() > 50, "catalogue France original conservé et filtres réversibles")
	check(StockCatalog.targets().size() > 20, "cache des destinations indépendant du filtre édition")
	print("TOTAL_ECHECS|", failures); quit(1 if failures else 0)
