extends RefCounted
## Decorative SNCF infrastructure below the tram bridge. All geometry is baked.
const SURVEY := "res://data/station_models/angers_2027/angers_gares_rail.json"
const SOUTH_WEST := Vector2(-113.49,-2266.61)
const NORTH := Vector2(-.128,-.99177)
const EAST := Vector2(.99177,-.128)
const BED_Y := 2.11

static func top_tri(g: LineView._Geo, a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	if (c-a).cross(b-a).y >= 0.0: g.tri(a,b,c,colour)
	else: g.tri(a,c,b,colour)

static func top_quad(g: LineView._Geo, a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color) -> void:
	top_tri(g,a,b,c,colour)
	top_tri(g,a,c,d,colour)

## The IGN surface between railway and road rises to the top of the bridge.
## Open that short interval only. The deck, abutments and carriageway are
## present in the station asset and the original height queries stay available.
static func open_underpass(mesh: ArrayMesh, tile_origin: Vector2) -> ArrayMesh:
	var rebuilt := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var point := points[i]
			var q := Vector2(point.x,point.z)+tile_origin-SOUTH_WEST
			var along := q.dot(EAST)
			var across := q.dot(NORTH)
			if along < -39 or along > 25 or across < -2 or across > 42: continue
			var weight := smoothstep(-39,-17,along)*(1.0-smoothstep(17,25,along))
			weight *= smoothstep(-2,3,across)*(1.0-smoothstep(36,42,across))
			point.y = lerpf(point.y,minf(point.y,BED_Y-.12),weight)
			points[i] = point
		arrays[Mesh.ARRAY_VERTEX] = points
		rebuilt.add_surface_from_arrays(mesh.surface_get_primitive_type(s),arrays)
		rebuilt.surface_set_material(s,mesh.surface_get_material(s))
	return rebuilt

static func build(site: StationIdentityView, group: Node3D) -> void:
	var features: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SURVEY))
	var stone := LineView._Geo.new()
	var roofs := LineView._Geo.new()
	var iron := LineView._Geo.new()
	var sleepers: Array[Transform3D] = []
	var strips := Color("#827261")
	for track in features.tracks:
		var line := PackedVector2Array()
		for ll in track.points: line.append(site._point(ll))
		var phase := .20
		for i in line.size()-1:
			var a := line[i]; var b := line[i+1]
			var t := (b-a).normalized()
			var n := Vector2(-t.y,t.x)
			var y := BED_Y+.095
			top_quad(stone,site._v(a-n*1.52,y),site._v(a+n*1.52,y),site._v(b+n*1.52,y),site._v(b-n*1.52,y),strips)
			for side: int in [-1,1]:
				var offset := n*side*.751
				site._beam(iron,site._v(a+offset,y+.13),site._v(b+offset,y+.13),.082,.125,Color("#745c50"))
				site._beam(iron,site._v(a+offset,y+.197),site._v(b+offset,y+.197),.070,.014,Color("#aaa9a1"))
			var length_ := a.distance_to(b)
			while phase < length_:
				var at := a+t*phase
				sleepers.append(Transform3D(Basis.looking_at(site._v(t,0)),site._v(at,y+.085)))
				phase += .67
			phase -= length_
	for feature in features.platforms:
		var polygon := PackedVector2Array()
		for ll in feature.points: polygon.append(site._point(ll))
		var triangles := Geometry2D.triangulate_polygon(polygon)
		for i in range(0,triangles.size(),3):
			top_tri(stone,site._v(polygon[triangles[i]],BED_Y+.68),site._v(polygon[triangles[i+1]],BED_Y+.68),site._v(polygon[triangles[i+2]],BED_Y+.68),Color("#a4a094"))
		for i in polygon.size():
			var a := polygon[i]; var b := polygon[(i+1)%polygon.size()]
			stone.quad(site._v(a,BED_Y+.68),site._v(b,BED_Y+.68),site._v(b,BED_Y-.20),site._v(a,BED_Y-.20),Color("#757163"))
			if a.distance_to(b)>5: site._beam(stone,site._v(a,BED_Y+.68),site._v(b,BED_Y+.68),.16,.045,Color("#c9c4ad"))
	for shape in features.roofs:
		var outline := PackedVector2Array()
		for ll in shape.points: outline.append(site._point(ll))
		# The old data interpreted the surveyed canopy shells as solid buildings.
		if site.view.city: site.view.city.replace_hangar(outline,true)
		var bounds := site._frame(outline)
		var t: Vector2 = bounds.t; var n: Vector2 = bounds.n; var c: Vector2 = bounds.c
		var low: Vector2 = bounds.lo; var high: Vector2 = bounds.hi
		var bays := maxi(2, roundi(float(bounds.length)/7.6))
		var roof_y := BED_Y+3.90
		var mid := (low.y+high.y)*.5
		var side_a := c+n*low.y; var side_b := c+n*high.y; var ridge := c+n*mid
		for side in [side_a,side_b]:
			top_quad(roofs,site._v(side+t*low.x,roof_y+.16),site._v(side+t*high.x,roof_y+.16),site._v(ridge+t*high.x,roof_y),site._v(ridge+t*low.x,roof_y),Color("#b9b8b2"))
			site._beam(roofs,site._v(side+t*low.x,roof_y+.05),site._v(side+t*high.x,roof_y+.05),.09,.24,Color("#b4b1a6"))
		for j in bays:
			var x := lerpf(low.x,high.x,(j+.5)/bays)
			var p := ridge+t*x
			site._beam(roofs,site._v(p,BED_Y+.68),site._v(p,roof_y),.15,.18,Color("#71766e"))
			for side in [side_a,side_b]: site._beam(roofs,site._v(p,roof_y-.40),site._v(side+t*x,roof_y+.04),.13,.14,Color("#92978e"))
	var ballast_mat := StandardMaterial3D.new()
	ballast_mat.vertex_color_use_as_albedo = true
	ballast_mat.vertex_color_is_srgb = true
	ballast_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ballast_mat.roughness = .94
	site._mesh(group,stone,ballast_mat,330).name = "QuaisEtBallastSNCF"
	site._mesh(group,roofs,ballast_mat,400).name = "MarquisesDesQuaisEnIlot"
	var rail_mat := ballast_mat.duplicate() as StandardMaterial3D
	rail_mat.metallic = .52; rail_mat.roughness = .52
	site._mesh(group,iron,rail_mat,330).name = "FilesDeRailSNCF"
	var tie := PlaneMesh.new()
	tie.size = Vector2(2.40,.23)
	tie.subdivide_width = 0
	tie.subdivide_depth = 0
	var tie_mat := StandardMaterial3D.new(); tie_mat.albedo_color = Color("#9b9483"); tie_mat.roughness=.92
	tie.material = tie_mat
	var mm := MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D; mm.mesh=tie; mm.instance_count=sleepers.size()
	for i in sleepers.size(): mm.set_instance_transform(i,sleepers[i])
	var inst := MultiMeshInstance3D.new(); inst.name="TraversesSNCF"; inst.multimesh=mm; inst.visibility_range_end=130
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; group.add_child(inst)
