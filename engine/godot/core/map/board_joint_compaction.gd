extends RefCounted

const Difference=preload("res://core/map/board_difference_constraints.gd")
const Repair=preload("res://core/map/board_route_repair.gd")
const Quality=preload("res://core/map/board_quality.gd")
const Metrics=preload("res://core/map/board_metrics.gd")
const Chains=preload("res://core/map/board_chain_layout.gd")
enum CityPortsMode { PLANNED, EXACT, BANDS, FREE }


## A degree-two game marker is not a fixed detour. If an assembled tile
## leaves it twice on one face, simplify the whole connection and reserve
## its ordered markers again before constructing the lane inequalities.
static func prepare_source(source: Dictionary) -> Dictionary:
	var result:=Repair._flatten_ports(source)
	if not result.has("size"):return result
	for chain: Dictionary in Chains.chains(result):
		var broken:=false
		for k in range(1,chain.nodes.size()-1):
			var id: String=chain.nodes[k]
			if not result.rings.has(id):continue
			var first:=Quality.ring_exit_side(result,chain.edges[k-1],id);var last:=Quality.ring_exit_side(result,chain.edges[k],id)
			if first<0 or last<0 or first==last:broken=true
			var footprint:=Repair._node_rect(result,id)
			for endpoint: String in [chain.nodes[0],chain.nodes[-1]]:
				var gap:=Metrics.RING_CITY_GAP if result.sites.has(endpoint) else Metrics.RING_GAP
				if footprint.grow(gap).intersects(Repair._node_rect(result,endpoint)):broken=true
		if not broken:continue
		var view:=result.duplicate(true);var sides:={}
		for end in 2:
			var id: String=chain.nodes[0] if end==0 else chain.nodes[-1]
			if result.rings.has(id):sides[id]=Quality.ring_exit_side(result,chain.edges[0] if end==0 else chain.edges[-1],id)
		for id: String in view.sites.keys():
			if not chain.nodes.has(id):view.sites.erase(id)
		for id: String in view.rings.keys():
			if not chain.nodes.has(id):view.rings.erase(id)
		for edge in view.traces.size():
			if not chain.edges.has(edge):view.traces[edge]=[];view.trace_ends[edge]=[]
		for key: String in ["column_axes","column_by_hex","column_anchors","edge_sites","boundary_rows","fixed_sites","tile_zones","tile_cells","zone_grid","row_by_hex"]:view.erase(key)
		view.grid=false;view.ring_gap=Metrics.RING_GAP;view.ring_city_gap=Metrics.RING_CITY_GAP
		var path:=[]
		for k in chain.edges.size():
			var part: Array=result.traces[chain.edges[k]]
			if result.trace_ends[chain.edges[k]][0]!=chain.nodes[k]:part=Repair._reverse_path(part)
			path.append_array(part if path.is_empty() else part.slice(2))
		path=Repair._simplify_path(path)
		var placed:=Chains.straight(view,chain) if view.get("terminal_pins",{}).is_empty() else {}
		if not placed.is_empty():
			for id: String in sides:
				var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
				if sides[id]>=0 and Quality.ring_exit_side(placed,edge,id)!=sides[id]:placed={};break
		if placed.is_empty():placed=Chains._place_path(view,chain,path,false,{},true,true)
		if placed.is_empty() and not Repair._node_rect(view,chain.nodes[0]).intersects(Repair._node_rect(view,chain.nodes[-1])):placed=Chains.reroute(view,chain,{"left":0},true,Callable(),sides,Callable(),2)
		if placed.is_empty():continue
		var keeps:=true
		for id: String in sides:
			var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
			if sides[id]>=0 and Quality.ring_exit_side(placed,edge,id)!=sides[id]:keeps=false
		if not keeps:continue
		for id: String in chain.nodes:
			if result.rings.has(id):result.rings[id]=placed.rings[id];result.slots[id]=placed.slots[id]
		for edge: int in chain.edges:result.traces[edge]=placed.traces[edge]
	return result


## Construct complete connection proposals for a chosen city placement.
## Junction gates retain their distinct faces; invisible joins contract.
## FREE lets the whole-connection search choose normal city faces instead
## of freezing a direction heuristic. Independent proposals still require
## a subsequent whole-board collision and topology audit.
static func rebuild_connections(source: Dictionary,independent := false,order_mode := 0,embedding: Dictionary = {},mirror_mask := 0,port_penalties: Dictionary = {},city_port_mode:=CityPortsMode.PLANNED,abort: Callable=Callable()) -> Dictionary:
	var result:=Repair._flatten_ports(source)
	if abort.is_valid() and abort.call():result["connection_rebuild"]={"expired":true};return result
	var reference:=Repair._flatten_ports(embedding) if not embedding.is_empty() else result
	var gates:={};var incident:={}
	for edge in result.trace_ends.size():
		for id: String in result.trace_ends[edge]:
			if not result.rings.has(id):continue
			if not incident.has(id):incident[id]=[]
			incident[id].append(edge);gates[[id,edge]]=Quality.ring_exit_side(reference,edge,id)
	var targets:={}
	for chain: Dictionary in Chains.chains(result):
		for end in 2:
			var id: String=chain.nodes[0] if end==0 else chain.nodes[-1]
			targets[[id,chain.edges[0] if end==0 else chain.edges[-1]]]=chain.nodes[-1] if end==0 else chain.nodes[0]
	var junction_index:=0
	for id: String in incident:
		if abort.is_valid() and abort.call():result["connection_rebuild"]={"expired":true};return result
		if incident[id].size()==2:continue
		var at:=Vector2(result.rings[id][0],result.rings[id][1])
		# Frame-only construction has deliberately moved the city groups
		# without claiming metric positions for old road markers. A branch
		# must be seeded from its real far terminals, not kept nearest to a
		# stale coordinate in a different tile. Coordinate medians minimise
		# the sum of L1 distances to those terminals before clearance tests.
		if source.get("frame_seed_only",false):
			var xx:=[];var yy:=[]
			for edge: int in incident[id]:
				var target: String=targets.get([id,edge],"")
				if not result.sites.has(target):continue
				var centre:=Repair._node_rect(result,target).get_center();xx.append(centre.x);yy.append(centre.y)
			if xx.size()>=2:
				xx.sort();yy.sort();at=Vector2(roundf((xx[(xx.size()-1)/2]+xx[xx.size()/2])*0.5),roundf((yy[(yy.size()-1)/2]+yy[yy.size()/2])*0.5))
		var xs:={at.x:true};var ys:={at.y:true}
		var legs:=[]
		for edge: int in incident[id]:
			var target: String=targets.get([id,edge],"")
			var direction: Vector2=(Repair._node_rect(result,target).get_center()-at).normalized() if not target.is_empty() else Vector2.ZERO
			var order: Array=result.get("planar_rotation",{}).get(id,[])
			var other: String=result.trace_ends[edge][0] if result.trace_ends[edge][1]==id else result.trace_ends[edge][1]
			legs.append([edge,direction,order.find(other) if not order.is_empty() else gates.get([id,edge],-1)])
		var assignment:={"cost":INF,"faces":[]}
		_assign_gates(legs,0,0,[],0,assignment)
		if legs.size()>=3:
			if mirror_mask&(1<<junction_index) and assignment.faces.size()==legs.size():
				for k in legs.size():legs[k][2]=posmod(4-int(assignment.faces[k]),4)
				assignment={"cost":INF,"faces":[]};_assign_gates(legs,0,0,[],0,assignment)
			junction_index+=1
		for k in assignment.faces.size():gates[[id,legs[k][0]]]=assignment.faces[k]
		for city: Dictionary in result.sites.values():
			var r: Array=city.rect
			for axis in 2:
				for value in [r[axis]-Metrics.RADIUS-Metrics.RING_CITY_GAP-1,r[axis]+r[axis+2]+Metrics.RADIUS+Metrics.RING_CITY_GAP]:
					if absf(value-at[axis])>96:continue
					if axis==0:xs[value]=true
					else:ys[value]=true
		var points:=[]
		for x: float in xs:
			for y: float in ys:points.append(Vector2(x,y))
		points.sort_custom(func(a,b):return a.distance_squared_to(at)<b.distance_squared_to(at))
		for point: Vector2 in points:
			if abort.is_valid() and abort.call():result["connection_rebuild"]={"expired":true};return result
			var box:=Rect2(point-Vector2.ONE*Metrics.RADIUS,Vector2.ONE*Metrics.DIAMETER);var clear:=true
			var f: Array=result.frame_bounds
			if not Rect2(f[0],f[1],f[2],f[3]).encloses(box):continue
			for city: Dictionary in result.sites.values():
				var r: Array=city.rect
				if box.grow(Metrics.RING_CITY_GAP).intersects(Rect2(r[0],r[1],r[2],r[3])):clear=false;break
			if not clear:continue
			var directions: Array[Vector2]=[Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]
			for edge: int in incident[id]:
				var face: int=gates.get([id,edge],-1)
				if face<0:clear=false;break
				if not _junction_lead_clear(result,point,directions[face],targets.get([id,edge],"")):clear=false
				if not clear:break
			if not clear:continue
			for other: String in incident:
				if other!=id and incident[other].size()!=2 and box.grow(Metrics.RING_GAP).intersects(Repair._node_rect(result,other)):clear=false;break
			if not clear:continue
			result.rings[id]=[point.x,point.y];result.slots[id].x=point.x;result.slots[id].y=point.y
			for edge: int in incident[id]:result.traces[edge]=Repair._move_endpoint(result.traces[edge],result.trace_ends[edge][0]==id,point)
			break
	# A failed independent leg retains its old path. Its visible exit is
	# therefore not the gate assigned above and may duplicate another leg.
	# Preserve the actual plan separately so the whole-fan retry can use it
	# even when only some of the initial independent legs were constructed.
	result["junction_gate_plan"]=[]
	for id: String in incident:
		if incident[id].size()<3:continue
		for edge: int in incident[id]:result.junction_gate_plan.append([id,edge,int(gates.get([id,edge],-1))])
	var city_ports:=preload("res://core/map/board_city_ports.gd").assign(result,targets,port_penalties)
	var windows:={};result["city_port_windows"]=[]
	result["city_port_constraints"]=[]
	for city: String in result.sites:
		for side in 4:
			var ports:=[];var across:=1 if side in [0,2] else 0
			for key: Array in city_ports:
				if key[0]==city and city_ports[key].side==side:ports.append([key[1],city_ports[key].pin[across]])
			ports.sort_custom(func(a,b):return a[1]<b[1])
			if city_port_mode==CityPortsMode.BANDS and ports.size()>1:
				var r: Array=result.sites[city].rect;var lo: int=int(r[across])+Metrics.CITY_PIN_INSET;var hi: int=int(r[across]+r[across+2])-Metrics.CITY_PIN_INSET-1;var room:=hi-lo+1-2*(ports.size()-1)
				for k in ports.size():
					var first:=lo+k*room/ports.size()+k*2;var last:=lo+(k+1)*room/ports.size()-1+k*2
					windows[[city,ports[k][0]]]=[across,first,last];result.city_port_windows.append([city,ports[k][0],across,first,last])
			if city_port_mode!=CityPortsMode.FREE:
				for k in range(1,ports.size()):result.city_port_constraints.append([across,ports[k-1][0],0 if result.trace_ends[ports[k-1][0]][0]==city else 1,ports[k][0],0 if result.trace_ends[ports[k][0]][0]==city else 1])
	var complete:=Chains.chains(result)
	if order_mode==1:complete.sort_custom(func(a,b):return _routing_rank(result,a)<_routing_rank(result,b))
	elif order_mode==2:complete.reverse()
	var laid:={};var placed_nodes:={};var failed:=[];var failed_ports:=[]
	for chain: Dictionary in complete:
		if abort.is_valid() and abort.call():result["connection_rebuild"]={"expired":true};return result
		var view:=result.duplicate(true);var sides:={}
		view["terminal_pins"]={}
		view["terminal_windows"]={}
		for end in 2:
			var id: String=chain.nodes[0] if end==0 else chain.nodes[-1]
			var edge: int=chain.edges[0] if end==0 else chain.edges[-1]
			if result.rings.has(id):sides[id]=gates.get([id,edge],-1)
			elif city_port_mode!=CityPortsMode.FREE and city_ports.has([id,edge]):
				sides[id]=city_ports[[id,edge]].side
				if city_port_mode==CityPortsMode.EXACT:view.terminal_pins[id]=city_ports[[id,edge]].pin
				elif city_port_mode==CityPortsMode.BANDS and windows.has([id,edge]):view.terminal_windows[id]=windows[[id,edge]]
		for id: String in view.rings.keys():
			if not chain.nodes.has(id) and (independent or not placed_nodes.has(id)) and incident.get(id,[]).size()==2:view.rings.erase(id)
		for edge in view.traces.size():
			if not chain.edges.has(edge) and (independent or not laid.has(edge)):view.traces[edge]=[];view.trace_ends[edge]=[]
		for key: String in ["column_axes","column_by_hex","column_anchors","edge_sites","boundary_rows","fixed_sites","tile_zones","tile_cells","zone_grid","row_by_hex"]:view.erase(key)
		view.grid=false;view.ring_gap=Metrics.RING_GAP;view.ring_city_gap=Metrics.RING_CITY_GAP;view.city_trace_gap=Metrics.CITY_TRACE_GAP
		var placed:=Chains.straight(view,chain) if view.get("terminal_pins",{}).is_empty() and view.terminal_windows.is_empty() else {}
		if not placed.is_empty():
			for id: String in sides:
				var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
				var face:=Quality.city_exit_side(placed,edge,id) if placed.sites.has(id) else Quality.ring_exit_side(placed,edge,id)
				if sides[id]<0 or face!=sides[id]:placed={};break
		if placed.is_empty():placed=Chains.reroute(view,chain,{"left":0},true,Callable(),sides,Callable(),2,false,Callable(),abort)
		if placed.is_empty():
			var answer: Array=[{}];var attempts: Array=[0]
			var accept: Callable=func(path):
				attempts[0]+=1
				var candidate:=Chains._place_path(view,chain,path,true,{},true,true,abort)
				if candidate.is_empty():return false
				answer[0]=candidate;return true
			for wide in [false,true]:
				preload("res://core/map/board_visibility_routes.gd").route(view,chain,sides,{},accept,abort,wide)
				if not answer[0].is_empty():break
			placed=answer[0]
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("VISIBILITY ",chain.nodes," paths=",attempts[0]," fit=",not placed.is_empty()," sides=",sides)
		if placed.is_empty():
			failed.append(chain.nodes)
			for end in 2:
				var id: String=chain.nodes[0] if end==0 else chain.nodes[-1];var edge: int=chain.edges[0] if end==0 else chain.edges[-1]
				if result.sites.has(id) and sides.has(id):failed_ports.append([id,edge,sides[id]])
			continue
		for id: String in chain.nodes:
			if result.rings.has(id):result.rings[id]=placed.rings[id];result.slots[id]=placed.slots[id];placed_nodes[id]=true
		for edge: int in chain.edges:result.traces[edge]=placed.traces[edge];laid[edge]=true
	var face_plan:=[]
	if city_port_mode==CityPortsMode.FREE:
		for edge in result.trace_ends.size():
			for id: String in result.trace_ends[edge]:
				if result.sites.has(id):face_plan.append([id,edge,Quality.city_exit_side(result,edge,id)])
	else:
		for key: Array in city_ports:face_plan.append([key[0],key[1],city_ports[key].side])
	result["connection_rebuild"]={"laid":laid.size(),"failed":failed,"failed_ports":failed_ports,"city_faces":face_plan,"junctions":junction_index,"mirror_mask":mirror_mask}
	return result


## The far endpoint city is not a blanket exemption for a junction lead.
## If the mandatory straight run already reaches its clearance envelope,
## it must approach through that city's legal normal-entry interval. A
## lead aimed at a corner cannot be repaired by bending inside that run.
static func _junction_lead_clear(s: Dictionary,point: Vector2,direction: Vector2,target: String) -> bool:
	var line:=Rect2(point,Vector2.ZERO).expand(point+direction*Quality.TraceGeometry.RING_BEND_LEAD).grow(0.01)
	var across:=1 if direction.x!=0 else 0
	for city: String in s.sites:
		var box:=Repair._node_rect(s,city)
		if not line.intersects(box.grow(Metrics.CITY_TRACE_GAP)):continue
		if city!=target:return false
		if point[across]<box.position[across]+Metrics.CITY_PIN_INSET or point[across]>box.end[across]-Metrics.CITY_PIN_INSET-1:return false
	return true


static func _routing_rank(s: Dictionary,chain: Dictionary) -> Array:
	var pinned:=0;var freedom:=1
	for id: String in [chain.nodes[0],chain.nodes[-1]]:
		if s.rings.has(id):continue
		var locks: Array=s.get("edge_sites",{}).get(id,[false,false])
		if locks[0] or locks[1]:pinned+=1
		freedom*=4-int(locks[0])-int(locks[1])
	var a:=Repair._node_rect(s,chain.nodes[0]).get_center();var b:=Repair._node_rect(s,chain.nodes[-1]).get_center()
	return [-pinned,freedom,-a.distance_squared_to(b)]


static func _assign_gates(legs: Array,at: int,used: int,faces: Array,cost: float,best: Dictionary) -> void:
	if cost>=best.cost:return
	if at==legs.size():
		if not _gate_order_valid(legs,faces):return
		best.cost=cost;best.faces=faces.duplicate();return
	var directions: Array[Vector2]=[Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]
	for side in 4:
		if used&(1<<side):continue
		faces.append(side)
		_assign_gates(legs,at+1,used|(1<<side),faces,cost+1.0-(legs[at][1] as Vector2).dot(directions[side]),best)
		faces.pop_back()


## Rotate/redistribute gates without reflecting a valid junction's cyclic
## embedding. A broken source fan has no trustworthy order to preserve.
static func _gate_order_valid(legs: Array,faces: Array) -> bool:
	var order:=[];var used:={}
	for i in legs.size():
		if legs[i][2]<0 or used.has(legs[i][2]):return true
		used[legs[i][2]]=true;order.append(i)
	if order.size()<3:return true
	order.sort_custom(func(a,b):return legs[a][2]<legs[b][2])
	var winding:=0
	for i in order.size():winding+=posmod(faces[order[(i+1)%order.size()]]-faces[order[i]],4)
	return winding==4


## Compact the original orthogonal embedding as one constraint system.
## Collinear coordinates are shared variables, so moving a lane moves its
## bends and troop markers together. City frames come from the grid solver.
## Collision constraints preserve a separating direction of the original
## valid drawing; no connection is greedily routed through another's lane.
static func repair(source: Dictionary,target: Dictionary,cuts: Array = [],failure: Dictionary = {},template: Dictionary = {},allow_reorder := false,deadline:=9223372036854775807,cancelled:Callable=Callable()) -> Dictionary:
	var model:=_model(source,target) if template.is_empty() else _fix_cities(template,target)
	if model.is_empty():
		if OS.get_environment("SYSTEM_DETAIL")=="1":print("JOINT COMPACT MODEL NO FIT")
		return {}
	var seen:={};var accepted:=cuts.duplicate(true);var passes:=0;var branches:=[]
	for cut: Array in cuts:
		if not Difference.add(model.graph[cut[0]],cut[1],cut[2],cut[3]):return {}
		seen[cut]=true
	var stop:Callable=func():return Time.get_ticks_msec()>=deadline or cancelled.is_valid() and cancelled.call()
	while true:
		if stop.call():failure["reason"]="expired";return {}
		var xy:=[]
		for axis in 2:
			var values:=Difference.closest(model.graph[axis],model.reference[axis],model.order[axis],stop)
			if values.is_empty():return {}
			xy.append(values)
		var collision:=_collision(model,xy)
		if collision.is_empty():
			var result:=_drawing(model,xy)
			result["joint_compaction"]={"passes":passes,"constraints":seen.size(),"coordinates":xy[0].size()+xy[1].size()}
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("JOINT COMPACT ",result.joint_compaction," valid=",_valid(result))
			failure["branches"]=branches
			if not _valid(result):return {}
			return result
		var options:=_separations(collision.a,collision.b,collision.gap,xy,seen)
		if not allow_reorder:
			var preferred:=options.filter(func(option):return option[5]==0)
			if not preferred.is_empty():options=preferred
		var prefix:=accepted.duplicate(true)
		if not _separate(model,options,seen,accepted):
			failure["cuts"]=accepted;failure["options"]=options;failure["branches"]=branches
			var nodes:=[]
			for object: Dictionary in [collision.a,collision.b]:
				if object.has("id"):nodes.append(object.id)
				elif object.has("edge"):nodes.append_array(model.source.trace_ends[object.edge])
			failure["nodes"]=nodes
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("JOINT COMPACT COLLISION NO FIT ",collision)
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("JOINT CURRENT ",_rect(collision.a,xy)," ",_rect(collision.b,xy)," OPTIONS ",options)
			return {}
		for i in range(options.size()-1,-1,-1):
			var option: Array=options[i].slice(0,4)
			if option==accepted[-1]:continue
			var branch:=prefix.duplicate(true);branch.append(option);branches.append(branch)
		passes+=1
	return {}


## Search alternative separations in one compiled lane model. Cities stay
## at their already certified positions during this pass. A conflict in
## the first locally feasible separation must backtrack that separation,
## rather than immediately re-projecting every wire onto a new city grid.
## An exhausted deadline returns no partial drawing and no impossibility
## claim; the caller can still try a joint city/lane representation.
static func search_fixed(source: Dictionary,deadline: int,diagnostics: Dictionary = {},template: Dictionary = {}) -> Dictionary:
	if Time.get_ticks_msec()>=deadline:return {}
	var model:=_model(source,source) if template.is_empty() else _fix_cities(template,source)
	if model.is_empty():return {}
	var pending: Array=[{"graph":model.graph,"seen":{},"depth":0}];var visited:={};var states:=0
	while not pending.is_empty() and Time.get_ticks_msec()<deadline:
		var current: Dictionary=pending.pop_back();model.graph=current.graph;states+=1
		var xy:=[]
		for axis in 2:
			var values:=Difference.closest(model.graph[axis],model.reference[axis],model.order[axis],func():return Time.get_ticks_msec()>=deadline)
			if values.is_empty():break
			xy.append(values)
		if xy.size()!=2:continue
		var collision:=_collision(model,xy)
		if collision.is_empty():
			var result:=_drawing(model,xy)
			if Time.get_ticks_msec()>=deadline:return {}
			if _valid(result):
				result["joint_compaction"]={"states":states,"constraints":current.depth,"fixed_city_search":true}
				diagnostics["fixed_states"]=states
				return result
			continue
		var options:=_separations(collision.a,collision.b,collision.gap,xy,current.seen)
		# Push in reverse order so the least-displacement legal alternative
		# is explored first, retaining every other direction for backtracking.
		for k in range(options.size()-1,-1,-1):
			if Time.get_ticks_msec()>=deadline:break
			var option: Array=options[k];var axis: int=option[0]
			var graph: Dictionary=model.graph[axis].duplicate(true)
			if not Difference.add(graph,option[1],option[2],option[3]):continue
			var seen: Dictionary=current.seen.duplicate();seen[option.slice(0,4)]=true
			var keys:=seen.keys();keys.sort();var key:=str(keys)
			if visited.has(key):continue
			visited[key]=true
			var graphs: Array=model.graph.duplicate();graphs[axis]=graph
			pending.append({"graph":graphs,"seen":seen,"depth":int(current.depth)+1})
	diagnostics["fixed_states"]=states
	diagnostics["fixed_pending"]=pending.size()
	return {}


## Project the complete wire constraints onto city positions. These exact
## difference inequalities let the grid solver choose cities and lanes
## jointly while retaining its column-centre equalities.
static func project(source: Dictionary,cuts: Array = [],template: Dictionary = {}) -> Dictionary:
	var model:=compile(source) if template.is_empty() else template.duplicate()
	if model.is_empty():return {}
	if not template.is_empty():model.graph=template.graph.duplicate(true)
	for cut: Array in cuts:
		if not Difference.add(model.graph[cut[0]],cut[1],cut[2],cut[3]):return {}
	var result:={"lower":{},"upper":{},"edges":[]}
	for id: String in model.cities:
		result.lower[id]=Vector2.ZERO;result.upper[id]=Vector2.ZERO
		for axis in 2:
			var variable: int=model.cities[id][axis]
			result.lower[id][axis]=model.graph[axis].lo[variable];result.upper[id][axis]=model.graph[axis].hi[variable]
			var distances:=Difference.distances(model.graph[axis],variable)
			for other: String in model.cities:
				if other==id:continue
				var distance: int=distances[model.cities[other][axis]]
				if distance>-100000000:result.edges.append([id,other,axis,distance])
	return result


## Compile the orthogonal representation once per whole-layout search.
## Branches change inequalities and city coordinates, never its variables.
static func compile(source: Dictionary) -> Dictionary:
	return _model(source,source,true)


static func _fix_cities(template: Dictionary,target: Dictionary) -> Dictionary:
	if not Quality.city_spacing_issues(target).is_empty() or not Quality.layout_issues(target).is_empty():return {}
	var model:=template.duplicate();model.graph=template.graph.duplicate(true);model.reference=template.reference.duplicate(true);model.target=target
	for id: String in model.cities:
		if not target.sites.has(id) or target.sites[id].rect.slice(2)!=template.source.sites[id].rect.slice(2):return {}
		for axis in 2:
			var variable: int=model.cities[id][axis];var value:=int(target.sites[id].rect[axis])
			if not Difference.fix(model.graph[axis],variable,value):return {}
			model.reference[axis][variable]=value
	return model


static func _model(source: Dictionary,target: Dictionary,free_cities := false,straight_faces: Dictionary = {}) -> Dictionary:
	if not free_cities and (not Quality.city_spacing_issues(target).is_empty() or not Quality.layout_issues(target).is_empty()):return _model_failed("target frames "+str(Quality.city_spacing_issues(target))+" "+str(Quality.layout_issues(target)))
	var original:=Repair.trim_terminal_loops(Repair._flatten_ports(source),[],true);var paths:=[];var faces:=[]
	var ring_radius:=Metrics.drawing_radius(source)
	for edge in original.traces.size():
		if straight_faces.has(edge):
			var city_face: int=straight_faces[edge]
			var ends: Array=original.trace_ends[edge]
			var city_first: bool=original.sites.has(ends[0])
			var at: Array=original.rings[ends[1] if city_first else ends[0]]
			var pin:=Vector2(at[0],at[1])
			pin-=Vector2([Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP][city_face])*(ring_radius+Metrics.RING_CITY_GAP+3)
			var straight: Array=[pin.x,pin.y,at[0],at[1]]
			var gate: Array=[city_face,(city_face+2)%4]
			if not city_first:straight=Repair._reverse_path(straight);gate.reverse()
			paths.append(straight);faces.append(gate)
			continue
		var path: Array=original.traces[edge].duplicate();var entry_faces:=[]
		for end in 2:
			if end==1:path=Repair._reverse_path(path)
			var id: String=original.trace_ends[edge][end]
			var references: Array=original.get("embedding_frames",{}).get(str(edge),[])
			var reference: Array=references[end] if references.size()==2 else []
			var centre: Array=[reference[0]+ring_radius,reference[1]+ring_radius] if original.rings.has(id) and reference.size()==4 else []
			var face:=Quality.city_exit_side(original,edge,id,reference) if original.sites.has(id) else Quality.ring_exit_side(original,edge,id,ring_radius,centre)
			var normalise_face:=face<0
			var box:=Repair._node_rect(original,id);var pin:=Vector2(path[0],path[1]);var outside:=-1
			if reference.size()==4:box=Rect2(reference[0],reference[1],reference[2],reference[3])
			for k in range(2,path.size(),2):
				var p:=Vector2(path[k],path[k+1])
				if (not box.has_point(p)) if original.sites.has(id) else p.distance_squared_to(box.get_center()-Vector2(0.5,0.5))>ring_radius*(ring_radius+1):outside=k;break
			# Moving a city into its cell can temporarily hide a short edge
			# inside a node. Its last nonzero segment still defines the normal
			# face; shared coordinate inequalities can stretch that segment.
			if outside<0:
				outside=path.size()-2
				if outside<2 or Vector2(path[outside],path[outside+1])==Vector2(path[outside-2],path[outside-1]):return _model_failed("hidden zero path "+id+" "+str(path))
			if face<0:
				var toward:=Vector2(path[outside],path[outside+1])-Vector2(path[outside-2],path[outside-1])
				face=(0 if toward.x>0 else 2) if toward.x!=0 else (1 if toward.y>0 else 3)
			if original.sites.has(id):
				var previous:=Vector2(path[outside-2],path[outside-1]);pin=previous
				if face<0:
					var toward:=Vector2(path[outside],path[outside+1])-previous
					face=(0 if toward.x>0 else 2) if toward.x!=0 else (1 if toward.y>0 else 3)
				if face==0:pin.x=box.end.x-4
				elif face==2:pin.x=box.position.x+3
				elif face==1:pin.y=box.end.y-4
				else:pin.y=box.position.y+3
			else:
				var at: Array=original.rings[id] if centre.is_empty() else centre;pin=Vector2(at[0],at[1])
				if normalise_face:
					# A baked local tile can turn just inside the disc and leave
					# tangentially. Share the exiting lane with the actual centre;
					# the lead inequality moves its bend outside the whole disc.
					path[outside+(1 if face in [0,2] else 0)]=pin.y if face in [0,2] else pin.x
			entry_faces.append(face)
			var next: Array=[pin.x,pin.y];next.append_array(path.slice(outside));path=Repair._simplify_path(next)
			if end==1:path=Repair._reverse_path(path)
		if path.size()==4 and path[0]!=path[2] and path[1]!=path[3]:
			# Removing two hidden endpoint elbows can expose a diagonal stub.
			# Reconstruct the orthogonal connector from its two normal faces;
			# its lane coordinates remain free variables in the global model.
			var horizontal_a: bool=entry_faces[0] in [0,2];var horizontal_b: bool=entry_faces[1] in [0,2]
			if horizontal_a!=horizontal_b:
				path=[path[0],path[1],path[2],path[1],path[2],path[3]] if horizontal_a else [path[0],path[1],path[0],path[3],path[2],path[3]]
			elif horizontal_a:
				var middle:=floorf((path[0]+path[2])*0.5)
				if entry_faces[0]==entry_faces[1]:middle=maxf(path[0],path[2])+12 if entry_faces[0]==0 else minf(path[0],path[2])-12
				path=[path[0],path[1],middle,path[1],middle,path[3],path[2],path[3]]
			else:
				var middle:=floorf((path[1]+path[3])*0.5)
				if entry_faces[0]==entry_faces[1]:middle=maxf(path[1],path[3])+12 if entry_faces[0]==1 else minf(path[1],path[3])-12
				path=[path[0],path[1],path[0],middle,path[2],middle,path[2],path[3]]
		paths.append(path)
		faces.append(entry_faces)
	original.traces=paths
	var model:={"source":original,"target":target,"faces":faces,"points":[],"lines":[],"parents":[[],[]],"ring_points":{},"point_vars":[[],[]],"reference":[[],[]],"order":[[],[]],"graph":[],"nodes":[],"node_by_id":{},"segments":[],"cities":{}}
	for edge in paths.size():
		var flat: Array=paths[edge];var line:=[]
		for k in range(0,flat.size(),2):
			var id: String=original.trace_ends[edge][0] if k==0 else (original.trace_ends[edge][1] if k==flat.size()-2 else "")
			var point: int=model.ring_points.get(id,-1) if original.rings.has(id) else -1
			if point<0:
				point=model.points.size();model.points.append(Vector2(flat[k],flat[k+1]));model.parents[0].append(point);model.parents[1].append(point)
				if original.rings.has(id):model.ring_points[id]=point
			line.append(point)
		for k in range(line.size()-1):
			var a: Vector2=model.points[line[k]];var b: Vector2=model.points[line[k+1]]
			if a==b or (a.x!=b.x and a.y!=b.y):return _model_failed("normalisation "+str(edge)+" "+str(paths[edge]))
			_union(model.parents[1 if a.y==b.y else 0],line[k],line[k+1])
		model.lines.append(line)
	var frame: Array=target.frame_bounds
	var lower: Array=[[],[]];var upper: Array=[[],[]]
	for axis in 2:
		var roots:={}
		for point in model.points.size():
			var root:=_find(model.parents[axis],point)
			if not roots.has(root):
				roots[root]=model.reference[axis].size();model.reference[axis].append(roundi(model.points[point][axis]));lower[axis].append(int(frame[axis]));upper[axis].append(int(frame[axis]+frame[axis+2]-1))
			model.point_vars[axis].append(roots[root])
	var tile_members:={}
	for id: String in target.sites:
		var tile:=id.get_slice(":",0)
		if not tile_members.has(tile):tile_members[tile]=[]
		tile_members[tile].append(id)
	for id: String in target.sites:
		var r: Array=target.sites[id].rect;var vars:=[]
		for axis in 2:
			var lo:=int(frame[axis]) if free_cities else int(r[axis]);var hi:=int(frame[axis]+frame[axis+2]-r[axis+2]) if free_cities else int(r[axis])
			if target.has("tile_zones"):
				var zone: Array=preload("res://core/map/board_tile_zones.gd").city_bounds(target,id)
				if zone.size()!=4:return _model_failed("missing city zone "+id)
				lo=maxi(lo,ceili(zone[axis]));hi=mini(hi,floori(zone[axis]+zone[axis+2]-r[axis+2]))
				# These are hard frame domains, not choices to postpone until
				# after eliminating all road coordinates. Retaining impossible
				# border/single-city motion here makes the city solver repeatedly
				# reject a lane representation that never had such freedom.
				var tile:=id.get_slice(":",0)
				var locked: bool=target.get("fixed_sites",[]).has(id) or target.get("edge_sites",{}).get(id,[false,false])[axis]
				var centred:=preload("res://core/map/board_tile_zones.gd").centred_axes(target,tile)
				if locked:
					lo=maxi(lo,int(r[axis]));hi=mini(hi,int(r[axis]))
				elif tile_members[tile].size()==1 and centred[axis]:
					var ideal: float=zone[axis]+zone[axis+2]*0.5-r[axis+2]*0.5
					# An exact half-pixel tie has TWO nearest native placements.
					# Keeping only the seed's tie choice can wrongly reject a
					# legal wire fit that needs the other integer coordinate.
					lo=maxi(lo,ceili(ideal-0.50001));hi=mini(hi,floori(ideal+0.50001))
				elif target.has("edge_snap"):
					lo=maxi(lo,int(frame[axis])+int(target.edge_snap)+1)
					hi=mini(hi,int(frame[axis]+frame[axis+2]-r[axis+2])-int(target.edge_snap)-1)
			vars.append(model.reference[axis].size());model.reference[axis].append(int(r[axis]));lower[axis].append(lo);upper[axis].append(hi)
		model.cities[id]=vars
	for id: String in model.ring_points:
		var point: int=model.ring_points[id]
		for axis in 2:
			var variable: int=model.point_vars[axis][point]
			lower[axis][variable]=maxi(lower[axis][variable],int(frame[axis])+ring_radius)
			upper[axis][variable]=mini(upper[axis][variable],int(frame[axis]+frame[axis+2])-ring_radius-1)
	for axis in 2:
		var graph:=Difference.create(lower[axis],upper[axis])
		if graph.is_empty():return _model_failed("coordinate domains")
		model.graph.append(graph)
		var ordered:={}
		for id: String in model.cities:ordered[model.cities[id][axis]]=true
		for point: int in model.ring_points.values():ordered[model.point_vars[axis][point]]=true
		for i in model.reference[axis].size():ordered[i]=true
		model.order[axis]=ordered.keys()
	for rule: Array in original.get("city_port_constraints",[]):
		var first_face: int=model.faces[rule[1]][rule[2]];var last_face: int=model.faces[rule[3]][rule[4]]
		if first_face!=last_face or rule[0]!=(1 if first_face in [0,2] else 0):continue
		var first: int=model.lines[rule[1]][0] if rule[2]==0 else model.lines[rule[1]][-1]
		var last: int=model.lines[rule[3]][0] if rule[4]==0 else model.lines[rule[3]][-1]
		if not Difference.add(model.graph[rule[0]],model.point_vars[rule[0]][first],model.point_vars[rule[0]][last],Metrics.PARALLEL_TRACE_GAP+1):return _model_failed("city port order")
	for edge in model.lines.size():
		var line: Array=model.lines[edge]
		for k in range(line.size()-1):
			var a: Vector2=model.points[line[k]];var b: Vector2=model.points[line[k+1]];var axis:=0 if a.y==b.y else 1
			var from: int=model.point_vars[axis][line[k]];var to: int=model.point_vars[axis][line[k+1]]
			if b[axis]<a[axis]:var swap:=from;from=to;to=swap
			# Preserve nonzero segment direction. The painter clamps adjacent
			# corner cuts to the available length; a full corner diameter is
			# not a feasibility constraint. Entry leads and every visible gap
			# retain their separate hard constraints and final raster audits.
			if not Difference.add(model.graph[axis],from,to,1):return _model_failed("segment order "+str(edge))
			model.segments.append(_segment(model,edge,k,line[k],line[k+1]))
		for end in 2:
			var id: String=original.trace_ends[edge][end];var point: int=line[0] if end==0 else line[-1]
			var face: int=model.faces[edge][end]
			if original.sites.has(id):
				var r: Array=target.sites[id].rect
				for axis in 2:
					var city: int=model.cities[id][axis];var pin: int=model.point_vars[axis][point]
					if not Difference.add(model.graph[axis],city,pin,Metrics.CITY_PIN_INSET) or not Difference.add(model.graph[axis],pin,city,-int(r[axis+2])+Metrics.CITY_PIN_INSET+1):return _model_failed("face interval "+id+" edge="+str(edge)+" axis="+str(axis)+" ends="+str(original.trace_ends[edge])+" path="+str(paths[edge])+" city="+str(r))
				var axis:=0 if face in [0,2] else 1;var offset: int=int(r[axis+2])-4 if face in [0,1] else 3
				if not Difference.add(model.graph[axis],model.cities[id][axis],model.point_vars[axis][point],offset) or not Difference.add(model.graph[axis],model.point_vars[axis][point],model.cities[id][axis],-offset):return _model_failed("face normal "+id)
			if line.size()>2:
				var axis:=0 if face in [0,2] else 1;var bend: int=line[1] if end==0 else line[-2]
				var from: int=model.point_vars[axis][point];var to: int=model.point_vars[axis][bend]
				if face in [2,3]:var swap:=from;from=to;to=swap
				if not Difference.add(model.graph[axis],from,to,Quality.TraceGeometry.CITY_PIN_BEND_LEAD if original.sites.has(id) else ring_radius+Quality.TraceGeometry.CITY_BEND_LEAD):return _model_failed("entry lead "+id+" edge "+str(edge))
	for id: String in target.sites:
		var r: Array=target.sites[id].rect;var old: Array=original.sites[id].rect;var v: Array=model.cities[id]
		var node:={"id":id,"kind":"city","x0":Vector2i(v[0],0),"x1":Vector2i(v[0],int(r[2])-1),"y0":Vector2i(v[1],0),"y1":Vector2i(v[1],int(r[3])-1),"old":Rect2(old[0],old[1],old[2],old[3])}
		model.nodes.append(node);model.node_by_id[id]=node
	for id: String in model.ring_points:
		var point: int=model.ring_points[id];var x: int=model.point_vars[0][point];var y: int=model.point_vars[1][point];var p: Array=original.rings[id]
		var node:={"id":id,"kind":"ring","x0":Vector2i(x,-ring_radius),"x1":Vector2i(x,ring_radius),"y0":Vector2i(y,-ring_radius),"y1":Vector2i(y,ring_radius),"old":Rect2(p[0]-ring_radius,p[1]-ring_radius,ring_radius*2+1,ring_radius*2+1)}
		model.nodes.append(node);model.node_by_id[id]=node
	return model


static func _find(parent: Array,id: int) -> int:
	while parent[id]!=id:id=parent[id]
	return id


static func _model_failed(label: String) -> Dictionary:
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("JOINT MODEL FAILURE ",label)
	return {}


static func _union(parent: Array,a: int,b: int) -> void:
	a=_find(parent,a);b=_find(parent,b)
	if a!=b:parent[b]=a


static func _segment(m: Dictionary,edge: int,k: int,a: int,b: int) -> Dictionary:
	var from: Vector2=m.points[a];var to: Vector2=m.points[b]
	var xlo:=a if from.x<=to.x else b;var xhi:=b if xlo==a else a
	var ylo:=a if from.y<=to.y else b;var yhi:=b if ylo==a else a
	return {"edge":edge,"k":k,"kind":"segment","x0":Vector2i(m.point_vars[0][xlo],0),"x1":Vector2i(m.point_vars[0][xhi],0),"y0":Vector2i(m.point_vars[1][ylo],0),"y1":Vector2i(m.point_vars[1][yhi],0),"old":Rect2(from.min(to),(to-from).abs()+Vector2.ONE)}


static func _rect(object: Dictionary,xy: Array) -> Rect2:
	var lo:=Vector2(xy[0][object.x0.x]+object.x0.y,xy[1][object.y0.x]+object.y0.y)
	var hi:=Vector2(xy[0][object.x1.x]+object.x1.y,xy[1][object.y1.x]+object.y1.y)
	return Rect2(lo,hi-lo+Vector2.ONE)


static func _collision(m: Dictionary,xy: Array) -> Dictionary:
	var nodes:=[];var segments:=[]
	for node: Dictionary in m.nodes:nodes.append(_rect(node,xy))
	for segment: Dictionary in m.segments:segments.append(_rect(segment,xy))
	for i in m.nodes.size():
		for j in range(i+1,m.nodes.size()):
			var a: Dictionary=m.nodes[i];var b: Dictionary=m.nodes[j]
			var gap:=Metrics.CITY_GAP if a.kind=="city" and b.kind=="city" else (Metrics.RING_CITY_GAP if a.kind!=b.kind else Metrics.RING_GAP)
			if (nodes[i] as Rect2).grow(gap).intersects(nodes[j]):return {"a":a,"b":b,"gap":gap}
	for i in m.segments.size():
		var segment: Dictionary=m.segments[i];var ends: Array=m.source.trace_ends[segment.edge]
		for j in m.nodes.size():
			var terminal:=false
			for end in 2:
				if ends[end]==m.nodes[j].id and segment.k==(0 if end==0 else m.lines[segment.edge].size()-2):terminal=true;break
			if terminal:continue
			var gap:=Metrics.CITY_TRACE_GAP if m.nodes[j].kind=="city" else Metrics.RING_TRACE_GAP
			if (segments[i] as Rect2).grow(gap).intersects(nodes[j]):return {"a":segment,"b":m.nodes[j],"gap":gap}
		for j in range(i+1,m.segments.size()):
			var other: Dictionary=m.segments[j]
			if segment.edge==other.edge and absi(segment.k-other.k)<=1:continue
			var parallel:=Quality.parallel_conflict(segments[i],segments[j],Metrics.PARALLEL_TRACE_GAP,1.0)
			if not (segments[i] as Rect2).intersects(segments[j]) and not parallel:continue
			var hidden:=false;var intersection:=Quality.conflict_region(segments[i],segments[j])
			for id: String in ends:
				if m.source.trace_ends[other.edge].has(id) and m.node_by_id.has(id) and _rect(m.node_by_id[id],xy).grow(0.01).encloses(intersection):hidden=true;break
			if not hidden:return {"a":segment,"b":other,"gap":Metrics.PARALLEL_TRACE_GAP if parallel else 0}
	return {}


static func _separations(a: Dictionary,b: Dictionary,gap: int,xy: Array,seen: Dictionary) -> Array:
	var options:=[]
	_append_separations(options,a,b,gap,xy,seen,true)
	# Preserve the old order first, but do not mistake it for a hard rule.
	# An old separating axis may become impossible after another city/lane
	# moves. The other directions still need to participate in backtracking.
	var preferred:=options.size()
	_append_separations(options,a,b,gap,xy,seen,false)
	for i in options.size():options[i].append(0 if i<preferred else 1)
	options.sort_custom(func(x,y):return x[4]<y[4] if x[4]!=y[4] else x[5]<y[5])
	return options


static func _append_separations(options: Array,a: Dictionary,b: Dictionary,gap: int,xy: Array,seen: Dictionary,preserve_order: bool) -> void:
	for axis in 2:
		var lo:= "x0" if axis==0 else "y0";var hi:="x1" if axis==0 else "y1"
		for pair: Array in [[a,b],[b,a]]:
			var first: Dictionary=pair[0];var last: Dictionary=pair[1]
			if preserve_order and first.old.end[axis]>last.old.position[axis]:continue
			var axis_gap:=gap
			if a.get("kind","")=="segment" and b.get("kind","")=="segment":
				var a_vertical: bool=a.x0==a.x1;var b_vertical: bool=b.x0==b.x1
				# The owner explicitly includes nearby ends/corners of parallel
				# segments, even when their length projections do not overlap.
				if a_vertical!=b_vertical:axis_gap=0
			var from: Vector2i=first[hi];var to: Vector2i=last[lo];var distance:=axis_gap+1+from.y-to.y
			var key: Array=[axis,from.x,to.x,distance]
			if seen.has(key):continue
			var duplicate:=false
			for option: Array in options:
				if option.slice(0,4)==key:duplicate=true;break
			if duplicate:continue
			options.append([axis,from.x,to.x,distance,maxi(0,distance-int(xy[axis][to.x]-xy[axis][from.x]))])


static func _separate(m: Dictionary,options: Array,seen: Dictionary,accepted: Array) -> bool:
	for option: Array in options:
		var trial: Dictionary=m.graph[option[0]].duplicate(true)
		if not Difference.add(trial,option[1],option[2],option[3]):continue
		var cut: Array=option.slice(0,4)
		m.graph[option[0]]=trial;seen[cut]=true;accepted.append(cut)
		return true
	return false


static func _drawing(m: Dictionary,xy: Array) -> Dictionary:
	var result: Dictionary=m.target.duplicate(true);result.traces=[];result.trace_ends=m.source.trace_ends.duplicate(true);result.ports={}
	for line: Array in m.lines:
		var path:=[]
		for point: int in line:path.append_array([xy[0][m.point_vars[0][point]],xy[1][m.point_vars[1][point]]])
		result.traces.append(Repair._simplify_path(path))
	for id: String in m.ring_points:
		var point: int=m.ring_points[id];var x: int=xy[0][m.point_vars[0][point]];var y: int=xy[1][m.point_vars[1][point]]
		result.rings[id]=[x,y];result.slots[id].x=x;result.slots[id].y=y
	for key: String in ["quality_issues","system_routing","__spacing_metrics","__chain_repair_signature","route_cleanup"]:result.erase(key)
	result["normal_city_entries"]=true
	result["ring_gap"]=Metrics.RING_GAP;result["ring_city_gap"]=Metrics.RING_CITY_GAP
	result["city_corner_gap"]=Metrics.CITY_CORNER_GAP
	result["parallel_trace_gap"]=Metrics.PARALLEL_TRACE_GAP;result["city_trace_gap"]=Metrics.CITY_TRACE_GAP
	result["ring_trace_gap"]=Metrics.RING_TRACE_GAP
	return result


static func _valid(s: Dictionary) -> bool:
	var q:=Quality.inspect(s)
	return q.overlaps==0 and q.crossings==0 and q.foreign_hits==0 and q.outside==0 and q.diagonals==0 and q.close_nodes.is_empty() and q.layout_issues.is_empty() and Quality.rendered_entry_issues(s,false).is_empty()
