class_name FarcyStock
extends RefCounted
## Metric rolling stock for the standalone Angers edition. Physical modules, doorway
## centres and seating anchors come from the same corrected master as the visuals.
const MANIFEST := "res://assets/models/rolling_stock/farcy_2027/manifest.json"
static var _entries: Dictionary = {}
static var _read := false

static func entry(variant: String) -> Dictionary:
	if not GameEdition.restricted() or variant.is_empty(): return {}
	if not _read:
		_read = true
		if FileAccess.file_exists(MANIFEST):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
			if parsed is Dictionary: _entries = parsed.get("variants", {})
	return _entries.get(variant, {})

static func configure(plan: Dictionary, variant: String) -> Dictionary:
	var record := entry(variant)
	if record.is_empty() or record.modules.size() != plan.modules.size(): return plan
	var start := -0.5 * float(record.length_m)
	for i in plan.modules.size():
		var module: Dictionary = plan.modules[i]
		var length := float(record.modules[i])
		var ratio := length / float(module.length_m)
		module.length_m = length
		for window in module.get("windows", []):
			window.z0_m *= ratio
			window.z1_m *= ratio
		for roof in module.get("roof", []):
			roof.z_m *= ratio
			if roof.type == "pantograph": roof.type = "box"
		if i == int(record.panto.module):
			module.roof.append({"type":"pantograph", "z_m":length * .5, "size":[1.2,.3,2.0]})
		if module.has("bogie_z_m"): module.bogie_z_m *= ratio
		module.doors = []
		for j in record.door_centers.size():
			var center := float(record.door_centers[j]) - start
			if center <= 0.0 or center >= length: continue
			var single: bool = j in record.single_doors
			module.doors.append({"z_m":center, "width_m":.8 if single else 1.36, "leaves":1 if single else 2})
		start += length
	plan.width_m = record.width_m
	plan.length_m = record.length_m
	return plan

static func attach_seats(rig, record: Dictionary) -> void:
	var start := -0.5 * float(record.length_m)
	for i in rig.modules.size():
		var module := rig.modules[i] as Node3D
		var length := float(record.modules[i])
		if not module.has_node("PassengerInterior"):
			var anchors := Node3D.new()
			anchors.name = "PassengerInterior"
			var seats: Array[Vector3] = []
			for point in record.seats:
				var z := float(point[2]) - start
				if z >= 0.0 and z < length:
					seats.append(Vector3(point[0], point[1], z - length * .5))
			anchors.set_meta("seats", seats)
			module.add_child(anchors)
		start += length

# Saloon lights affect the articulated vehicle, including its windshield and the
# trim inside it. Restrict their influence to avoid illuminating the road below
# the car as if the floor were transparent.
const STOCK_LIGHT_LAYER := 1 << 17
static var _lens_material: StandardMaterial3D

static func mark_light_receivers(model: Node3D) -> void:
	for part in model.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).layers |= STOCK_LIGHT_LAYER

static func lamp(parent: Node3D, at: Vector3, reach: float, power: float, color: Color) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = power
	light.light_specular = .45
	light.omni_range = reach
	light.omni_attenuation = 1.15
	light.light_cull_mask = STOCK_LIGHT_LAYER
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38.0
	light.distance_fade_length = 14.0
	light.shadow_enabled = false
	light.visible = false
	parent.add_child(light)
	return light

static func install_saloon_lights(rig, light_list: Array) -> void:
	for i in rig.modules.size():
		var length := float(rig.module_lengths[i])
		var centers := [-length * .24, length * .24] if length > 6.0 else [0.0]
		for z in centers:
			# The cab has a dim task light of its own.
			if i == 0 and z < 0: continue
			if i == rig.modules.size() - 1 and z > 0: continue
			light_list.append(lamp(rig.modules[i], Vector3(0, 2.64, z), 4.1, 2.8, Color("#fff0d9")))

static func install_headlamp_glints(model: Node3D) -> Array:
	var result := []
	var lens := model.find_child("em_head_A", true, false) as MeshInstance3D
	if lens == null or lens.mesh == null: return result
	if _lens_material == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, .13, .22, .45, 1.0])
		ramp.colors = PackedColorArray([Color(1,1,1,1), Color(.96,.98,1,1), Color(.85,.91,1,.65), Color(.8,.87,1,.13), Color(.75,.8,1,0)])
		var lens_map := GradientTexture2D.new()
		lens_map.gradient = ramp
		lens_map.width = 64
		lens_map.height = 64
		lens_map.fill = GradientTexture2D.FILL_RADIAL
		lens_map.fill_from = Vector2(.5,.5)
		lens_map.fill_to = Vector2(1,.5)
		_lens_material = StandardMaterial3D.new()
		_lens_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lens_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_lens_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_lens_material.albedo_texture = lens_map
		_lens_material.albedo_color = Color(1.7,1.8,1.9)
	var quad := QuadMesh.new()
	quad.size = Vector2(.30,.30)
	quad.material = _lens_material
	var vertices := lens.mesh.get_faces()
	for side in [-1, 1]:
		var sum := Vector3.ZERO
		var forward := INF
		var count := 0
		for point in vertices:
			if point.x * side <= 0.0: continue
			sum += point
			forward = minf(forward, point.z)
			count += 1
		if count == 0: continue
		var glint := MeshInstance3D.new()
		glint.name = "OptiqueG" if side < 0 else "OptiqueD"
		glint.mesh = quad
		glint.position = sum / count
		glint.position.z = forward - .04
		glint.rotation.y = PI
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.add_child(glint)
		result.append(glint)
	return result
