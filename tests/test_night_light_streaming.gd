extends SceneTree
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("ok: ", message)
	else: failures += 1; printerr("ECHEC: ", message)

func _initialize() -> void: _run.call_deferred()

func _tile(parent: Node3D) -> Node3D:
	var tile := Node3D.new(); tile.position = Vector3(20, 0, 30); parent.add_child(tile)
	tile.add_child(StreetProps.instances(StreetProps.HALO, [Transform3D.IDENTITY]))
	return tile

func _run() -> void:
	StreetProps.halo_sets.clear(); StationShelters.lights.clear()
	var view := Node3D.new(); root.add_child(view)
	var lights := NightLights.new(); lights.view = view; view.add_child(lights); lights.set_process(false)
	var tile := _tile(view)
	lights._scan()
	var position_ := Vector3(20, NightLights.LAMP_H, 30)
	check(lights.sources.size() == 1 and lights.sources[0].is_equal_approx(position_), "loaded tile contributes its transformed lamp position")
	StreetProps.halo_sets.append(weakref(tile.get_child(0)))
	lights._scan()
	check(lights.sources.size() == 1 and StreetProps.halo_sets.size() == 1, "duplicate weak registrations cannot duplicate lights")
	view.remove_child(tile); lights._scan()
	check(lights.sources.is_empty() and lights._known.is_empty(), "detached tile immediately leaves next source scan even if cached alive")
	view.add_child(tile); lights._scan()
	check(lights.sources.size() == 1 and lights.sources[0].is_equal_approx(position_), "cached tile can be attached again without losing its lamp")
	tile.queue_free(); await process_frame; lights._scan()
	check(lights.sources.is_empty() and StreetProps.halo_sets.is_empty(), "eviction releases source positions and dead weak references")
	StationShelters.lights.append(Vector3(100, 4, 100))
	var revisits_ok := true
	for i in 4:
		tile = _tile(view); lights._scan()
		if lights.sources.size() != 2 or lights._known.size() != 1: revisits_ok = false
		tile.queue_free(); await process_frame; lights._scan()
		if lights.sources.size() != 1 or not lights._known.is_empty() or not StreetProps.halo_sets.is_empty(): revisits_ok = false
	check(revisits_ok, "four load/evict/revisit cycles retain only current sources and one shelter lamp")
	StationShelters.lights.clear(); lights._scan()
	check(lights.sources.is_empty(), "reset shelter data cannot leave stale light positions")
	var unrelated := Node3D.new(); root.add_child(unrelated)
	tile = _tile(unrelated); lights._scan()
	check(lights.sources.is_empty(), "another view's live tiles do not illuminate this view")
	unrelated.queue_free(); view.queue_free(); await process_frame
	print("CHECKS|", checks, "|TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)
