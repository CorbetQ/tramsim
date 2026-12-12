extends RefCounted
## Metric boarding edges and the west-corridor shelter family.
## The station data always supplies the geographic placement and roof size.
const NEAR_SHELTER = preload("res://data/station_models/angers_2027/angers_abri_lod0.glb")
const DISTANT_SHELTER = preload("res://data/station_models/angers_2027/angers_abri_lod1.glb")
const TACTILE = preload("res://src/rendering/shaders/foch_tactile.gdshader")
const QUAY = preload("res://src/rendering/shaders/angers_quay.gdshader")
const NETWORK_POSTER := preload("res://assets/textures/angers_2027/plan_reseau.webp")
const KERB_DEPTH := .16

static func paving(precast_edge := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = QUAY
	mat.set_shader_parameter("stone", preload("res://assets/textures/angers_2027/quai.webp"))
	mat.set_shader_parameter("stone_normal", preload("res://assets/textures/angers_2027/quai_normal.webp"))
	mat.set_shader_parameter("precast_edge", precast_edge)
	return mat

static func toward_track(site: StationIdentityView, profile: Dictionary, way: int, center: Vector2, axis: Vector2) -> Vector2:
	# Two platforms can be staggered by tens of metres. Project the vector
	# across the roof instead of treating the opposite centroid as a bearing.
	var normal := Vector2(-axis.y, axis.x)
	var platforms: Array = site._platforms.get(profile.id, [])
	var target: Dictionary = {}
	for platform in platforms:
		if int(platform.osm_way) == way:
			target = platform
		elif platforms.size() == 2:
			var side := (_centroid(platform.pts) - center).dot(normal)
			if absf(side) > .25: return normal * signf(side)
	if target.is_empty(): return Vector2.ZERO
	var pts: PackedVector2Array = site.view.net.edge_info.get(str(target.edge), {}).get("pts", PackedVector2Array())
	var distance := INF
	var nearest := center
	for i in range(1, pts.size()):
		var point := Geometry2D.get_closest_point_to_segment(center, pts[i-1], pts[i])
		var dist := point.distance_squared_to(center)
		if dist < distance:
			nearest = point
			distance = dist
	var lateral := (nearest - center).dot(normal)
	return normal * signf(lateral) if absf(lateral) > .05 else Vector2.ZERO

static func _centroid(points: Array) -> Vector2:
	var mean := Vector2.ZERO
	for p in points: mean += Vector2(p[0], p[1])
	return mean / maxi(1, points.size())

static func _normal(poly: PackedVector2Array, i: int, center: Vector2) -> Vector2:
	var a := poly[i]
	var b := poly[(i+1) % poly.size()]
	var t := (b - a).normalized()
	var n := Vector2(-t.y, t.x)
	return n if n.dot(center-(a+b)*.5) > 0 else -n

static func _junction(first: Vector2, second: Vector2) -> Vector2:
	var bisector := (first + second).normalized()
	return bisector / maxf(.5, bisector.dot(first))

static func _kerb(geo: LineView._Geo, a: Vector3, b: Vector3, inside_a: Vector3, inside_b: Vector3, start: float, length_: float) -> void:
	# Precast blocks have a narrow bevel at the exposed nose. Keep the
	# rail-facing face on the mapped outline; chamfer only towards the quay.
	var shape := [Vector2(0, -KERB_DEPTH), Vector2(0, .002),
		Vector2(.012, .012), Vector2(.245, .009)]
	var distance_ := 0.0
	for i in range(shape.size() - 1):
		var from: Vector2 = shape[i]
		var to: Vector2 = shape[i+1]
		var next := distance_ + from.distance_to(to)
		geo.quad(a+inside_a*from.x+Vector3.UP*from.y, b+inside_b*from.x+Vector3.UP*from.y,
			b+inside_b*to.x+Vector3.UP*to.y, a+inside_a*to.x+Vector3.UP*to.y, Color.WHITE)
		var uv := [Vector2(start,distance_),Vector2(start+length_,distance_),
			Vector2(start+length_,next),Vector2(start,distance_),Vector2(start+length_,next),Vector2(start,next)]
		for j in 6: geo.uv[geo.uv.size()-6+j] = uv[j]
		distance_ = next

static func edges(site: StationIdentityView, owner: Node3D, poly: PackedVector2Array, top: PackedVector3Array, facing: Vector2, center: Vector2, details: LineView._Geo) -> PackedByteArray:
	var strip := LineView._Geo.new()
	var kerb := LineView._Geo.new()
	var boarded := PackedByteArray()
	boarded.resize(poly.size())
	var grey := Color("#585e60")
	var metal := Color("#969b9a")
	var norms := PackedVector2Array()
	var chainage := 0.0
	for i in poly.size(): norms.append(_normal(poly, i, center))
	for i in top.size():
		var j := (i+1) % top.size()
		var inward := norms[i]
		var a := top[i]
		var b := top[j]
		var length_ := poly[i].distance_to(poly[j])
		var start := chainage
		chainage += length_
		if inward.dot(facing) > -.72 or length_ < .4: continue
		boarded[i] = 1
		var prev := posmod(i-1, poly.size())
		var na := _junction(inward, norms[prev]) if norms[prev].dot(facing) < -.72 else inward
		var nb := _junction(inward, norms[j]) if norms[j].dot(facing) < -.72 else inward
		var inside_a := Vector3(na.x,0,na.y)
		var inside_b := Vector3(nb.x,0,nb.y)
		_kerb(kerb, a, b, inside_a, inside_b, start, length_)
		var p := a+inside_a*.36+Vector3.UP*.014
		var q := b+inside_b*.36+Vector3.UP*.014
		var first_uv := strip.uv.size()
		strip.quad(p,q,q+inside_b*.42,p+inside_a*.42,Color.WHITE)
		var uvs := PackedVector2Array([Vector2.ZERO,Vector2(length_,0),Vector2(length_,.42),Vector2.ZERO,Vector2(length_,.42),Vector2(0,.42)])
		for k in 6: strip.uv[first_uv+k] = uvs[k]
		var along := (b-a).normalized()
		var across := Vector3(inward.x,0,inward.y)
		for index in range(1, floori(length_/7.0)+1):
			var grate := a + (b-a)*((index-.45)*7.0/length_) + across*1.35 + Vector3.UP*.012
			var x := along*.20
			var z := across*.10
			details.quad(grate-x-z,grate+x-z,grate+x+z,grate-x+z,grey)
			for k in 8:
				var bar := grate + along*(k*.048-.172) + Vector3.UP*.002
				details.quad(bar-z,bar+along*.013-z,bar+along*.013+z,bar+z,metal)
	if strip.v.is_empty(): return boarded
	if site._atelier_kerb == null: site._atelier_kerb = paving(true)
	var curb := site._mesh(owner, kerb, site._atelier_kerb, 340)
	curb.name = "BordureQuai_%d" % owner.get_child_count()
	# The main platform hull casts this shadow. An extra strip just above
	# the flat top would generate self-shadowing on the concrete face.
	curb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if site._foch_tactile == null:
		site._foch_tactile = ShaderMaterial.new()
		site._foch_tactile.shader = TACTILE
	var mesh := site._mesh(owner, strip, site._foch_tactile, 145)
	mesh.name = "BandePodotactile_%d" % owner.get_child_count()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return boarded

static func shelter(site: StationIdentityView, owner: Node3D, profile: Dictionary, model: Dictionary, footprint: PackedVector2Array) -> bool:
	var f := site._frame(footprint)
	var center: Vector2 = f.c
	var face := toward_track(site, profile, int(model.get("platform_way",0)), center, f.t)
	if face == Vector2.ZERO: return false
	var rear := -face
	var tangent := Vector2(rear.y,-rear.x)
	var basis := Basis(Vector3(tangent.x,0,tangent.y), Vector3.UP, Vector3(rear.x,0,rear.y))
	var length_: float = f.length
	var width: float = f.width
	var near_center := center-tangent*length_*.42
	var far_center := center+tangent*length_*.42
	var grade := (site._floor(far_center,profile)-site._floor(near_center,profile))/(length_*.84)
	var frame := Node3D.new()
	frame.name = "AbriIrigo_%d" % int(model.get("platform_way",0))
	frame.basis = basis
	frame.position = Vector3(center.x,site._floor(center,profile),center.y)
	owner.add_child(frame)
	var lights: PackedVector3Array = owner.get_meta("quay_lights", PackedVector3Array())
	for side in [-.24, .24]:
		var x := length_ * float(side)
		lights.append(frame.transform * Vector3(x, 2.45 + x * grade, -width * .34))
	owner.set_meta("quay_lights", lights)
	for lod in 2:
		var obj: Node3D = (NEAR_SHELTER if lod == 0 else DISTANT_SHELTER).instantiate()
		frame.add_child(obj)
		obj.scale = Vector3(length_/8.3,1,width/2.7)
		# Tilt along the real boarded edge; x scaling is independent of grade.
		obj.rotate_z(atan(grade))
		for mesh in obj.find_children("*","MeshInstance3D",true,false):
			mesh.visibility_range_begin = 0 if lod == 0 else 75
			mesh.visibility_range_end = 75 if lod == 0 else 295
			mesh.visibility_range_end_margin = 0
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The panel lives on the track-facing surface of the information cabinet.
	var poster := MeshInstance3D.new()
	poster.name = "PlanDesLignes"
	var card := QuadMesh.new()
	card.size = Vector2(1.59 * length_ / 8.3, .92)
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = NETWORK_POSTER
	ink.roughness = .72
	card.material = ink
	poster.mesh = card
	poster.position = Vector3(-2.58 * length_ / 8.3, 1.57 - grade * 2.58 * length_ / 8.3, width * .36 - .074 * width / 2.7)
	poster.rotation.y = PI
	poster.visibility_range_end = 42
	poster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(poster)
	var street_plan := poster.duplicate() as MeshInstance3D
	street_plan.name = "PlanDuQuartier"
	street_plan.rotation.y = 0
	street_plan.position.z = width * .36 + .074 * width / 2.7
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = load("res://assets/textures/angers_2027/quartiers/%s.webp" % profile.id)
	paper.roughness = .82
	street_plan.material_override = paper
	frame.add_child(street_plan)
	var label_base := Vector3(-length_*.21,2.50-grade*length_*.21,-width*.50-.012)
	var label := Label3D.new()
	label.text = profile.name
	label.font = UiTheme.font(true)
	label.font_size = 54
	label.pixel_size = minf(.0039,2.2/maxf(1,profile.name.length()*32))
	label.outline_size = 0
	label.double_sided = false
	label.modulate = Color("#eeeae0")
	label.position = label_base
	label.rotation.y = PI
	label.visibility_range_end = 92
	frame.add_child(label)
	# Paint the served lines beside the shelter name, using the surveyed platform.
	for station in site.view.net.stations:
		if int(station.get("stop_area", {}).get("osm_way", -1)) != int(model.get("platform_way", 0)): continue
		var lines: Array = station.get("lines", [])
		for i in lines.size():
			var line := str(lines[i])
			var colors := {"A":"#E30613","B":"#00569D","C":"#379E32"}
			if not colors.has(line): continue
			var plate := MeshInstance3D.new()
			var panel := QuadMesh.new()
			panel.size = Vector2(.24,.22)
			var enamel := StandardMaterial3D.new()
			enamel.albedo_color = Color(colors[line])
			panel.material = enamel
			plate.mesh = panel
			plate.position = Vector3(length_*.22 - i*.27,2.50 + grade*(length_*.22-i*.27),label_base.z-.01)
			plate.rotation.y = PI
			plate.visibility_range_end = 72
			frame.add_child(plate)
			var letter := Label3D.new()
			letter.text = line
			letter.font = label.font
			letter.font_size = 48
			letter.pixel_size = .004
			letter.outline_size = 0
			letter.double_sided = false
			letter.position.z = .004
			letter.visibility_range_end = 72
			plate.add_child(letter)
		break
	var ticket_pos := center+tangent*(length_*.52+1)
	site._info(owner,profile,ticket_pos,tangent,site._floor(ticket_pos,profile))
	return true
