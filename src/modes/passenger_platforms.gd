extends RefCounted
## Foot surfaces from the same tessellated OSM platforms as the visible station.
## Coordinates and elevations are in the loaded network's local frame.
const CELL_M := 32.0
var _cells := {}
var _landings := {}

func build(platforms: Array) -> void:
	_cells.clear()
	_landings.clear()
	for platform in platforms:
		var polygon := PackedVector2Array()
		var deck := PackedVector3Array()
		if platform.pts.size() != platform.y.size():
			continue
		for i in platform.pts.size():
			var p := Vector2(platform.pts[i][0], platform.pts[i][1])
			polygon.append(p)
			deck.append(Vector3(p.x, float(platform.y[i]) + float(platform.get("height_m", 0.3)), p.y))
		var indices := Geometry2D.triangulate_polygon(polygon)
		var best_clearance := -1.0
		for i in range(0, indices.size(), 3):
			var a := polygon[indices[i]]
			var b := polygon[indices[i + 1]]
			var c := polygon[indices[i + 2]]
			var triangle := PackedVector3Array([deck[indices[i]], deck[indices[i + 1]], deck[indices[i + 2]]])
			var low := Vector2i((a.min(b).min(c) / CELL_M).floor())
			var high := Vector2i((a.max(b).max(c) / CELL_M).floor())
			for x in range(low.x, high.x + 1):
				for z in range(low.y, high.y + 1):
					var cell := Vector2i(x, z)
					if not _cells.has(cell): _cells[cell] = []
					_cells[cell].append(triangle)
			# A triangle centroid is inside even when a curved platform is concave.
			# Choose the one with most clearance from the outer platform edges.
			var center := (a + b + c) / 3.0
			var clearance := INF
			for j in polygon.size():
				var closest := Geometry2D.get_closest_point_to_segment(center, polygon[j], polygon[(j + 1) % polygon.size()])
				clearance = minf(clearance, center.distance_squared_to(closest))
			if clearance > best_clearance:
				best_clearance = clearance
				_landings[int(platform.osm_way)] = (triangle[0] + triangle[1] + triangle[2]) / 3.0

func landing(ways: Array, marker: Vector3) -> Vector3:
	var result := Vector3.INF
	var nearest := INF
	for way in ways:
		if not _landings.has(int(way)): continue
		var point: Vector3 = _landings[int(way)]
		var distance := point.distance_squared_to(marker)
		if distance < nearest:
			nearest = distance
			result = point
	return result

func deck_height(foot: Vector3, step_m: float) -> float:
	var p := Vector2(foot.x, foot.z)
	var cell := Vector2i((p / CELL_M).floor())
	var height_ := NAN
	var closest := step_m
	for triangle: PackedVector3Array in _cells.get(cell, []):
		var a := Vector2(triangle[0].x, triangle[0].z)
		var ab := Vector2(triangle[1].x, triangle[1].z) - a
		var ac := Vector2(triangle[2].x, triangle[2].z) - a
		var det := ab.cross(ac)
		if is_zero_approx(det): continue
		var u := (p - a).cross(ac) / det
		var v := ab.cross(p - a) / det
		if u < -0.00001 or v < -0.00001 or u + v > 1.00001: continue
		var y := triangle[0].y + u * (triangle[1].y - triangle[0].y) + v * (triangle[2].y - triangle[0].y)
		var distance := absf(y - foot.y)
		# A pedestrian under a bridge must stay on the lower level.
		if distance <= closest:
			closest = distance
			height_ = y
	return height_
