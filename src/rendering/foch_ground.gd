extends RefCounted
## Mineral finishes woven into the existing boulevard Foch TIN. The barycentric
## vertices preserve its slope, kerbs, normals, original UVs and tile edges.
const PATH := "res://data/scenes/angers_foch_finishes.bin"
const TINT := [Color.WHITE, Color("#ab7771"), Color("#b38a80"), Color("#e3ded2"), Color("#c4bcb0")]

static func for_tile(city: String, k: Vector2i) -> Dictionary:
	if city != "angers" or k.x != 0 or k.y not in [-7, -8]:
		return {}
	if GameEdition.id() != "angers" or not FileAccess.file_exists(PATH):
		return {}
	var bytes := CityDataStore.bytes(PATH)
	if bytes.size() < 6 or bytes.slice(0, 4).get_string_from_ascii() != "FSF1":
		return {}
	var count := bytes.decode_u16(4)
	if bytes.size() < 6 + 12 * count:
		return {}
	for j in count:
		var at := 6 + 12 * j
		if bytes.decode_s16(at) != k.x or bytes.decode_s16(at + 2) != k.y:
			continue
		return _records(bytes, bytes.decode_u32(at + 8), bytes.decode_u16(at + 4))
	return {}

static func _records(bytes: PackedByteArray, at: int, count: int) -> Dictionary:
	var patches := {}
	for i in count:
		if at + 13 > bytes.size():
			return {}
		var face := bytes.decode_u16(at)
		var indices := Vector3i(bytes.decode_u16(at + 2), bytes.decode_u16(at + 4), bytes.decode_u16(at + 6))
		var size_ := bytes.decode_u16(at + 8)
		var material := bytes[at + 10]
		at += 13
		if at + 25 * size_ > bytes.size():
			return {}
		patches[face] = [indices, material, at, size_, bytes]
		at += 25 * size_
	return patches

## The topology guard discards a stale face after geometry updates.
static func draw(record: Array, t: TerrainView.Tile, face: int, m: int, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, color: Color, id: Vector2, emit: Callable) -> bool:
	var start := face * 3
	if record[1] != m or record[0] != Vector3i(t.tri[start], t.tri[start + 1], t.tri[start + 2]):
		return false
	var bytes: PackedByteArray = record[4]
	var at: int = record[2]
	var ab := b - a
	var ac := c - a
	for i in int(record[3]):
		var kind := bytes[at]
		var finish: Color = color if kind == 0 else TINT[kind]
		var surface := id
		if kind == 4:
			surface.x = RoadView.M_PAVING + float(RoadView.SIDEWALK) / 1024.0
			finish.a = 0.29
		else:
			finish.a = color.a
		var p := a + ab * bytes.decode_float(at + 1) + ac * bytes.decode_float(at + 5)
		var q := a + ab * bytes.decode_float(at + 9) + ac * bytes.decode_float(at + 13)
		var r := a + ab * bytes.decode_float(at + 17) + ac * bytes.decode_float(at + 21)
		emit.call(p, q, r, normal, finish, surface)
		at += 25
	return true
