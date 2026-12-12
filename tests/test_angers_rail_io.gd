extends SceneTree
## Replay rapid view changes with large shipping assets. Run under a graphical
## renderer (xvfb + GL is sufficient) to exercise background mesh loading.
const NORTH := ["osm:246328258:1", "osm:677703901:3"]
const SOUTH := ["osm:890151132:0", "osm:890151133:0"]
const ORIGIN := Vector3.ZERO
const DISTANT := Vector3(1500,0,0)
var errors := 0

func _init() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		printerr(message)

func _test_view() -> LineView:
	var view := LineView.new()
	root.add_child(view)
	view.stream_tracks = true
	view.baked_infrastructure = true
	view.net = NetworkLoader.new()
	view.net.meta.id = "angers_libre"
	view.view_distance = 100
	for id: String in NORTH + SOUTH:
		var parent := Node3D.new()
		view.add_child(parent)
		view.sectors[id] = parent
		view.sector_bounds[id] = AABB(ORIGIN if id in NORTH else DISTANT,Vector3.ONE)
	return view

func _drive_until_resident(view: LineView, center: Vector3, ids: Array) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		view.update_sectors(center)
		if ids.all(func(id): return view._track_nodes.has(id)): return
		await process_frame
	_check(false,"Timed out while loading track sectors " + str(ids))

func _run() -> void:
	root.disable_3d = true
	var view := _test_view()
	view._priority_track = NORTH[0]
	view.update_sectors(ORIGIN)
	if DisplayServer.get_name() == "headless":
		# Dummy cannot allocate the mesh RIDs of multiple readers safely.
		view.warm_track_sectors(ORIGIN)
		_check(view._track_nodes.has(NORTH[0]) and view._track_nodes.has(NORTH[1]),"Headless preparation did not produce both rail sectors")
	else:
		_check(view._track_nodes.is_empty() and view._rail_reads.size() == LineView.MAX_RAIL_READS,"Driving blocked on cold sector IO")
		view._priority_track = SOUTH[1]
		await _drive_until_resident(view,DISTANT,SOUTH)
		_check(view._track_nodes.size() == SOUTH.size() and view._discarded_rail_reads == NORTH.size(),"Old location attached after a teleport")
		_check(view.track_stream_metrics().pending == 0,"Completed requests remain queued")
		# Explicit asset preparation during an ongoing graphical read must be
		# balanced and immediately return the real geometry to its caller.
		view._priority_track = NORTH[0]
		view.update_sectors(ORIGIN)
		view.warm_track_sectors(ORIGIN)
		_check(view._rail_reads.is_empty() and view._track_nodes.has(NORTH[0]) and view._track_nodes.has(NORTH[1]),"Preparation failed to consume the pending reads")
		# Close with in-flight reads. A subsequent session can request precisely
		# the same paths while callbacks release the previous session's claims.
		view._priority_track = SOUTH[0]
		view.update_sectors(DISTANT)
		_check(not view._rail_reads.is_empty(),"Missing pending read before shutdown")
		view.free()
		view = _test_view()
		view._priority_track = SOUTH[0]
		await _drive_until_resident(view,DISTANT,SOUTH)
		for id: String in SOUTH:
			var sector: Node3D = view._track_nodes[id]
			_check(sector.get_node_or_null("Plateforme") is MeshInstance3D,"Re-entry did not restore real rail geometry")
		_check(view.track_stream_metrics().failed_reads == 0,"Errors reading after immediate re-entry")
	view.free()
	await CityScene.drain_background_jobs(self)
	_check(LineView.AngersMap._retired_reads.is_empty(),"Abandoned rail reads were not drained")
	print("ANGERS_RAIL_IO errors=",errors)
	quit(1 if errors else 0)
