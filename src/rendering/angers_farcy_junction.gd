extends RefCounted
## Authoring-only patch on the Farcy terrain TIN. The shipped scene contains the
## finished triangles, including the road paint, with no overlapping decals.
const PATH := "res://data/scenes/angers_farcy_junction.json"
var faces: Dictionary
var openings: Array[PackedVector2Array] = []
var bounds: Array[Rect2] = []

static func parking_exclusions() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for row: Array in CityDataStore.document(PATH).no_parking:
		var polygon := PackedVector2Array()
		for xy: Array in row: polygon.append(Vector2(xy[0], xy[1]))
		result.append(polygon)
	return result

func _init() -> void:
	var plan: Dictionary = CityDataStore.document(PATH)
	faces = plan.faces
	for item: Array in plan.cuts:
		var polygon := PackedVector2Array()
		for xy: Array in item: polygon.append(Vector2(xy[0], xy[1]))
		openings.append(polygon)
		bounds.append(Rect2(polygon[0], Vector2.ZERO).expand(polygon[1]).expand(polygon[2]))

func draw(face: int, tile: TerrainView.Tile, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, source: int, colors: Array[Color], ids: Array[Vector2], emit: Callable) -> bool:
	var record: Array = faces.get(str(face), [])
	if record.is_empty(): return false
	for i in 3:
		if int(record[0][i]) != tile.tri[face * 3 + i]:
			push_error("Farcy junction must be rebaked for this terrain topology")
			return false
	for part: Array in record[1]:
		var surface := int(part[0])
		if surface < 0: surface = source
		var lift := RoadView.BORDURE if surface in RoadView.RAISED else 0.0
		var id := ids[surface]
		id.y = lift
		var origin := a + Vector3.UP * lift
		var p := origin + (b-a)*float(part[1]) + (c-a)*float(part[2])
		var q := origin + (b-a)*float(part[3]) + (c-a)*float(part[4])
		var r := origin + (b-a)*float(part[5]) + (c-a)*float(part[6])
		emit.call(p, q, r, normal, colors[surface], id)
	return true

## Remove the old kerb walls and the generic paint exactly at the patch boundary.
func outside(a: Vector3, b: Vector3, c: Vector3) -> Array:
	var rect := Rect2(Vector2(a.x,a.z), Vector2.ZERO).expand(Vector2(b.x,b.z)).expand(Vector2(c.x,c.z))
	var polygons := [PackedVector3Array([a,b,c])]
	for i in openings.size():
		if not bounds[i].intersects(rect, true): continue
		var remainder := []
		for poly in polygons: remainder.append_array(TerrainClip.subtract(poly,openings[i]))
		polygons = remainder
		if polygons.is_empty(): break
	return polygons
