extends SceneTree
## Authoring tool. Run with the Godot 4.6.3 desktop renderer so tile mask textures can be read back.
const ROOT := "res://data/angers_map_3d"
const NETWORKS := ["res://data/free/angers.json", "res://data/networks/angers_a.json", "res://data/networks/angers_b.json", "res://data/networks/angers_c.json"]
var failed := false
var keep_shared := false

func _init() -> void:
	Engine.set_meta("angers_map_authoring", true)
	_run.call_deferred()

func _store(resource: Resource, path: String, shared := false) -> void:
	if resource == null: return
	if shared and keep_shared and ResourceLoader.exists(path):
		resource.take_over_path(path)
		return
	if ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Écriture impossible " + path); failed = true
	elif shared: resource.take_over_path(path)

func _own(node: Node, origin: Node) -> void:
	for child in node.get_children():
		child.owner = origin
		_own(child, origin)

func _pack(node: Node, path: String) -> void:
	_own(node, node)
	var packed := PackedScene.new()
	if packed.pack(node) != OK:
		push_error("Scène invalide " + path); failed = true; return
	_store(packed,path)

func _prototypes() -> void:
	var shared: Dictionary = {"world":Materials.building(),"foliage":Materials.foliage(),"water":Materials.water(),"object":Materials.object()}
	_vegetation_prototypes()
	for k in StreetProps.KINDS:
		shared["prop_mat_%d" % k] = StreetProps.material(k)
		shared["prop_%d" % k] = StreetProps.mesh(k)
		shared["detail_%d" % k] = StreetProps.detail_mesh(k)
	for key in shared:
		var r: Resource = shared[key]
		if r != null and r.resource_path.is_empty(): _store(r, ROOT+"/shared/"+key+".res", true)

func _vegetation_prototypes() -> void:
	for kind in Vegetation.species().size():
		_store(Vegetation.mesh(kind), ROOT + "/shared/tree_%d.res" % kind, true)
		if Vegetation.has_impostor(kind):
			_store(Vegetation.impostor_mesh(kind), ROOT + "/shared/tree_far_%d.res" % kind, true)

func _bake_city(view: LineView, limit: int, selected: PackedStringArray) -> void:
	var city := view.city
	var coords := city.table.duplicate()
	for k in city.terrain.keys: coords[k] = true
	var keys := coords.keys()
	keys.sort()
	var count := 0
	for choice in selected:
		var axes := choice.split(",")
		if axes.size() != 2 or not axes[0].is_valid_int() or not axes[1].is_valid_int() or not coords.has(Vector2i(int(axes[0]),int(axes[1]))):
			printerr("Unknown city tile: ", choice)
			failed = true
			return
	for k in keys:
		if not selected.is_empty() and not "%d,%d" % [k.x,k.y] in selected: continue
		var tile := city._build_tile(k)
		if city._water_tiles.has(k): tile.set_meta("mapped_water",city._water_tiles[k])
		_pack(tile, ROOT+"/city/%d_%d.scn" % [k.x,k.y])
		tile.free()
		count += 1
		if count % 25 == 0: print("VILLE|",count,"/",keys.size())
		if failed or (limit > 0 and count >= limit): return
	if not selected.is_empty():
		print("VILLE_TERMINEE|",count)
		return
	# Lower-resolution terrain stays resident behind the detailed urban tiles.
	# Its colour and elevation use the stored IGN land-cover and DEM samples.
	var terrain := city.terrain
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in terrain._far_nz-1:
		for x in terrain._far_nx-1:
			var cx := terrain._far_x0 + x*terrain._far_step
			var cz := terrain._far_z0 + z*terrain._far_step
			for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var px: float = cx + corner.x*terrain._far_step
				var pz: float = cz + corner.y*terrain._far_step
				var land := terrain.land_class(px,pz,true)
				surface.set_color(terrain.land_colors[land] if land>=0 else terrain.color)
				surface.set_normal(Vector3.UP)
				surface.add_vertex(Vector3(px,terrain.far_height(px,pz)-1.5,pz))
	surface.index()
	var horizon := MeshInstance3D.new()
	horizon.mesh = surface.commit()
	var backdrop := ShaderMaterial.new()
	backdrop.shader = Shader.new()
	backdrop.shader.code = TerrainView.FAR_SHADER
	backdrop.set_shader_parameter("near_m",TerrainView.FAR_NEAR)
	horizon.material_override = backdrop
	horizon.custom_aabb = horizon.mesh.get_aabb().grow(6000)
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pack(horizon,ROOT+"/horizon.scn")
	horizon.free()
	print("VILLE_TERMINEE|",count)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := str(args[0]) if not args.is_empty() else "all"
	if mode not in ["all","city","tracks","pilot","vegetation"]: quit(2); return
	# A tracks bake can target the explicit network/sector IDs touched by one survey.
	var requested := args.slice(1)
	if mode not in ["tracks","city"] and not requested.is_empty(): quit(2); return
	for folder in ["shared","city","rail"]:
		DirAccess.make_dir_recursive_absolute(ROOT+"/"+folder)
	DayNight.low_quality = false
	PbrMaterials.set_profile("high")
	if mode == "vegetation":
		_vegetation_prototypes()
		quit(1 if failed else 0)
		return
	keep_shared = mode == "tracks" or (mode == "city" and not requested.is_empty())
	if mode in ["all", "tracks"] and DisplayServer.get_name() == "headless":
		printerr("Rail bake requires a graphics renderer to preserve grass instances.")
		quit(1)
		return
	_prototypes()
	for file: String in NETWORKS:
		var net := NetworkLoader.new()
		if not net.load_file(file).is_empty(): quit(1); return
		var view := LineView.new()
		root.add_child(view)
		view.stream_tracks = true
		view.build(net, str(net.meta.edges[0].id), VehicleLibrary.default_for(net.meta))
		if file == NETWORKS[0] and mode != "tracks":
			_bake_city(view,1 if mode == "pilot" else 0,requested)
			requested.clear()
		if mode in ["all","tracks"]: _bake_rail(view, requested, args.size() > 1)
		view.free()
		if failed or mode in ["pilot","city"]: break
	if not requested.is_empty():
		printerr("Unknown rail sectors: ", requested)
		failed = true
	quit(1 if failed else 0)

func _bake_rail(view: LineView, requested: PackedStringArray, selective: bool) -> void:
	var network := str(view.net.meta.id)
	var folder := ROOT+"/rail/"+network.validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	var count := 0
	for id: String in view.net.graph.edges:
		if selective:
			var match_i := requested.find(network + "/" + id)
			if match_i == -1: continue
			requested.remove_at(match_i)
		view._ensure_track_sector(id)
		var track: Node3D = view._track_nodes[id]
		for child in view.sectors[id].get_children():
			if child.has_meta("bake_with_track"):
				child.remove_meta("bake_with_track")
				child.reparent(track, false)
		_pack(track,folder+"/"+id.validate_filename()+".scn")
		view._track_nodes.erase(id)
		track.free()
		count += 1
	print("RAILS|",network,"|",count)
