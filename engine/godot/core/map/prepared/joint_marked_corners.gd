extends RefCounted

const Arms = preload("res://core/map/prepared/joint_city_arms.gd")
const C8 = preload("res://core/map/prepared/c8_formation.gd")
const Tensor = C8.Tensor
const Metrics = C8.Metrics
const Rules = Arms.Rules
const Policy = Arms.Policy
const DOGLEG_STATES = 16


## Rebuild a two-arm road with a new corner at its existing marker.
## The surrounding groups and lanes are solved together with that corner.
static func improve(source: Dictionary, deadline: int, stop: Callable, validator: Callable, doglegs := false) -> Dictionary:
	if source.get("troop_diameter") != Metrics.TROOP_DIAMETER or not source.get("grid_routed", false) or not source.has("tile_zones") or not source.ports.is_empty():
		return {}
	var roads := Tensor.Chains.chains(source)
	var zones := Policy.zones(source)
	var formation := C8.describe(source, zones) if source.get("c8_formation", false) else {}
	var before := Rules.score(source)
	var reach := Metrics.drawing_radius(source) + int(source.ring_city_gap)
	var horizontal_lanes := {}
	var protected := []
	if doglegs:
		for tile: String in source.tile_zones:
			if not C8.Zones.vrith_beside_lolth(source, tile):
				continue
			var links := C8.Zones.vrith_connections(source, tile)
			horizontal_lanes[links.inner] = int(source.traces[links.inner][1])
			horizontal_lanes[links.outer] = int(source.traces[links.outer][1])
			protected.append_array([links.lolth, links.vrith])
	for road: Dictionary in roads:
		if stop.call():
			break
		var nodes: Array = road.nodes
		if nodes.size() != 3 or not source.sites.has(nodes[0]) or not source.sites.has(nodes[2]) or not source.rings.has(nodes[1]):
			continue
		if not formation.is_empty() and nodes[1] == formation.hub:
			continue
		if int(Rules.local_score(source, road)[1]) < (3 if doglegs else 2):
			continue
		var poses := _doglegs(source, road, reach) if doglegs else _corners(source, road, reach)
		for pose: Dictionary in poses:
			if stop.call():
				return {}
			var placement := _placement(source, road, pose, roads, zones, formation, protected)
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
			var shaped := _shape(source, road, pose) if doglegs else source
			Arms.Spacing.search_lanes(shaped, placement, pose.get("faces", {}), accept, deadline, stop,
				centres, horizontal_lanes, DOGLEG_STATES if doglegs else 128)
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


static func _doglegs(source: Dictionary, road: Dictionary, reach: int) -> Array:
	var nodes: Array = road.nodes
	var edges: Array = road.edges
	var old := Vector2i(source.rings[nodes[1]][0], source.rings[nodes[1]][1])
	var prior_first := Arms.Quality.city_exit_side(source, edges[0], nodes[0])
	var prior_last := Arms.Quality.city_exit_side(source, edges[1], nodes[2])
	var marker_lead := Metrics.drawing_radius(source) + Arms.Quality.TraceGeometry.CITY_BEND_LEAD
	var city_lead := Arms.Quality.TraceGeometry.CITY_PIN_BEND_LEAD
	var result := []
	for left: Dictionary in Tensor.faces(source, nodes[0], edges, true):
		for right: Dictionary in Tensor.faces(source, nodes[2], edges, true):
			if left.axis != right.axis or left.sign == right.sign or left.pins.is_empty() or right.pins.is_empty():
				continue
			var axis: int = left.axis
			var sign: int = left.sign
			var start: int = left.fixed
			var finish: int = right.fixed
			if (finish - start) * sign < reach + 1 + city_lead:
				continue
			var changes := int(_face(left) != prior_first) + int(_face(right) != prior_last)
			for pair: Vector2i in _offsets(left.pins, right.pins, marker_lead):
				for marked: int in [1, 2]:
					var first := start + (reach + 1 if marked == 1 else city_lead) * sign
					var last := finish - (city_lead if marked == 1 else reach + 1) * sign
					var existing := clampi(old[axis], mini(first, last), maxi(first, last))
					# Try the lane closest to the bend without a marker, and
					# the nearest lane to the current marker.
					var preferred := last if marked == 1 else first
					var candidates := [preferred] if preferred == existing else [preferred, existing]
					for along: int in candidates:
						var points := [
							_xy(axis, start, pair.x), _xy(axis, along, pair.x),
							_xy(axis, along, pair.y), _xy(axis, finish, pair.y),
						]
						result.append({"path":points, "marked":marked, "point":points[marked],
							"changes":changes, "length":absi(finish-start)+absi(pair.x-pair.y),
							"preserves_first":_face(left)==prior_first})
	result.sort_custom(func(a, b):
		if a.changes != b.changes:
			return a.changes < b.changes
		if a.length != b.length:
			return a.length < b.length
		return a.preserves_first and not b.preserves_first)
	return result


static func _offsets(first: Array, last: Array, lead: int) -> Array:
	var result := []
	var a_min: int = first[0]
	var a_max: int = first[-1]
	var b_min: int = last[0]
	var b_max: int = last[-1]
	# Closest pins in each orientation that leave a visible straight lead
	# between the marked corner and the second bend.
	var a := mini(a_max, b_max - lead)
	if a >= a_min:
		result.append(Vector2i(a, maxi(b_min, a + lead)))
	a = maxi(a_min, b_min + lead)
	if a <= a_max:
		result.append(Vector2i(a, mini(b_max, a - lead)))
	return result


static func _xy(axis: int, along: int, across: int) -> Vector2i:
	return Vector2i(along, across) if axis == 0 else Vector2i(across, along)


static func _shape(source: Dictionary, road: Dictionary, pose: Dictionary) -> Dictionary:
	var result := source.duplicate(false)
	result.rings = source.rings.duplicate()
	result.traces = source.traces.duplicate()
	var marker: String = road.nodes[1]
	result.rings[marker] = [pose.point.x, pose.point.y]
	var parts: Array = [pose.path.slice(0, pose.marked + 1), pose.path.slice(pose.marked)]
	for i: int in 2:
		var edge: int = road.edges[i]
		var points: Array = parts[i]
		if source.trace_ends[edge][0] != road.nodes[i]:
			points.reverse()
		var flat := []
		for p: Vector2i in points:
			flat.append_array([p.x, p.y])
		result.traces[edge] = flat
	return result


static func _placement(source: Dictionary, road: Dictionary, pose: Dictionary, roads: Array, zones: Dictionary, formation: Dictionary, protected: Array) -> Dictionary:
	var point := Vector2(pose.point)
	var bodies := Rect2(point, Vector2.ONE).grow(Metrics.drawing_radius(source) + int(source.ring_city_gap))
	var path: Array = pose.path if pose.has("path") else [pose.start, pose.point, pose.finish]
	var streets := []
	for index: int in path.size() - 1:
		streets.append(Rect2(Vector2(path[index]), Vector2.ZERO).expand(Vector2(path[index + 1])).grow(float(source.city_trace_gap) + 1.0))
	var blocked := {}
	for id: String in source.sites:
		if road.nodes.has(id):
			continue
		var rect := Tensor.Chains.Repair._node_rect(source, id)
		if bodies.intersects(rect) or streets.any(func(segment): return segment.intersects(rect)):
			blocked[id.get_slice(":",0)] = true
	if pose.has("path"):
		for neighbour: Dictionary in roads:
			if neighbour.edges != road.edges and _blocks(source, neighbour, bodies, streets):
				blocked[neighbour.nodes[0].get_slice(":",0)] = true
				blocked[neighbour.nodes[-1].get_slice(":",0)] = true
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
		if group == "a" or not groups.has(group) or not zones.has(group) or road.nodes.has(id) or protected.has(id) or (
				not formation.is_empty() and formation.cities.has(id)):
			if not fixed.has(id):
				fixed.append(id)
	result.fixed_sites = fixed
	return result


static func _blocks(source: Dictionary, road: Dictionary, marker: Rect2, streets: Array) -> bool:
	for node: String in road.nodes:
		if not source.rings.has(node):
			continue
		var rect := Tensor.Chains.Repair._node_rect(source, node).grow(float(source.ring_trace_gap))
		if marker.intersects(rect) or streets.any(func(segment): return segment.intersects(rect)):
			return true
	for edge: int in road.edges:
		var path: Array = source.traces[edge]
		for i: int in range(0, path.size() - 2, 2):
			var segment := Rect2(Vector2(path[i], path[i+1]), Vector2.ZERO).expand(Vector2(path[i+2], path[i+3])).grow(0.01)
			if marker.intersects(segment) or streets.any(func(other): return other.intersects(segment)):
				return true
	return false
