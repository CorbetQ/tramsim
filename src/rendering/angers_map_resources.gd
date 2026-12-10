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
