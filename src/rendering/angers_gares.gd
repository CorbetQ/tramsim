extends RefCounted
## Bake-time geometry of the Les Gares stop on the Létanduère bridge.
## WGS84 outlines and stair directions are shared by all three network origins.
var site: StationIdentityView
var station: Dictionary
var group := Node3D.new()
var steel := LineView._Geo.new()
var mineral := LineView._Geo.new()
var glass := LineView._Geo.new()
var fascia := LineView._Geo.new()
var markings := LineView._Geo.new()
const Railway := preload("res://src/rendering/angers_gares_railway.gd")
const WHITE := Color("#d9ddd9")
const GALV := Color("#aeb9bc")
const CHARCOAL := Color("#394044")
const CONCRETE := Color("#a79e8a")
const SHADOW := Color("#484d4c")

## Identifies this single mapped span in both commercial graphs and the physical network.
static func contains_span(view: LineView, midpoint: Vector3) -> bool:
	if GameEdition.id() != "angers" or view.net.meta.get("source_id", "") != "angers": return false
	var origin: Array = view.net.meta.origin
	var x := deg_to_rad(-.555403 - float(origin[1])) * CityScene.R * cos(deg_to_rad(float(origin[0])))
	var z := deg_to_rad(float(origin[0]) - 47.464474) * CityScene.R
	var delta := Vector2(midpoint.x-x,midpoint.z-z)
	var north := Vector2(-.128,-.992)
	return absf(delta.dot(north)) < 21.0 and absf(delta.dot(north.orthogonal())) < 3.8

func build(author: StationIdentityView, owner: Node3D, profile: Dictionary) -> void:
	site = author
	station = profile
	group.name = "PontLetanduereMarengo"
	owner.add_child(group)
	for model in profile.canopies:
		_canopy(model)
	_public_walk()
	Railway.build(site,group)
	_parking(profile.landmarks[0])
	_batch(steel, "CharpenteEtSerrurerie", .43, .29, 370)
	_batch(mineral, "BetonEtTabliers", .88, .04, 470)
	_batch(markings, "MarquageDuParking", .82, 0, 230)
	var clear := site._glass.duplicate() as StandardMaterial3D
	clear.albedo_color = Color(.60,.78,.81,.21)
	var glazing := site._mesh(group, glass, clear, 285)
	glazing.name = "VitrageFeuillete"
	glazing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var etched := clear.duplicate() as StandardMaterial3D
	etched.albedo_color = Color(.71,.86,.88,.86)
	etched.roughness = .36
	var band := site._mesh(group, fascia, etched, 290)
	band.name = "BandeauDeVerreDepoli"
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _batch(mesh: LineView._Geo, label: String, rough: float, metal: float, reach: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic = metal
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	site._mesh(group, mesh, mat, reach).name = label

func _xyz(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x,height,p.y)

func _y(p: Vector2) -> float:
	return site._floor(p,station)

func _girder(g: LineView._Geo, a: Vector3, b: Vector3, breadth: float, depth: float, colour: Color) -> void:
	site._beam(g,a,b,breadth*.20,depth,colour)
	for side: int in [-1,1]:
		var lift := Vector3.UP*side*(depth*.5-.013)
		site._beam(g,a+lift,b+lift,breadth,.026,colour)

func _railing(start: Vector3, end: Vector3, height: float, verticals: bool) -> void:
	var length_ := start.distance_to(end)
	var panels := maxi(1, roundi(length_/1.85))
	for i in panels+1:
		var at := start.lerp(end,float(i)/panels)
		site._beam(steel,at,at+Vector3.UP*height,.044,.044,GALV)
	for h in [.13,height]:
		site._beam(steel,start+Vector3.UP*h,end+Vector3.UP*h,.045,.045,GALV)
	if verticals:
		for i in panels*8:
			var at := start.lerp(end,(i+.5)/(panels*8))
			site._beam(steel,at+Vector3.UP*.13,at+Vector3.UP*height,.021,.021,GALV)
	else:
		for h in [.35,.58,.79]:
			site._beam(steel,start+Vector3.UP*h,end+Vector3.UP*h,.021,.025,GALV)

func _canopy(model: Dictionary) -> void:
	var polygon := PackedVector2Array()
	for ll in model.footprint: polygon.append(site._point(ll))
	var frame := site._frame(polygon)
	var center: Vector2 = frame.c
	var t: Vector2 = frame.t
	var n: Vector2 = frame.n
	var long_one := int(model.platform_way) == 835015304
	var length_ := 40.0 if long_one else 20.0
	var width_ := 6.05 if long_one else 4.30
	var back := n if long_one else -n
	var front := center-back*1.72
	var base := _y(center)
	var top := base+3.46
	var bays := 18 if long_one else 9
	for j in bays:
		var a := front+t*length_*(float(j)/bays-.5)
		var b := front+t*length_*((j+1.0)/bays-.5)
		for row in 2:
			var q := a+back*(row*.5*width_+.018)
			var r := b+back*(row*.5*width_+.018)
			var w := back*(width_*.5-.035)
			glass.quad(_xyz(q,top),_xyz(r,top),_xyz(r+w,top+.018),_xyz(q+w,top+.018),Color.WHITE)
		if long_one:
			fascia.quad(_xyz(a,top-.12),_xyz(b-t*.016,top-.12),_xyz(b-t*.016,top+.78),_xyz(a,top+.78),Color.WHITE)
	for j in bays+1:
		var at := front+t*length_*(float(j)/bays-.5)
		_girder(steel,_xyz(at+back*.07,top-.13),_xyz(at+back*(width_-.06),top-.13),.082,.18,WHITE)
	for ratio: float in [.026,.5,.98]:
		var at := front+back*width_*ratio
		site._beam(steel,_xyz(at-t*length_*.5,top+.024),_xyz(at+t*length_*.5,top+.024),.036,.035,GALV)
	var support_n := 10 if long_one else 5
	var spine := front+back*(2.08 if long_one else 2.24)
	_girder(steel,_xyz(spine-t*length_*.5,top-.28),_xyz(spine+t*length_*.5,top-.28),.19,.25,WHITE)
	for j in support_n:
		var p := spine+t*length_*((j+.5)/support_n-.5)
		var foot := _y(p)
		var basis := Basis(Vector3(t.x,0,t.y),Vector3.UP,Vector3(back.x,0,back.y))
		steel.box_basis(_xyz(p,(foot+top-.28)*.5),Vector3(.19,top-.28-foot,.205),basis,WHITE)
		steel.box_basis(_xyz(p,foot+.022),Vector3(.29,.044,.30),basis,GALV)
	var device := spine+t*(length_*.14)
	var orientation := Basis(Vector3(t.x,0,t.y),Vector3.UP,Vector3(back.x,0,back.y))
	steel.box_basis(_xyz(device,base+1.04),Vector3(1.63,2.08,.46),orientation,CHARCOAL)
	steel.box_basis(_xyz(device-back*.24,base+1.21),Vector3(1.25,1.31,.04),orientation,Color("#becbcc"))
	var map := QuadMesh.new()
	map.size = Vector2(.92,.93)
	var poster := StandardMaterial3D.new()
	poster.albedo_texture = preload("res://assets/textures/angers_2027/plan_reseau.webp")
	poster.roughness = .76
	poster.cull_mode = BaseMaterial3D.CULL_DISABLED
	var face := MeshInstance3D.new()
	face.name = "PlanDuReseau"
	face.mesh = map
	face.material_override = poster
	face.position = _xyz(device-back*.271,base+1.27)
	face.basis = Basis.looking_at(_xyz(back,0))
	face.visibility_range_end = 48
	group.add_child(face)
	if long_one:
		var signboard := Label3D.new()
		signboard.name = "InscriptionSurVerre"
		signboard.text = "L E S   G A R E S"
		signboard.font = UiTheme.font(false)
		signboard.font_size = 92
		signboard.pixel_size = .012
		signboard.modulate = Color("#414d59")
		signboard.outline_size = 0
		signboard.position = _xyz(front-back*.025,top+.32)
		signboard.basis = Basis.looking_at(_xyz(back,0))
		signboard.visibility_range_end = 165
		group.add_child(signboard)
	else:
		for offset: float in [-5.5,2.5]:
			var a := spine+t*offset
			var b := a+t*3.1
			glass.quad(_xyz(a,base+.14),_xyz(b,base+.14),_xyz(b,base+2.82),_xyz(a,base+2.82),Color.WHITE)
			for end in [a,b]: site._beam(steel,_xyz(end,base),_xyz(end,base+2.82),.055,.052,GALV)

func _public_walk() -> void:
	# West limit of the mapped bridge deck, OSM 611615382.
	var outer_a := site._point([47.4642861,-0.5555411])
	var outer_b := site._point([47.4646306,-0.5555955])
	var t := (outer_b-outer_a).normalized()
	var n := Vector2(-t.y,t.x)
	var ay := _y(outer_a)-.035
	var by := _y(outer_b)-.035
	Railway.top_quad(mineral,_xyz(outer_a,ay),_xyz(outer_b,by),_xyz(outer_b+n*4.85,by),_xyz(outer_a+n*4.85,ay),Color("#c8c3b4"))
	mineral.quad(_xyz(outer_a,ay),_xyz(outer_b,by),_xyz(outer_b,by-1.10),_xyz(outer_a,ay-1.10),CONCRETE)
	# The two platform edges and rail beds sit on one deck. Its soffit spans
	# the full crossing, so no road-style parapet passes between train and quay.
	var width_ := 20.25
	var underside := 1.24
	var p0 := _xyz(outer_a,ay-.33)
	var p1 := _xyz(outer_b,by-.33)
	var lateral := _xyz(n*width_,0)
	var down := Vector3.DOWN*underside
	Railway.top_quad(mineral,p0,p1,p1+lateral,p0+lateral,Color("#8b8b83"))
	mineral.quad(p0+down,p0+lateral+down,p1+lateral+down,p1+down,CONCRETE)
	mineral.quad(p0,p0+lateral,p0+lateral+down,p0+down,CONCRETE)
	mineral.quad(p1,p1+down,p1+lateral+down,p1+lateral,CONCRETE)
	_railing(_xyz(outer_a+n*.16,ay),_xyz(outer_b+n*.16,by),1.04,false)
	# Both edges descend independently onto the surveyed embankment. Retaining
	# masonry closes the outside edge where the MNT drops toward the railway.
	var pavement := LineView._Geo.new()
	var before_l := _xyz(outer_a,ay)
	var before_r := _xyz(outer_a+n*4.85,ay)
	for step in range(1,8):
		var f := step/7.0
		var near_edge := outer_a-t*(f*6.8)+n*(1.5*f)
		var far_edge := near_edge+n*lerpf(4.85,3.35,f)
		var left_y := site.view.ground_at(_xyz(near_edge,0))+.085
		var right_y := site.view.ground_at(_xyz(far_edge,0))+.085
		var entry := smoothstep(0.0,1.0,f)
		var left := _xyz(near_edge,lerpf(ay,left_y,entry))
		var right := _xyz(far_edge,lerpf(ay,right_y,entry))
		Railway.top_quad(pavement,before_l,left,right,before_r,Color.WHITE)
		mineral.quad(before_l-Vector3.UP*2.7,left-Vector3.UP*2.7,left,before_l,CONCRETE)
		var top_l := before_l+Vector3.UP*.38
		var top_r := left+Vector3.UP*.38
		site._beam(mineral,top_l,top_r,.25,.78,Color("#a59d89"))
		before_l=left; before_r=right
	for i in pavement.v.size():
		var v := Vector2(pavement.v[i].x,pavement.v[i].z)-outer_a
		pavement.uv[i] = Vector2(v.dot(t),v.dot(n))/3.8
	var paving := preload("res://src/rendering/angers_quays_2027.gd").paving()
	site._mesh(group,pavement,paving,200).name = "AccesQuaiOuest"

func _parking(model: Dictionary) -> void:
	var ring := PackedVector2Array()
	for ll in model.footprint: ring.append(site._point(ll))
	var sw := ring[2]
	var north := (ring[5]-sw).normalized()
	var east := Vector2(-north.y,north.x)
	var ref := _y(sw)
	var deck := ref+3.68
	var tris := Geometry2D.triangulate_polygon(ring)
	for i in range(0,tris.size(),3):
		Railway.top_tri(mineral,_xyz(ring[tris[i]],deck),_xyz(ring[tris[i+1]],deck),_xyz(ring[tris[i+2]],deck),Color("#626767"))
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i+1)%ring.size()]
		var len_ := a.distance_to(b)
		mineral.quad(_xyz(a,deck+.48),_xyz(b,deck+.48),_xyz(b,deck-.58),_xyz(a,deck-.58),CONCRETE)
		site._beam(mineral,_xyz(a,deck+.49),_xyz(b,deck+.49),.24,.12,Color("#aea796"))
		if len_ < 7: continue
		var count := maxi(1,roundi(len_/5.4))
		for j in count:
			var p := a.lerp(b,(j+.18)/count)
			mineral.box(_xyz(p,deck-2.2),Vector3(.36,3.8,.40),CONCRETE)
	# The east and south faces have open horizontal slots between the decks.
	for i in [0,1]:
		var a := ring[i]
		var b := ring[i+1]
		site._beam(mineral,_xyz(a,ref+.05),_xyz(b,ref+.05),.37,.79,CONCRETE)
		site._beam(mineral,_xyz(a+north*.85,ref+1.4),_xyz(b+north*.85,ref+1.4),.15,2.45,SHADOW)
	for flight in model.stairs:
		var a := site._point(flight.points[0]); var b := site._point(flight.points[1])
		if flight.ascent == "down":
			var swap := a; a=b; b=swap
		var lateral := (b-a).normalized().orthogonal()
		var n := int(flight.steps)
		var foot := _y(a)
		for j in n:
			var start := a.lerp(b,float(j)/n); var end := a.lerp(b,(j+1.0)/n)
			var h := lerpf(foot,deck,(j+1.0)/n); var below := lerpf(foot,deck,float(j)/n)
			Railway.top_quad(mineral,_xyz(start-lateral*.75,h),_xyz(start+lateral*.75,h),_xyz(end+lateral*.75,h),_xyz(end-lateral*.75,h),Color("#aaa99e"))
			mineral.quad(_xyz(start-lateral*.75,below),_xyz(start+lateral*.75,below),_xyz(start+lateral*.75,h),_xyz(start-lateral*.75,h),Color("#817e75"))
		for sign_ in [-1,1]: _railing(_xyz(a+lateral*sign_*.80,foot),_xyz(b+lateral*sign_*.80,deck),.97,false)
	# A second grille lies behind the stair flights, leaving the exits open.
	for gap in [[.5,9.3],[15.4,25.9],[31.8,43.8]]:
		var a := sw+north*float(gap[0]); var b := sw+north*float(gap[1])
		_railing(_xyz(a,ref),_xyz(b,ref),2.57,true)
	# Parked vehicles share the same two low-poly meshes as the city streets.
	var transforms := [[],[]]
	var colours := [[],[]]
	var rng := RandomNumberGenerator.new(); rng.seed = 611767530
	for row: float in [3.3,17.4,22.7,36.4]:
		for column in 24:
			var center := sw+north*row+east*(7.4+column*2.50)
			var outer := center+east*1.25
			var bottom := _xyz(outer-north*2.35,deck+.022)
			var top := _xyz(outer+north*2.35,deck+.022)
			var half_width := _xyz(east*.033,0)
			Railway.top_quad(markings,bottom-half_width,bottom+half_width,top+half_width,top-half_width,Color("#d8d6bf"))
			if rng.randf() > .58: continue
			var variant := rng.randi_range(0,1)
			var facing := north if rng.randf()>.4 else -north
			var basis := Basis.looking_at(_xyz(facing,0)).rotated(Vector3.UP,rng.randf_range(-.018,.018))
			transforms[variant].append(Transform3D(basis,_xyz(center,deck+.025)))
			colours[variant].append(StreetProps.car_color(rng))
	for variant in 2:
		var cars := StreetProps.instances(StreetProps.CAR+variant,transforms[variant],colours[variant])
		cars.name = "ParkingHaut_%d" % variant
		cars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(cars)
