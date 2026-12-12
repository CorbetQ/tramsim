extends RefCounted
## Runtime catalogue for the authored PC world. Only dynamic simulation objects are built in play.
const ROOT := "res://data/angers_map_3d"
const NETWORKS := ["angers_libre", "angers_a", "angers_b", "angers_c"]

static func enabled(city: String) -> bool:
	return city == "angers" and GameEdition.id() == "angers" and not Engine.has_meta("angers_map_authoring")

static func tile_path(key: Vector2i) -> String:
	return ROOT + "/city/%d_%d.scn" % [key.x, key.y]

static func track_path(network: String, edge: String) -> String:
	return ROOT + "/rail/%s/%s.scn" % [network.validate_filename(), edge.validate_filename()]

static func instance(path: String) -> Node3D:
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if scene == null:
		push_error("Carte Angers 2027 : ressource géographique absente " + path)
		return Node3D.new()
	return scene.instantiate() as Node3D

## Several sessions can request the same path. Each successful request must
## eventually have a matching get, even if its owner leaves the tree early.
static var _retired_reads: Array[String] = []

static func release_read(path: String) -> void:
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_retired_reads.append(path)
		var tree := Engine.get_main_loop() as SceneTree
		if tree and not tree.process_frame.is_connected(_reap_reads):
			tree.process_frame.connect(_reap_reads)
	elif status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_get(path)

static func _reap_reads() -> void:
	for i in range(_retired_reads.size()-1,-1,-1):
		var path := _retired_reads[i]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(path)
		_retired_reads.remove_at(i)
	if _retired_reads.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_reap_reads)
