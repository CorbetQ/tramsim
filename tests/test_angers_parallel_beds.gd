extends SceneTree
## Metric checks for the baked top surface, with opposite track directions,
## distinct survey vertices, grade separation and a converging branch.
var failures := 0

func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("Rail bed: ", label)
		failures += 1

func _init() -> void:
	var axis: Array = [Vector3(0,0,0), Vector3(12,0,0), Vector3(28,0,0)]
	var other: Array = [Vector3(28,.06,3.8), Vector3(9,.06,3.8), Vector3(0,.06,3.8)]
	var index := TrackView.BedNeighbours.new()
	index.add_axis("A", axis, 0)
	index.add_axis("B", other, 0)
	index.add_axis("viaduc", [Vector3(0,4,.8), Vector3(28,4,.8)], 0)
	index.add_axis("croisement", [Vector3(9,0,-12), Vector3(9,0,12)], 0)
	var a := index.boundary("A",Vector3(9,0,0),Vector3.BACK)
	var b := index.boundary("B",Vector3(9,.06,3.8),Vector3.FORWARD)
	_check(is_equal_approx(a.x + b.x, 3.8) and is_equal_approx(a.y,.03) and is_equal_approx(.06+b.y,.03), "raccord de deux voies de sens opposés avec dévers")
	_check(index.boundary("A",Vector3(9,0,0),Vector3.FORWARD).is_equal_approx(Vector3(1.75,0,0)), "aucun élargissement vers un croisement ou un viaduc")
	var geo := LineView._Geo.new()
	var pts := TrackView.densify(axis)
	var bed: Array = []
	bed.resize(pts.size()-1)
	bed.fill(TrackView._mat(TrackView.CONCRETE, TrackView.A_CONCRETE))
	TrackView._integrated_bed(geo,pts,TrackView.miter_normals(pts),0,bed,index,"A",Callable(),func(_p): return -.05)
	var max_z := -INF
	var found_rail_pad := false
	for i in geo.v.size():
		if geo.uv[i].x != TrackView.BED_FINISH_U: continue
		var point := geo.v[i]
		var lateral := geo.uv[i].y
		_check(is_equal_approx(lateral, point.z), "distance latérale en mètres")
		max_z = maxf(max_z,point.z)
		if is_equal_approx(absf(lateral),.98):
			found_rail_pad = true
			_check(is_equal_approx(point.y, TrackView.BED_TOP_M), "sous les rails la face reste à plat")
	_check(found_rail_pad and is_equal_approx(max_z,1.9), "la surface béton atteint le milieu réel de l'entrevoie")
	var branch: Array = [Vector3(2,0,.4),Vector3(13,0,1.1),Vector3(25,0,3.2)]
	index.add_axis("aiguille",branch,0)
	var throat := index.boundary("A",Vector3(3,0,0),Vector3.BACK)
	_check(throat.x >= 1.0 and throat.x < 1.1, "assise continue sous le rail au nœud d'aiguillage")
	var scene := load("res://data/angers_map_3d/rail/angers_libre/osm_890151132_0.scn") as PackedScene
	_check(scene != null, "secteur de Farcy absent")
	if scene:
		var root_ := scene.instantiate()
		var base := root_.get_node("Plateforme") as MeshInstance3D
		var uv: PackedVector2Array = base.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var surveyed := false
		for tag in uv:
			if tag.x == TrackView.BED_FINISH_U and absf(tag.y) > 1.8: surveyed = true; break
		_check(surveyed, "la scène livrée contient les largeurs variables")
		root_.free()
	print("ANGERS_PARALLEL_BEDS failures=",failures)
	quit(1 if failures else 0)
