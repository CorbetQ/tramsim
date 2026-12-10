extends SceneTree
## Build from the canonical all-lines map; meshes and LOD materials are stored
## in independently streamable .scn files. No gameplay scene runs this script.
const OUTPUT := "res://data/station_models/angers_2027/baked"
const INDEX := OUTPUT + "/angers_stations.json"

func _init() -> void:
	_bake.call_deferred()

func _assign(node: Node, document: Node) -> void:
	for child in node.get_children():
		child.scene_file_path = ""
		child.owner = document
		_assign(child, document)

func _save(node: Node3D, id: String) -> bool:
	_assign(node,node)
	var packed := PackedScene.new()
	return packed.pack(node) == OK and ResourceSaver.save(packed,OUTPUT+"/angers_"+id+".scn",ResourceSaver.FLAG_COMPRESS) == OK

func _bake() -> void:
	OS.set_environment("TRAMSIM_EDITION","angers")
	Engine.set_meta("angers_map_authoring",true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var view := LineView.new()
	root.add_child(view)
	view.net = NetworkLoader.new()
	if not view.net.load_file("res://data/free/angers.json").is_empty(): quit(1); return
	view.geometric = true
	view.city = CityScene.new()
	view.add_child(view.city)
	if not view.city.open("angers",view.net.meta.origin): quit(1); return
	view.city.bind_network(view.net)
	var site := StationIdentityView.new()
	view.add_child(site)
	site.setup(view,"angers")
	for pf in view.net.meta.platforms:
		if not site.build_platform(pf): printerr("Missing mapped platform ",pf.osm_way); quit(1); return
	for depot in view.net.meta.get("depots",[]):
		for building in depot.get("buildings",[]): site.build_depot_building(site,depot,building)
	site.build_sites()
	var entries := {}
	for profile in site._profiles:
		var id := str(profile.id)
		if not site.owners.has(id):
			# Some terminus stations are entirely handled by a dedicated landmark.
			var empty := Node3D.new(); empty.name=id; site.add_child(empty); site.owners[id]=empty
		var owner: Node3D = site.owners[id]
		if not _save(owner,id): printerr("Saving failed: ",id); quit(1); return
		entries[id] = [profile.lat,profile.lon]
	var yard := Node3D.new()
	yard.name = "RaymondPerron"
	site.add_child(yard)
	for child in site.get_children():
		if str(child.name).begins_with("depot_") or str(child.name) == "Raymond_Perron_yard": child.reparent(yard)
	if not _save(yard,"depot"): printerr("Depot save failed"); quit(1); return
	entries["depot"] = [site.data.depot.lat,site.data.depot.lon]
	var f := FileAccess.open(INDEX,FileAccess.WRITE)
	if f == null: quit(1); return
	f.store_string(JSON.stringify({"origin":view.net.meta.origin,"stations":entries},"  ",true,true)+"\n")
	f.close()
	print("BAKED_ANGERS_STATIONS ",entries.size()-1," stations and depot")
	view.queue_free()
	await process_frame
	quit(0)
