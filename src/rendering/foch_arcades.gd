extends RefCounted
## Portion de façade face au quai Foch–Maison Bleue, TSC4 Angers, bâtiment 0,-8:519.
## Les cinq sommets et la hauteur proviennent de la tuile. Les niveaux sont
## interprétés d'après les panoramas indiqués dans docs/angers-twin/foch/arcades.md.
const SOURCE_KEY := "0,-8:519"
const HEIGHT_M := 34.3
const FOOTPRINT := [
	[47.4690919634, -0.5501039411], [47.4692025798, -0.5499629885],
	[47.4691054532, -0.5498127276], [47.4689912395, -0.5499749561],
	[47.4690101252, -0.5499789454]
]
const Concrete := Color("#dcdcd5")
const Fascia := Color("#b5c5c0")
const Paint := Color("#e6e5db")
const Spandrel := Color("#8a918b")
const Glass := Color("#647982")
const Shop := Color("#344349")
const Rail := Color("#d8e0de")
const Gallery := Color("#aba597")

var walls := LineView._Geo.new()
var glazing := LineView._Geo.new()
var iron := LineView._Geo.new()

func build(site: StationIdentityView, owner: Node3D) -> void:
	var ring := PackedVector2Array()
	for ll in FOOTPRINT: ring.append(site._point(ll))
	var centre := Vector2.ZERO
	for p in ring: centre += p
	centre /= ring.size()
	var base := site.view.ground_at(Vector3(centre.x, 0, centre.y))
	var left := Vector3(ring[3].x, base, ring[3].y)
	var right := Vector3(ring[2].x, base, ring[2].y)
	var tangent := (right - left).normalized()
	var building := Node3D.new()
	building.name = "GalerieFaceAuQuai"
	building.set_meta("source_building_key", SOURCE_KEY)
	building.transform = Transform3D(Basis(tangent, Vector3.UP, tangent.cross(Vector3.UP)), left)
	var local := PackedVector2Array()
	for p in ring:
		var q := building.transform.affine_inverse() * Vector3(p.x, base, p.y)
		local.append(Vector2(q.x, q.z))
	_shell(local)
	var width_ := ring[3].distance_to(ring[2])
	_front(width_)
	_gallery_floor(width_, building.transform, site.view)
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.vertex_color_is_srgb = true
	solid.roughness = 0.84
	var glass_mat := solid.duplicate() as StandardMaterial3D
	glass_mat.roughness = 0.32
	glass_mat.metallic = 0.20
	_batch(building, walls, "BetonEtBalcons", solid, 520.0)
	_batch(building, glazing, "BaiesEtVitrines", glass_mat, 520.0)
	_batch(building, iron, "Barreaudages", solid, 70.0 if DayNight.low_quality else 125.0)
	owner.add_child(building)
	if site.view.city:
		site.view.city.replace_hangar(ring, true)
		site.view.city.add_building_obstacle(ring, base, HEIGHT_M)

func _batch(parent: Node3D, g: LineView._Geo, title: String, mat: Material, distance_: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = g.mesh()
	mi.material_override = mat
	mi.visibility_range_end = distance_
	mi.visibility_range_end_margin = 6.0
	parent.add_child(mi)

func _gallery_floor(w: float, frame: Transform3D, view: LineView) -> void:
	# Continue the stone paving under the colonnade within the measured footprint.
	# Each corner follows the terrain under it, including at the mitoyen boundary.
	var colours := [Color("#aca89d"), Color("#b5b1a7"), Color("#b3afa5"), Color("#aaa69e")]
	var front_left := .20
	var back_left := 1.37
	var columns := 24
	for row in 3:
		for col in columns:
			var points := PackedVector3Array()
			for offset in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
				var inward := float(row + offset.y) / 3.0
				var x := lerpf(lerpf(front_left, back_left, inward), w - .07, float(col + offset.x) / columns)
				var p := Vector3(x, 0, lerpf(-.09, -2.05, inward))
				p.y = view.ground_at(frame * p) - frame.origin.y + .075
				points.append(p)
			walls.quad(points[0], points[1], points[2], points[3], colours[(col * 5 + row * 3) % 4])

func _shell(poly: PackedVector2Array) -> void:
	for i in poly.size():
		if i == 2: continue # Le côté 2→3 porte la galerie ouverte et les balcons.
		var a := Vector3(poly[i].x, 0, poly[i].y)
		var b := Vector3(poly[(i + 1) % poly.size()].x, 0, poly[(i + 1) % poly.size()].y)
		walls.quad(a, b, b + Vector3.UP * HEIGHT_M, a + Vector3.UP * HEIGHT_M, Concrete)
	var triangles := Geometry2D.triangulate_polygon(poly)
	for n in range(0, triangles.size(), 3):
		var a := poly[triangles[n]]
		var b := poly[triangles[n + 1]]
		var c := poly[triangles[n + 2]]
		walls.tri(Vector3(a.x, HEIGHT_M, a.y), Vector3(b.x, HEIGHT_M, b.y), Vector3(c.x, HEIGHT_M, c.y), Color("#aaa8a1"))

## Visible face of a rectangular panel. Positive z looks onto the boulevard.
func _panel(batch: LineView._Geo, x0: float, x1: float, lo: float, hi: float, z: float, c: Color) -> void:
	batch.quad(Vector3(x0, lo, z), Vector3(x0, hi, z), Vector3(x1, hi, z), Vector3(x1, lo, z), c)

func _front(w: float) -> void:
	const gallery_h := 5.45
	const balcony_base := 14.65
	# Shop windows sit at the back of a real void behind tall, white piers.
	_panel(glazing, 1.36, w - .03, -.3, gallery_h, -2.05, Shop)
	walls.quad(Vector3(1.37, gallery_h, -2.06), Vector3(1.37, gallery_h, 0), Vector3(w, gallery_h, 0), Vector3(w, gallery_h, -2.06), Gallery)
	for i in 4:
		var start := lerpf(1.37, w - .12, i / 4.0)
		var end := lerpf(1.37, w - .12, (i + 1) / 4.0)
		var c: Color = [Color("#445459"), Color("#35454a"), Color("#303e44"), Color("#594556")][i]
		_panel(glazing, start + .16, end - .16, .34, 3.42, -1.99, c)
		_panel(glazing, start + .16, end - .16, 3.49, 4.85, -1.99, Glass)
		glazing.box(Vector3((start+end)*.5, 1.9, -1.94), Vector3(.075,3.8,.07), Shop)
	# A dark, double-height shop projects between two arcade passages.
	var shop_left := w * .57
	var shop_right := w * .87
	_panel(glazing, shop_left, shop_right, 0, gallery_h - .08, -.49, Shop)
	glazing.quad(Vector3(shop_left, 0, -2.0), Vector3(shop_left, gallery_h, -2.0), Vector3(shop_left, gallery_h, -.49), Vector3(shop_left, 0, -.49), Shop)
	glazing.quad(Vector3(shop_right, 0, -.49), Vector3(shop_right, gallery_h, -.49), Vector3(shop_right, gallery_h, -2.0), Vector3(shop_right, 0, -2.0), Shop)
	for i in 2:
		var a := lerpf(shop_left, shop_right, i / 2.0) + .16
		var b := lerpf(shop_left, shop_right, (i + 1) / 2.0) - .16
		_panel(glazing, a, b, .34, 2.72, -.45, Color("#435154"))
		_panel(glazing, a, b, 3.22, gallery_h - .18, -.45, Glass)
	for i in 4:
		var x := lerpf(.55, w - .30, i / 3.0)
		walls.box(Vector3(x, gallery_h * .5, -.43), Vector3(.48, gallery_h, .73), Paint)
		for dz in [-.12, .12]:
			iron.box(Vector3(x + dz, gallery_h * .5, -.054), Vector3(.024, gallery_h - .12, .025), Spandrel)
	# Three storeys of punched windows and solid grey-green spandrels.
	var wall_step := (balcony_base - gallery_h) / 3.0
	_panel(walls, .27, w, gallery_h, balcony_base, -.35, Paint)
	for floor_ in 3:
		var y := gallery_h + floor_ * wall_step
		for i in 5:
			var start := lerpf(.58, w - .25, i / 5.0)
			var end := lerpf(.58, w - .25, (i + 1) / 5.0)
			var x0 := start + .32
			var x1 := end - .32
			_panel(walls, x0, x1, y + .04, y + 1.07, -.31, Spandrel)
			_panel(glazing, x0, x1, y + 1.12, y + wall_step - .14, -.28, Glass)
			_panel(iron, (x0 + x1) * .5 - .026, (x0 + x1) * .5 + .026, y + 1.12, y + wall_step - .14, -.25, Rail)
	walls.box(Vector3(w * .5, gallery_h + .23, -.22), Vector3(w, .46, .42), Concrete)
	# Six horizontal balcony courses. A continuous opaque fascia and cap stay
	# legible at distance; the thin open balusters are restricted to near LOD.
	const depth := 1.36
	var step := (HEIGHT_M - balcony_base - .38) / 6.0
	_panel(walls, 1.10, w - .04, balcony_base, HEIGHT_M, -depth, Concrete)
	for level in 6:
		var y := balcony_base + level * step
		var left := 1.10
		for i in 5:
			var a := lerpf(left, w - .15, i / 5.0)
			var b := lerpf(left, w - .15, (i + 1) / 5.0)
			_panel(glazing, a + .17, b - .28, y + .12, y + step - .36, -depth + .035, Glass if (i + level) % 4 != 0 else Spandrel)
		walls.box(Vector3(w * .5 + .20, y + .13, -depth * .52), Vector3(w - .40, .26, depth), Concrete)
		walls.quad(Vector3(1.1, y, -depth), Vector3(.4, y, 0), Vector3(w, y, 0), Vector3(w, y, -depth), Gallery)
		# The continuous fascia and the parapet have different depths in the reference.
		walls.box(Vector3(w * .5 + .10, y + .41, -.16), Vector3(w - .2, .44, .23), Fascia)
		walls.box(Vector3(w * .5 + .10, y + 1.04, -.12), Vector3(w - .2, .066, .09), Rail)
		for k in 69:
			var x := lerpf(.24, w - .13, k / 68.0)
			_panel(iron, x - .016, x + .016, y + .60, y + 1.03, -.12, Rail)
	walls.box(Vector3(w * .5 + .20, HEIGHT_M - .155, -.68), Vector3(w - .40, .31, 1.36), Concrete)
	walls.quad(Vector3(1.1, HEIGHT_M - .31, -depth), Vector3(.4, HEIGHT_M - .31, 0), Vector3(w, HEIGHT_M - .31, 0), Vector3(w, HEIGHT_M - .31, -depth), Gallery)
