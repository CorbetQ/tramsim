extends SceneTree
## Inspect the actual two road meshes, including unchanged track and elevation.
const Finish := preload("res://src/rendering/foch_ground.gd")
var failures := 0

func check(passed: bool, message: String) -> void:
	if not passed:
		printerr("ECHEC: ", message)
		failures += 1

func _init() -> void:
	test.call_deferred()

func projected_area(vertices: PackedVector3Array) -> float:
	var area := 0.0
	for i in range(0, vertices.size(), 3):
		area += absf((vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).y) * 0.5
	return area

func test() -> void:
	var previous := OS.get_environment("TRAMSIM_EDITION")
	OS.set_environment("TRAMSIM_EDITION", "france")
	check(Finish.for_tile("angers", Vector2i(0,-7)).is_empty(), "Édition France conservée")
	OS.set_environment("TRAMSIM_EDITION", "angers")
	var terrain := TerrainView.new()
	check(terrain.open("angers"), "Ouverture TGR Angers")
	check(Finish.for_tile("nantes", Vector2i(0,-7)).is_empty(), "Aucune finition Foch hors Angers")
	check(Finish.for_tile("angers", Vector2i(1,-6)).is_empty(), "Aucune finition hors secteur")
	var areas := PackedFloat64Array([0., 0., 0., 0., 0.])
	var count := 0
	for key: Vector2i in [Vector2i(0,-7), Vector2i(0,-8)]:
		var tile := terrain.tile(key)
		var patches := Finish.for_tile("angers", key)
		count += patches.size()
		for face: int in patches:
			var r: Array = patches[face]
			var m := tile.mat[face] & 31
			check(m in [RoadView.GROUND, RoadView.SIDEWALK, RoadView.ASPHALT, RoadView.ASPHALT_MAJOR],
					"Seuls sol urbain, trottoirs et chaussées sont traités")
			var a := tile.pos[tile.tri[face * 3]]
			var b := tile.pos[tile.tri[face * 3 + 1]]
			var c := tile.pos[tile.tri[face * 3 + 2]]
			var up := (b - a).cross(c - a).normalized()
			var bytes: PackedByteArray = r[4]
			var offset: int = r[2]
			var measured := {"area": 0.0, "piece": 0}
			var consume := func(p: Vector3, q: Vector3, s: Vector3, _n: Vector3, _col: Color, _id: Vector2):
				for v: Vector3 in [p, q, s]:
					check(absf((v-a).dot(up)) < 0.001, "Précision altimétrique inférieure au millimètre")
				var footprint := absf((q - p).cross(s - p).y) * .5
				areas[bytes[offset + 25 * int(measured.piece)]] += footprint
				measured.area += footprint
				measured.piece += 1
			check(Finish.draw(r, tile, face, m, a, b, c, up, Color.WHITE, Vector2.ZERO, consume),
					"Indices du maillage archivés toujours valides")
			check(absf(float(measured.area) - absf((b - a).cross(c - a).y) * .5) < .02, "Chaque face reste intégralement couverte")
		var base := RoadView.build(terrain, tile, key, {}, null)
		var game := RoadView.build(terrain, tile, key, {}, null, "angers")
		check(game.get_surface_count() == base.get_surface_count(), "Nombre de surfaces de rendu constant")
		var bv: PackedVector3Array = base.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var gv: PackedVector3Array = game.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = game.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var winding := true
		for i in range(0, gv.size(), 3):
			if (gv[i+2] - gv[i]).cross(gv[i+1] - gv[i]).dot(normals[i]) < -0.00001:
				winding = false
				break
		check(winding, "Faces du sol, des découpes et des bordures orientées vers leurs normales")
		check(gv.size() > bv.size() and absf(projected_area(bv) - projected_area(gv)) < .1, "Tuiles complètes, sans double surface")
	check(count == 90 and areas[1] > 95 and areas[2] > 500 and areas[3] > 10 and areas[4] > 360, "Emprises mesurées")
	print("FOCH_SOL|faces_sources=", count, "|aires_m2=", areas, "|echecs=", failures)
	terrain.free()
	if previous.is_empty(): OS.unset_environment("TRAMSIM_EDITION")
	else: OS.set_environment("TRAMSIM_EDITION", previous)
	quit(1 if failures else 0)
