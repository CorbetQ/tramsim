extends RefCounted
## Low perennial planting in the surveyed beds. Each patch shares one mesh
## across instances; long views retain the bed and its coloured ground cover.
static var _clump: ArrayMesh
static var _material: StandardMaterial3D

static func _grass() -> ArrayMesh:
	if _clump != null: return _clump
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4856
	for i in 18:
		var angle := rng.randf()*TAU
		var forward := Vector3(cos(angle),0,sin(angle))
		var across := Vector3(-forward.z,0,forward.x)*rng.randf_range(.010,.028)
		var base := forward*rng.randf_range(.008,.064)
		var height := rng.randf_range(.23,.72)
		var shoulder := base+forward*rng.randf_range(.03,.13)+Vector3.UP*height*.74
		var tip := base+forward*rng.randf_range(.16,.29)+Vector3.UP*height
		var tint := Color("#526940").lerp(Color("#b0ab73"),rng.randf())
		for vertex in [base-across,shoulder-across,shoulder+across, base-across,shoulder+across,base+across, shoulder-across,tip,shoulder+across]:
			surface.set_color(tint.darkened(.19) if vertex.y < .01 else tint)
			surface.add_vertex(vertex)
	surface.generate_normals()
	_clump = surface.commit()
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.roughness = .92
	_clump.surface_set_material(0,_material)
	return _clump

static func bed(site: StationIdentityView, owner: Node3D, at: Vector3, basis: Basis, width: float, length_: float, item: Dictionary) -> void:
	var g := LineView._Geo.new()
	var gravel := Color("#676652")
	var wall := Color("#a5a596")
	g.box_basis(at+Vector3.UP*.135,Vector3(width,.27,length_),basis,wall)
	g.box_basis(at+Vector3.UP*.273,Vector3(width-.13,.018,length_-.13),basis,gravel)
	var mesh := site._mesh(owner,g,site._metal,180)
	mesh.name = "MassifPlante_%d" % owner.get_child_count()
	var transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(item.position)
	var centers := maxi(2,floori(width*length_/.23))
	for i in centers:
		var local := Vector3(rng.randf_range(-.46,.46)*width,.285,rng.randf_range(-.48,.48)*length_)
		var scale_ := rng.randf_range(.64,1.27)
		var b := Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(scale_,scale_,scale_))
		transforms.append(Transform3D(b,basis*local))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _grass()
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i])
	var plants := MultiMeshInstance3D.new()
	plants.name = "Vivaces_%d" % owner.get_child_count()
	plants.multimesh = mm
	plants.position = at
	plants.visibility_range_end = 105
	plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner.add_child(plants)
