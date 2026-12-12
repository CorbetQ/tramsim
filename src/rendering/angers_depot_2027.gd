extends RefCounted
## Raymond-Perron workshop details compiled with the surveyed depot scene.
const FRAME := Color("#b7c1bc", .41)
const STEEL := Color("#397448", .41)
const LIGHT := Color("#ebf5f4", .14)
const WHITE := Color("#e0e0d0", .41)

static func roof_opening(site: StationIdentityView, owner: Node3D, roof: LineView._Geo,
		polygon: PackedVector2Array, oval: PackedVector2Array, height_: float) -> void:
	var glass := LineView._Geo.new()
	var frame := site._frame(polygon)
	var center: Vector2 = frame.c
	var index := Geometry2D.triangulate_polygon(polygon)
	for i in range(0, index.size(), 3):
		var tri := PackedVector3Array()
		for j in 3: tri.append(site._v(polygon[index[i+j]], height_))
		for part: PackedVector3Array in TerrainClip.subtract(tri, oval):
			for j in range(1, part.size() - 1):
				glass.tri(part[0], part[j], part[j+1], Color.WHITE)
	var glazing := StandardMaterial3D.new()
	glazing.albedo_color = Color(.66, .84, .90, .28)
	glazing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	glazing.cull_mode = BaseMaterial3D.CULL_DISABLED
	glazing.roughness = .28
	var canopy := site._mesh(owner, glass, glazing, 450)
	canopy.name = "VerriereOculus"
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in oval.size():
		var a := site._v(oval[i], height_)
		var b := site._v(oval[(i+1) % oval.size()], height_)
		site._beam(roof, a, b, .34, .27, FRAME)
		site._beam(roof, a + Vector3.UP*.78, b + Vector3.UP*.78, .22, .18, FRAME)
		site._beam(roof, a, b + Vector3.UP*.78, .10, .10, FRAME)
	var tangent: Vector2 = frame.t
	var lateral: Vector2 = frame.n
	var beams := Geometry2D.convex_hull(oval)
	var border := [polygon, beams]
	var cell := 3.2
	for u in range(floori(frame.lo.x / cell), ceili(frame.hi.x / cell)):
		for v in range(floori(frame.lo.y / cell), ceili(frame.hi.y / cell)):
			var a := center + tangent * (u * cell) + lateral * (v * cell)
			var b := a + tangent * cell
			var c := a + lateral * cell
			for line in [[a,b], [a,c], [b,c]]:
				# Keep every member on the glazed ring, with no chords across the oculus.
				var valid := true
				for t in [0., .25, .5, .75, 1.]:
					var p: Vector2 = line[0].lerp(line[1],t)
					if not Geometry2D.is_point_in_polygon(p,border[0]) or Geometry2D.is_point_in_polygon(p,border[1]):
						valid = false
						break
				if valid: site._beam(roof, site._v(line[0],height_-.16), site._v(line[1],height_-.16), .07, .10, FRAME)

static func facade(site: StationIdentityView, shell: LineView._Geo, details: LineView._Geo, polygon: PackedVector2Array,
		portals: TrackView.KeepOut, base: float, height_: float, workshop: bool) -> void:
	var winding := -1.0 if Geometry2D.is_polygon_clockwise(polygon) else 1.0
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i+1) % polygon.size()]
		var along := (b - a).normalized()
		var inward := Vector2(-along.y, along.x) * winding
		var count := maxi(1, ceili(a.distance_to(b) / 1.35))
		var open := PackedByteArray()
		open.resize(count)
		for k in count:
			open[k] = int(portals.blocked(a.lerp(b, (k+.5)/count)))
		var portal_front := 1 in open
		var top := base+height_-.42
		for k in count:
			var u := a.lerp(b, float(k)/count)
			var v := a.lerp(b, float(k+1)/count)
			var portal := open[k] != 0
			# The workshop has turquoise glazed bays, silver side cladding
			# and horizontal ribbon windows on the closed elevations.
			var tone := float(posmod(i*43+k*17,11)) / 10.0
			var panel := Color("#398f9e", .41).lerp(Color("#6aafb7", .41), tone*.48)
			var silver := Color("#a1aab0", .41).lerp(Color("#d1d2c8", .41), tone*.34)
			var wall := panel if portal_front else silver
			var bottom := base+4.85 if portal else base+.02
			var window_lo := maxf(bottom,base+2.35)
			var window_hi := minf(top,base+(7.25 if portal_front else 6.35))
			_face(site,shell,u,v,bottom,window_lo,wall)
			_face(site,shell,u,v,window_lo,window_hi,panel.darkened(.20) if portal_front else Color("#4b696b", .41).lerp(panel,tone*.25))
			_face(site,shell,u,v,window_hi,top,wall)
			var outer := -inward*.04
			if not portal or (k > 0 and open[k-1] != open[k]):
				site._beam(details,site._v(u+outer,bottom),site._v(u+outer,top),.065,.085,FRAME)
			for crossbar in [window_lo, window_hi]:
				site._beam(details,site._v(u+outer,crossbar),site._v(v+outer,crossbar),.045,.055,FRAME)
			if portal:
				site._beam(details,site._v(u+outer,bottom-.035),site._v(v+outer,bottom-.035),.16,.19,WHITE)
		# Rounded metallic fascia cap over the facade.
		var profile := [Vector2(0,-.58),Vector2(.23,-.33),Vector2(.27,-.13),Vector2(.16,.035),Vector2(-.02,.08)]
		for k in range(profile.size()-1):
			var lower: Vector2 = profile[k]
			var upper: Vector2 = profile[k+1]
			var tone := Color("#929eaa", .41).lerp(Color("#d1d5d4", .41), float(k)/3.)
			details.quad(site._v(a-inward*lower.x,base+height_+lower.y), site._v(b-inward*lower.x,base+height_+lower.y),
				site._v(b-inward*upper.x,base+height_+upper.y), site._v(a-inward*upper.x,base+height_+upper.y), tone)
		if workshop and not portal_front and a.distance_to(b) > 30.0:
			var opening_lo := base+2.35
			for k in [1.0,2.0]:
				var at := opening_lo + float(k)*1.25
				site._beam(details,site._v(a-inward*.075,at),site._v(b-inward*.075,at),.05,.065,FRAME)

static func _face(site: StationIdentityView, geo: LineView._Geo, a: Vector2, b: Vector2,
		bottom: float, top: float, color: Color) -> void:
	if top-bottom < .005: return
	geo.quad(site._v(a,bottom),site._v(b,bottom),site._v(b,top),site._v(a,top),color)

static func hall_details(site: StationIdentityView, owner: Node3D, geo: LineView._Geo, shell: PackedVector2Array,
		courtyard: PackedVector2Array, base: float, height_: float) -> void:
	var lights := PackedVector3Array()
	var frame := site._frame(shell)
	var keepout := _tracks(site, 2.45)
	var center: Vector2 = frame.c
	var depth: Vector2 = frame.n
	var tangent: Vector2 = frame.t
	for x in range(floori(frame.lo.x / 9.0), ceili(frame.hi.x / 9.0)):
		for z in [-9.0,9.0,24.0,-24.0,42.0,-42.0]:
			var a := center + tangent*(x * 9.0) + depth*float(z)
			var b := a + tangent*4.4
			if not Geometry2D.is_point_in_polygon(a,shell) or not Geometry2D.is_point_in_polygon(b,shell): continue
			if Geometry2D.is_point_in_polygon(a,courtyard) or Geometry2D.is_point_in_polygon(b,courtyard): continue
			var top := base + height_ - 2.22
			var fixture := (a+b)*.5
			site._beam(geo,site._v(a,top),site._v(b,top),.19,.15,WHITE)
			site._beam(geo,site._v(a,top-.10),site._v(b,top-.10),.12,.055,LIGHT)
			lights.append(site._v(fixture,top-.20))
			if (x % 2 == 0) and not keepout.blocked(a):
				var foot := site._v(a,site.view.ground_at(site._v(a,0)))
				geo.box(foot + Vector3.UP*.12, Vector3(.66,.27,.68), Color("#b6b5a9"))
				site._beam(geo,foot,site._v(a,top+.35),.24,.23,STEEL)
				site._beam(geo,site._v(a,top-.83),site._v(a+tangent*.65,top-.04),.13,.14,STEEL)
	owner.set_meta("depot_lights",lights)

static func stabling(site: StationIdentityView, owner: Node3D, geo: LineView._Geo) -> void:
	var lights := PackedVector3Array()
	var depot: Dictionary = site.view.net.meta.depots[0]
	var frame := site.view._frame(depot.edge, float(depot.offset))
	var keepout := _tracks(site, 2.45)
	var half_width := Vector2(frame.basis.x.x,frame.basis.x.z)*.67
	var marker := frame.origin+frame.basis.x*3.2
	var footprint := Vector2(marker.x,marker.z)
	# Check the extents of the sign, not just its post, against every
	# nearby yard track. The measured location lies in a wider median.
	if not keepout.blocked(footprint-half_width) and not keepout.blocked(footprint+half_width):
		_sign(site, owner, geo, frame, marker)
	var post := Color("#555e61",.41)
	for position_ in [float(depot.offset)-32.0,float(depot.offset)+32.0]:
		var pose := site.view._frame(depot.edge,position_)
		var p := pose.origin+pose.basis.x*4.0
		if keepout.blocked(Vector2(p.x,p.z)): continue
		p.y = site.view.ground_at(p)
		var head := p+Vector3.UP*7.0
		var luminaire := head-pose.basis.x*.85
		geo.box(p+Vector3.UP*.16,Vector3(.51,.32,.54),Color("#807e70"))
		site._beam(geo,p,head,.135,.14,post)
		site._beam(geo,head,luminaire,.075,.09,post)
		geo.box_basis(luminaire+Vector3.UP*.01,Vector3(.49,.15,.38),pose.basis,post)
		geo.box_basis(luminaire-Vector3.UP*.07,Vector3(.43,.025,.32),pose.basis,LIGHT)
		lights.append(luminaire-Vector3.UP*.12)
	owner.set_meta("depot_lights",lights)

static func _sign(site: StationIdentityView, owner: Node3D, geo: LineView._Geo,
		frame: Transform3D, marker: Vector3) -> void:
	marker.y = site.view.ground_at(marker)
	var post := Color("#555e61",.41)
	site._beam(geo,marker,marker+Vector3.UP*2.52,.092,.092,post)
	geo.box_basis(marker+Vector3.UP*2.2,Vector3(1.34,.49,.078),frame.basis,Color("#ebe9dd",.41))
	var nameplate := Label3D.new()
	nameplate.name = "RepereRemisage"
	nameplate.text = "REMISAGE"
	nameplate.font = UiTheme.font(true)
	nameplate.font_size = 57
	nameplate.pixel_size = .0043
	nameplate.outline_size = 0
	nameplate.modulate = Color("#192528")
	nameplate.position = marker+Vector3.UP*2.2-frame.basis.z*.046
	nameplate.basis = frame.basis.rotated(Vector3.UP,PI)
	nameplate.double_sided = false
	nameplate.visibility_range_end = 145
	owner.add_child(nameplate)

static func _tracks(site: StationIdentityView, clearance: float) -> TrackView.KeepOut:
	var keepout := TrackView.KeepOut.new()
	for id in site._depot_tracks:
		if site.view.net.edge_info.has(id):
			keepout.add_polyline(site.view.net.edge_info[id].pts,clearance)
	return keepout
