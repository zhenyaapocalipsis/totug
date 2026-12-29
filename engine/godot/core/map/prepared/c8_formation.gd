extends RefCounted

const Metrics = preload("res://core/map/board_metrics.gd")
const Zones = preload("res://core/map/board_tile_zones.gd")
const Tensor = preload("res://core/map/prepared/prepared_tensor.gd")
const Components = preload("res://core/map/prepared/prepared_components.gd")
const Chains = Tensor.Chains

## Uses native IDs. Which city heads up or down depends on its external
## connection in this rotation. The cities without such a connection
## retain their relative vertical order.
static func describe(drawing: Dictionary, zones: Dictionary) -> Dictionary:
	for tile: String in ["c7", "c8"]:
		var prefix := tile + ":C8_"
		var hub := prefix + "route1"
		if not zones.has(tile) or not drawing.rings.has(hub):
			continue
		var cities: Array = drawing.sites.keys().filter(func(id): return id.begins_with(prefix))
		if cities.size() != 3:
			return {}
		cities.sort_custom(func(a, b): return drawing.sites[a].rect[1] < drawing.sites[b].rect[1] or (
			drawing.sites[a].rect[1] == drawing.sites[b].rect[1] and a < b))
		var rows := ["", "", ""]
		for ends: Array in drawing.trace_ends:
			if ends.size() != 2 or ends[0].begins_with(prefix) == ends[1].begins_with(prefix):
				continue
			var own: String = ends[0] if ends[0].begins_with(prefix) else ends[1]
			var other: String = ends[1] if own == ends[0] else ends[0]
			var cell: Array = drawing.tile_cells.get(other.get_slice(":", 0), [])
			if own == hub or cell.is_empty() or cell[1] == drawing.tile_cells[tile][1]:
				continue
			var row := 0 if cell[1] < drawing.tile_cells[tile][1] else 2
			for local: Array in drawing.trace_ends:
				if not local.has(own):
					continue
				for id: String in local:
					if cities.has(id):
						rows[row] = id
		if rows[0] != "" and rows[0] == rows[2]:
			rows = ["", "", ""]
		var unused: Array = cities.filter(func(id): return not rows.has(id))
		for row: int in rows.size():
			if rows[row] == "":
				rows[row] = unused.pop_front()
		return _positions(drawing, zones[tile], rows, hub, tile == "c7")
	return {}


static func _positions(drawing: Dictionary, zone: Array, cities: Array, hub: String, left: bool) -> Dictionary:
	var outer := ceili(zone[0]) if left else floori(zone[0] + zone[2]) - 1
	var top := ceili(zone[1])
	var bottom := floori(zone[1] + zone[3])
	var width: int = drawing.sites[cities[1]].rect[2]
	var reach := Metrics.drawing_radius(drawing) + int(drawing.get("ring_city_gap", Metrics.RING_CITY_GAP))
	var axis := outer + (width + reach) * (1 if left else -1)
	var positions := {}
	for index: int in cities.size():
		var id: String = cities[index]
		var r: Array = drawing.sites[id].rect
		# Put the straight vertical arm on the innermost legal pin.
		# A more outward frame would put that arm in the corner margin.
		var inset := Metrics.CITY_PIN_INSET
		var x := axis - (int(r[2]) - 1 - inset if left else inset)
		var y := int(r[1])
		if index == 0:
			y = top
		elif index == 1:
			x = outer if left else outer - int(r[2]) + 1
		else:
			y = bottom - int(r[3])
		positions[id] = Vector2i(x, y)
	var upper_end: int = top + int(drawing.sites[cities[0]].rect[3])
	var lower_start: int = positions[cities[2]].y
	var gap := int(drawing.get("city_gap", Metrics.CITY_GAP))
	return {
		"cities": cities, "hub": hub, "axis": axis, "positions": positions, "left": left,
		"city_y": Vector2i(upper_end + gap, lower_start - gap - int(drawing.sites[cities[1]].rect[3])),
		"hub_y": Vector2i(upper_end + reach, lower_start - reach - 1),
	}


static func matches(drawing: Dictionary, formation: Dictionary) -> bool:
	if formation.is_empty():
		return true
	var city: String = formation.cities[1]
	var hub: Array = drawing.rings[formation.hub]
	var middle: Array = drawing.sites[city].rect
	if hub[0] != formation.axis or hub[1] < formation.hub_y.x or hub[1] > formation.hub_y.y:
		return false
	if middle[1] < formation.city_y.x or middle[1] > formation.city_y.y:
		return false
	var inset := Metrics.CITY_PIN_INSET
	if hub[1] < middle[1] + inset or hub[1] > middle[1] + middle[3] - 1 - inset:
		return false
	for id: String in formation.cities:
		var r: Array = drawing.sites[id].rect
		var position: Vector2i = formation.positions[id]
		if r[0] != position.x or (id != city and r[1] != position.y):
			return false
	var arms := _arms(drawing, formation)
	if arms.size() != 3:
		return false
	for id: String in arms:
		var trace: Array = drawing.traces[arms[id]]
		var pin := _pin(drawing, formation, id, Vector2i(hub[0], hub[1]))
		var expected := _trace(drawing.trace_ends[arms[id]], id, pin, Vector2i(hub[0], hub[1]))
		if not Components.same_points(trace, expected):
			return false
	return true


static func place(source: Dictionary, formation: Dictionary, city_y: int, hub_y: int) -> Dictionary:
	var result := source.duplicate(true)
	var middle: String = formation.cities[1]
	var hub: String = formation.hub
	for id: String in formation.cities:
		var position: Vector2i = formation.positions[id]
		if id == middle:
			position.y = city_y
		var r: Array = result.sites[id].rect
		Zones.translate_frame(result, id, Vector2(position.x - r[0], position.y - r[1]))
		if result.has("edge_sites"):
			result.edge_sites[id] = [id == middle, false]
	var centre := Vector2i(formation.axis, hub_y)
	result.rings[hub] = [centre.x, centre.y]
	result.slots[hub].x = centre.x
	result.slots[hub].y = centre.y
	var arms := _arms(result, formation)
	for id: String in arms:
		var edge: int = arms[id]
		result.traces[edge] = _trace(result.trace_ends[edge], id, _pin(result, formation, id, centre), centre)
	return result


static func _pin(drawing: Dictionary, formation: Dictionary, id: String, centre: Vector2i) -> Vector2i:
	var r: Array = drawing.sites[id].rect
	if id == formation.cities[1]:
		return Vector2i(int(r[0] + r[2] - 1) if formation.left else int(r[0]), centre.y)
	return Vector2i(centre.x, int(r[1] + r[3] - 1) if id == formation.cities[0] else int(r[1]))


static func _trace(ends: Array, id: String, pin: Vector2i, centre: Vector2i) -> Array:
	if ends[0] == id:
		return [pin.x, pin.y, centre.x, centre.y]
	return [centre.x, centre.y, pin.x, pin.y]


static func _arms(drawing: Dictionary, formation: Dictionary) -> Dictionary:
	var result := {}
	for edge: int in drawing.trace_ends.size():
		var ends: Array = drawing.trace_ends[edge]
		if ends.has(formation.hub):
			for id: String in ends:
				if formation.cities.has(id):
					result[id] = edge
	return result


## Try vertical positions with complete rerouting of the roads that touch
## the moved frames or junction. Commit only a fully audited drawing.
static func fit(source: Dictionary, formation: Dictionary, validator: Callable, stop: Callable) -> Dictionary:
	var best := {}
	var limit: Array = []
	var hub: String = formation.hub
	var current_y := int(source.rings[hub][1])
	var hub_rows := range(formation.hub_y.x, formation.hub_y.y + 1)
	hub_rows.sort_custom(func(a, b): return absi(a - current_y) < absi(b - current_y))
	var arm_edges := _arms(source, formation).values()
	var affected := []
	var all_chains := Chains.chains(source)
	for chain: Dictionary in all_chains:
		if chain.edges.any(func(edge): return arm_edges.has(edge)):
			continue
		if chain.nodes.any(func(id): return id == hub or formation.cities.has(id)):
			affected.append(chain)
	for hub_y: int in hub_rows:
		if stop.call():
			break
		var city_y := clampi(hub_y - int(source.sites[formation.cities[1]].rect[3]) / 2, formation.city_y.x, formation.city_y.y)
		var placed := place(source, formation, city_y, hub_y)
		var candidate := _route_pose(placed, formation, affected, all_chains, arm_edges, stop)
		if not candidate.is_empty() and matches(candidate, formation) and validator.call(candidate):
			var score := Tensor.Rules.score(candidate)
			if limit.is_empty() or Tensor.Rules.Router.System.better(score, limit):
				best = candidate
				limit = score
	return best


## Both free Y coordinates can be changed while keeping the three arms
## straight. A central city move may also change an exterior connection.
static func improve(source: Dictionary, formation: Dictionary, validator: Callable, stop: Callable) -> Dictionary:
	var hub_y: int = source.rings[formation.hub][1]
	var city_y: int = source.sites[formation.cities[1]].rect[1]
	var best := source
	var score := Tensor.Rules.score(source)
	var all_chains := Chains.chains(source)
	var arms := _arms(source, formation).values()
	for offset: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
			Vector2i(-1, -1), Vector2i(1, 1)]:
		if stop.call():
			break
		var posed := place(source, formation, city_y + offset.x, hub_y + offset.y)
		if not matches(posed, formation):
			continue
		var touched := []
		if offset.x != 0:
			touched.append(formation.cities[1])
		if offset.y != 0:
			touched.append(formation.hub)
		var affected := all_chains.filter(func(chain): return (
			chain.nodes.any(func(id): return touched.has(id)) and not chain.edges.any(func(edge): return arms.has(edge))))
		var candidate := _route_pose(posed, formation, affected, all_chains, arms, stop)
		if candidate.is_empty():
			continue
		var candidate_score := Tensor.Rules.score(candidate)
		if Tensor.Rules.Router.System.better(candidate_score, score) and validator.call(candidate):
			best = candidate
			score = candidate_score
	return {} if best == source else best


static func _route_pose(placed: Dictionary, formation: Dictionary, affected: Array, chains: Array, arms: Array, stop: Callable) -> Dictionary:
	var hub: String = formation.hub
	var incident := range(placed.trace_ends.size()).filter(func(edge): return placed.trace_ends[edge].has(hub))
	if incident.size() != 5 or not placed.get("short_diagonal_ring_nodes", []).has(hub):
		return _reroute(placed, affected, chains, arms, stop)
	var external := incident.filter(func(edge): return not arms.has(edge))
	var pending := affected.duplicate()
	for chain: Dictionary in chains:
		if not pending.has(chain) and chain.edges.any(func(edge): return external.has(edge)):
			pending.append(chain)
	var centre: Array = placed.rings[hub]
	var x_sign := 1 if formation.left else -1
	for edge: int in external:
		for y_sign: int in [-1, 1]:
			for distance: int in range(9, 13):
				if stop.call():
					return {}
				var trial := placed.duplicate(true)
				trial._offline_native_degrees = {hub: 5}
				var end := [centre[0] + distance * x_sign, centre[1] + distance * y_sign]
				trial.traces[edge] = centre + end if trial.trace_ends[edge][0] == hub else end + centre
				var result := _reroute(trial, pending, chains, arms, stop)
				if not result.is_empty():
					result.erase("_offline_native_degrees")
					return result
	return {}


static func _reroute(placed: Dictionary, affected: Array, all_chains: Array, arm_edges: Array, stop: Callable) -> Dictionary:
	var opened := placed.duplicate(true)
	for chain: Dictionary in affected:
		Chains._hide(opened, chain)
	var quality := Tensor.Rules.Router.Quality.inspect(opened)
	var blocked := {}
	for pair: Array in quality.overlap_nodes + quality.close_nodes:
		for node: String in pair:
			if opened.rings.has(node):
				blocked[node] = true
	var pending := affected.duplicate()
	for chain: Dictionary in all_chains:
		if pending.has(chain) or chain.edges.any(func(edge): return arm_edges.has(edge)):
			continue
		if chain.nodes.slice(1, -1).any(func(id): return blocked.has(id)) or chain.edges.any(func(edge): return quality.bad_traces.has(edge)):
			Chains._hide(opened, chain)
			pending.append(chain)
	var initial := _solve(opened, placed, pending, stop)
	if not initial.is_empty() or stop.call():
		return initial
	# A pinned corner city's other roads can block the only normal entry.
	# Open that terminal's neighbouring roads on a second attempt.
	var terminals := {}
	for chain: Dictionary in pending:
		terminals[chain.nodes[0]] = true
		terminals[chain.nodes[-1]] = true
	for chain: Dictionary in all_chains:
		if pending.has(chain) or chain.edges.any(func(edge): return arm_edges.has(edge)):
			continue
		if terminals.has(chain.nodes[0]) or terminals.has(chain.nodes[-1]):
			Chains._hide(opened, chain)
			pending.append(chain)
	return _solve(opened, placed, pending, stop)


static func _solve(source: Dictionary, placed: Dictionary, pending: Array, stop: Callable) -> Dictionary:
	var opened := source.duplicate(true)
	for chain: Dictionary in pending:
		if stop.call():
			return {}
		var context := opened.duplicate(true)
		Chains._restore(opened, placed, chain)
		opened = Tensor.best_choice(opened, chain, [0, 3, INF], true, stop, context, {}, true)
		if opened.is_empty():
			return {}
	return opened
