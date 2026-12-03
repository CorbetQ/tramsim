extends RefCounted
## Foch–Haras, BD TOPO footprint, local tile key 0,-7:237. The boulevard is the first edge of this four-sided
## footprint. Local x increases from left to right as seen from across the rails.
const SOURCE_KEY := "0,-7:237"
const STONE := Color("#d5caba")
const TRIM := Color("#e8dfce")
const SHUTTER := Color("#deded6")
const IRON := Color("#3d4242")

var masonry := LineView._Geo.new()
var roof := LineView._Geo.new()
var openings := LineView._Geo.new()
var trim := LineView._Geo.new()

func build(owner: Node3D, poly: PackedVector2Array, base: float, height_m: float) -> void:
	var model := Node3D.new()
	model.name = "HarasTroisTravees"
	model.set_meta("source_building_key", SOURCE_KEY)
	var left := Vector3(poly[1].x, base, poly[1].y)
	var right := Vector3(poly[0].x, base, poly[0].y)
	var tangent := (right - left).normalized()
	model.transform = Transform3D(Basis(tangent, Vector3.UP, tangent.cross(Vector3.UP)), left)
	owner.add_child(model)
	var w := left.distance_to(right)
	var rear_left := model.transform.affine_inverse() * Vector3(poly[2].x, base, poly[2].y)
	var rear_right := model.transform.affine_inverse() * Vector3(poly[3].x, base, poly[3].y)
	var corners := [Vector3.ZERO, Vector3(w, 0, 0), rear_right, rear_left]
	for i in range(1, 4):
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		masonry.quad(a, a + Vector3.UP * 9.8, b + Vector3.UP * 9.8, b, STONE)
	_roof(w, rear_left, rear_right)
	_facade(w)
	model.scale.y = height_m / 9.8
	var light := {"tint": Color.WHITE, "vertex_color": true, "local": true}
	_batch(model, masonry, "Maconnerie", PbrMaterials.surface("facade_enduit", light), 520.0)
	_batch(model, roof, "Ardoise", PbrMaterials.surface("toiture", light), 520.0)
	var painted := StandardMaterial3D.new()
	painted.vertex_color_use_as_albedo = true
	painted.vertex_color_is_srgb = true
	painted.roughness = 0.59
	_batch(model, openings, "Ouvertures", painted, 520.0)
	_batch(model, trim, "MenuiseriesEtFers", painted, 65.0 if DayNight.low_quality else 105.0)

func _batch(parent: Node3D, g: LineView._Geo, title: String, mat: Material, distance_m: float) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = title
	mesh.mesh = g.mesh()
	mesh.material_override = mat
	mesh.visibility_range_end = distance_m
	mesh.visibility_range_end_margin = 8.0
	parent.add_child(mesh)

func _box(mesh: LineView._Geo, x: float, y: float, z: float, width: float, height_: float, depth: float, col: Color) -> void:
	mesh.box(Vector3(x, y, z), Vector3(width, height_, depth), col)

## A true gap in the facade, with visible returns and an inset sill.
func _row(w: float, lo: float, hi: float, opening_width: float, depth: float) -> void:
	var start := 0.0
	for i in 3:
		var x := w * (0.18 + i * 0.32)
		var a := x - opening_width * 0.5
		var b := x + opening_width * 0.5
		_wall(start, a, lo, hi)
		masonry.quad(Vector3(a, lo, 0), Vector3(a, hi, 0), Vector3(a, hi, -depth), Vector3(a, lo, -depth), TRIM)
		masonry.quad(Vector3(b, lo, -depth), Vector3(b, hi, -depth), Vector3(b, hi, 0), Vector3(b, lo, 0), TRIM)
		masonry.quad(Vector3(a, lo, 0), Vector3(a, lo, -depth), Vector3(b, lo, -depth), Vector3(b, lo, 0), TRIM)
		start = b
	_wall(start, w, lo, hi)

func _wall(x0: float, x1: float, y0: float, y1: float) -> void:
	masonry.quad(Vector3(x0, y0, 0), Vector3(x0, y1, 0), Vector3(x1, y1, 0), Vector3(x1, y0, 0), STONE)

func _facade(w: float) -> void:
	var shop_width := w * .236
	_row(w, 0.0, 2.85, shop_width, 0.24)
	_wall(0.0, w, 2.85, 3.80)
	_row(w, 3.80, 6.22, 1.56, 0.20)
	_wall(0.0, w, 6.22, 7.30)
	_row(w, 7.30, 8.96, 1.48, 0.20)
	_wall(0.0, w, 8.96, 9.8)
	for band in [[3.20, .09, .12], [6.97, .09, .10], [9.58, .12, .15], [9.78, .20, .26]]:
		_box(masonry, w * .5, band[0], float(band[2]) * .5, w + .08, band[1], band[2], TRIM)
	for i in 3:
		var x := w * (0.18 + i * 0.32)
		_window(x, 3.80, 6.22, 1.56, false)
		_window(x, 7.30, 8.96, 1.48, true)
		_shop(x, shop_width, i)
	# Tall stone piers frame the upper registers at both party walls.
	for x in [.17, w - .17]:
		_box(masonry, x, 6.39, .03, .32, 6.42, .07, TRIM)

func _window(x: float, lo: float, hi: float, w: float, short_window: bool) -> void:
	var h := hi - lo
	var mid := (lo + hi) * .5
	_box(openings, x, mid, -.21, w, h, .04, Color("#586977") if short_window else Color("#526164"))
	_box(masonry, x, lo - .07, .065, w + .24, .14, .26, TRIM)
	_box(masonry, x, hi + .09, .06, w + (.27 if short_window else .54), .14, .20, TRIM)
	if not short_window:
		_box(masonry, x, hi + .22, .10, w + .64, .08, .27, TRIM)
	for sign_ in [-1, 1]:
		var sash_x: float = x + sign_ * (w * .5 - .045)
		_box(openings, sash_x, mid, -.156, .075, h, .085, SHUTTER)
		var leaf_x: float = x + sign_ * (w * .5 + .31)
		_box(openings, leaf_x, mid, .063, .56, h - .025, .085, SHUTTER)
		# Two inset louvred panels per folding leaf, rails stay continuous.
		for j in 2:
			var panel_y := lo + h * (.25 + .50 * j)
			_box(trim, leaf_x, panel_y, .111, .42, h * .41, .02, Color("#abadab"))
			var louvres := 4 if short_window else 6
			for k in louvres:
				var sy := panel_y - h * .18 + float(k) * h * .36 / (louvres - 1)
				_box(trim, leaf_x, sy, .126, .42, .033, .035, SHUTTER)
	_box(openings, x, mid, -.145, .062, h, .08, SHUTTER)
	for f in [.04, .36, .65, .96]:
		_box(trim, x, lo + h * f, -.148, w, .054, .077, SHUTTER)
	# French-window ironwork on the lower sash; narrow guards on the upper row.
	var railing_height := .31 if short_window else .46
	for f in [0.0, 1.0]:
		_box(trim, x, lo + .08 + f * railing_height, .159, w + .04, .04, .07, IRON)
	for i in 9:
		_box(trim, x + w * (i / 8.0 - .5), lo + .08 + railing_height * .5, .15, .026, railing_height, .037, IRON)

func _shop(x: float, w: float, bay: int) -> void:
	var color_: Color = [Color("#252e31"), Color("#586067"), Color("#566871")][bay]
	_box(openings, x, 1.43, -.25, w, 2.86, .055, color_)
	_box(openings, x, 2.66, -.154, w, .33, .10, Color("#304253"))
	if bay == 0:
		_box(trim, x, 1.23, -.20, .036, 2.45, .05, Color("#555c5b"))
	elif bay == 1:
		for i in 16:
			_box(trim, x, .09 + .151 * i, -.198, w - .08, .02, .04, Color("#454f53"))
	else:
		# Printed window displays observed in the right bay, without copying shop advertising.
		var paper := [Color("#c0ae87"), Color("#819599"), Color("#dbc8a7"), Color("#a0917b")]
		for row in 2:
			for col in 6:
				_box(trim, x + (col - 2.5) * w * .142, .46 + .33 * row, -.204, w * .124, .26, .03, paper[(col + row * 2) % 4])
		_box(trim, x, 1.34, -.165, .047, 2.52, .08, IRON)

func _roof(w: float, rear_left: Vector3, rear_right: Vector3) -> void:
	var left := Vector3.UP * 9.8
	var right := Vector3(w, 9.8, 0)
	rear_left.y = 9.8
	rear_right.y = 9.8
	var ridge_l := left.lerp(rear_left, .48) + Vector3.UP * 2.55
	var ridge_r := right.lerp(rear_right, .48) + Vector3.UP * 2.55
	var slate := Color("#636971")
	roof.quad(left, ridge_l, ridge_r, right, slate)
	roof.quad(ridge_l, rear_left, rear_right, ridge_r, slate)
	masonry.tri(left, rear_left, ridge_l, STONE)
	masonry.tri(right, ridge_r, rear_right, STONE)
	var z0 := -0.83
	var pitch := 2.55 / absf((ridge_l.z + ridge_r.z) * .5)
	for i in 3:
		var x := w * (0.18 + i * .32)
		var bottom := 9.8 - pitch * z0
		var top := bottom + 1.32
		var end := z0 - 1.32 / pitch
		# Flat zinc dormer roof and triangular cheeks against the actual roof slope.
		roof.tri(Vector3(x - .69, bottom, z0), Vector3(x - .69, top, end), Vector3(x - .69, top, z0), slate)
		roof.tri(Vector3(x + .69, bottom, z0), Vector3(x + .69, top, z0), Vector3(x + .69, top, end), slate)
		_box(roof, x, top, (z0 + end) * .5, 1.58, .095, z0 - end + .16, slate)
		_box(openings, x, (top + bottom) * .5, z0, 1.38, 1.32, .09, Color("#929593"))
		_box(openings, x, (top + bottom) * .5, z0 + .07, .99, 1.12, .06, Color("#4b5964"))
		if i == 1:
			_box(trim, x, top - .38, z0 + .117, .98, .61, .06, Color("#d3d0c4"))
		_box(trim, x, (top + bottom) * .5, z0 + .11, .047, 1.12, .06, SHUTTER)
	# Party-wall stack visible at the southern end of the facade.
	_box(openings, w - .2, 11.46, -3.2, .40, 2.42, 1.40, Color("#a66e54"))
	_box(trim, w - .2, 12.69, -3.2, .52, .13, 1.50, Color("#79685e"))
