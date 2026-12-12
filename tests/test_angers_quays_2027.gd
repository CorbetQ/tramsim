extends SceneTree
## Instantiates the real station renderer using each network coordinate origin.
var errors := 0

func _init() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		printerr(message)

func _packing() -> void:
	var base := StationIdentityView.BAKED_DIR
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + "/angers_stations.json"))
	_check(catalogue.stations.size() == 43, "42 stations et un dépôt")
	for id in catalogue.stations:
		var scene := load(base + "/angers_" + str(id) + ".scn") as PackedScene
		_check(scene != null, "cache absent " + id)
		if scene == null: continue
		var node := scene.instantiate() as Node3D
		_check(not node.find_children("*", "GeometryInstance3D", true, false).is_empty(), "cache vide " + id)
		if id == "depot": _check_depot(node)
		node.free()

func _check_depot(root_: Node3D) -> void:
	var lights: PackedVector3Array = root_.get_meta("depot_lights", PackedVector3Array())
	var marker := root_.get_node_or_null("Raymond_Perron_yard/RepereRemisage") as Label3D
	var glass := root_.find_children("VerriereOculus","MeshInstance3D",true,false)
	_check(lights.size() > 10, "Raymond-Perron : éclairage précalculé")
	_check(glass.size() == 1, "Raymond-Perron : verrière précalculée")
	_check(marker != null, "Raymond-Perron : repère de remisage")
	if marker == null: return
	var net := NetworkLoader.new()
	_check(net.load_file("res://data/free/angers.json").is_empty(), "Raymond-Perron : graphe de référence")
	var depot: Dictionary = net.meta.depots[0]
	var stop: Vector2 = net.point_on(depot.edge, depot.offset).p
	var center := Vector2(marker.position.x,marker.position.z)
	_check(center.distance_to(stop) < 3.30, "Raymond-Perron : repère aligné sur l’arrêt")
	var box := TrackView.KeepOut.new()
	for id in depot.tracks: box.add_polyline(net.edge_info[id].pts, 2.45)
	var half_width := Vector2(marker.basis.x.x,marker.basis.x.z)*.67
	_check(not box.blocked(center+half_width) and not box.blocked(center-half_width), "Raymond-Perron : dégagement des voies")

func _check_farcy_gardens(site: StationIdentityView, station: Node3D) -> void:
	var garden := station.get_node_or_null("JardinsFarcy")
	_check(garden != null, "Farcy : jardins précalculés")
	if garden == null: return
	var survey: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/station_models/angers_2027/angers_farcy_gardens.json"))
	_check(garden.get_meta("traced_plots", 0) == survey.plots.size(), "Farcy : emprises du relevé")
	var footprints: Array[PackedVector2Array] = []
	for platform in site._platforms.farcy:
		var footprint := PackedVector2Array()
		for q in platform.pts: footprint.append(Vector2(q[0], q[1]))
		footprints.append(footprint)
	var canopy_count := 0
	var border_count := 0
	for batch in garden.find_children("Plantation_*", "MultiMeshInstance3D", false, false):
		var count_: int = batch.multimesh.instance_count
		if Vegetation.has_impostor(int(str(batch.name).get_slice("_",1))):
			canopy_count += count_
		else:
			border_count += count_
		# The dummy backend cannot read per-instance transforms. On a rendering
		# backend inspect the actual buffer restored from the packed station.
		if DisplayServer.get_name() == "headless": continue
		_check(batch.multimesh.buffer.size() == count_ * 12, "Farcy : matrices d’instance embarquées")
		for i in count_:
			var p: Vector3 = batch.global_transform * batch.multimesh.get_instance_transform(i).origin
			for footprint in footprints:
				_check(not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z), footprint), "Farcy : plantation sur le quai")
	_check(canopy_count == survey.crowns.size() and border_count > 100, "Farcy : couvert arboré et plantations basses")

func _run() -> void:
	OS.set_environment("TRAMSIM_EDITION","angers")
	_packing()
	for network in ["networks/angers_b","networks/angers_c","free/angers"]:
		var view := LineView.new()
		view.net = NetworkLoader.new()
		view.net.load_file("res://data/%s.json" % network)
		var site := StationIdentityView.new()
		root.add_child(site)
		site.setup(view,"angers")
		for id in ["elysee","farcy","le-quai"]:
			var profile: Dictionary = {}
			for station in site._profiles:
				if station.id == id: profile = station; break
			_check(not profile.is_empty(),network+" "+id)
			if profile.is_empty(): continue
			var owner := site._owner(profile)
			for platform in site._platforms[id]:
				_check(site.build_platform(platform),"quai manquant")
			for canopy in profile.canopies:
				site._canopy(owner,profile,canopy)
				var shelter := owner.get_node_or_null("AbriIrigo_%d" % int(canopy.platform_way)) as Node3D
				_check(shelter != null,"abri absent %s %s" % [network,id])
				if shelter == null: continue
				var footprint := PackedVector2Array()
				for vertex in canopy.footprint: footprint.append(site._point(vertex))
				var pos := Vector2(shelter.position.x,shelter.position.z)
				_check(Geometry2D.is_point_in_polygon(pos,footprint),"emprise "+id)
				var near_mesh := shelter.get_child(0).find_children("*","MeshInstance3D",true,false)
				var far_mesh := shelter.get_child(1).find_children("*","MeshInstance3D",true,false)
				_check(near_mesh.size() == 2 and far_mesh.size() == 2,"lots opaques et verre")
				_check(near_mesh[0].visibility_range_end == far_mesh[0].visibility_range_begin,"raccord LOD")
			_check(owner.find_children("BandePodotactile*","MeshInstance3D",false,false).size() == site._platforms[id].size(),"bande côté voie "+id)
			_check(owner.find_children("BordureQuai*","MeshInstance3D",false,false).size() == site._platforms[id].size(),"bordure de quai "+id)
		site.free()
		var baked := StationIdentityView.new()
		root.add_child(baked)
		baked.setup(view,"angers",true)
		baked.build_sites()
		_check(baked.owners.is_empty(),"aucune station chargée avant sélection")
		for id in ["elysee","farcy","le-quai"]:
			var center: Vector2 = baked._baked_centers[id]
			baked.update_baked(Vector3(center.x,0,center.y),true)
			var instance: Node3D = baked.owners[id]
			if id == "farcy": _check_farcy_gardens(baked, instance)
			var kerbs := instance.find_children("BordureQuai*","MeshInstance3D",false,false)
			_check(kerbs.size() == baked._platforms[id].size(), "bordures précalculées " + id)
			for kerb: MeshInstance3D in kerbs:
				_check(kerb.mesh != null and kerb.mesh.get_aabb().size.y > .16, "face verticale " + id)
				_check(kerb.material_override.get_shader_parameter("precast_edge") == true, "matériau de bordure " + id)
			var canopy: Dictionary = baked.by_name[StationIdentityView.key(str(instance.get_meta("station_name")))].canopies[0]
			var model := instance.get_node("AbriIrigo_%d" % int(canopy.platform_way)) as Node3D
			var lights: PackedVector3Array = instance.get_meta("quay_lights", PackedVector3Array())
			_check(lights.size() == baked.by_name[StationIdentityView.key(str(instance.get_meta("station_name")))].canopies.size() * 2, "repères LED " + id)
			_check(model.get_node_or_null("PlanDesLignes") != null, "plan réseau " + id)
			var polygon := PackedVector2Array()
			for ll in canopy.footprint: polygon.append(baked._point(ll))
			var origin := model.global_position
			_check(Geometry2D.is_point_in_polygon(Vector2(origin.x,origin.z),polygon),"abri précalculé dans son emprise "+id)
			_check(not model.find_children("*","MeshInstance3D",true,false).is_empty(),"géométrie présente")
		baked.update_baked(Vector3(100000,0,100000),true)
		_check(baked.owners.is_empty(),"libération des stations distantes")
		baked.free()
		view.free()
	print("ANGERS_QUAIS_2027 failures=",errors)
	quit(1 if errors else 0)
