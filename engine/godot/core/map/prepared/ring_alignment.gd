extends RefCounted

const Strict = preload("res://core/map/prepared/scored_choice.gd")
const Identity = preload("res://core/map/prepared/identity.gd")
const Metrics = preload("res://core/map/board_metrics.gd")
const Rendering = Strict.Rules.Rendering

## Only nudge visibly near rows and columns. The span is measured in ring
## pitches, so the same search works on the legacy and current drawings.
const MAX_OFFSET := 4
const MAX_PITCHES := 2


static func improve(source: Dictionary, validator: Callable, stop: Callable) -> Dictionary:
	if not source.get("grid_routed", false) or not source.ports.is_empty():
		return {}
	var drawing := source
	var changes: Array = []
	while not stop.call():
		var move := _first_move(drawing, validator, stop)
		if move.is_empty():
			break
		drawing = move.drawing
		changes.append(move.pair)
	return {} if changes.is_empty() else {"drawing": drawing, "pairs": changes}


static func aligned_pairs(drawing: Dictionary) -> Array:
	return _near_pairs(drawing).filter(func(pair): return pair.offset == 0)


static func _first_move(source: Dictionary, validator: Callable, stop: Callable) -> Dictionary:
	var pairs := _near_pairs(source)
	var existing := pairs.filter(func(pair): return pair.offset == 0)
	if pairs.size() == existing.size():
		return {}
	var model := _lanes(source, existing)
	if model.is_empty():
		return {}
	var before := Strict.score(source)
	for pair: Dictionary in pairs:
		if stop.call():
			return {}
		if pair.offset == 0:
			continue
		var axis: int = pair.axis
		var left: int = model.rings[pair.rings[0]]
		var right: int = model.rings[pair.rings[1]]
		var a: int = model.points[left][axis]
		var b: int = model.points[right][axis]
		var roots: Array = model.roots[axis]
		var locks: Dictionary = model.locks[axis]
		var coordinates := range(mini(a, b), maxi(a, b) + 1)
		coordinates.sort_custom(func(x, y): return absi(2 * x - a - b) < absi(2 * y - a - b))
		for at: int in coordinates:
			if stop.call():
				return {}
			if (at != a and locks.has(roots[left])) or (at != b and locks.has(roots[right])):
				continue
			var shifts := {roots[left]: at - a, roots[right]: at - b}
			var candidate := _move(source, model, axis, shifts)
			if candidate.is_empty() or aligned_pairs(candidate).size() <= existing.size():
				continue
			var after := Strict.score(candidate)
			if after.slice(0, 3) != before.slice(0, 3) or after[3] > before[3] or after[4] > before[4]:
				continue
			if not _valid(candidate, source) or not validator.call(candidate):
				continue
			return {"drawing": candidate, "pair": {"rings": pair.rings, "axis": axis, "coordinate": at}}
	return {}


static func _near_pairs(drawing: Dictionary) -> Array:
	var rings: Dictionary = drawing.rings
	var ids: Array = rings.keys()
	ids.sort()
	var pitch := 2 * Metrics.drawing_radius(drawing) + 1 + Metrics.RING_GAP
	var pairs: Array = []
	for left: int in ids.size():
		var a: Array = rings[ids[left]]
		for right: int in range(left + 1, ids.size()):
			var b: Array = rings[ids[right]]
			for axis: int in 2:
				var offset := absi(int(a[axis] - b[axis]))
				var span := absi(int(a[1 - axis] - b[1 - axis]))
				if offset <= MAX_OFFSET and span >= pitch and span <= MAX_PITCHES * pitch:
					pairs.append({"rings": [ids[left], ids[right]], "axis": axis, "offset": offset, "span": span})
	pairs.sort_custom(func(a, b):
		return a.span < b.span if a.offset == b.offset else a.offset < b.offset)
	return pairs


## A straight segment shares its transverse coordinate, including through a
## ring at the end of one road and the start of another. Union those points so
## a move translates the entire lane without inserting a kink.
static func _lanes(source: Dictionary, existing: Array) -> Dictionary:
	var points: Array[Vector2i] = []
	var rings: Dictionary = {}
	var lines: Array = []
	var fixed_points: Array[int] = []
	for id: String in source.rings:
		var point: Array = source.rings[id]
		if point[0] != int(point[0]) or point[1] != int(point[1]):
			return {}
		rings[id] = points.size()
		points.append(Vector2i(point[0], point[1]))
	for edge: int in source.traces.size():
		var path: Array = source.traces[edge]
		var ends: Array = source.trace_ends[edge]
		var line: Array[int] = []
		if path.size() < 4:
			return {}
		for index: int in range(0, path.size(), 2):
			var point := Vector2i(path[index], path[index + 1])
			if point.x != path[index] or point.y != path[index + 1]:
				return {}
			var node: String = ends[0] if index == 0 else (ends[1] if index == path.size() - 2 else "")
			if rings.has(node):
				var ring: int = rings[node]
				if point != points[ring]:
					return {}
				line.append(ring)
			else:
				line.append(points.size())
				points.append(point)
		lines.append(line)
		for index: int in range(1, line.size()):
			var delta: Vector2i = points[line[index]] - points[line[index - 1]]
			if delta.x != 0 and delta.y != 0:
				fixed_points.append(line[index - 1])
				fixed_points.append(line[index])
	var all_roots: Array = []
	var all_locks: Array = []
	for axis: int in 2:
		var parents := range(points.size())
		for line: Array in lines:
			for index: int in range(1, line.size()):
				var a: int = line[index - 1]
				var b: int = line[index]
				if points[a][axis] == points[b][axis]:
					parents[_root(parents, a)] = _root(parents, b)
		for pair: Dictionary in existing:
			if pair.axis == axis:
				parents[_root(parents, rings[pair.rings[0]])] = _root(parents, rings[pair.rings[1]])
		var roots := range(points.size())
		for point: int in roots.size():
			roots[point] = _root(parents, point)
		var locks: Dictionary = {}
		for point: int in fixed_points:
			locks[roots[point]] = true
		all_roots.append(roots)
		all_locks.append(locks)
	return {"points": points, "rings": rings, "lines": lines, "roots": all_roots, "locks": all_locks}


static func _root(parents: Array, point: int) -> int:
	while parents[point] != point:
		point = parents[point]
	return point


static func _move(source: Dictionary, model: Dictionary, axis: int, shifts: Dictionary) -> Dictionary:
	var roots: Array = model.roots[axis]
	var original: Array = model.points
	var points := original.duplicate()
	for index: int in points.size():
		points[index][axis] += shifts.get(roots[index], 0)
	var candidate := source.duplicate()
	candidate.traces = source.traces.duplicate()
	for edge: int in model.lines.size():
		var line: Array = model.lines[edge]
		var path: Array = []
		var changed := false
		for index: int in line.size():
			var point: Vector2i = points[line[index]]
			changed = changed or point != original[line[index]]
			if index > 0:
				var old_delta: int = original[line[index]][axis] - original[line[index - 1]][axis]
				var new_delta: int = point[axis] - points[line[index - 1]][axis]
				if signi(old_delta) != signi(new_delta):
					return {}
			path.append(point.x)
			path.append(point.y)
		if changed:
			candidate.traces[edge] = path
	candidate.rings = source.rings.duplicate()
	candidate.slots = source.slots.duplicate()
	for id: String in model.rings:
		var index: int = model.rings[id]
		var at: Vector2i = points[index]
		if at == original[index]:
			continue
		candidate.rings[id] = [at.x, at.y]
		candidate.slots[id] = source.slots[id].duplicate()
		candidate.slots[id].x = at.x
		candidate.slots[id].y = at.y
	return candidate


static func _valid(candidate: Dictionary, source: Dictionary) -> bool:
	return (Strict.valid(candidate, source) and Strict.no_shoulders(candidate)
		and Identity.identity_entry_issues(candidate).is_empty()
		and Strict.EntryPolicy.straight_lead_issues(candidate).is_empty()
		and Rendering.trace_clearance_valid(candidate))
