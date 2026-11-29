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
	var margins := {}
	for id: String in nodes:
		var margin: Rect2 = (nodes[id] as Rect2).grow(1)
		margin.position-=Vector2(0.5,0.5)
		margins[id]=margin
	var incident := {}
	for edge in s["trace_ends"].size():
		for id: String in s["trace_ends"][edge]:
			if not incident.has(id): incident[id]=[]
			incident[id].append(edge)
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
	var ring_hits := []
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
		var line_segments: Array[Rect2] = []
		var trace_bounds := Rect2()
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
			var segment := Rect2(a,Vector2.ZERO).expand(b).grow(0.01)
			segments.append([segment,t,k/2])
			line_segments.append(segment)
			trace_bounds=trace_bounds.merge(segment) if trace_bounds.has_area() else segment
		for id: String in nodes:
			if (s["trace_ends"][t] as Array).has(id):
				continue
			# One empty raster pixel between a 1px trace and the city frame.
			# Rect2.end is exclusive, so offset the pixel envelope by half a pixel.
			var margin: Rect2 = margins[id]
			if not trace_bounds.intersects(margin): continue
			for segment: Rect2 in line_segments:
				if segment.intersects(margin):
					if sites.has(id) and _port_contact(s, t, id, segment.intersection(margin)):
						continue
					foreign_hits += 1
					if s["rings"].has(id): ring_hits.append([t,id])
					bad_traces[t] = true
					break
	var crossings := 0
	var city_entries := []
	for id: String in (sites.keys() if s.get("normal_city_entries",false) else []):
		for edge: int in incident.get(id,[]):
			if city_exit_side(s,edge,id)<0:
				city_entries.append([id,edge])
				if s.get("normal_city_entries",false):crossings+=1;bad_traces[edge]=true
	var ring_entries := []
	for id: String in s["rings"]:
		var faces := {}
		for edge: int in incident.get(id,[]):
			var face := ring_exit_side(s,edge,id,ring_radius)
			if face < 0 or faces.has(face):
				crossings += 1
				bad_traces[edge] = true
				if faces.has(face): bad_traces[faces[face]] = true
				ring_entries.append([id,edge,faces.get(face,-1),face])
			else: faces[face] = edge
	var intersecting:=_intersecting_segments(segments)
	for i in segments.size():
		for j: int in intersecting[i]:
			var a: Array = segments[i]
			var b: Array = segments[j]
			if a[1] == b[1] and absi(a[2] - b[2]) <= 1:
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
		"layout_issues": layout_issues(s), "bad_traces": bad_traces.keys(), "overlap_nodes": overlap_nodes,"close_nodes":close_nodes,
		"ring_hits":ring_hits,"ring_entries":ring_entries,"city_entries":city_entries}


## The visible pixel frame has four open faces; corners and tangential
## approaches are not entry pins. Follow degree-two technical joins when
## the city half-edge ends before it reaches the frame.
static func city_exit_side(s: Dictionary,edge: int,id: String) -> int:
	var r: Array=s["sites"][id]["rect"]
	var lo:=Vector2(r[0],r[1]);var hi:=lo+Vector2(r[2]-1,r[3]-1)
	var at:=id;var seen:={}
	while not seen.has(edge):
		seen[edge]=true
		var ends: Array=s["trace_ends"][edge];var flat: Array=s["traces"][edge]
		var reverse: bool=ends[1]==at
		for step in range(0,flat.size()-2,2):
			var k: int=flat.size()-2-step if reverse else step
			var next: int=k-2 if reverse else k+2
			var a:=Vector2(flat[k],flat[k+1]);var b:=Vector2(flat[next],flat[next+1])
			if b.x>=lo.x and b.x<=hi.x and b.y>=lo.y and b.y<=hi.y:continue
			if a.y==b.y and a.y>lo.y and a.y<hi.y:
				if b.x>hi.x and a.x<=hi.x:return 0
				if b.x<lo.x and a.x>=lo.x:return 2
			if a.x==b.x and a.x>lo.x and a.x<hi.x:
				if b.y>hi.y and a.y<=hi.y:return 1
				if b.y<lo.y and a.y>=lo.y:return 3
			return -1
		at=ends[0] if reverse else ends[1]
		if not s["ports"].has(at):return -1
		var onward:=-1
		for other in s["trace_ends"].size():
			if not seen.has(other) and s["trace_ends"][other].has(at):
				if onward>=0:return -1
				onward=other
		if onward<0:return -1
		edge=onward
	return -1


## Sweep x intervals, then preserve the original i/j order. Routing uses
## bad_traces insertion order, so spatial pruning must not reorder faults.
static func _intersecting_segments(segments: Array) -> Array:
	var order:=[];var result:=[]
	for i in segments.size():order.append(i);result.append([])
	order.sort_custom(func(a,b):return (segments[a][0] as Rect2).position.x<(segments[b][0] as Rect2).position.x)
	for k in order.size():
		var i: int=order[k];var a: Rect2=segments[i][0]
		for l in range(k+1,order.size()):
			var j: int=order[l];var b: Rect2=segments[j][0]
			if b.position.x>a.end.x:break
			if a.intersects(b):result[mini(i,j)].append(maxi(i,j))
	for entries: Array in result:entries.sort()
	return result


## Identify the face where the road actually leaves the visible marker.
## A bend hidden inside the circle must not disguise two exits on one face.
static func ring_exit_side(s: Dictionary, edge: int, id: String, radius := Metrics.RADIUS) -> int:
	var path: Array = s["traces"][edge]
	var reverse: bool = s["trace_ends"][edge][1] == id
	var at: Array = s["rings"][id]
	var centre := Vector2(at[0],at[1])
	for step in range(0,path.size()-2,2):
		var k: int = path.size()-2-step if reverse else step
		var next: int = k-2 if reverse else k+2
		var a := Vector2(path[k],path[k+1])
		var b := Vector2(path[next],path[next+1])
		if b.distance_squared_to(centre) < radius*radius: continue
		var direction := (b-a).normalized()
		# The visible segment must lie on a central diameter, not merely
		# leave through the correct quadrant after a hidden bend.
		if (not is_zero_approx(direction.x) and not is_equal_approx(a.y,centre.y)) or (not is_zero_approx(direction.y) and not is_equal_approx(a.x,centre.x)): return -1
		return [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP].find(direction)
	return -1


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


## The drawing must preserve the exact game graph and all clickable spaces.
static func topology_issues(s: Dictionary, graph: MapGraph) -> Array:
	var issues := []
	if s["sites"].size() != graph.sites.size(): issues.append("city_count")
	for id: String in graph.sites:
		if not s["sites"].has(id): issues.append("missing_city:"+id)
	if s["slots"].size() != graph.slots.size(): issues.append("slot_count")
	for id: String in graph.slots:
		if not s["slots"].has(id): issues.append("missing_slot:"+id)
	for id: String in s["rings"]:
		var slot: Dictionary = s["slots"].get(id,{})
		if slot.get("x",INF) != s["rings"][id][0] or slot.get("y",INF) != s["rings"][id][1]: issues.append("marker_hit_target:"+id)
	for city: Dictionary in s["sites"].values():
		for id: String in city.get("slots",{}):
			var slot: Dictionary = s["slots"].get(id,{})
			if slot.get("x",INF) != city["slots"][id][0] or slot.get("y",INF) != city["slots"][id][1]: issues.append("city_hit_target:"+id)
	var expected := {}
	for slot: String in graph.slots:
		var a: String = graph.site_of_slot(slot)
		if a.is_empty(): a=slot
		for neighbour: String in graph.adjacent_slots(slot):
			var b: String = graph.site_of_slot(neighbour)
			if b.is_empty(): b=neighbour
			if a != b: expected[_link_key(a,b)]=true
	for site: String in graph.sites:
		for neighbour: String in graph.adjacent_sites(site): expected[_link_key(site,neighbour)]=true
	var adjacency := {}
	for ends: Array in s["trace_ends"]:
		for end in 2:
			if not adjacency.has(ends[end]): adjacency[ends[end]]={}
			adjacency[ends[end]][ends[1-end]]=true
	for port: String in s["ports"]:
		if not adjacency.has(port): continue
		var neighbours: Array = adjacency[port].keys()
		if neighbours.size() != 2: issues.append("port_degree:"+port)
		for a: String in neighbours:
			adjacency[a].erase(port)
			for b: String in neighbours:
				if a != b: adjacency[a][b]=true
		adjacency.erase(port)
	var actual := {}
	for a: String in adjacency:
		for b: String in adjacency[a]: actual[_link_key(a,b)]=true
	for key: String in expected:
		if not actual.has(key): issues.append("missing_link:"+key)
	for key: String in actual:
		if not expected.has(key): issues.append("extra_link:"+key)
	return issues


static func _link_key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a


## The fixed A3 column template and outer city frames must survive routing.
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
	if axes.is_empty():
		if s.get("grid",false): issues.append("missing_column_axes")
		return issues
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
		else:
			var anchor: String = s.get("column_anchors",{}).get(hex,"")
			var box: Rect2 = frames[hex]
			if not anchor.is_empty():
				if not s["sites"].has(anchor) or anchor.get_slice(":",0) != hex:
					issues.append("invalid_anchor:"+hex)
					continue
				var r: Array=s["sites"][anchor]["rect"]
				box=Rect2(r[0],r[1],r[2],r[3])
			if absf(floorf(box.get_center().x)-float(axes[col])) > 1: issues.append("column_drift:"+hex)
	for hex: String in s.get("boundary_rows",{}):
		var row: String = s["boundary_rows"][hex]
		for id: String in s["sites"]:
			if id.get_slice(":",0) != hex: continue
			var r: Array=s["sites"][id]["rect"]
			var edge: float=float(r[1]) if row=="top" else float(r[1]+r[3])
			var expected: float=float(f[1]) if row=="top" else float(f[1]+f[3])
			if not is_equal_approx(edge,expected):issues.append("boundary_row:"+id)
	return issues
