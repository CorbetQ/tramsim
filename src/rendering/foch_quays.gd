extends RefCounted
## Foch street shelters. All positions are relative to the two OSM platform ways
## and their six roof polygons. See docs/angers-twin/foch/quais.md.

const PAIRS := {190452611: 190452612, 190452612: 190452611, 190452800: 190452801, 190452801: 190452800}
const FRAME := Color("#343c41")
const ALUMINIUM := Color("#afbabd")
const CURB := Color("#cbc9bb")

static func center(pts: Array) -> Vector2:
	var middle := Vector2.ZERO
	for point in pts:
		middle += Vector2(point[0], point[1])
	return middle / pts.size()

static func boarding_direction(platforms: Array, way: int) -> Vector2:
	# The mission graph can split a rail mid-platform. Its nearest endpoint is
	# not a reliable transverse direction; both platform edges are mapped here.
	if not PAIRS.has(way) or GameEdition.id() != "angers": return Vector2.ZERO
	var centers := {}
	for pf in platforms:
		centers[int(pf.osm_way)] = center(pf.pts)
	if not centers.has(way) or not centers.has(PAIRS[way]): return Vector2.ZERO
	return (Vector2(centers[PAIRS[way]]) - Vector2(centers[way])).normalized()

static func boarding_edge(poly: PackedVector2Array, facing: Vector2) -> int:
	# Ignore the ends of the narrow platform, including where mission polygons
	# begin at a different vertex than their free-roam equivalents.
	var longest := 0.0
	for i in poly.size():
		longest = maxf(longest, poly[i].distance_to(poly[(i + 1) % poly.size()]))
	var best := -INF
	var index := -1
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < longest * .5: continue
		var distance_ := a.lerp(b, .5).dot(facing)
		if distance_ > best:
			best = distance_
			index = i
	return index

static func edges(site: StationIdentityView, owner: Node3D, top: PackedVector3Array, poly: PackedVector2Array, facing: Vector2, detail: LineView._Geo) -> void:
	var edge := boarding_edge(poly, facing)
	var back := boarding_edge(poly, -facing)
	var a := top[edge]
	var b := top[(edge + 1) % top.size()]
	var t := (poly[(edge + 1) % poly.size()] - poly[edge]).normalized()
	var inset := Vector2(-t.y, t.x)
	if inset.dot(facing) > 0.0: inset = -inset
	var inward := Vector3(inset.x, 0, inset.y)
	# Both bands follow the full slope of the rail-facing edge. Keeping the
	# offsets perpendicular prevents the tactile strip thinning at either end.
	detail.quad(a + Vector3.UP * .007, b + Vector3.UP * .007, b + inward * .18 + Vector3.UP * .007, a + inward * .18 + Vector3.UP * .007, CURB)
	var tactile := LineView._Geo.new()
	var end_trim := .04 / a.distance_to(b)
	var p := a.lerp(b, end_trim) + inward * .48 + Vector3.UP * .012
	var q := b.lerp(a, end_trim) + inward * .48 + Vector3.UP * .012
	var w := .42
	tactile.quad(p, q, q + inward * w, p + inward * w, Color.WHITE)
	var length_ := poly[edge].distance_to(poly[(edge + 1) % poly.size()])
	tactile.uv = PackedVector2Array([Vector2.ZERO, Vector2(length_, 0), Vector2(length_, w), Vector2.ZERO, Vector2(length_, w), Vector2(0, w)])
	var band := site._mesh(owner, tactile, site._foch_tactile, 230.0)
	band.name = "Tactile_%d" % owner.get_child_count()
	# Roadside protection terminates before the ramps. No duplicate fence on
	# the track centreline from the old manually centred furniture record.
	a = top[back]
	b = top[(back + 1) % top.size()]
	var southwest := a if a.x < b.x else b
	var northeast := b if a.x < b.x else a
	_planting(detail, southwest.lerp(northeast, .35), southwest.lerp(northeast, .70), -inward)
	var inner := (b - a).normalized()
	var inside := -inward * .10
	a += inner * 2.0 + inside
	b += inside - inner * 2.0
	var bays := maxi(1, roundi(a.distance_to(b) / 2.25))
	for i in bays + 1:
		site._pole(detail, a.lerp(b, float(i) / bays), 1.06, .034, FRAME)
	for h in [.32, .68, 1.02]:
		site._beam(detail, a + Vector3.UP * h, b + Vector3.UP * h, .041, .045, FRAME)

static func _planting(g: LineView._Geo, a: Vector3, b: Vector3, inside: Vector3) -> void:
	# Two approx. 7 m troughs. On both georeferenced orthophotos the strip of
	# vegetation occupies the central third, between shelter and clear approach.
	var soil := Color("#4b4439")
	var wall := Color("#454b47")
	var foliage := [Color("#44583c"), Color("#62754c"), Color("#546c40"), Color("#66784e")]
	for part in 2:
		var start := a.lerp(b, .50 * part + .008) + inside * .16
		var end := a.lerp(b, .50 * part + .495) + inside * .16
		var width := inside * .53
		var lip := Vector3.UP * .28
		g.quad(start, end, end + lip, start + lip, wall)
		g.quad(end + width, start + width, start + width + lip, end + width + lip, wall)
		g.quad(start + width, start, start + lip, start + width + lip, wall)
		g.quad(end, end + width, end + width + lip, end + lip, wall)
		g.quad(start + lip, end + lip, end + width + lip, start + width + lip, soil)
		var bays := ceili(start.distance_to(end) / .48)
		# Adjacent faceted sections share a crest, with small irregularities in
		# width and height so the low planted hedge catches the light.
		var last_crown := Vector3.ZERO
		for i in bays + 1:
			var p := start.lerp(end, float(i) / bays) + lip
			var crown := p + inside * (.26 + .061 * sin(i * 2.7 + part)) + Vector3.UP * (.19 + .083 * sin(i * 1.67 + part))
			if i > 0:
				var previous := start.lerp(end, float(i - 1) / bays) + lip
				g.quad(previous + inside * .025, p + inside * .025, crown, last_crown, foliage[(i + part) % foliage.size()])
				g.quad(last_crown, crown, p + width - inside * .025, previous + width - inside * .025, foliage[(i + 2 + part) % foliage.size()])
			if i == 0 or i == bays:
				g.tri(p + inside * .025, p + width - inside * .025, crown, foliage[0])
			last_crown = crown

static func shelter(site: StationIdentityView, owner: Node3D, profile: Dictionary, model: Dictionary, footprint: PackedVector2Array, facing: Vector2) -> void:
	var f := site._frame(footprint)
	var c: Vector2 = f.c
	var rear: Vector2 = f.n
	if rear.dot(facing) > 0.0: rear = -rear
	var t := Vector2(rear.y, -rear.x)
	var basis := Basis(Vector3(t.x, 0, t.y), Vector3.UP, Vector3(rear.x, 0, rear.y))
	var length_: float = f.length
	var width: float = f.width
	var roof := 2.54
	var frame := LineView._Geo.new()
	var glass := LineView._Geo.new()
	var floor_y := site._floor(c, profile)
	var grade := (site._floor(c + t * length_ * .45, profile) - site._floor(c - t * length_ * .45, profile)) / (length_ * .90)
	var world := func(x: float, y: float, z: float) -> Vector3:
		return Vector3(c.x, floor_y, c.y) + basis * Vector3(x, y + grade * x, z)
	var rear_z := width * .39
	var half := length_ * .47
	# Reuse the surveyed polygon, even if its sides are slightly skewed.
	var tris := Geometry2D.triangulate_polygon(footprint)
	for i in range(0, tris.size(), 3):
		var triangle := PackedVector3Array()
		for j in 3:
			var p := footprint[tris[i + j]]
			triangle.append(Vector3(p.x, floor_y + roof + grade * (p-c).dot(t), p.y))
		frame.tri(triangle[0], triangle[1], triangle[2], FRAME)
	for i in footprint.size():
		var a := footprint[i]
		var b := footprint[(i + 1) % footprint.size()]
		site._beam(frame, Vector3(a.x, floor_y + roof - .094 + grade * (a-c).dot(t), a.y), Vector3(b.x, floor_y + roof - .094 + grade * (b-c).dot(t), b.y), .10, .19, FRAME)
	# Square uprights, cantilever shoes, tinted back glazing and one glazed
	# windbreak; the opposite side stays open for boarding.
	for i in 4:
		var x := lerpf(-half, half, i / 3.0)
		frame.box_basis(world.call(x, roof*.48, rear_z), Vector3(.085, roof*.96, .105), basis, FRAME)
		site._beam(frame, world.call(x, roof-.38, rear_z), world.call(x, roof-.12, -width*.24), .055, .065, FRAME)
		frame.box_basis(world.call(x, .064, rear_z), Vector3(.15,.128,.16), basis, FRAME)
	glass.quad(world.call(-half,.18,rear_z), world.call(half,.18,rear_z), world.call(half,roof-.18,rear_z), world.call(-half,roof-.18,rear_z), Color.WHITE)
	glass.quad(world.call(-half,.18,rear_z), world.call(-half,.18,-width*.30), world.call(-half,roof-.18,-width*.30), world.call(-half,roof-.18,rear_z), Color.WHITE)
	for h in [.18, roof-.18]:
		site._beam(frame, world.call(-half,h,rear_z), world.call(half,h,rear_z), .035,.044,FRAME)
		site._beam(frame, world.call(-half,h,rear_z), world.call(-half,h,-width*.30), .035,.044,FRAME)
	# White collision markers are single flat diamonds, on both viewing sides
	# of the transparent back wall. Batch into the opaque frame.
	for i in floori(2.0 * half / .24):
		var x := -half + .15 + i * .24
		for z in [rear_z - .008, rear_z + .008]:
			frame.quad(world.call(x-.021,1.36,z), world.call(x,1.386,z), world.call(x+.021,1.36,z), world.call(x,1.334,z), Color("#e0e6df"))
	# Brushed-metal seat pan and backrest fitted between the uprights.
	var seat_x := -length_ * .19
	var seat_z := rear_z - .37
	frame.box_basis(world.call(seat_x,.50,seat_z), Vector3(2.12,.07,.39), basis, ALUMINIUM)
	frame.box_basis(world.call(seat_x,.77,seat_z+.18), Vector3(2.12,.18,.045), basis, ALUMINIUM)
	for leg in [-.76,.76]:
		site._beam(frame, world.call(seat_x+leg,.03,rear_z-.13), world.call(seat_x+leg,.48,seat_z-.11), .065,.065,FRAME)
		site._beam(frame, world.call(seat_x+leg,.22,rear_z-.21), world.call(seat_x+leg,.77,seat_z+.18), .045,.046,FRAME)
	# Glazed information case recessed in the rear wall. Generic extra ticket/
	# LED pairs used to repeat at the end of every adjoining canopy.
	var case_x := length_*.21
	frame.box_basis(world.call(case_x,1.17,rear_z-.04), Vector3(1.09,2.24,.17), basis, FRAME)
	frame.box_basis(world.call(case_x,1.38,rear_z-.135), Vector3(.89,1.43,.018), basis, Color("#ced5c8"))
	for i in 5:
		frame.box_basis(world.call(case_x-.04,1.82-i*.16,rear_z-.153), Vector3(.67,.023,.012), basis, Color("#657879"))
	for side in [-1,1]:
		var label := Label3D.new()
		label.font = UiTheme.font(true)
		label.text = profile.name
		label.font_size = 56
		label.pixel_size = .0028
		label.outline_size = 0
		label.modulate = Color("#f2f1e8")
		label.basis = basis if side == 1 else basis.rotated(Vector3.UP, PI)
		label.position = world.call(0,roof-.10,side*(width*.50+.072))
		label.visibility_range_end = 110.0
		owner.add_child(label)
	var opaque := site._mesh(owner, frame, site._metal, 280.0)
	opaque.name = "Abribus_%d" % int(model.source_osm_way)
	site._mesh(owner, glass, site._glass, 190.0)
