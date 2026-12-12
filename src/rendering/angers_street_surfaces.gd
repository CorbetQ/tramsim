extends RefCounted
## Registration of the street finishes prepared by tools/import/angers_corridor_surfaces.py.
const FOLDER := "res://assets/textures/angers_2027/"
static var _grid: Vector4
static var _first: Vector2i
static var _atlas: Texture2D
static var _lookup: Texture2D
static var _paint_groups: Texture2D
static var _road_axes: Texture2D
static var _road_axis_grid: Vector4
static var _asphalt: Texture2D
static var _rail_details: Texture2D
static var _atlas_pixels: Image
static var _lookup_pixels: Image

static func _load() -> void:
	if _atlas != null: return
	_asphalt = load(FOLDER + "enrobe.webp")
	_road_axes = load(FOLDER + "axes_chaussees.png")
	_paint_groups = load(FOLDER + "traversee_axes.png")
	var road_setting: Dictionary = CityDataStore.document(FOLDER + "axes_chaussees.json")
	_road_axis_grid = Vector4(road_setting.origin_m[0], road_setting.origin_m[1],
		road_setting.metres_per_texel, road_setting.half_width_range)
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
	material.set_shader_parameter("road_axes", _road_axes)
	material.set_shader_parameter("paint_groups", _paint_groups)
	material.set_shader_parameter("road_axis_grid", _road_axis_grid)
	material.set_shader_parameter("rail_detail_atlas", _rail_details)

static func city_frame(city: CityScene) -> Vector3:
	if city == null: return Vector3(0, 0, 1)
	return Vector3(city.position.x, city.position.z, city.scale.x)

## At the south end of Létanduère bridge the two surveyed zebra crossings
## meet the outside shoulders 13–16 cm below the baked bed. Taper the outer
## asphalt to the existing road. Positions here use the geographic city frame.
static func gares_shoulder(p: Vector3, outward: Vector3, city: CityScene) -> Vector3:
	var xz := Vector2((p.x-city.position.x)/city.scale.x,p.z-city.position.z)
	var delta := xz - Vector2(-99.95,-2255.5) # midpoint of the two TGR rectangles
	var axis := Vector2(.128,.992).normalized()
	var along := absf(delta.dot(axis))
	var across := absf(delta.dot(Vector2(-axis.y,axis.x)))
	if along >= 12.0 or across >= 6.4: return p
	if not paved_at(xz): return p
	var grade := p.y-city.height_at(p)
	if grade < .015 or grade > .24: return p
	var blend := (1.-smoothstep(5.5,12.,along))*(1.-smoothstep(4.5,6.4,across))
	var toe := p + outward*.72*blend
	var at := Vector2((toe.x-city.position.x)/city.scale.x,toe.z-city.position.z)
	if not paved_at(at): toe = p
	toe.y = lerpf(p.y,city.height_at(toe)+.004,blend)
	return toe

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
