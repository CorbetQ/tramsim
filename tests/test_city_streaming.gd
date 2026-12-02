extends SceneTree
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var meta: Dictionary = CityDataStore.document("res://data/scenes/angers.json")
	var scene := CityScene.new(); root.add_child(scene)
	check(scene.open("angers", meta.origin), "Angers indexed scene opens")
	check(scene.v4 and scene._file.is_empty(), "TSC4 full container is not retained")
	check(scene.chunk_source.metrics().read_bytes < scene.chunk_source.file_size, "opening scenery reads index and required bridge-neighbor blocks, not full container")
	var terrain := scene.terrain
	check(terrain != null and terrain._buf.is_empty(), "ground container is not retained")
	check(terrain.chunk_source.metrics().read_bytes < terrain.chunk_source.file_size, "terrain startup avoids complete container read")
	var keys: Array = terrain.table.keys()
	var a: TerrainView.Tile = terrain.tile(keys[0]); var b: TerrainView.Tile = terrain.tile(keys[1]); var c: TerrainView.Tile = terrain.tile(keys[2])
	var limit := maxi(TerrainView.tile_payload_bytes(a) + TerrainView.tile_payload_bytes(b), TerrainView.tile_payload_bytes(a) + TerrainView.tile_payload_bytes(c))
	terrain._clear_tile_cache(); terrain.set_cache_limit(limit)
	terrain.tile(keys[0]); terrain.tile(keys[1]); terrain.tile(keys[0]); terrain.tile(keys[2])
	check(terrain._cache.has(keys[0]) and terrain._cache.has(keys[2]) and not terrain._cache.has(keys[1]), "terrain cache refreshes hits and evicts least recent tile")
	check(terrain.stream_metrics().decoded_payload_bytes <= limit, "decoded tile payload fits byte budget")
	terrain.tile_height(a, a.pos[0].x, a.pos[0].z)
	check(terrain.stream_metrics().decoded_payload_bytes <= limit, "lazy height index is accounted before budget check")
	terrain.set_cache_limit(0)
	check(terrain._cache.is_empty() and terrain.stream_metrics().decoded_payload_bytes == 0, "zero budget releases decoded cache")
	var corridor := terrain._cor_cell(Vector2i.ZERO)
	terrain.set_corridor_cache_limit(0)
	check(terrain._cor_cache.is_empty() and terrain.stream_metrics().corridor_payload_bytes == 0, "corridor cache also honors a byte budget")
	check(terrain._cor_cell(Vector2i.ZERO)[0] == corridor[0], "eviction preserves regenerated corridor geometry")
	check(CityDataStore.indexed_scene_file("res://data/scenes/angers.bin") and CityDataStore.indexed_scene_file("res://data/scenes/angers_ground.bin"), "preload excludes indexed city and terrain containers")
	check(not CityDataStore.indexed_scene_file("res://data/scenes/angers_land.bin") and not CityDataStore.indexed_scene_file("res://data/scenes/angers_terrain.bin"), "landcover and legacy terrain retain compatible preload")
	var halos_before := StreetProps.halo_sets.size()
	var halo := StreetProps.instances(StreetProps.HALO, [Transform3D.IDENTITY], [], false, false)
	check(StreetProps.halo_sets.size() == halos_before, "off-tree halo construction does not mutate shared registry")
	scene._publish_halos(halo)
	check(StreetProps.halo_sets.size() == halos_before + 1, "main-thread publication registers prepared halo")
	halo.free()
	var state := {"cells": [[1, 2]]}
	var snapshot: Dictionary = CityScene._stream_snapshot(state)
	state.cells[0][0] = 9
	check(snapshot.cells[0][0] == 1, "worker snapshot owns nested CPU containers")
	var key: Vector2i = scene.table.keys()[0]
	var center := Vector3((key.x + .5) * scene.tile_m, 0, (key.y + .5) * scene.tile_m)
	scene.radius = 40; scene.enable_async_lod()
	check(Vegetation._meshes.has(Vegetation.MARRONNIER), "regional chestnut mesh already exists before any graphical worker")
	check(not Vegetation.has_impostor(Vegetation.MARRONNIER) or Vegetation._impostors.has(Vegetation.MARRONNIER), "regional chestnut impostor is also prepared on the main thread")
	scene.update(center, 1)
	check(scene._lod_task >= 0, "asynchronous tile worker started")
	scene.cancel_streaming()
	var deadline := Time.get_ticks_msec() + 60000
	while scene._lod_task >= 0 and Time.get_ticks_msec() < deadline:
		await process_frame
		scene._poll_lod_tile()
	check(scene._lod_task < 0 and scene.built.is_empty() and scene.stream_metrics().discarded_tiles == 1, "cancelled generation cannot publish its completed tile")
	scene.update(center, 1)
	while scene._lod_task >= 0 and Time.get_ticks_msec() < deadline:
		await process_frame
		scene._poll_lod_tile()
	check(scene.built.size() == 1 and scene.stream_metrics().activated_tiles == 1, "new generation still activates normally after cancellation")
	print("STREAM_METRICS|", JSON.stringify(scene.stream_metrics()))
	scene.queue_free(); await process_frame
	await CityScene.drain_background_jobs(self)
	var preload_city := CityPreload.new(); root.add_child(preload_city)
	# Returning to the original city must still invalidate its cancelled first
	# task; comparing the city name alone would publish an incomplete result.
	preload_city.request("Angers"); preload_city.request("Bordeaux"); preload_city.request("Angers")
	deadline = Time.get_ticks_msec() + 60000
	while not preload_city.is_ready("Angers") and preload_city.error == "" and Time.get_ticks_msec() < deadline:
		await process_frame
	check(preload_city.is_ready("Angers") and not preload_city.is_ready("Bordeaux"), "rapid A-B-A preload discards cancelled generation even when city matches")
	var retained_container := false
	for path in preload_city._bundle_files:
		if CityDataStore.indexed_scene_file(path): retained_container = true
	check(not retained_container, "ready preload bundle retains no indexed city/ground containers")
	preload_city.queue_free(); await process_frame
	print("CHECKS|", checks, "|TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
