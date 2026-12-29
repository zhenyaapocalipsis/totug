extends RefCounted

const Zones = preload("res://core/map/board_tile_zones.gd")
const Metrics = Zones.Metrics
const Policy = preload("res://core/map/prepared/city_policy.gd")
const Strict = preload("res://core/map/prepared/scored_choice.gd")
const Rules = Strict.Rules


## Fit Vrith between its neighbouring tile and the border-pinned shrine.
## Leave the shrine, the other cities and all markers in place.
static func improve(source: Dictionary, stop: Callable, validator: Callable) -> Dictionary:
	if source.get("troop_diameter") != Metrics.TROOP_DIAMETER or not source.get("grid_routed", false) or not source.has("tile_zones"):
		return {}
	var zones := Policy.zones(source)
	var before := Rules.score(source)
	for hex: String in source.tile_zones:
		if stop.call():
			break
		var links := Zones.vrith_connections(source, hex)
		if links.is_empty() or Zones.vrith_beside_lolth(source, hex):
			continue
		var exterior := {"nodes": source.trace_ends[links.outer], "edges": [links.outer]}
		if int(Rules.local_score(source, exterior)[1]) == 0:
			continue
		var cities: Dictionary = source.sites
		var shrine: Array = cities[links.lolth].rect
		var current: Array = cities[links.vrith].rect
		var neighbour: String = links.neighbour
		var box := Rules.Router.Chains.Repair._node_rect(source, neighbour)
		var left: bool = box.end.x <= shrine[0]
		if not left and box.position.x < shrine[0] + shrine[2]:
			continue
		var zone: Array = zones[hex]
		var gap := int(source.city_gap)
		var outer_gap := gap if cities.has(neighbour) else int(source.ring_city_gap)
		var x_min := ceili(zone[0])
		var x_max := floori(zone[0] + zone[2] - current[2])
		if left:
			x_min = maxi(x_min, ceili(box.end.x + outer_gap))
			x_max = mini(x_max, int(shrine[0] - gap - current[2]))
		else:
			x_min = maxi(x_min, int(shrine[0] + shrine[2] + gap))
			x_max = mini(x_max, floori(box.position.x - outer_gap - current[2]))
		var axis: float = shrine[1] + shrine[3] * 0.5
		var y := roundi(axis - current[3] * 0.5)
		var inset := Metrics.CITY_PIN_INSET
		var pin_min := maxi(y, int(shrine[1])) + inset
		var pin_max := mini(y + int(current[3]), int(shrine[1] + shrine[3])) - inset - 1
		if cities.has(neighbour):
			pin_min = maxi(pin_min, int(box.position.y) + inset)
			pin_max = mini(pin_max, int(box.end.y) - inset - 1)
		else:
			var ring_y: int = source.rings[neighbour][1]
			pin_min = maxi(pin_min, ring_y)
			pin_max = mini(pin_max, ring_y)
		if y < ceili(zone[1]) or y + current[3] > floori(zone[1] + zone[3]) or pin_min > pin_max:
			continue
		var pins := range(pin_min, pin_max + 1)
		pins.sort_custom(func(a, b): return absf(a - axis) < absf(b - axis))
		var positions := range(x_max, x_min - 1, -1) if left else range(x_min, x_max + 1)
		for x: int in positions:
			for pin: int in pins:
				if stop.call():
					return {}
				var value := Policy.move(source, {links.vrith: Vector2i(x - int(current[0]), y - int(current[1]))})
				_join(value, links.inner, links.vrith, links.lolth, pin, left)
				_join(value, links.outer, links.vrith, neighbour, pin, not left)
				if Rules.Router.System.better(Rules.score(value), before) and Policy.valid(source, value, zones) and (
					Strict.EntryPolicy.straight_lead_issues(value).is_empty() and validator.call(value)):
					return value
	return {}


static func _join(view: Dictionary, edge: int, from: String, to: String, y: int, east: bool) -> void:
	var city: Array = view.sites[from].rect
	var x := int(city[0] + city[2] - 1) if east else int(city[0])
	var end: int
	if view.sites.has(to):
		var other: Array = view.sites[to].rect
		end = int(other[0]) if east else int(other[0] + other[2] - 1)
	else:
		end = view.rings[to][0]
	view.traces[edge] = [x, y, end, y] if view.trace_ends[edge][0] == from else [end, y, x, y]
