extends RefCounted
## Registration of the street finishes prepared by tools/import/angers_corridor_surfaces.py.
const FOLDER := "res://assets/textures/angers_2027/"
static var _grid: Vector4
static var _first: Vector2i
static var _atlas: Texture2D
static var _lookup: Texture2D
static var _asphalt: Texture2D
static var _rail_details: Texture2D
static var _atlas_pixels: Image
static var _lookup_pixels: Image

static func _load() -> void:
	if _atlas != null: return
	_asphalt = load(FOLDER + "enrobe.webp")
	_rail_details = load(FOLDER + "voie_detail.webp")
	var plan: Dictionary = CityDataStore.document(FOLDER + "raccords_voirie.json")
	_first = Vector2i(plan.first_cell[0], plan.first_cell[1])
	_grid = Vector4(plan.cell_m, plan.border_m, plan.slot_px, plan.pixels_per_m)
	_lookup = load(FOLDER + "raccords_index.png")
	_atlas = load(FOLDER + "raccords_voirie.png")

static func apply(material: ShaderMaterial, city := false) -> void:
	_load()
	material.set_shader_parameter("angers_city", city)
	material.set_shader_parameter("street_first_cell", Vector2(_first))
	material.set_shader_parameter("street_grid", _grid)
	material.set_shader_parameter("street_index", _lookup)
	material.set_shader_parameter("street_coverage", _atlas)
	material.set_shader_parameter("street_asphalt", _asphalt)
	material.set_shader_parameter("rail_detail_atlas", _rail_details)

static func city_frame(city: CityScene) -> Vector3:
	if city == null: return Vector3(0, 0, 1)
	return Vector3(city.position.x, city.position.z, city.scale.x)

## The CPU reads the same raster during scene authoring to cut the curb and
## exclude grass instances where a solid pavement actually crosses.
static func paved_at(xz: Vector2) -> bool:
	_load()
	if _lookup_pixels == null:
		_lookup_pixels = _lookup.get_image()
		_atlas_pixels = _atlas.get_image()
	var cell := Vector2i((xz / _grid.x).floor())
	var address := cell - _first
	if not Rect2i(Vector2i.ZERO, _lookup_pixels.get_size()).has_point(address): return false
	var slot := _lookup_pixels.get_pixelv(address)
	if slot.b < .25: return false
	var pixel := Vector2(roundf(slot.r * 255), roundf(slot.g * 255)) * (_grid.z * .5)
	var pixels_m := _grid.w * .5 if slot.b > .75 else _grid.w
	pixel += (xz - Vector2(cell) * _grid.x + Vector2.ONE * _grid.y) * pixels_m
	var surface := _atlas_pixels.get_pixelv(Vector2i(pixel.floor()))
	return maxf(surface.r, surface.b) > .5
