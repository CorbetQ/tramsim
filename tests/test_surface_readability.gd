extends SceneTree
## Régression de rendu : les joints des matériaux structurés ne doivent pas être mélangés avec une
## seconde grille tournée. Le shader de production est exercé sur un motif déterministe ; ce test ne
## prétend mesurer ni le réalisme ni les performances Android. Nécessite un affichage OpenGL/Vulkan.
var failures := 0
var output := ""

func check(ok: bool, message: String) -> void:
	if ok: print("ok: ", message)
	else:
		failures += 1
		printerr("ECHEC: ", message)

func _init() -> void:
	_run.call_deferred()

func difference(a: Image, b: Image) -> float:
	var error := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y); var q := b.get_pixel(x, y)
			error += (p.r - q.r) * (p.r - q.r) + (p.g - q.g) * (p.g - q.g) + (p.b - q.b) * (p.b - q.b)
	return error / float(a.get_width() * a.get_height() * 3)

func texture_array(image: Image) -> Texture2DArray:
	var array := Texture2DArray.new()
	check(array.create_from_images([image]) == OK, "tableau de texture témoin construit")
	return array

func render_case(viewport: SubViewport, material: ShaderMaterial, quality: int, rotation_mix: float, name_: String) -> Image:
	material.set_shader_parameter("pbr_tex_quality", quality)
	var mask := PackedFloat32Array(); mask.resize(PbrMaterials.N_LAYERS); mask.fill(rotation_mix)
	material.set_shader_parameter("pbr_layer_repeat_mix", mask)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if output != "": image.save_png(output.path_join(name_ + ".png"))
	return image

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP surface_readability : rendu réel requis")
		quit(0); return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		output = args[0]; DirAccess.make_dir_recursive_absolute(output)
	var viewport := SubViewport.new(); viewport.size = Vector2i(256, 256)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true; root.add_child(viewport)
	var camera := Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0; camera.position = Vector3(0, 0, 2)
	viewport.add_child(camera); camera.make_current()
	var mesh := MeshInstance3D.new(); var quad := QuadMesh.new(); quad.size = Vector2(2, 2)
	mesh.mesh = quad; viewport.add_child(mesh)
	var material := ShaderMaterial.new(); var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://src/rendering/shaders/pbr_textures.gdshaderinc"
void fragment() {
	// Domaine témoin hors du zéro de bruit macro : à l’origine, le mélange serait nul et le test aveugle.
	vec2 uvm = UV * 2.0 + vec2(24.1, 0.0);
	vec3 ratio, nts, orm;
	pbr_tex_sample(0, uvm, dFdx(uvm), dFdy(uvm), ratio, nts, orm);
	ALBEDO = ratio;
}
"""
	material.shader = shader; mesh.material_override = material
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var joint := x % 32 < 3 or y % 16 < 3
			image.set_pixel(x, y, Color(0.28, 0.3, 0.32) if joint else Color(0.75, 0.7, 0.58))
	image.generate_mipmaps()
	material.set_shader_parameter("pbr_albedo_tex", texture_array(image))
	var normal := Image.create(128, 128, true, Image.FORMAT_RGBA8); normal.fill(Color(0.5, 0.5, 1))
	material.set_shader_parameter("pbr_normal_tex", texture_array(normal))
	var orm := Image.create(128, 128, true, Image.FORMAT_RGBA8); orm.fill(Color(1, 0.8, 0))
	material.set_shader_parameter("pbr_orm_tex", texture_array(orm))
	var means := PackedVector3Array(); means.resize(PbrMaterials.N_LAYERS); means.fill(Vector3.ONE)
	var info := PackedVector4Array(); info.resize(PbrMaterials.N_LAYERS); info.fill(Vector4(1, 0.8, 1, 1))
	material.set_shader_parameter("pbr_layer_mean", means); material.set_shader_parameter("pbr_layer_info", info)
	var reference := await render_case(viewport, material, 1, 0, "reference_single_sample")
	var structured := await render_case(viewport, material, 2, 0, "structured_corrected")
	var blended := await render_case(viewport, material, 2, 1, "legacy_rotated_blend")
	var corrected_error := difference(reference, structured)
	var legacy_error := difference(reference, blended)
	check(corrected_error < 0.000001, "joints structurés conservés : MSE %.8f" % corrected_error)
	check(legacy_error > 0.0005, "témoin détecte le dédoublement de grille : MSE %.8f" % legacy_error)
	for id in ["dallage", "paves_granit", "toiture", "facade_tuffeau", "facade_brique", "beton_banche"]:
		var surface := PbrMaterials.surface(id)
		var mask: PackedFloat32Array = surface.get_shader_parameter("pbr_layer_repeat_mix")
		check(mask.size() == PbrMaterials.N_LAYERS and mask[PbrMaterials.layer_of(id)] == 0.0, id + " : rotation exclue dans le matériau réel")
	for id in ["enrobe", "gazon", "sol_nu", "ballast"]:
		var surface := PbrMaterials.surface(id)
		var mask: PackedFloat32Array = surface.get_shader_parameter("pbr_layer_repeat_mix")
		check(mask.size() == PbrMaterials.N_LAYERS and mask[PbrMaterials.layer_of(id)] == 1.0, id + " : anti-répétition conservée")
	if output != "":
		var report := FileAccess.open(output.path_join("measurements.json"), FileAccess.WRITE)
		report.store_string(JSON.stringify({"renderer": VisualEffects.renderer(), "image_size": [256, 256],
			"structured_mse": corrected_error, "legacy_blend_mse": legacy_error,
			"description": "Production texture sampler rendered against a deterministic mortar pattern; not a device performance benchmark."}, "  "))
	viewport.queue_free(); await process_frame
	print("TOTAL_ECHECS|%d" % failures); quit(1 if failures else 0)
