extends RefCounted

const Metrics = preload("res://core/map/board_metrics.gd")
const TraceGeometry=preload("res://core/map/board_trace_geometry.gd")


## Audit the strokes after rounding and integer rasterisation. No routing
## score or pre-render entry check substitutes for these visible gates.
static func rendered_entry_issues(s: Dictionary, protect_entries := true) -> Array:
	var view:=s.duplicate(false);view["traces"]=[]
	var guards:=TraceGeometry.entry_guards(s) if protect_entries else []
	for flat: Array in s["traces"]:
		var points:=PackedVector2Array()
		for k in range(0,flat.size(),2):points.append(Vector2(flat[k],flat[k+1]))
		view["traces"].append(TraceGeometry.raster_path(TraceGeometry.rounded(points,guards)))
	var issues:=[];var faces:={}
	for edge in s["trace_ends"].size():
		for id: String in s["trace_ends"][edge]:
			if s["sites"].has(id) and city_exit_side(view,edge,id)<0:issues.append(["city",id,edge])
			if s["rings"].has(id):
				var side:=ring_exit_side(view,edge,id)
				if not faces.has(id):faces[id]={}
				if side<0 or faces[id].has(side):issues.append(["ring",id,edge])
				else:faces[id][side]=edge
	for id:String in faces:
		var diagonal:int=0
		for face:int in faces[id]:
			if face>=4:diagonal+=1
		if diagonal>1:issues.append(["multiple_diagonal_ring_entries",id])
	return issues

## Geometry checks on the exported pixels, independent of the layout solver.
static func inspect(s: Dictionary, ring_radius := -1,changed_nodes: Dictionary = {},changed_edges: Dictionary = {}) -> Dictionary:
	if ring_radius<0:ring_radius=Metrics.drawing_radius(s)
	var incremental:=not changed_nodes.is_empty() or not changed_edges.is_empty()
	# Moving a city can reveal crossings previously hidden by its body.
	# Placement's fast audit applies only while all city frames stay fixed.
	for id: String in changed_nodes:
		if s.sites.has(id):incremental=false;break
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
		var margin: Rect2 = (nodes[id] as Rect2).grow(float(s.get("city_trace_gap",1)) if sites.has(id) else float(s.get("ring_trace_gap",Metrics.RING_TRACE_GAP)))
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
			if incremental and not changed_nodes.has(ids[i]) and not changed_nodes.has(ids[j]):continue
			if (nodes[ids[i]] as Rect2).intersects(nodes[ids[j]]):
				overlaps += 1
				overlap_nodes.append([ids[i], ids[j]])
	var close_nodes := []
	for ring: String in s["rings"]:
		for city: String in sites:
			if incremental and not changed_nodes.has(ring) and not changed_nodes.has(city):continue
			if not (nodes[ring] as Rect2).intersects(sites[city]) and (nodes[ring] as Rect2).grow(float(s.get("ring_city_gap",2))).intersects(sites[city]): close_nodes.append([ring,city])
	var ring_ids: Array=s.rings.keys()
	for i in ring_ids.size():
		for j in range(i+1,ring_ids.size()):
			if incremental and not changed_nodes.has(ring_ids[i]) and not changed_nodes.has(ring_ids[j]):continue
			var a: Rect2=nodes[ring_ids[i]];var b: Rect2=nodes[ring_ids[j]]
			if not a.intersects(b) and a.grow(float(s.get("ring_gap",0))).intersects(b):close_nodes.append([ring_ids[i],ring_ids[j]])
	var segments := []
	var foreign_hits := 0
	var node_reentries:=[]
	var ring_hits := []
	var bad_traces := {}
	var outside := 0
	var diagonals := 0
	var frame: Array = s.get("frame_bounds",[])
	var bounds := Rect2(frame[0],frame[1],frame[2],frame[3]) if frame.size() == 4 else Rect2()
	if bounds.has_area():
		for id: String in nodes:
			if incremental and not changed_nodes.has(id):continue
			if not bounds.encloses(nodes[id]): outside += 1
	for t in s["traces"].size():
		var f: Array = s["traces"][t]
		var line_segments: Array[Rect2] = []
		var trace_bounds := Rect2()
		if bounds.has_area() and (not incremental or changed_edges.has(t)):
			for k in range(0,f.size(),2):
				if not bounds.has_point(Vector2(f[k],f[k+1])):
					outside += 1
					bad_traces[t] = true
					break
		for k in range(0, f.size() - 2, 2):
			var a := Vector2(f[k], f[k + 1])
			var b := Vector2(f[k + 2], f[k + 3])
			var diagonal_lead:bool=allowed_diagonal_segment(s,t,k/2)
			if (not incremental or changed_edges.has(t)) and a.x != b.x and a.y != b.y and not diagonal_lead:
				diagonals += 1
				bad_traces[t] = true
			var segment := Rect2(a,Vector2.ZERO).expand(b).grow(0.01)
			# Axis-aligned bounding boxes overestimate a diagonal lead's
			# intersection with its cardinal siblings. Their exact visible
			# crossings are checked by TraceGeometry's pixel raster instead.
			if not diagonal_lead:segments.append([segment,t,k/2])
			line_segments.append(segment)
			trace_bounds=trace_bounds.merge(segment) if trace_bounds.has_area() else segment
		for id: String in nodes:
			if incremental and not changed_edges.has(t) and not changed_nodes.has(id):continue
			var own: bool=(s["trace_ends"][t] as Array).has(id);var entry:={}
			if own:
				for end in 2:
					if s.trace_ends[t][end]==id:entry.merge(entry_segments(f,end==1,nodes[id]))
			# Only the terminal lead may meet its own body. Later portions of
			# that SAME road must keep the agreed passing-trace clearance.
			# Rect2.end is exclusive, so offset the pixel envelope by half a pixel.
			var margin: Rect2 = margins[id]
			if not trace_bounds.intersects(margin): continue
			for segment_index in line_segments.size():
				if entry.has(segment_index):continue
				var segment: Rect2=line_segments[segment_index]
				if segment.intersects(margin):
					if allowed_diagonal_segment(s,t,segment_index) and not diagonal_pixels_hit_rect(Vector2(f[segment_index*2],f[segment_index*2+1]),Vector2(f[segment_index*2+2],f[segment_index*2+3]),margin):continue
					if not own and _port_contact(s, t, id, segment.intersection(margin)):
						continue
					foreign_hits += 1
					if own:node_reentries.append([t,id,segment_index])
					if s["rings"].has(id): ring_hits.append([t,id])
					bad_traces[t] = true
					break
	var crossings := 0
	var city_entries := []
	for id: String in (sites.keys() if s.get("normal_city_entries",false) else []):
		for edge: int in incident.get(id,[]):
			if incremental and not changed_nodes.has(id) and not changed_edges.has(edge):continue
			if city_exit_side(s,edge,id)<0:
				city_entries.append([id,edge])
				if s.get("normal_city_entries",false):crossings+=1;bad_traces[edge]=true
	var ring_entries := []
	for id: String in s["rings"]:
		if incremental and not changed_nodes.has(id):
			var affected:=false
			for edge: int in incident.get(id,[]):
				if changed_edges.has(edge):affected=true;break
			if not affected:continue
		var faces := {}
		var diagonal_count:int=0
		for edge: int in incident.get(id,[]):
			var face := ring_exit_side(s,edge,id,ring_radius)
			if face>=4:diagonal_count+=1
			if face < 0 or faces.has(face) or diagonal_count>1:
				crossings += 1
				bad_traces[edge] = true
				if faces.has(face): bad_traces[faces[face]] = true
				ring_entries.append([id,edge,faces.get(face,-1),face])
			else: faces[face] = edge
	var parallel_gap:=int(s.get("parallel_trace_gap",0))
	var intersecting:=_intersecting_segments(segments,parallel_gap)
	for i in segments.size():
		for j: int in intersecting[i]:
			var a: Array = segments[i]
			var b: Array = segments[j]
			if incremental and not changed_edges.has(a[1]) and not changed_edges.has(b[1]):continue
			if a[1] == b[1] and absi(a[2] - b[2]) <= 1:
				continue
			if not (a[0] as Rect2).intersects(b[0]) and not parallel_conflict(a[0],b[0],parallel_gap):continue
			var intersection := conflict_region(a[0],b[0])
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
		"layout_issues": [] if incremental else layout_issues(s), "bad_traces": bad_traces.keys(), "overlap_nodes": overlap_nodes,"close_nodes":close_nodes,
		"ring_hits":ring_hits,"ring_entries":ring_entries,"city_entries":city_entries,"node_reentries":node_reentries}


## The contiguous hidden prefix and its first outward segment are the
## sole permitted contact with an incident node. Re-entering later is a
## physical extra connection even when the abstract edge IDs are intact.
static func entry_segments(path: Array,reverse: bool,body: Rect2) -> Dictionary:
	var result:={}
	if path.size()<4:return result
	var start:=path.size()-2 if reverse else 0
	if not body.has_point(Vector2(path[start],path[start+1])):return result
	for step in range(0,path.size()-2,2):
		var k: int=path.size()-2-step if reverse else step;var next: int=k-2 if reverse else k+2
		result[mini(k,next)/2]=true
		if not body.has_point(Vector2(path[next],path[next+1])):break
	return result


## The visible pixel frame has four open faces; corners and tangential
## approaches are not entry pins. Follow degree-two technical joins when
## the city half-edge ends before it reaches the frame.
static func city_exit_side(s: Dictionary,edge: int,id: String,reference: Array = []) -> int:
	var r: Array=s["sites"][id]["rect"] if reference.is_empty() else reference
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
			if a.y==b.y and a.y>=lo.y+Metrics.CITY_PIN_INSET and a.y<=hi.y-Metrics.CITY_PIN_INSET:
				if b.x>hi.x and a.x<=hi.x:return 0
				if b.x<lo.x and a.x>=lo.x:return 2
			if a.x==b.x and a.x>=lo.x+Metrics.CITY_PIN_INSET and a.x<=hi.x-Metrics.CITY_PIN_INSET:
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
static func conflict_region(a: Rect2,b: Rect2) -> Rect2:
	if a.intersects(b):return a.intersection(b)
	var along:=0 if a.size.x>a.size.y else 1;var across:=1-along
	var lo:=a.position.min(b.position);var hi:=a.end.max(b.end)
	if a.end[along]<b.position[along]:
		lo[along]=a.end[along]-a.size[across];hi[along]=b.position[along]+b.size[across]
	elif b.end[along]<a.position[along]:
		lo[along]=b.end[along]-b.size[across];hi[along]=a.position[along]+a.size[across]
	else:lo[along]=maxf(a.position[along],b.position[along]);hi[along]=minf(a.end[along],b.end[along])
	return Rect2(lo,hi-lo)


static func parallel_conflict(a: Rect2,b: Rect2,gap: int,pixel_width := 0.02) -> bool:
	if gap<=0:return false
	var horizontal:=a.size.y<=pixel_width+0.001 and a.size.x>pixel_width+0.001
	var vertical:=a.size.x<=pixel_width+0.001 and a.size.y>pixel_width+0.001
	if horizontal and b.size.y<=pixel_width+0.001 and b.size.x>pixel_width+0.001:
		var along:=maxf(0,maxf(b.position.x-a.end.x+pixel_width,a.position.x-b.end.x+pixel_width))
		return along<gap+1-0.001 and absf(a.position.y-b.position.y)<gap+1-0.001
	if vertical and b.size.x<=pixel_width+0.001 and b.size.y>pixel_width+0.001:
		var along:=maxf(0,maxf(b.position.y-a.end.y+pixel_width,a.position.y-b.end.y+pixel_width))
		return along<gap+1-0.001 and absf(a.position.x-b.position.x)<gap+1-0.001
	return false


static func _intersecting_segments(segments: Array,padding := 0) -> Array:
	var order:=[];var result:=[]
	for i in segments.size():order.append(i);result.append([])
	order.sort_custom(func(a,b):return (segments[a][0] as Rect2).position.x<(segments[b][0] as Rect2).position.x)
	for k in order.size():
		var i: int=order[k];var a: Rect2=segments[i][0]
		for l in range(k+1,order.size()):
			var j: int=order[l];var b: Rect2=segments[j][0]
			if b.position.x>a.end.x+padding+1:break
			if a.grow(padding).intersects(b):result[mini(i,j)].append(maxi(i,j))
	for entries: Array in result:entries.sort()
	return result


## Identify the face where the road actually leaves the visible marker.
## A bend hidden inside the circle must not disguise two exits on one face.
static func ring_exit_side(s: Dictionary, edge: int, id: String, radius := -1,reference: Array = []) -> int:
	if radius<0:radius=Metrics.drawing_radius(s)
	var diagonal:Dictionary=short_diagonal_entry(s,edge,id,reference)
	if not diagonal.is_empty():return diagonal.face
	var at: Array = s["rings"][id] if reference.is_empty() else reference
	var centre := Vector2(at[0],at[1])
	var node:=id;var seen:={}
	while not seen.has(edge):
		seen[edge]=true
		var path: Array=s["traces"][edge];var ends: Array=s["trace_ends"][edge]
		var reverse: bool=ends[1]==node
		for step in range(0,path.size()-2,2):
			var k: int=path.size()-2-step if reverse else step
			var next: int=k-2 if reverse else k+2
			var a:=Vector2(path[k],path[k+1]);var b:=Vector2(path[next],path[next+1])
			# Match the actual painted disc, including its outline pixels.
			if b.distance_squared_to(centre)<=radius*radius+radius:continue
			var direction:=(b-a).normalized()
			if (not is_zero_approx(direction.x) and not is_equal_approx(a.y,centre.y)) or (not is_zero_approx(direction.y) and not is_equal_approx(a.x,centre.x)):return -1
			return [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP].find(direction)
		node=ends[0] if reverse else ends[1]
		if not s.get("ports",{}).has(node):break
		var onward:=-1
		for other in s["trace_ends"].size():
			if other!=edge and s["trace_ends"][other].has(node):
				if onward>=0:return -1
				onward=other
		if onward<0:break
		edge=onward
	return -1

## The owner-approved fifth entry is one short 45-degree radial lead.
## All other diagonal segments remain illegal. Faces 0..3 stay cardinal;
## faces 4..7 identify the four diagonal choices, with at most one used.
static func diagonal_pixels_hit_rect(a:Vector2,b:Vector2,box:Rect2)->bool:
	# A short 45-degree lead occupies a thin line, not its bounding square.
	# Half-pixel node margins already encode the empty-pixel gap rule.
	var extent:int=maxi(absi(roundi(b.x-a.x)),absi(roundi(b.y-a.y)))
	if extent==0:return box.has_point(a)
	for k:int in extent+1:
		if box.has_point((a+(b-a)*float(k)/extent).round()):return true
	return false

static func short_diagonal_entry(s:Dictionary,edge:int,id:String,reference:Array=[])->Dictionary:
	if not id in s.get("short_diagonal_ring_nodes",[]):return {}
	if not s.get("rings",{}).has(id) or not s.trace_ends[edge].has(id):return {}
	var centre:Array=s.rings[id] if reference.is_empty() else reference;var p:=Vector2(centre[0],centre[1]);var path:Array=s.traces[edge];var reverse:bool=s.trace_ends[edge][1]==id
	if path.size()<4:return {}
	var first:int=path.size()-2 if reverse else 0
	if Vector2(path[first],path[first+1])!=p:return {}
	var direction:=Vector2.ZERO;var segments:Array=[];var last:Vector2=p
	for step:int in range(0,path.size()-2,2):
		var k:int=path.size()-2-step if reverse else step;var next:int=k-2 if reverse else k+2;var at:=Vector2(path[next],path[next+1]);var delta:=at-p
		if is_zero_approx(delta.x) or absf(delta.x)!=absf(delta.y):break
		var ray:=Vector2(signf(delta.x),signf(delta.y))
		if direction!=Vector2.ZERO and ray!=direction:break
		if maxf(absf(delta.x),absf(delta.y))<maxf(absf(last.x-p.x),absf(last.y-p.y)):return {}
		direction=ray;last=at;segments.append(mini(k,next)/2)
	var extent:float=maxf(absf(last.x-p.x),absf(last.y-p.y))
	if extent<9 or extent>12:return {}
	var face:int=[Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)].find(direction)
	return {"face":4+face,"segments":segments} if face>=0 else {}

static func allowed_diagonal_segment(s:Dictionary,edge:int,index:int)->bool:
	var path:Array=s.traces[edge]
	if path[index*2]==path[index*2+2] or path[index*2+1]==path[index*2+3]:return false
	for node:String in s.trace_ends[edge]:
		var entry:Dictionary=short_diagonal_entry(s,edge,node)
		if not entry.is_empty() and index in entry.segments:return true
	return false


## A connection split at an invisible port may continue on a physical
## node's rim. Only that tiny shared contact is allowed, never a crossing
## through the node; the visible exit gate is audited through the join.
static func _port_contact(s: Dictionary, edge: int, city: String, contact: Rect2) -> bool:
	for port: String in s["trace_ends"][edge]:
		if not s["ports"].has(port):
			continue
		var p: Array = s["ports"][port]
		# A technical split on a marker rim also shares the marker's empty
		# trace clearance. Increasing that clearance must not turn its own
		# straight continuation into a foreign passing road.
		var reach:=maxf(2.0,float(s.get("ring_trace_gap",Metrics.RING_TRACE_GAP))+1.0) if s["rings"].has(city) else 2.0
		if not Rect2(p[0] - reach, p[1] - reach, reach*2, reach*2).encloses(contact):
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
## Rect2.end is exclusive: b.left-a.end counts empty native pixel columns.
## The L-infinity gap gives the same minimum square clearance at corners.
static func city_spacing_issues(s: Dictionary,gap := float(Metrics.CITY_GAP)) -> Array:
	var ids: Array=s["sites"].keys();var issues:=[]
	if gap<=0:return issues
	for a in ids.size():
		var ar: Array=s["sites"][ids[a]]["rect"];var box:=Rect2(ar[0],ar[1],ar[2],ar[3])
		for b in range(a+1,ids.size()):
			var br: Array=s["sites"][ids[b]]["rect"]
			if box.grow(gap).intersects(Rect2(br[0],br[1],br[2],br[3])):issues.append([ids[a],ids[b]])
	return issues


static func layout_issues(s: Dictionary) -> Array:
	var issues := []
	# Old prepared geometry carries the previous 8px metadata. The current
	# owner rule is shared by all tiles; saved metadata cannot restore it.
	var gap:float=float(Metrics.CITY_GAP) if float(s.get("city_gap",0))>0 else 0.0
	for pair: Array in city_spacing_issues(s,gap):issues.append("city_gap:"+str(pair))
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
	if s.has("tile_zones"):
		issues.append_array(preload("res://core/map/board_tile_zones.gd").issues(s))
		return issues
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
