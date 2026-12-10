extends SceneTree
## Capture the actual mature-tree meshes on transparent orthographic cards.
## godot --rendering-method gl_compatibility -s tools/models/props/bake_angers_impostors.gd -- OUTPUT
func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		printerr("Provide an output directory and a rendering display.")
		quit(1)
		return
	var output := str(args[0])
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	root.disable_3d = true
	var viewport := SubViewport.new()
	viewport.size = Vector2i(384,384)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = .84
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	world.environment = environment
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-63, -32, 0)
	sun.light_energy = .72
	viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	var tree := MeshInstance3D.new()
	tree.material_override = Vegetation.material().duplicate()
	tree.material_override.set_shader_parameter("wind_strength", 0.0)
	viewport.add_child(tree)
	for kind in Vegetation.species().size():
		if not Vegetation.has_impostor(kind): continue
		var cell := int(Vegetation.spec(kind).imp)
		var side := Vegetation.impostor_side(kind)
		tree.mesh = Vegetation.mesh(kind)
		for angle in 2:
			camera.size = side
			var azimuth := .4 + PI * .50 * angle
			var centre := Vector3.UP * side * .5
			camera.position = centre + Vector3(sin(azimuth), 0, cos(azimuth)) * 20.0
			camera.look_at(centre)
			for i in 2: await process_frame
			await RenderingServer.frame_post_draw
			var frame := viewport.get_texture().get_image()
			if frame.save_png(output.path_join("%d_%d.png" % [cell, angle])) != OK:
				quit(1)
				return
	viewport.free()
	quit()
