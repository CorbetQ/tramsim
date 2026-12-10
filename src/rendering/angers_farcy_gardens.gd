extends RefCounted
## Editor-only reconstruction from the north-up IGN orthophoto. The shipped
## station stores the planted footprints, individual positions and all meshes.
const SURVEY := "res://data/station_models/angers_2027/angers_farcy_gardens.json"
const MATURE_TREE_LOD := 188.0

static func build(site: StationIdentityView, owner: Node3D, profile: Dictionary) -> void:
	var survey: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SURVEY))
	var gardens := Node3D.new()
	gardens.name = "JardinsFarcy"
	owner.add_child(gardens)
	var footways: Array[PackedVector2Array] = []
	for platform in site._platforms[profile.id]:
		var poly := PackedVector2Array()
		for p in platform.pts: poly.append(Vector2(p[0],p[1]))
		footways.append(poly)
	var rng := RandomNumberGenerator.new()
	rng.seed = 470234
	var groups := {}
	var soil := LineView._Geo.new()
	for plot in survey.plots:
		var ring := PackedVector2Array()
		for ll in plot.ring: ring.append(site._point(ll))
		var parts: Array[PackedVector2Array] = [ring]
		for footprint in footways:
			var outside: Array[PackedVector2Array] = []
			for part in parts: outside.append_array(Geometry2D.clip_polygons(part, footprint))
			parts = outside
		for part in parts:
			if part.size() < 3: continue
			_bed(site, soil, part, str(plot.cover))
			if plot.cover != "lawn": _plant_border(site, part, str(plot.cover), groups, rng)
	# The turf lies within a single existing 50 cm orthophoto tile. Match its
	# colour to the surrounding terrain while keeping the grass PBR detail.
	var soil_material := site._metal.duplicate() as ShaderMaterial
	var anchor := site._point(survey.source.center_wgs84)
	var tile_key := Vector2i((anchor / site.view.city.tile_m).floor())
	var aerial := CityScene._load_block(tile_key)
	if aerial != null:
		var photo_origin := Vector2(CityScene._ortho_block(tile_key)) * 1600.0 - Vector2(2, 2)
		soil_material.set_shader_parameter("aerial", aerial)
		soil_material.set_shader_parameter("aerial_uv", Vector4(-photo_origin.x, -photo_origin.y, 1, 1) / 1604.0)
	var cover := site._mesh(gardens, soil, soil_material, 360.0)
	cover.name = "SolsPlantes"
	for crown in survey.crowns:
		var kind := int(crown.template)
		var bounds := Vegetation.mesh(kind).get_aabb().size
		var size_ := Vector3(crown.spread_m[0],crown.height_m,crown.spread_m[1]) / bounds
		_place(site, groups, kind, site._point(crown.base), size_, rng.randf_range(-.42,.42), .05)
	var leaves := Vegetation.material().duplicate() as ShaderMaterial
	leaves.set_shader_parameter("lod_near", MATURE_TREE_LOD)
	leaves.set_shader_parameter("albedo_mul", Vector3(.62,.69,.76))
	var far_leaves := Vegetation.impostor_material().duplicate() as ShaderMaterial
	far_leaves.set_shader_parameter("lod_near", MATURE_TREE_LOD)
	far_leaves.set_shader_parameter("albedo_mul", Vector3(.62,.69,.76))
	for key in groups:
		var kind := int(key)
		var instances: Array = groups[kind]
		var tree := Vegetation.has_impostor(kind)
		_batch(gardens, instances, Vegetation.mesh(kind), leaves, "Plantation_%d" % kind, MATURE_TREE_LOD + 24 if tree else 180.0)
		if tree:
			_batch(gardens, instances, Vegetation.impostor_mesh(kind), far_leaves, "CouronnesLointaines_%d" % kind, 620.0)
	gardens.set_meta("traced_plots", survey.plots.size())
	gardens.set_meta("surveyed_crowns", survey.crowns.size())

static func _bed(site: StationIdentityView, soil: LineView._Geo, part: PackedVector2Array, cover: String) -> void:
	var grass := Color("#657054") if cover == "lawn" else Color("#646544")
	grass.a = .30
	var indices := Geometry2D.triangulate_polygon(part)
	var start := soil.v.size()
	for i in range(0, indices.size(), 3):
		site._drape(soil, part[indices[i]], part[indices[i+1]], part[indices[i+2]], grass)
	# Beds rise slightly above adjacent paths. The hedges sit on the lawn.
	for i in range(start, soil.v.size()):
		soil.v[i].y += .045 if cover == "lawn" else .095

static func _plant_border(site: StationIdentityView, ring: PackedVector2Array, cover: String, groups: Dictionary, rng: RandomNumberGenerator) -> void:
	var bounds := Rect2(ring[0],Vector2.ZERO)
	for p in ring: bounds = bounds.expand(p)
	var spacing := .89 if cover == "hedge" else .78
	var hedge := cover == "hedge"
	for row in ceili(bounds.size.y / spacing):
		for col in ceili(bounds.size.x / spacing):
			var x := float(col) + rng.randf_range(.15,.80)
			var z := float(row) + rng.randf_range(.15,.80)
			var p := bounds.position + Vector2(x, z) * spacing
			if not Geometry2D.is_point_in_polygon(p, ring): continue
			var fraction := rng.randf()
			var kind := 7 if hedge or fraction < .22 else (8 if fraction < .84 else 9)
			# Keep foliage inside the bed, including the boarding clearances.
			var clearance := INF
			for i in ring.size():
				var nearest := Geometry2D.get_closest_point_to_segment(p,ring[i],ring[(i+1) % ring.size()])
				clearance = minf(clearance, p.distance_to(nearest))
			var radius := float(Vegetation.spec(kind).crown[1])
			var width := minf(rng.randf_range(.56,.91), clearance/radius)
			if width < .24: continue
			var height_ := rng.randf_range(.55,.84) if hedge else rng.randf_range(.32,.68)
			_place(site, groups, kind, p, Vector3(width,height_,width), rng.randf()*TAU, .20)

static func _place(site: StationIdentityView, groups: Dictionary, kind: int, p: Vector2, scale_: Vector3, yaw: float, lift: float) -> void:
	var root := Vector3(p.x,0,p.y)
	root.y = site.view.ground_at(root) + lift
	if not groups.has(kind): groups[kind] = []
	groups[kind].append(Transform3D(Basis(Vector3.UP,yaw) * Basis.from_scale(scale_), root))

static func _batch(parent: Node3D, transforms: Array, mesh: Mesh, material: Material, label: String, distance_: float) -> void:
	var center: Vector3 = transforms[0].origin
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		var xf: Transform3D = transforms[i]
		xf.origin -= center
		mm.set_instance_transform(i,xf)
	var plants := MultiMeshInstance3D.new()
	plants.name = label
	plants.position = center
	plants.multimesh = mm
	plants.material_override = material
	plants.visibility_range_end = distance_
	plants.visibility_range_end_margin = 8.0
	parent.add_child(plants)
