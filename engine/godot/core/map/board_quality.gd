extends RefCounted

const Metrics = preload("res://core/map/board_metrics.gd")

## Geometry checks on the exported pixels, independent of the layout solver.
static func inspect(s: Dictionary, ring_radius := Metrics.RADIUS) -> Dictionary:
	var sites := {}
	var nodes := {}
	for id: String in s["sites"]:
		var r: Array = s["sites"][id]["rect"]
		sites[id] = Rect2(r[0], r[1], r[2], r[3])
		nodes[id] = sites[id]
	for id: String in s["rings"]:
		var p: Array = s["rings"][id]
		nodes[id] = Rect2(p[0] - ring_radius, p[1] - ring_radius,
			ring_radius * 2 + 1, ring_radius * 2 + 1)
	var overlaps := 0
	var overlap_nodes := []
	var ids: Array = nodes.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if (nodes[ids[i]] as Rect2).intersects(nodes[ids[j]]):
				overlaps += 1
				overlap_nodes.append([ids[i], ids[j]])
	var close_nodes := []
	for ring: String in s["rings"]:
		for city: String in sites:
			if not (nodes[ring] as Rect2).intersects(sites[city]) and (nodes[ring] as Rect2).grow(2).intersects(sites[city]): close_nodes.append([ring,city])
	var segments := []
	var foreign_hits := 0
	var bad_traces := {}
	var outside := 0
	var diagonals := 0
	var frame: Array = s.get("frame_bounds",[])
	var bounds := Rect2(frame[0],frame[1],frame[2],frame[3]) if frame.size() == 4 else Rect2()
	if bounds.has_area():
		for rect: Rect2 in nodes.values():
			if not bounds.encloses(rect): outside += 1
	for t in s["traces"].size():
		var f: Array = s["traces"][t]
		if bounds.has_area():
			for k in range(0,f.size(),2):
				if not bounds.has_point(Vector2(f[k],f[k+1])):
					outside += 1
					bad_traces[t] = true
					break
		for k in range(0, f.size() - 2, 2):
			var a := Vector2(f[k], f[k + 1])
			var b := Vector2(f[k + 2], f[k + 3])
			if a.x != b.x and a.y != b.y:
				diagonals += 1
				bad_traces[t] = true
			segments.append([Rect2(a, Vector2.ZERO).expand(b).grow(0.01), t, k / 2])
		for id: String in sites:
			if (s["trace_ends"][t] as Array).has(id):
				continue
			var rect: Rect2 = sites[id]
			# One empty raster pixel between a 1px trace and the city frame.
			# Rect2.end is exclusive, so offset the pixel envelope by half a pixel.
			var margin := rect.grow(1)
			margin.position -= Vector2(0.5, 0.5)
			for k in range(0, f.size() - 2, 2):
				var a := Vector2(f[k], f[k + 1])
				var b := Vector2(f[k + 2], f[k + 3])
				var segment := Rect2(a, Vector2.ZERO).expand(b).grow(0.01)
				if segment.intersects(margin):
					if _port_contact(s, t, id, segment.intersection(margin)):
						continue
					foreign_hits += 1
					bad_traces[t] = true
					break
	var crossings := 0
	for i in segments.size():
		for j in range(i + 1, segments.size()):
			var a: Array = segments[i]
			var b: Array = segments[j]
			if a[1] == b[1] and absi(a[2] - b[2]) <= 1:
				continue
			if not (a[0] as Rect2).intersects(b[0]):
				continue
			var intersection := (a[0] as Rect2).intersection(b[0])
			var hidden := false
			for rect: Rect2 in sites.values():
				if rect.grow(0.02).encloses(intersection):
					hidden = true
			if hidden:
				continue
			var shared := false
			if a[1] != b[1]:
				for id: String in s["trace_ends"][a[1]]:
					if not (s["trace_ends"][b[1]] as Array).has(id):
						continue
					if nodes.has(id) and (nodes[id] as Rect2).grow(0.02).encloses(intersection):
						shared = true
					elif s["ports"].has(id):
						var p: Array = s["ports"][id]
						if Rect2(p[0] - 0.1, p[1] - 0.1, 0.2, 0.2).encloses(intersection):
							shared = true
			if not shared:
				crossings += 1
				bad_traces[a[1]] = true
				bad_traces[b[1]] = true
	return {"overlaps": overlaps, "crossings": crossings, "foreign_hits": foreign_hits, "outside":outside, "diagonals":diagonals,
		"layout_issues": layout_issues(s), "bad_traces": bad_traces.keys(), "overlap_nodes": overlap_nodes,"close_nodes":close_nodes}


## A city-to-city connection is split at a hex port. The second half may
## touch the first city's frame only at that shared port, never elsewhere.
static func _port_contact(s: Dictionary, edge: int, city: String, contact: Rect2) -> bool:
	for port: String in s["trace_ends"][edge]:
		if not s["ports"].has(port):
			continue
		var p: Array = s["ports"][port]
		if not Rect2(p[0] - 2, p[1] - 2, 4, 4).encloses(contact):
			continue
		for other in s["trace_ends"].size():
			var ends: Array = s["trace_ends"][other]
			if other != edge and ends.has(port) and ends.has(city):
				return true
	return false


## A3 layout is a contract: routing and spacing must preserve its axes.
static func layout_issues(s: Dictionary) -> Array:
	var issues := []
	var f: Array = s.get("frame_bounds",[])
	if f.size() == 4:
		var frame := Rect2(f[0],f[1],f[2],f[3])
		for id: String in s["sites"]:
			var r: Array = s["sites"][id]["rect"]
			var dx := minf(absf(r[0]-frame.position.x),absf(frame.end.x-r[0]-r[2]))
			var dy := minf(absf(r[1]-frame.position.y),absf(frame.end.y-r[1]-r[3]))
			var snap := float(s.get("edge_snap",8.0))
			if dx > 0.01 and dx <= snap: issues.append("unpinned_x:"+id)
			if dy > 0.01 and dy <= snap: issues.append("unpinned_y:"+id)
	var axes: Array = s.get("column_axes",[])
	if axes.is_empty(): return issues
	if axes.size() != 5: return ["column_count"]
	var step := float(axes[1])-float(axes[0])
	for i in 5:
		if float(axes[i]) != roundf(float(axes[i])): issues.append("fractional_axis")
		if not is_equal_approx(float(axes[i]),float(axes[0])+step*i): issues.append("unequal_step")
	if s["sites"].has("a:A3_site6"):
		var r: Array = s["sites"]["a:A3_site6"]["rect"]
		# Odd viewport widths put their mathematical centre between native pixels.
		if absf(float(r[0])+float(r[2])*0.5-float(s["size"][0])*0.5) > 0.5: issues.append("web_not_centred")
	var frames := {}
	for id: String in s["sites"]:
		var hex := id.get_slice(":",0)
		var r: Array = s["sites"][id]["rect"]
		var rect := Rect2(r[0],r[1],r[2],r[3])
		frames[hex] = (frames[hex] as Rect2).merge(rect) if frames.has(hex) else rect
	for hex: String in frames:
		var col := int(s.get("column_by_hex",{}).get(hex,-1))
		if col < 0 or col >= 5:
			issues.append("missing_column:"+hex)
		elif (col == 0 or col == 4) and not s.get("edge_sites",{}).is_empty():
			# Outer columns align their city frames, rather than differently sized centres.
			var frame: Rect2 = frames[hex]
			var edge := frame.position.x if col == 0 else frame.end.x
			var margin := float(s.get("frame_margin",4.0))
			var expected := margin if col == 0 else float(s["size"][0])-margin
			if absf(edge-expected) > 2.0: issues.append("edge_drift:"+hex)
		elif absf(floorf((frames[hex] as Rect2).get_center().x)-float(axes[col])) > 1:
			issues.append("column_drift:"+hex)
	return issues
