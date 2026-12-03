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
				for i in range(first, owner.get_child_count()):
					var node := owner.get_child(i) as MeshInstance3D
					if node and node.material_override == site._foch_tactile:
						band = node
				check(band != null, "une bande podotactile")
				if not band: continue
				var verts: PackedVector3Array = band.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				check(verts.size() == 6 and verts[0].distance_to(verts[1]) > 35, "bande continue sur toute la longueur")
				check(absf(verts[0].distance_to(verts[5]) - .42) < .001, "largeur constante aux extrémités")
				var poly := PackedVector2Array()
				for p in pf.pts: poly.append(Vector2(p[0], p[1]))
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
	print("TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
