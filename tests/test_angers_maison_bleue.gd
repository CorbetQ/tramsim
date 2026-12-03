extends SceneTree
## Read imported geometry, surfaces, bounds and visibility ranges for the real station.
var failures := 0

func check(condition: bool, message: String) -> void:
	if condition: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var previous := OS.get_environment("TRAMSIM_EDITION")
	OS.set_environment("TRAMSIM_EDITION", "angers")
	var original_mobile := DayNight.low_quality
	var network := NetworkLoader.new()
	check(network.load_file("res://data/free/angers.json").is_empty(), "physical Angers graph")
	var view := LineView.new()
	root.add_child(view)
	view.net = network
	var sites := StationIdentityView.new()
	view.add_child(sites)
	sites.setup(view,"angers")
	var profile: Dictionary = sites.by_name[StationIdentityView.key("Foch-Maison Bleue")]
	var model: Dictionary = profile.landmarks.filter(func(item): return item.kind == "maison_bleue")[0]
	for mobile in [false,true]:
		DayNight.low_quality = mobile
		var owner := Node3D.new()
		sites.add_child(owner)
		sites._landmark(owner,model)
		var building := owner.get_node_or_null("MaisonBleue")
		check(building != null and owner.get_child_count() == 1, "single mapped Maison Bleue instance")
		if building == null: continue
		var expected := Vector2.ZERO
		for ll in model.footprint: expected += sites._point(ll)
		expected /= model.footprint.size()
		check(expected.distance_to(Vector2(building.position.x,building.position.z)) < 0.02, "IGN footprint anchor")
		var high_detail := not LandmarkModels.mobile_content() and ResourceLoader.exists(StationIdentityView.MAISON_BLEUE_LOD % 0)
		check(building.has_node("LOD0") == high_detail, "near PC mesh withheld for mobile and reduced packages")
		check(building.get_child_count() == (3 if high_detail else 2), "complete LOD chain")
		var last_count := 1000000
		var last_end := 0.0
		for instance in building.get_children():
			var meshes := instance.find_children("*","MeshInstance3D",true,false)
			check(meshes.size() == 1, "batched scene mesh")
			if meshes.size() != 1:
				continue
			var mi: MeshInstance3D = meshes[0]
			var count := 0
			check(mi.mesh.get_surface_count() <= 3,"no more than three material batches")
			for s in mi.mesh.get_surface_count():
				count += mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size()/3
				var material := mi.mesh.surface_get_material(s) as BaseMaterial3D
				check(material != null and material.albedo_texture != null and material.albedo_texture.get_width() == 1024,
					"imported photographic mosaic atlas attached")
			check(count < last_count and count < (13000 if mobile else 23000),"decreasing measured triangles")
			check(mi.visibility_range_begin == last_end and mi.visibility_range_end > last_end, "adjacent LOD distances")
			last_end = mi.visibility_range_end; last_count = count
			var bounds := mi.get_aabb()
			check(bounds.size.y > 26 and bounds.size.y < 29, "building retains measured roof scale")
		owner.free()
	DayNight.low_quality = original_mobile
	if previous.is_empty(): OS.unset_environment("TRAMSIM_EDITION")
	else: OS.set_environment("TRAMSIM_EDITION",previous)
	view.free()
	print("TOTAL_ECHECS|",failures)
	quit(1 if failures else 0)
