extends RefCounted

const Arms = preload("res://core/map/prepared/joint_city_arms.gd")
const C8 = preload("res://core/map/prepared/c8_formation.gd")
const Tensor = C8.Tensor
const Metrics = C8.Metrics
const Rules = Arms.Rules
const Policy = Arms.Policy


## Rebuild a two-arm road as a single corner at its existing marker.
## The surrounding groups and lanes are solved together with that corner.
static func improve(source: Dictionary, deadline: int, stop: Callable, validator: Callable) -> Dictionary:
	if source.get("troop_diameter") != Metrics.TROOP_DIAMETER or not source.get("grid_routed", false) or not source.has("tile_zones") or not source.ports.is_empty():
		return {}
	var roads := Tensor.Chains.chains(source)
	var zones := Policy.zones(source)
	var formation := C8.describe(source, zones) if source.get("c8_formation", false) else {}
	var before := Rules.score(source)
	var reach := Metrics.drawing_radius(source) + int(source.ring_city_gap)
	for road: Dictionary in roads:
		if stop.call():
			break
		var nodes: Array = road.nodes
		if nodes.size() != 3 or not source.sites.has(nodes[0]) or not source.sites.has(nodes[2]) or not source.rings.has(nodes[1]):
			continue
		if not formation.is_empty() and nodes[1] == formation.hub:
			continue
		if int(Rules.local_score(source, road)[1]) < 2:
			continue
		for pose: Dictionary in _corners(source, road, reach):
			if stop.call():
				return {}
			var placement := _placement(source, road, pose, roads, zones, formation)
			var centres := {nodes[1]: pose.point}
			if not formation.is_empty():
				var hub: Array = source.rings[formation.hub]
				centres[formation.hub] = Vector2i(hub[0], hub[1])
			var accepted := [{}]
			var accept := func(raw: Dictionary) -> bool:
				var value := raw if formation.is_empty() else C8.place(raw, formation, centres[formation.hub].y)
				if not Rules.Router.System.better(Rules.score(value), before) or not Policy.valid(source, value, zones):
					return false
				if not Arms.Strict.valid(value) or not Arms.Strict.no_shoulders(value) or (
						not Arms.Strict.EntryPolicy.straight_lead_issues(value).is_empty() or not validator.call(value)):
					return false
				accepted[0] = value
				return true
			Arms.Spacing.search_straight_arms(source, placement, pose.faces, accept, deadline, stop, centres)
			var result: Dictionary = accepted[0]
			if not result.is_empty():
				result.erase("fixed_sites")
				if source.has("fixed_sites"):
					result.fixed_sites = source.fixed_sites
				return result
	return {}


static func _corners(source: Dictionary, road: Dictionary, reach: int) -> Array:
	var nodes: Array = road.nodes
	var edges: Array = road.edges
	var old := Vector2i(source.rings[nodes[1]][0], source.rings[nodes[1]][1])
	var old_faces := [
		Arms.Quality.city_exit_side(source, edges[0], nodes[0]),
		Arms.Quality.city_exit_side(source, edges[1], nodes[2]),
	]
	var result := []
	for left: Dictionary in Tensor.faces(source, nodes[0], edges, true):
		for right: Dictionary in Tensor.faces(source, nodes[2], edges, true):
			if left.axis == right.axis or left.pins.is_empty() or right.pins.is_empty():
				continue
			var axes := [left, right] if left.axis == 0 else [right, left]
			var lower := Vector2i(axes[1].pins[0], axes[0].pins[0])
			var upper := Vector2i(axes[1].pins[-1], axes[0].pins[-1])
			var preferred := Vector2i.ZERO
			for axis: int in 2:
				if axes[axis].sign > 0:
					lower[axis] = maxi(lower[axis], int(axes[axis].fixed) + reach + 1)
					preferred[axis] = lower[axis]
				else:
					upper[axis] = mini(upper[axis], int(axes[axis].fixed) - reach - 1)
					preferred[axis] = upper[axis]
			if lower.x > upper.x or lower.y > upper.y:
				continue
			var faces := [_face(left), _face(right)]
			var changes := int(faces[0] != old_faces[0]) + int(faces[1] != old_faces[1])
			var points := {}
			for point: Vector2i in [preferred, old.clamp(lower, upper), lower, upper,
					Vector2i(lower.x, upper.y), Vector2i(upper.x, lower.y)]:
				if points.has(point):
					continue
				points[point] = true
				var start := point
				start[int(left.axis)] = int(left.fixed)
				var finish := point
				finish[int(right.axis)] = int(right.fixed)
				var length := absi(start.x - finish.x) + absi(start.y - finish.y)
				result.append({"point":point, "faces":{edges[0]:faces[0], edges[1]:faces[1]},
					"start":start, "finish":finish, "changes":changes, "length":length})
	result.sort_custom(func(a, b): return a.changes < b.changes or (a.changes == b.changes and a.length < b.length))
	return result


static func _face(face: Dictionary) -> int:
	return int(face.axis) + (0 if face.sign > 0 else 2)


static func _placement(source: Dictionary, road: Dictionary, pose: Dictionary, roads: Array, zones: Dictionary, formation: Dictionary) -> Dictionary:
	var point := Vector2(pose.point)
	var bodies := Rect2(point, Vector2.ONE).grow(Metrics.drawing_radius(source) + int(source.ring_city_gap))
	var first := Rect2(point, Vector2.ZERO).expand(Vector2(pose.start)).grow(float(source.city_trace_gap) + 1.0)
	var last := Rect2(point, Vector2.ZERO).expand(Vector2(pose.finish)).grow(float(source.city_trace_gap) + 1.0)
	var blocked := {}
	for id: String in source.sites:
		if road.nodes.has(id):
			continue
		var rect := Tensor.Chains.Repair._node_rect(source, id)
		if bodies.intersects(rect) or first.intersects(rect) or last.intersects(rect):
			blocked[id.get_slice(":",0)] = true
	var groups := blocked.duplicate()
	# Consecutive markers can push an adjacent city's entry along the
	# same lane. Include the group served by the other end of that road.
	for neighbour: Dictionary in roads:
		if neighbour.nodes.size() < 4:
			continue
		var a: String = neighbour.nodes[0].get_slice(":",0)
		var b: String = neighbour.nodes[-1].get_slice(":",0)
		if blocked.has(a) or blocked.has(b):
			groups[a] = true
			groups[b] = true
	var result := source.duplicate(false)
	var fixed: Array = source.get("fixed_sites", []).duplicate()
	for id: String in source.sites:
		var group := id.get_slice(":",0)
		if group == "a" or not groups.has(group) or not zones.has(group) or road.nodes.has(id) or (
				not formation.is_empty() and formation.cities.has(id)):
			if not fixed.has(id):
				fixed.append(id)
	result.fixed_sites = fixed
	return result
