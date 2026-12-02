extends SceneTree
## Contrôle des matériaux réellement attachés au secteur Ralliement et du contenu Mobile en repli.
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else:
		failures += 1; printerr("ECHEC: ", message)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var entry := {}
	for model in LandmarkModels.manifest().get("models", []):
		if str(model.id) == "angers_ralliement": entry = model
	check(not entry.is_empty(), "secteur pilote Ralliement présent")
	if entry.is_empty(): quit(1); return
	var options: Dictionary = entry.get("material_overrides", {})
	check(options.has("paves_granit") and options.has("dallage") and options.has("toiture"), "variantes de sols et ardoises déclarées")
	check(str(entry.get("material_reference", {}).get("accuracy", "")).contains("estimated"), "interprétation visuelle explicitement signalée")
	check(str(entry.get("material_reference", {}).get("license", "")) == "CC-BY-SA-4.0", "référence photographique et licence conservées")
	var material := LandmarkModels.override_material("paves_granit", options.get("paves_granit", {})) as ShaderMaterial
	check(material != null, "sol dédié produit un vrai matériau PBR")
	check(int(material.get_shader_parameter("layer")) == PbrMaterials.layer_of("bordure_granit"), "pavage irrégulier remplacé par pierre à joints fins")
	check(material.get_shader_parameter("uv_scale_axes") == Vector2(2.0, 1.2), "grandes dalles rectangulaires, dimensions interprétées")
	check(absf(float(material.get_shader_parameter("uv_rotation_rad")) - deg_to_rad(-53.167711)) < 0.00001, "calepinage orienté dans l'axe du site")
	var roof := LandmarkModels.override_material("toiture", options.get("toiture", {})) as ShaderMaterial
	var tint: Vector3 = roof.get_shader_parameter("albedo_tint")
	check(tint.z > tint.x and tint.length() < Vector3(0.55, 0.55, 0.55).length(), "ardoise sombre bleu-gris, pas gris-beige clair")
	check(LandmarkModels.override_material("dallage", {}) == LandmarkModels.material("dallage"), "autres sites inchangés sans surcharge")
	check(LandmarkModels.override_material("dallage", {"material": "absent"}) == LandmarkModels.material("dallage"), "surcharge inconnue : repli sûr")
	var view := LineView.new(); view.net = NetworkLoader.new(); view.net.load_file("res://data/networks/angers_c.json")
	root.add_child(view)
	var initial := DayNight.low_quality
	DayNight.low_quality = true
	var node := LandmarkModels.new(); node.view = view; view.add_child(node); node._add(entry)
	var model_root: Node3D = node.models[0].node
	check(model_root.get_node_or_null("lod0") == null and model_root.get_node_or_null("lod1") != null, "Mobile en OpenGL : aucun LOD0 PC instancié")
	check(int(node.models[0].triangles) == int(entry.triangles[1]), "compteur de triangles du bon LOD Mobile")
	var checked := 0
	for mesh in model_root.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var original: Material = mesh.mesh.surface_get_material(i)
			if original != null and options.has(original.resource_name):
				check(mesh.get_surface_override_material(i) == LandmarkModels.override_material(original.resource_name, options[original.resource_name]), "matériau pilote réellement attaché : " + original.resource_name)
				checked += 1
	check(checked >= 3, "sols et toitures présents dans les GLB livrés")
	DayNight.low_quality = initial
	view.queue_free(); await process_frame; await process_frame
	print("TOTAL_ECHECS|%d" % failures); quit(1 if failures else 0)
