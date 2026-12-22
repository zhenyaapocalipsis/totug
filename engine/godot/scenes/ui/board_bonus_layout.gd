extends RefCounted
## UI placement for drawings whose constructor did not reserve an A2 legend.
## The city/road geometry and the published bank remain unchanged.

static func a2_plate(drawing: Dictionary) -> Rect2:
	var homes: Array[Rect2] = []
	var obstacles: Array[Rect2] = []
	for site: Dictionary in drawing.get("sites", {}).values():
		var r: Array = site.rect
		var box := Rect2(r[0], r[1], r[2], r[3])
		obstacles.append(box.grow(2))
		if ClusterBonus.SITE_NAMES.has(String(site.get("name", ""))):
			homes.append(box)
	if homes.size() != ClusterBonus.SITE_NAMES.size():
		return Rect2()
	var reserved: Array = drawing.get("a2_legend", [])
	if reserved.size() == 4:
		return Rect2(reserved[0], reserved[1], reserved[2], reserved[3])
	var envelope := homes[0]
	for box in homes:
		envelope = envelope.merge(box)
	for ring: Array in drawing.get("rings", {}).values():
		obstacles.append(Rect2(Vector2(ring[0], ring[1]) - Vector2(8, 8), Vector2(17, 17)))
	var size := BoardSchematic.A2_LEGEND
	var dimensions: Array = drawing.get("size", [641, 314])
	var bounds := envelope.grow(40).intersection(Rect2(1, 1, dimensions[0] - 2, dimensions[1] - 2))
	var best := Rect2()
	var best_score := INF
	for y in range(ceili(bounds.position.y), floori(bounds.end.y - size.y) + 1):
		for x in range(ceili(bounds.position.x), floori(bounds.end.x - size.x) + 1):
			var plate := Rect2(Vector2(x, y), size)
			var score := envelope.merge(plate.grow(3)).get_area() + plate.get_center().distance_squared_to(envelope.get_center()) * 0.01
			if score >= best_score or not clear(plate, obstacles, drawing.get("traces", [])):
				continue
			best = plate
			best_score = score
	return best


static func clear(plate: Rect2, obstacles: Array[Rect2], traces: Array) -> bool:
	for obstacle in obstacles:
		if plate.intersects(obstacle):
			return false
	var r := plate.grow(2)
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for trace: Array in traces:
		for i in range(0, trace.size() - 2, 2):
			var a := Vector2(trace[i], trace[i + 1])
			var b := Vector2(trace[i + 2], trace[i + 3])
			if r.has_point(a) or r.has_point(b):
				return false
			for edge in 4:
				if Geometry2D.segment_intersects_segment(a, b, corners[edge], corners[(edge + 1) % 4]) != null:
					return false
	return true
