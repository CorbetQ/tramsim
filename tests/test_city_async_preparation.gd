extends SceneTree
## GUI regression for the real warm()/graphical-worker deadlock. A headless
## invocation is explicitly skipped and is not rendering/deadlock evidence.
var failures := 0
var checks := 0
var process_ticks := 0
var draw_ticks := 0

class Outcome:
	var finished := false
	var ok := false

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)

func _initialize() -> void: _run.call_deferred()

static func _observe(scene: CityScene, center: Vector3, outcome: Outcome) -> void:
	outcome.ok = await CityScene.prepare_region(scene, center)
	outcome.finished = true

func _city(origin: Array) -> CityScene:
	var result := CityScene.new(); root.add_child(result)
	if not result.open("angers", origin):
		check(false, "Angers opens for asynchronous GUI test")
	result.radius = 35.0
	return result

func _center(key: Vector2i, city: CityScene) -> Vector3:
	return city.position + Vector3((key.x + .5) * city.tile_m * city._x_scale, 0, (key.y + .5) * city.tile_m)

func _aim(camera: Camera3D, target: Vector3) -> void:
	camera.position = target + Vector3(0, 40, 60)
	camera.look_at(target, Vector3.UP)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP|test_city_async_preparation requires GUI and real frame_post_draw callbacks")
		quit(0); return
	process_frame.connect(func(): process_ticks += 1)
	RenderingServer.frame_post_draw.connect(func(): draw_ticks += 1)
	var meta: Dictionary = CityDataStore.document("res://data/scenes/angers.json")
	var city := _city(meta.origin)
	var keys: Array = city.table.keys()
	# Select a dense tile: this exercises actual mesh/material creation rather
	# than a synthetic sleeping worker that cannot wait on the rendering server.
	keys.sort_custom(func(a, b): return city.table[a].y > city.table[b].y)
	var first: Vector2i = keys[0]
	var second: Vector2i = keys[1]
	var third: Vector2i = keys[2]
	var camera := Camera3D.new(); camera.far = 1400; root.add_child(camera); camera.make_current()
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 25, 0); root.add_child(sun)
	var center := _center(first, city); _aim(camera, center)
	city.enable_async_lod(); city.update(center, 1)
	check(city._lod_task >= 0 and not WorkerThreadPool.is_task_completed(city._lod_task), "real graphical worker is in flight before synchronous warm")
	var started := Time.get_ticks_usec()
	var warmed := city.warm(center)
	check(not warmed and city.warm_status == "worker_active_use_prepare_region", "warm explicitly refuses an unfinished graphical worker")
	check(Time.get_ticks_usec() - started < 100000, "busy warm returns without blocking the GUI thread")
	var process_before := process_ticks; var draw_before := draw_ticks
	check(await CityScene.prepare_region(city, center), "awaitable preparation completes with graphical worker active")
	await process_frame; await RenderingServer.frame_post_draw
	check(process_ticks > process_before and draw_ticks > draw_before, "process and render callbacks advance during GUI preparation")
	check(city.built.has(first) and city.preparation_status == "ready", "ready status corresponds to the requested loaded region")
	var activated := int(city.stream_metrics().activated_tiles)
	check(await CityScene.prepare_region(city, center), "already loaded region can be prepared again")
	check(int(city.stream_metrics().activated_tiles) == activated, "hot preparation reuses loaded tiles")
	var old := Outcome.new()
	_observe(city, _center(second, city), old)
	city.cancel_streaming()
	center = _center(third, city); _aim(camera, center)
	check(await CityScene.prepare_region(city, center), "teleport prepares the new region without joining old work")
	check(old.finished and not old.ok, "superseded region returns false instead of false-ready")
	check(city.built.has(third) and not city.built.has(second), "only the new teleport destination is published")
	var cancellation := CityPreload.LoadControl.new(); cancellation.cancel()
	check(not await CityScene.prepare_region(city, center, cancellation), "cancelled preparation never reports ready")
	check(city.preparation_status == "cancelled", "cancelled status is inspectable")
	check(not city._horizon_deferred and not city._region_preparing, "cancellation restores horizon updates")
	var absent := CityScene.new(); root.add_child(absent)
	check(not await CityScene.prepare_region(absent, Vector3.ZERO), "an empty task queue without local city data is not false-ready")
	check(absent.preparation_status == "unavailable", "missing geographic coverage is explicit")
	absent.queue_free()
	var closing := _city(meta.origin)
	var closed := Outcome.new()
	_observe(closing, _center(first, closing), closed)
	check(closing._lod_task >= 0 and not closed.finished, "close starts while GUI region preparation is awaiting a worker")
	closing.queue_free()
	var deadline := Time.get_ticks_msec() + 60000
	while not closed.finished and Time.get_ticks_msec() < deadline: await process_frame
	check(closed.finished and not closed.ok and not is_instance_valid(closing), "removing the scene resolves its static await safely with false")
	await CityScene.drain_background_jobs(self)
	check(CityScene.retired_lod_jobs == 0, "graphical worker is reclaimed after scene removal while frames continue")
	print("ASYNC_GUI|", JSON.stringify({"display":DisplayServer.get_name(), "renderer":VisualEffects.renderer(),
		"process_ticks":process_ticks, "draw_ticks":draw_ticks, "checks":checks, "failures":failures,
		"physical_hardware":false, "note":"GUI rendering/deadlock regression, not hardware FPS"}))
	city.queue_free(); camera.queue_free(); sun.queue_free(); await process_frame
	await CityScene.drain_background_jobs(self)
	print("CHECKS|", checks, "|TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
