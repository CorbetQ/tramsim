extends SceneTree
## Regression on real free-roam and mission coordinates. Inspect emitted meshes.
const Quays := preload("res://src/rendering/foch_quays.gd")
var failures := 0

func check(passed: bool, message: String) -> void:
	if not passed:
		printerr("ECHEC ", message)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var previous := OS.get_environment("TRAMSIM_EDITION")
	OS.set_environment("TRAMSIM_EDITION", "angers")
	for path in ["res://data/free/angers.json", "res://data/networks/angers_a.json", "res://data/networks/angers_c.json"]:
		var net := NetworkLoader.new()
		check(net.load_file(path).is_empty(), path)
		var view := LineView.new()
		view.net = net
		var site := StationIdentityView.new()
		site.setup(view, "angers")
		var n_abris := 0
		var n_quais := 0
		for station in ["Foch-Haras", "Foch-Maison Bleue"]:
			var profile: Dictionary = site.by_name[StationIdentityView.key(station)]
			var platforms: Array = site._platforms[profile.id]
			var owner := site._owner(profile)
			for pf in platforms:
				var first := owner.get_child_count()
				check(site.build_platform(pf), "quai OSM %s" % pf.osm_way)
				var facing := Quays.boarding_direction(platforms, int(pf.osm_way))
				check(facing.length() > .99, "quais opposés")
				var band: MeshInstance3D
				var earth := PackedVector2Array()
				for i in range(first, owner.get_child_count()):
					var node := owner.get_child(i) as MeshInstance3D
					if not node: continue
					if node.material_override == site._foch_tactile:
						band = node
					elif node.material_override == site._metal:
						var surface := node.mesh.surface_get_arrays(0)
						var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
						var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
						for j in colors.size():
							if colors[j].to_html(false) == "4b4439":
								earth.append(Vector2(points[j].x, points[j].z))
				check(band != null, "une bande podotactile")
				if not band: continue
				var verts: PackedVector3Array = band.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				check(verts.size() == 6 and verts[0].distance_to(verts[1]) > 35, "bande continue sur toute la longueur")
				check(absf(verts[0].distance_to(verts[5]) - .42) < .001, "largeur constante aux extrémités")
				var poly := PackedVector2Array()
				for p in pf.pts: poly.append(Vector2(p[0], p[1]))
				check(earth.size() == 12, "deux bacs sur le tiers central du quai")
				for p in earth:
					check(Geometry2D.is_point_in_polygon(p, poly), "les jardinières restent à quai")
					check((p - Quays.center(pf.pts)).dot(facing) < -.63, "jardinières côté route, espace voyageurs dégagé")
				for p in verts:
					check(Geometry2D.is_point_in_polygon(Vector2(p.x,p.z), poly), "signalisation sur le quai")
				var p0 := verts[0].lerp(verts[1], .5)
				var mid := Vector2(p0.x,p0.z) - Quays.center(pf.pts)
				check(mid.dot(facing) > .9, "bande du côté de l'embarquement")
				n_quais += 1
			for canopy in profile.canopies:
				var first := owner.get_child_count()
				site._canopy(owner, profile, canopy)
				var footprint := PackedVector2Array()
				for p in canopy.footprint: footprint.append(site._point(p))
				var c: Vector2 = site._frame(footprint).c
				var facing := Quays.boarding_direction(platforms, int(canopy.platform_way))
				var tested := false
				for i in range(first, owner.get_child_count()):
					var node := owner.get_child(i) as MeshInstance3D
					if not node or node.material_override != site._glass: continue
					var verts: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					check(verts.size() == 12, "paroi vitrée et coupe-vent latéral")
					for j in 6:
						check((Vector2(verts[j].x,verts[j].z) - c).dot(facing) < -.45, "vitrage arrière à l'opposé du tram")
					tested = true
				check(tested, "abri %s" % canopy.source_osm_way)
				n_abris += 1
		check(n_abris == 6 and n_quais == 4, path + " six abris et quatre quais")
		print(path, " : ", n_quais, " quais, ", n_abris, " abris")
		site.free()
		view.free()
	OS.set_environment("TRAMSIM_EDITION", "france")
	check_france()
	if previous.is_empty(): OS.unset_environment("TRAMSIM_EDITION")
	else: OS.set_environment("TRAMSIM_EDITION", previous)
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)


func check_france() -> void:
	var net := NetworkLoader.new()
	check(net.load_file("res://data/free/angers.json").is_empty(), "réseau national de référence")
	var view := LineView.new()
	view.net = net
	var site := StationIdentityView.new()
	site.setup(view, "angers")
	var profile: Dictionary = site.by_name[StationIdentityView.key("Foch-Haras")]
	site._profiles = [profile]
	for pf in site._platforms[profile.id]:
		check(site.build_platform(pf), "quai France")
	site.build_sites()
	var owner := site._owner(profile)
	var back_glazing := 0
	for child in owner.get_children():
		var mesh := child as MeshInstance3D
		if mesh and mesh.material_override == site._glass:
			check(mesh.mesh.surface_get_array_len(0) == 6, "vitrage monoface du mobilier national conservé")
			back_glazing += 1
	check(back_glazing == 2 and site.stats.context_items == 1, "deux abris historiques et la clôture du profil")
	check(site._foch_tactile == null, "matériau spécifique absent de l'édition France")
	print("Édition France : deux abris et mobilier historique conservés")
	site.free()
	view.free()
