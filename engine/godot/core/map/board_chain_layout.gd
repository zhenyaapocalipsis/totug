extends RefCounted

const Metrics = preload("res://core/map/board_metrics.gd")
const Repair = preload("res://core/map/board_route_repair.gd")
const Quality = preload("res://core/map/board_quality.gd")
const GAP := 3
const PIN := Metrics.CITY_PIN_INSET


## Contract degree-two drawing joins and troop markers only for the search.
## Reconstruct every original edge/marker afterwards, in the same order.
static func chains(s: Dictionary) -> Array:
	var incident := {}
	for edge in s["trace_ends"].size():
		for id: String in s["trace_ends"][edge]:
			if not incident.has(id):incident[id]=[]
			incident[id].append(edge)
	var seen := {};var result := []
	var terminals: Array=s["sites"].keys()
	for id: String in incident:
		if not s["sites"].has(id) and incident[id].size()!=2:terminals.append(id)
	for city: String in terminals:
		for first: int in incident.get(city,[]):
			if seen.has(first):continue
			var nodes := [city];var edges := [];var edge:=first;var at:=city
			while not seen.has(edge):
				seen[edge]=true;edges.append(edge)
				var ends: Array=s["trace_ends"][edge]
				at=ends[1] if ends[0]==at else ends[0]
				nodes.append(at)
				if s["sites"].has(at) or incident[at].size()!=2:break
				edge=incident[at][1] if incident[at][0]==edge else incident[at][0]
			# Partial drawings may terminate at technical ports or symbolic
			# wire endpoints. Ordinary wire cleanup handles those; complete
			# marker placement needs a city or troop marker at both terminals.
			if at!=city and _known(s,city) and _known(s,at):result.append({"nodes":nodes,"edges":edges})
	return result


static func _known(s: Dictionary,id: String) -> bool:
	return s["sites"].has(id) or s["rings"].has(id)


## Exact straight-corridor feasibility on native integer coordinates.
## For each common city-face pin, dynamic programming places the ordered
## markers/joins with separation constraints and minimum squared movement.
## This certifies the tested straight corridor, not a global board optimum.
static func straight(s: Dictionary, chain: Dictionary, pin_bias := Vector2.ZERO) -> Dictionary:
	var nodes: Array=chain["nodes"]
	var first := Repair._node_rect(s,nodes[0]);var last:=Repair._node_rect(s,nodes[-1])
	for axis in 2:
		var lo:=ceili(maxf(first.position[axis]+PIN,last.position[axis]+PIN))
		var hi:=floori(minf(first.end[axis]-PIN-1,last.end[axis]-PIN-1))
		for id: String in [nodes[0],nodes[-1]]:
			if s["rings"].has(id):lo=maxi(lo,int(s["rings"][id][axis]));hi=mini(hi,int(s["rings"][id][axis]))
		if lo>hi:continue
		var order:=nodes.duplicate();var edges: Array=chain["edges"].duplicate()
		var along:=1-axis
		if first.get_center()[along]>last.get_center()[along]:order.reverse();edges.reverse()
		var a:=Repair._node_rect(s,order[0]);var b:=Repair._node_rect(s,order[-1])
		if a.end[along]>=b.position[along]:continue
		var pins:=[]
		var mean:=0.0
		for id: String in order.slice(1,-1):mean+=_at(s,id)[axis]/float(order.size()-2)
		for pin in range(lo,hi+1):pins.append(pin)
		pins.sort_custom(func(x,y):
			if pin_bias[axis]!=0:return x<y if pin_bias[axis]<0 else x>y
			return absf(x-mean)<absf(y-mean) if absf(x-mean)!=absf(y-mean) else x<y)
		for pin: int in pins:
			if not _corridor_clear(s,order,edges,axis,pin,a,b):continue
			var positions:=_positions(s,order,edges,axis,pin,a,b)
			if positions.is_empty() and order.size()>2:continue
			var candidate:=s.duplicate(true)
			var points:={}
			var start:=a.get_center().floor();start[axis]=pin;points[order[0]]=start
			var finish:=b.get_center().floor();finish[axis]=pin;points[order[-1]]=finish
			for k in range(1,order.size()-1):
				var id: String=order[k];var p:=Vector2.ZERO;p[axis]=pin;p[along]=positions[k-1];points[id]=p
				if candidate["rings"].has(id):
					candidate["rings"][id]=[p.x,p.y]
					candidate["slots"][id]["x"]=p.x;candidate["slots"][id]["y"]=p.y
				else:candidate["ports"][id]=[p.x,p.y]
			for edge: int in edges:
				var ends: Array=candidate["trace_ends"][edge]
				var p: Vector2=points[ends[0]];var q: Vector2=points[ends[1]]
				candidate["traces"][edge]=[p.x,p.y,q.x,q.y]
			candidate.erase("__spacing_metrics")
			var quality:=Quality.inspect(candidate)
			if Quality.layout_issues(candidate).is_empty() and quality["crossings"]==0 and quality["foreign_hits"]==0 and quality["overlaps"]==0 and quality["outside"]==0 and quality["close_nodes"].is_empty():return candidate
	return {}


static func _at(s: Dictionary,id: String) -> Vector2:
	var p: Array=s["rings"][id] if s["rings"].has(id) else s["ports"][id]
	return Vector2(p[0],p[1])


static func is_straight(s: Dictionary,chain: Dictionary) -> bool:
	var at: Array=s["traces"][chain["edges"][0]]
	var vertical:=true;var horizontal:=true
	for edge: int in chain["edges"]:
		var path: Array=s["traces"][edge]
		for k in range(0,path.size(),2):
			if path[k]!=at[0]:vertical=false
			if path[k+1]!=at[1]:horizontal=false
	return vertical or horizontal


## Negotiate the whole fan at a shared city. A neighbouring movable marker
## must not permanently block the straight corridor of a two-marker road.
static func straighten_cluster(s: Dictionary,main: Dictionary,all: Array,straight_only := true,accept: Callable = Callable(),require_turns := false,search_work: Dictionary = {}) -> Dictionary:
	# A city link without troop circles can be trapped just as a long chain
	# can. First prove that a common face interval exists; removing adjacent
	# roads cannot help when the endpoint geometry itself forbids a straight.
	if straight_only and not _shared_straight_pin(s,main):return {}
	if straight_only and not _static_straight_pin(s,main):return {}
	for anchor: String in [main["nodes"][0],main["nodes"][-1]]:
		var neighbours:=[];var direction:=Vector2.ZERO
		for chain: Dictionary in all:
			if chain==main or not chain["nodes"].has(anchor):continue
			neighbours.append(chain)
			var other: String=chain["nodes"][-1] if chain["nodes"][0]==anchor else chain["nodes"][0]
			direction+=Repair._node_rect(s,other).get_center()-Repair._node_rect(s,anchor).get_center()
		for chain: Dictionary in all:
			if chain!=main and not neighbours.has(chain) and (chain["nodes"].has(main["nodes"][0]) or chain["nodes"].has(main["nodes"][-1])):neighbours.append(chain)
		if neighbours.is_empty() or neighbours.size()>10:continue
		var bias:=Vector2(-signf(direction.x),-signf(direction.y))
		var plans:=[neighbours]
		var expanded:=neighbours.duplicate();var near:={}
		for chain: Dictionary in neighbours:near[chain["nodes"][0]]=true;near[chain["nodes"][-1]]=true
		for chain: Dictionary in all:
			if chain!=main and not expanded.has(chain) and (near.has(chain["nodes"][0]) or near.has(chain["nodes"][-1])):expanded.append(chain)
		if expanded.size()<=10 and expanded.size()>neighbours.size():plans.append(expanded)
		for plan: Array in plans:
			var found:=_try_fan(s,main,plan,bias,straight_only,accept,require_turns,search_work)
			if not found.is_empty():return found
	return {}


static func _shared_straight_pin(s: Dictionary,chain: Dictionary) -> bool:
	var nodes: Array=chain["nodes"]
	var a:=Repair._node_rect(s,nodes[0]);var b:=Repair._node_rect(s,nodes[-1])
	for axis in 2:
		var lo:=ceili(maxf(a.position[axis]+PIN,b.position[axis]+PIN))
		var hi:=floori(minf(a.end[axis]-PIN-1,b.end[axis]-PIN-1))
		for id: String in [nodes[0],nodes[-1]]:
			if s["rings"].has(id):lo=maxi(lo,int(s["rings"][id][axis]));hi=mini(hi,int(s["rings"][id][axis]))
		if lo<=hi and (a.end[1-axis]<b.position[1-axis] or b.end[1-axis]<a.position[1-axis]):return true
	return false


## Fan negotiation moves internal degree-two markers, never city frames or
## branching endpoint markers. Subtract those fixed obstacles from the
## common face interval before attempting any neighbouring-road reroute.
static func _static_straight_pin(s: Dictionary,chain: Dictionary) -> bool:
	var degree:={}
	for ends: Array in s.trace_ends:
		for id: String in ends:degree[id]=int(degree.get(id,0))+1
	var a:=Repair._node_rect(s,chain.nodes[0]);var b:=Repair._node_rect(s,chain.nodes[-1])
	for axis in 2:
		var lo:=ceili(maxf(a.position[axis]+PIN,b.position[axis]+PIN));var hi:=floori(minf(a.end[axis]-PIN-1,b.end[axis]-PIN-1))
		for id: String in [chain.nodes[0],chain.nodes[-1]]:
			if s.rings.has(id):lo=maxi(lo,int(s.rings[id][axis]));hi=mini(hi,int(s.rings[id][axis]))
		for pin in range(lo,hi+1):
			var from:=a.get_center();var to:=b.get_center();from[axis]=pin;to[axis]=pin
			var line:=Rect2(from,Vector2.ZERO).expand(to).grow(0.01);var blocked:=false
			for id: String in s.sites.keys()+s.rings.keys():
				if chain.nodes.has(id) or (s.rings.has(id) and degree.get(id,0)==2):continue
				var obstacle:=Repair._node_rect(s,id).grow(1);obstacle.position-=Vector2(0.5,0.5)
				if line.intersects(obstacle):blocked=true;break
			if not blocked:return true
	return false


static func _try_fan(s: Dictionary,main: Dictionary,neighbours: Array,bias: Vector2,straight_only := true,accept: Callable = Callable(),require_turns := false,search_work: Dictionary = {}) -> Dictionary:
	for reversed in [false,true]:
			var work: Dictionary=search_work if not search_work.is_empty() else {"left":20000}
			var order:=neighbours.duplicate()
			if reversed:order.reverse()
			var view:=s.duplicate(true)
			for chain: Dictionary in order:_hide(view,chain)
			var candidate:=straight(view,main,bias)
			if not candidate.is_empty() and accept.is_valid() and not accept.call(candidate):candidate={}
			if candidate.is_empty() and not straight_only:candidate=reroute(view,main,work,require_turns,accept)
			if candidate.is_empty():continue
			var complete:=true
			for chain: Dictionary in order:
				_restore(candidate,s,chain)
				# A reserved main corridor need not disturb a neighbouring road
				# which still fits. Replacing it greedily could trap a feasible
				# joint drawing in an unnecessary new route.
				if _valid(candidate):continue
				var routed:=reroute(candidate,chain,work,require_turns)
				if routed.is_empty():complete=false;break
				candidate=routed
			if complete and _valid(candidate):return candidate
	return {}


static func _hide(s: Dictionary,chain: Dictionary) -> void:
	for id: String in (chain["nodes"] as Array).slice(1,-1):s["rings"].erase(id);s["ports"].erase(id)
	for edge: int in chain["edges"]:s["traces"][edge]=[];s["trace_ends"][edge]=[]


static func _restore(s: Dictionary,before: Dictionary,chain: Dictionary) -> void:
	for id: String in (chain["nodes"] as Array).slice(1,-1):
		if before["rings"].has(id):s["rings"][id]=before["rings"][id].duplicate()
		else:s["ports"][id]=before["ports"][id].duplicate()
	for edge: int in chain["edges"]:s["traces"][edge]=before["traces"][edge].duplicate();s["trace_ends"][edge]=before["trace_ends"][edge].duplicate()


static func reroute(s: Dictionary,chain: Dictionary,work: Dictionary, require_turns := false, accept: Callable = Callable(),ring_sides: Dictionary = {},path_accept: Callable = Callable(),maximum_turns := -1,critical_pins := false,path_rank: Callable = Callable(),abort: Callable = Callable()) -> Dictionary:
	if abort.is_valid() and abort.call():return {}
	# Under the default bend-first order every zero/one-turn candidate
	# precedes every two-turn corridor. Try that complete face-pin family
	# before constructing the much larger two-turn Cartesian product.
	# Custom rankings retain their original combined enumeration order.
	if maximum_turns!=1 and not critical_pins and not path_rank.is_valid():
		var simple:=reroute(s,chain,work,require_turns,accept,ring_sides,path_accept,1,false,path_rank,abort)
		if not simple.is_empty():return simple
		if abort.is_valid() and abort.call():return {}
	# Visible-road mode excludes hidden city-centre stubs from the objective.
	# The whole-frame repair opts in; initial/legacy proposals keep their
	# original order. Explicit custom objectives retain their old flow.
	var option_rank:=path_rank
	if not option_rank.is_valid() and work.get("visible_rank",false):
		var first_box:=Repair._node_rect(s,chain.nodes[0]);var last_box:=Repair._node_rect(s,chain.nodes[-1])
		var first_city:bool=s.sites.has(chain.nodes[0]);var last_city:bool=s.sites.has(chain.nodes[-1])
		option_rank=func(path):return visible_shape(path,first_box,last_box,first_city,last_city)
	var placement_masks:={}
	var view:=s.duplicate(true);_hide(view,chain)
	var nodes: Array=chain["nodes"];var edge: int=chain["edges"][0]
	var occupied:={}
	for id: String in [nodes[0],nodes[-1]]:
		if not s.rings.has(id):continue
		var mask:=0
		for other in s.trace_ends.size():
			if chain.edges.has(other) or not s.trace_ends[other].has(id):continue
			var face:=Quality.ring_exit_side(s,other,id)
			if face>=0:mask|=1<<face
		occupied[id]=mask
		if ring_sides.has(id) and mask&(1<<int(ring_sides[id])):return {}
	var a:=Repair._node_rect(s,nodes[0]).get_center().floor()
	var b:=Repair._node_rect(s,nodes[-1]).get_center().floor()
	a=s.get("terminal_pins",{}).get(nodes[0],a);b=s.get("terminal_pins",{}).get(nodes[-1],b)
	view["trace_ends"][edge]=[nodes[0],nodes[-1]];view["traces"][edge]=[a.x,a.y,b.x,b.y]
	# Try whole-connection L lanes before weighted pixel routing.
	for corner: Vector2 in [Vector2(a.x,b.y),Vector2(b.x,a.y)]:
		if abort.is_valid() and abort.call():return {}
		if path_rank.is_valid():break
		var path:=Repair._simplify_path([a.x,a.y,corner.x,corner.y,b.x,b.y])
		if path_accept.is_valid() and not path_accept.call(path):continue
		if not _terminal_gates(s,chain,path,ring_sides,occupied) or not _has_capacity(s,chain,path,true) or not _polyline_clear(s,chain,path,true):continue
		for compact in [false,true]:
			var placed:=_place_path(s,chain,path,require_turns,placement_masks,false,compact,abort)
			if not placed.is_empty() and (not accept.is_valid() or accept.call(placed)):return placed
	# A shortest wire through a narrow gap may have no room for its troop
	# marker. Enumerate two-bend corridors with full marker-width clearance.
	var xs:={};var ys:={}
	for id: String in s["sites"].keys()+s["rings"].keys():
		if abort.is_valid() and abort.call():return {}
		var box:=Repair._node_rect(s,id)
		for gap in [2,3,4,Metrics.RADIUS+1,Metrics.RADIUS+2,Metrics.RADIUS+3,Metrics.RADIUS+GAP+1,Metrics.RADIUS+int(s.get("ring_city_gap",2))+1,Metrics.DIAMETER+maxi(GAP,int(s.get("ring_gap",0)))]:
			xs[box.position.x-gap]=true;xs[box.end.x+gap]=true
			ys[box.position.y-gap]=true;ys[box.end.y+gap]=true
	var options:=[]
	var ar:=Repair._node_rect(s,nodes[0]);var br:=Repair._node_rect(s,nodes[-1])
	var lane_obstacles:=_corridor_obstacles(s,chain,true)
	if not critical_pins:
		# A city face is an interval, not just its centre and one clamped pin.
		# Enumerate integer face pins so neighbouring roads can use distinct
		# normal exits while their circles occupy the actual corners.
		var horizontal_spans:={};var vertical_spans:={}
		for y: int in _pin_values(s,nodes[-1],1):horizontal_spans[y]=_free_span(lane_obstacles,0,y,b.x)
		for x: int in _pin_values(s,nodes[-1],0):vertical_spans[x]=_free_span(lane_obstacles,1,x,b.y)
		for x: int in _pin_values(s,nodes[0],0):
			if abort.is_valid() and abort.call():return {}
			if s["rings"].has(nodes[0]) and x!=int(a.x):continue
			var span:=_free_span(lane_obstacles,1,x,a.y)
			for y: int in _pin_values(s,nodes[-1],1):
				if s["rings"].has(nodes[-1]) and y!=int(b.y):continue
				if y<span.x or y>span.y or x<horizontal_spans[y].x or x>horizontal_spans[y].y:continue
				var lane:=Repair._simplify_path([x,a.y,x,y,b.x,y])
				_add_option(options,lane,path_accept,option_rank)
		for y: int in _pin_values(s,nodes[0],1):
			if abort.is_valid() and abort.call():return {}
			if s["rings"].has(nodes[0]) and y!=int(a.y):continue
			var span:=_free_span(lane_obstacles,0,y,a.x)
			for x: int in _pin_values(s,nodes[-1],0):
				if s["rings"].has(nodes[-1]) and x!=int(b.x):continue
				if x<span.x or x>span.y or y<vertical_spans[x].x or y>vertical_spans[x].y:continue
				var lane:=Repair._simplify_path([a.x,y,x,y,x,b.y])
				_add_option(options,lane,path_accept,option_rank)
	var ax:=[a.x,clampf(b.x,ar.position.x+PIN,ar.end.x-PIN-1)]
	var bx:=[b.x,clampf(a.x,br.position.x+PIN,br.end.x-PIN-1)]
	var ay:=[a.y,clampf(b.y,ar.position.y+PIN,ar.end.y-PIN-1)]
	var by:=[b.y,clampf(a.y,br.position.y+PIN,br.end.y-PIN-1)]
	if s["rings"].has(nodes[0]):ax=[a.x];ay=[a.y]
	if s["rings"].has(nodes[-1]):bx=[b.x];by=[b.y]
	if maximum_turns!=1:
		if critical_pins:
			ax=_face_pins(s,chain,0,0);ay=_face_pins(s,chain,0,1)
			bx=_face_pins(s,chain,1,0);by=_face_pins(s,chain,1,1)
		var obstacles:=lane_obstacles
		var a_horizontal:={};var b_horizontal:={};var a_vertical:={};var b_vertical:={}
		for pin: float in ay:a_horizontal[pin]=_free_span(obstacles,0,pin,a.x)
		for pin: float in by:b_horizontal[pin]=_free_span(obstacles,0,pin,b.x)
		for pin: float in ax:a_vertical[pin]=_free_span(obstacles,1,pin,a.y)
		for pin: float in bx:b_vertical[pin]=_free_span(obstacles,1,pin,b.y)
		var frame: Array=s.get("frame_bounds",[0,0,s["size"][0],s["size"][1]])
		# A two-turn x lane exits both terminals horizontally; a y lane
		# exits both vertically. Fixed junction gates already determine
		# which family is possible. Do not construct/sort thousands of
		# candidates that _terminal_gates would inevitably reject later.
		var horizontal:=true;var vertical:=true
		for id: String in [nodes[0],nodes[-1]]:
			if not ring_sides.has(id):continue
			if int(ring_sides[id])%2==0:vertical=false
			else:horizontal=false
		var x_lanes: Dictionary=xs if horizontal else {};var y_lanes: Dictionary=ys if vertical else {}
		for x: float in x_lanes:
			if abort.is_valid() and abort.call():return {}
			if x<frame[0] or x>=frame[0]+frame[2]:continue
			# A bend hidden inside either endpoint has at most one visible
			# turn. Its normal face pin was already enumerated by the complete
			# integer L family above; do not rebuild it for every hidden stub.
			if (x>=ar.position.x and x<ar.end.x) or (x>=br.position.x and x<br.end.x):continue
			var starts:=[];var finishes:=[]
			for pin: float in ay:
				if x>=a_horizontal[pin].x and x<=a_horizontal[pin].y:starts.append(pin)
			for pin: float in by:
				if x>=b_horizontal[pin].x and x<=b_horizontal[pin].y:finishes.append(pin)
			for y_a: float in starts:
				var span:=_free_span(obstacles,1,x,y_a)
				for y_b: float in finishes:
					if y_b<span.x or y_b>span.y:continue
					var path:=Repair._simplify_path([a.x,y_a,x,y_a,x,y_b,b.x,y_b])
					_add_option(options,path,path_accept,option_rank)
		for y: float in y_lanes:
			if abort.is_valid() and abort.call():return {}
			if y<frame[1] or y>=frame[1]+frame[3]:continue
			if (y>=ar.position.y and y<ar.end.y) or (y>=br.position.y and y<br.end.y):continue
			var starts:=[];var finishes:=[]
			for pin: float in ax:
				if y>=a_vertical[pin].x and y<=a_vertical[pin].y:starts.append(pin)
			for pin: float in bx:
				if y>=b_vertical[pin].x and y<=b_vertical[pin].y:finishes.append(pin)
			for x_a: float in starts:
				var span:=_free_span(obstacles,0,y,x_a)
				for x_b: float in finishes:
					if x_b<span.x or x_b>span.y:continue
					var path:=Repair._simplify_path([x_a,a.y,x_a,y,x_b,y,x_b,b.y])
					_add_option(options,path,path_accept,option_rank)
	var option_heap:=_option_heap(options,abort)
	var tested:=0;var seen:={}
	while not option_heap.is_empty():
		var option:Array=options[_take_option(options,option_heap)]
		if abort.is_valid() and abort.call():return {}
		var key:=str(option[0])
		if seen.has(key):continue
		seen[key]=true
		if path_accept.is_valid() and not path_accept.call(option[0]):continue
		if not _terminal_gates(s,chain,option[0],ring_sides,occupied) or not _has_capacity(s,chain,option[0],true) or not _polyline_clear(s,chain,option[0],true):continue
		for compact in [false,true]:
			var placed:=_place_path(s,chain,option[0],require_turns,placement_masks,false,compact,abort)
			if not placed.is_empty() and (not accept.is_valid() or accept.call(placed)):return placed
		tested+=1
		if tested>=128 and not work.get("exhaustive_candidates",false):break
	# Every visible zero/one-turn path is represented by a straight face
	# interval or an L with two legal face pins. Higher-turn lanes cannot
	# improve a covered one-turn road's lexicographic objective.
	if maximum_turns==1:return {}
	# Try common face pins first. Only obstructed joint candidates need the
	# larger critical-coordinate search, never every simple road by default.
	if not critical_pins:return reroute(s,chain,work,require_turns,accept,ring_sides,path_accept,maximum_turns,true,path_rank,abort)
	var path:=Repair._route(view,edge,[],GAP,4,20000,6,true,work)
	if path.is_empty() or (path_accept.is_valid() and not path_accept.call(path)) or not _terminal_gates(s,chain,path,ring_sides,occupied):return {}
	for compact in [false,true]:
		var placed:=_place_path(s,chain,path,require_turns,placement_masks,false,compact,abort)
		if not placed.is_empty() and (not accept.is_valid() or accept.call(placed)):return placed
	return {}


static func _add_option(options: Array,path: Array,accept: Callable,rank: Callable = Callable()) -> void:
	if accept.is_valid() and not accept.call(path):return
	var length:=_length(path);var key: Array=rank.call(path) if rank.is_valid() else [0,path.size(),length]
	options.append([path,length,key[1],key[2]])


## The built-in comparator sort cannot be interrupted. A large critical
## corridor family must not continue sorting past the board's deadline.
## This stable merge sort retains the same bend/length ordering and checks
## cancellation during every pass and bounded batches of comparisons.
static func _sort_options(options: Array,abort: Callable=Callable()) -> Array:
	if options.size()<2:return options
	var source:=options.duplicate(false);var target:=[];target.resize(source.size());var width:=1
	while width<source.size():
		if abort.is_valid() and abort.call():return []
		for left in range(0,source.size(),width*2):
			var middle:=mini(left+width,source.size());var right:=mini(left+width*2,source.size());var a:=left;var b:=middle
			for at in range(left,right):
				if at%512==0 and abort.is_valid() and abort.call():return []
				if b>=right or a<middle and (source[a][2]<source[b][2] or source[a][2]==source[b][2] and source[a][3]<=source[b][3]):target[at]=source[a];a+=1
				else:target[at]=source[b];b+=1
		var swap:=source;source=target;target=swap;width*=2
	return source


## Factor a three-leg corridor into independently visible legs before
## combining its face pins. Shared endpoint roads are omitted here only;
## the complete exact geometry audit still validates every candidate.
static func _corridor_obstacles(s: Dictionary,chain: Dictionary,compact: bool) -> Array:
	var result:=[]
	for id: String in s.sites.keys()+s.rings.keys():
		if chain.nodes.has(id):continue
		var clearance:=int(s.get("city_trace_gap",1)) if s.sites.has(id) else int(s.get("ring_trace_gap",Metrics.RING_TRACE_GAP))
		var box:=Repair._node_rect(s,id).grow(clearance if compact else GAP)
		if compact:box.position-=Vector2(0.5,0.5)
		result.append(box)
	for edge in s.traces.size():
		if chain.edges.has(edge) or s.trace_ends[edge].has(chain.nodes[0]) or s.trace_ends[edge].has(chain.nodes[-1]):continue
		var flat: Array=s.traces[edge]
		for k in range(0,flat.size()-2,2):result.append(Rect2(Vector2(flat[k],flat[k+1]),Vector2.ZERO).expand(Vector2(flat[k+2],flat[k+3])).grow(1 if compact else 4))
	return result


static func _free_span(obstacles: Array,axis: int,fixed: float,origin: float) -> Vector2:
	var span:=Vector2(-INF,INF)
	for obstacle: Rect2 in obstacles:
		if fixed+0.01<=obstacle.position[1-axis] or fixed-0.01>=obstacle.end[1-axis]:continue
		if origin+0.01<=obstacle.position[axis]:span.y=minf(span.y,obstacle.position[axis]-0.01)
		elif origin-0.01>=obstacle.end[axis]:span.x=maxf(span.x,obstacle.end[axis]+0.01)
		else:return Vector2(INF,-INF)
	return span


## Visibility and footprint constraints change at obstacle boundaries.
## Keep their adjacent integer coordinates as face pins instead of fixing
## every two-bend route to the city centre and one clamped pin.
static func _face_pins(s: Dictionary,chain: Dictionary,end: int,axis: int) -> Array:
	var id: String=chain["nodes"][0] if end==0 else chain["nodes"][-1]
	if s.get("terminal_pins",{}).has(id):return [float(s.terminal_pins[id][axis])]
	if s["rings"].has(id):return [float(s["rings"][id][axis])]
	var own:=Repair._node_rect(s,id);var lo:=ceili(own.position[axis])+PIN;var hi:=floori(own.end[axis])-PIN-1
	var window: Array=s.get("terminal_windows",{}).get(id,[])
	if window.size()==3 and window[0]==axis:lo=maxi(lo,window[1]);hi=mini(hi,window[2])
	if lo>hi:return []
	var pins:={};var points:=[lo,hi,(lo+hi)/2,floori(own.get_center()[axis])]
	var other:=Repair._node_rect(s,chain["nodes"][-1] if end==0 else chain["nodes"][0])
	points.append(roundi(clampf(other.get_center()[axis],lo,hi)))
	var band_lo:=minf(own.position[1-axis],other.position[1-axis])-Metrics.RADIUS-4
	var band_hi:=maxf(own.end[1-axis],other.end[1-axis])+Metrics.RADIUS+4
	for node: String in s["sites"].keys()+s["rings"].keys():
		var box:=Repair._node_rect(s,node)
		if box.end[1-axis]<band_lo or box.position[1-axis]>band_hi:continue
		for value in [box.position[axis],box.end[axis]-1]:
			for gap in [1,2,3,4,Metrics.RADIUS+1,Metrics.RADIUS+2,Metrics.RADIUS+3,Metrics.RADIUS+4,Metrics.RADIUS+int(s.get("ring_city_gap",2))+1]:points.append(roundi(value-gap));points.append(roundi(value+gap))
	for flat: Array in s["traces"]:
		for k in range(0,flat.size(),2):
			if flat[k+1-axis]<band_lo or flat[k+1-axis]>band_hi:continue
			for gap in [2,3,4,Metrics.RADIUS+2]:points.append(roundi(flat[k+axis]-gap));points.append(roundi(flat[k+axis]+gap))
	for pin: int in points:
		if pin>=lo and pin<=hi:pins[pin]=true
	return pins.keys()


static func _pin_values(s: Dictionary,id: String,axis: int) -> Array:
	if s.get("terminal_pins",{}).has(id):return [roundi(s.terminal_pins[id][axis])]
	var box:=Repair._node_rect(s,id)
	var lo:=int(box.position[axis])+PIN;var hi:=int(box.end[axis])-PIN-1;var window: Array=s.get("terminal_windows",{}).get(id,[])
	if window.size()==3 and window[0]==axis:lo=maxi(lo,window[1]);hi=mini(hi,window[2])
	return range(lo,hi+1)


static func _terminal_gates(s: Dictionary,chain: Dictionary,path: Array,sides: Dictionary,occupied: Dictionary = {}) -> bool:
	var nodes: Array=chain["nodes"]
	var probe:={"sites":s["sites"],"rings":s["rings"],"ports":{},"trace_ends":[[nodes[0],nodes[-1]]],"traces":[path]}
	for id: String in [nodes[0],nodes[-1]]:
		if s["sites"].has(id):
			var side:=Quality.city_exit_side(probe,0,id)
			if side<0 or (sides.has(id) and side!=sides[id]):return false
			var window: Array=s.get("terminal_windows",{}).get(id,[])
			if window.size()==3:
				var own:=Repair._node_rect(s,id);var across:=1 if side in [0,2] else 0;var line: Array=path if id==nodes[0] else Repair._reverse_path(path)
				for k in range(0,line.size()-2,2):
					if own.has_point(Vector2(line[k+2],line[k+3])):continue
					if across!=window[0] or line[k+across]<window[1] or line[k+across]>window[2]:return false
					break
			if s.get("terminal_pins",{}).has(id):
				var own:=Repair._node_rect(s,id);var across:=1 if side in [0,2] else 0
				var line: Array=path if id==nodes[0] else Repair._reverse_path(path)
				for k in range(0,line.size()-2,2):
					if own.has_point(Vector2(line[k+2],line[k+3])):continue
					if line[k+across]!=s.terminal_pins[id][across]:return false
					break
		if not s["rings"].has(id):continue
		var face:=Quality.ring_exit_side(probe,0,id)
		if face<0 or (sides.has(id) and face!=sides[id]) or int(occupied.get(id,0))&(1<<face):return false
	return true


static func _length(path: Array) -> float:
	var length:=0.0
	for k in range(0,path.size()-2,2):length+=absf(path[k+2]-path[k])+absf(path[k+3]-path[k+1])
	return length


## Exact visible polyline rank without copying/reversing arrays for every
## face-pin candidate. City clipping uses the same inclusive frame pixel.
static func visible_shape(path: Array,a: Rect2,b: Rect2,city_a: bool,city_b: bool) -> Array:
	var total:=_length(path)
	var hidden_a:=_hidden_length(path,a,false) if city_a else 0.0
	var hidden_b:=_hidden_length(path,b,true) if city_b else 0.0
	var distance:=0.0;var turns:=0
	for k in range(2,path.size()-2,2):
		distance+=absf(path[k]-path[k-2])+absf(path[k+1]-path[k-1])
		if distance>hidden_a and distance<total-hidden_b:turns+=1
	return [0,turns,total-hidden_a-hidden_b]


static func _hidden_length(path: Array,box: Rect2,reverse: bool) -> float:
	var distance:=0.0
	for step in range(0,path.size()-2,2):
		var k: int=path.size()-2-step if reverse else step;var next: int=k-2 if reverse else k+2
		var a:=Vector2(path[k],path[k+1]);var b:=Vector2(path[next],path[next+1])
		if box.has_point(b):distance+=absf(a.x-b.x)+absf(a.y-b.y);continue
		if not box.has_point(a):return 0.0
		var border:=a
		if a.x!=b.x:border.x=box.end.x-1 if b.x>a.x else box.position.x
		else:border.y=box.end.y-1 if b.y>a.y else box.position.y
		return distance+absf(a.x-border.x)+absf(a.y-border.y)
	return 0.0


static func _has_capacity(s: Dictionary,chain: Dictionary,path: Array,compact := false) -> bool:
	var nodes: Array=chain["nodes"]
	var required: float=(2 if compact else GAP)*(nodes.size()-1)
	var circles:=0
	for id: String in nodes.slice(1,-1):
		if s["rings"].has(id):required+=Metrics.RADIUS*2;circles+=1
	if compact:required=maxf(nodes.size()-1,circles*Metrics.RADIUS*2+maxf(2,float(s.get("ring_gap",0))+1)*(circles+1))
	var hidden:=0.0
	for end in 2:
		var box:=Repair._node_rect(s,nodes[0] if end==0 else nodes[-1])
		for step in range(0,path.size()-2,2):
			var k:int=step if end==0 else path.size()-2-step
			var next:int=k+2 if end==0 else k-2
			var a:=Vector2(path[k],path[k+1]);var b:=Vector2(path[next],path[next+1])
			if not box.has_point(a):break
			if box.has_point(b):hidden+=a.distance_to(b);continue
			var border:=a
			if a.x!=b.x:border.x=box.end.x-1 if b.x>a.x else box.position.x
			else:border.y=box.end.y-1 if b.y>a.y else box.position.y
			hidden+=a.distance_to(border);break
	return _length(path)-hidden>=required


static func _polyline_clear(s: Dictionary,chain: Dictionary,path: Array,compact := false) -> bool:
	var nodes: Array=chain["nodes"];var own: Array=chain["edges"]
	var f: Array=s.get("frame_bounds",[0,0,s["size"][0],s["size"][1]])
	var frame:=Rect2(f[0],f[1],f[2],f[3])
	for k in range(0,path.size()-2,2):
		if not frame.has_point(Vector2(path[k],path[k+1])) or not frame.has_point(Vector2(path[k+2],path[k+3])):return false
		var line:=Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).expand(Vector2(path[k+2],path[k+3])).grow(0.01)
		for id: String in s["sites"].keys()+s["rings"].keys():
			var clearance:=int(s.get("city_trace_gap",1)) if s.sites.has(id) else int(s.get("ring_trace_gap",Metrics.RING_TRACE_GAP))
			var margin:=Repair._node_rect(s,id).grow(clearance if compact else GAP)
			if compact:margin.position-=Vector2(0.5,0.5)
			if not nodes.has(id) and line.intersects(margin):
				var a:=Vector2(path[k],path[k+1]);var b:=Vector2(path[k+2],path[k+3])
				if a.x!=b.x and absf(a.x-b.x)==absf(a.y-b.y) and not Quality.diagonal_pixels_hit_rect(a,b,margin):continue
				return false
		for edge in s["traces"].size():
			if own.has(edge):continue
			var flat: Array=s["traces"][edge]
			for j in range(0,flat.size()-2,2):
				var segment:=Rect2(Vector2(flat[j],flat[j+1]),Vector2.ZERO).expand(Vector2(flat[j+2],flat[j+3])).grow(1 if compact else 4)
				if not line.intersects(segment):continue
				var shared:=false
				for endpoint: String in [nodes[0],nodes[-1]]:
					if s["trace_ends"][edge].has(endpoint) and Repair._node_rect(s,endpoint).grow(4).encloses(line.intersection(segment)):shared=true
				if not shared:return false
	return true


## Ordered placement on a fixed polyline. Prefix minima solve
## min sum_i |p(t_i)-old_i|^2 subject to t_(i+1)-t_i >= separation_i,
## forbidden obstacle intervals and no off-centre turns inside a marker.
static func _place_path(s: Dictionary,chain: Dictionary,path: Array, require_turns := false, masks: Dictionary = {},prefer_turns := false,compact := false,abort: Callable=Callable(),ring_radius := Metrics.RADIUS) -> Dictionary:
	if abort.is_valid() and abort.call():return {}
	var points:=[];var turns:=[]
	for j in range(0,path.size()-2,2):
		var a:=Vector2i(path[j],path[j+1]);var b:=Vector2i(path[j+2],path[j+3])
		var direction:=Vector2i((Vector2(b-a)).normalized())
		var distance:=absi(b.x-a.x)+absi(b.y-a.y)
		for step in distance:points.append(a+direction*step)
		turns.append(points.size())
	if points.is_empty():return {}
	points.append(Vector2i(path[-2],path[-1]));turns.pop_back()
	var nodes: Array=chain["nodes"];var edges: Array=chain["edges"]
	var visible_turns:=[]
	for turn: int in turns:
		var hidden:=false
		for id: String in [nodes[0],nodes[-1]]:
			if s["sites"].has(id) and Repair._node_rect(s,id).has_point(Vector2(points[turn])):hidden=true
		if not hidden:visible_turns.append(turn)
	var count:=points.size();var number:=nodes.size()-2
	if number==0:
		var candidate:=s.duplicate(true);var flat:=path.duplicate();var edge: int=edges[0]
		if candidate["trace_ends"][edge][0]!=nodes[0]:
			flat=[]
			for j in range(path.size()-2,-1,-2):flat.append_array([path[j],path[j+1]])
		candidate["traces"][edge]=flat;candidate.erase("__spacing_metrics")
		return candidate if _placement_valid(candidate,s,chain,masks) else {}
	var parents:=[];var previous:=PackedFloat64Array();var previous_radius:=0
	var previous_turns:=PackedInt32Array()
	var dimensions:=Vector2i(s["size"][0],s["size"][1])
	for k in number:
		if abort.is_valid() and abort.call():return {}
		var id: String=nodes[k+1];var radius:=ring_radius if s["rings"].has(id) else 0
		var mask_key:=Vector2i(radius,1 if compact else 0)
		if not masks.has(mask_key):
			var grid:=Image.create(dimensions.x,dimensions.y,false,Image.FORMAT_L8);grid.fill(Color.WHITE)
			var f: Array=s.get("frame_bounds",[0,0,dimensions.x,dimensions.y])
			grid.fill_rect(Rect2i(f[0]+radius,f[1]+radius,f[2]-radius*2,f[3]-radius*2),Color.BLACK)
			for other: String in s["sites"].keys()+s["rings"].keys():
				if abort.is_valid() and abort.call():return {}
				if nodes.has(other) and other!=nodes[0] and other!=nodes[-1]:continue
				var obstacle:=Repair._node_rect(s,other)
				if compact and radius==0 and (other==nodes[0] or other==nodes[-1]):
					# Invisible joins can lie on their endpoint node's rim.
					obstacle=obstacle.grow(-1);obstacle.size-=Vector2.ONE
				elif compact and radius>0:
					# Match the hard pixel contract rather than making preferred
					# spacing a reason to leave a legal turn's marker elsewhere.
					obstacle=obstacle.grow(radius+(int(s.get("ring_city_gap",2)) if s["sites"].has(other) else maxi(1,int(s.get("ring_gap",0)))));obstacle.size-=Vector2.ONE
				else:obstacle=obstacle.grow(maxi(radius+GAP,6) if radius>0 else 1)
				Repair._mark(grid,dimensions,obstacle)
			for other in s["traces"].size():
				if edges.has(other):continue
				var flat: Array=s["traces"][other]
				var trace_gap:=int(s.get("ring_trace_gap",Metrics.RING_TRACE_GAP)) if radius>0 else 1
				for j in range(0,flat.size()-2,2):Repair._mark(grid,dimensions,Rect2(Vector2(flat[j],flat[j+1]),Vector2.ZERO).expand(Vector2(flat[j+2],flat[j+3])).grow(radius+(trace_gap if compact else 4)))
			masks[mask_key]=grid.get_data()
		var mask: PackedByteArray=masks[mask_key]
		if require_turns and radius>0:
			var available:=0;var ring_count:=0
			for id_in_chain: String in nodes.slice(1,-1):
				if s["rings"].has(id_in_chain):ring_count+=1
			for turn: int in visible_turns:
				var corner: Vector2i=points[turn]
				if corner.x>=0 and corner.y>=0 and corner.x<dimensions.x and corner.y<dimensions.y and mask[corner.y*dimensions.x+corner.x]==0:available+=1
			if available<mini(ring_count,visible_turns.size()):return {}
		var current:=PackedFloat64Array();current.resize(count);current.fill(INF)
		var current_turns:=PackedInt32Array();current_turns.resize(count);current_turns.fill(-1)
		var parent:=PackedInt32Array();parent.resize(count);parent.fill(-1)
		var best:=INF;var best_at:=-1;var best_turns:=-1;var gap:=previous_radius+radius+(maxi(2,int(s.get("ring_gap",0))+1) if compact else maxi(GAP+1,int(s.get("ring_gap",0))+1))
		if compact and (radius==0 or previous_radius==0):gap=maxi(1,previous_radius+radius)
		for t in count:
			if t%256==0 and abort.is_valid() and abort.call():return {}
			if k>0 and t-gap>=0 and (previous_turns[t-gap]>best_turns or (previous_turns[t-gap]==best_turns and previous[t-gap]<best)):
				best=previous[t-gap];best_at=t-gap;best_turns=previous_turns[t-gap]
			var p: Vector2i=points[t]
			if p.x<0 or p.y<0 or p.x>=dimensions.x or p.y>=dimensions.y or mask[p.y*dimensions.x+p.x]!=0:continue
			var near_turn:=false
			for turn: int in turns:
				if (radius==0 and absi(t-turn)<=1) or (radius>0 and t!=turn and absi(t-turn)<radius+Quality.TraceGeometry.CITY_BEND_LEAD):near_turn=true
			if near_turn:continue
			var cost:=Vector2(p).distance_squared_to(_at(s,id))
			var covered:=1 if (require_turns or prefer_turns) and radius>0 and visible_turns.has(t) else 0
			if k==0:current[t]=cost;current_turns[t]=covered
			elif best_at>=0:current[t]=best+cost;parent[t]=best_at;current_turns[t]=best_turns+covered
		parents.append(parent);previous=current;previous_radius=radius;previous_turns=current_turns
	var best:=INF;var at:=-1;var best_turns:=-1
	for t in count:
		if previous_turns[t]>best_turns or (previous_turns[t]==best_turns and previous[t]<best):best=previous[t];at=t;best_turns=previous_turns[t]
	if at<0:return {}
	if require_turns:
		var ring_count:=0
		for id: String in nodes.slice(1,-1):
			if s["rings"].has(id):ring_count+=1
		if best_turns<mini(ring_count,visible_turns.size()):return {}
	var indices:=[0];indices.resize(nodes.size());indices[-1]=count-1
	for k in range(number-1,-1,-1):indices[k+1]=at;at=parents[k][at]
	var candidate:=s.duplicate(true)
	for k in range(1,nodes.size()-1):
		var id: String=nodes[k];var p: Vector2i=points[indices[k]]
		if candidate["rings"].has(id):candidate["rings"][id]=[p.x,p.y];candidate["slots"][id]["x"]=p.x;candidate["slots"][id]["y"]=p.y
		else:candidate["ports"][id]=[p.x,p.y]
	for k in edges.size():
		var flat:=[]
		for t in range(indices[k],indices[k+1]+1):flat.append_array([points[t].x,points[t].y])
		flat=Repair._simplify_path(flat)
		var edge: int=edges[k]
		if candidate["trace_ends"][edge][0]!=nodes[k]:
			var reverse:=[]
			for j in range(flat.size()-2,-1,-2):reverse.append_array([flat[j],flat[j+1]])
			flat=reverse
		candidate["traces"][edge]=flat
	candidate.erase("__spacing_metrics")
	if OS.get_environment("PLACEMENT_DETAIL")=="1":print("PLACEMENT AUDIT ",Quality.inspect(candidate))
	return candidate if _placement_valid(candidate,s,chain,masks) else {}


static func _valid(s: Dictionary) -> bool:
	return _quality_valid(Quality.inspect(s))


static func _quality_valid(q: Dictionary) -> bool:
	return q["layout_issues"].is_empty() and q["crossings"]==0 and q["foreign_hits"]==0 and q["overlaps"]==0 and q["outside"]==0 and q["diagonals"]==0 and q["close_nodes"].is_empty()


## Placement masks belong to one immutable source and one connection. Once
## its baseline is fully certified, only pairs touching moved markers or
## reconstructed edges can change validity; the final board audit is full.
static func _placement_valid(candidate: Dictionary,before: Dictionary,chain: Dictionary,masks: Dictionary) -> bool:
	if not masks.has("__valid_base"):
		# The old connection is being replaced and may already be invalid.
		# Certify the unchanged context with that entire connection removed;
		# then every reintroduced marker and edge is covered by the partial
		# audit. An invalid unrelated object still forces a complete audit.
		var context:=before.duplicate(true);_hide(context,chain)
		masks["__valid_base"]=_valid(context)
	if not masks["__valid_base"]:return _valid(candidate)
	var nodes:={};var edges:={}
	for id: String in chain.nodes.slice(1,-1):nodes[id]=true
	for edge: int in chain.edges:edges[edge]=true
	return _quality_valid(Quality.inspect(candidate,Metrics.RADIUS,nodes,edges))


static func _corridor_clear(s: Dictionary,nodes: Array,edges: Array,axis: int,pin: int,a: Rect2,b: Rect2) -> bool:
	var along:=1-axis;var start:=a.get_center().floor();var finish:=b.get_center().floor()
	start[axis]=pin;finish[axis]=pin
	var line:=Rect2(start,Vector2.ZERO).expand(finish).grow(0.01)
	for id: String in s["sites"].keys()+s["rings"].keys():
		if not nodes.has(id) and line.intersects(Repair._node_rect(s,id).grow(GAP)):return false
	for edge in s["traces"].size():
		if edges.has(edge):continue
		var f: Array=s["traces"][edge]
		for k in range(0,f.size()-2,2):
			var segment:=Rect2(Vector2(f[k],f[k+1]),Vector2.ZERO).expand(Vector2(f[k+2],f[k+3])).grow(4)
			if not line.intersects(segment):continue
			var shared:=false
			for endpoint: String in [nodes[0],nodes[-1]]:
				if s["trace_ends"][edge].has(endpoint) and Repair._node_rect(s,endpoint).grow(4).encloses(line.intersection(segment)):shared=true
			if not shared:return false
	return true


static func _positions(s: Dictionary,nodes: Array,edges: Array,axis: int,pin: int,a: Rect2,b: Rect2) -> Array:
	var along:=1-axis
	# Technical joins have no footprint. Requiring six empty pixels at each
	# city falsely rejects a straight road through a nine-pixel city gap.
	# Actual marker radii and city clearances are enforced by the masks below.
	var lo:=ceili(a.end[along]+1);var hi:=floori(b.position[along]-2)
	var count:=hi-lo+1;var number:=nodes.size()-2
	if count<=0 or number==0:return []
	var parents:=[];var previous:=PackedFloat64Array();var previous_radius:=0
	for k in number:
		var id: String=nodes[k+1];var radius:=Metrics.RADIUS if s["rings"].has(id) else 0
		var blocked:=PackedByteArray();blocked.resize(count)
		for other: String in s["sites"].keys()+s["rings"].keys():
			if nodes.has(other) and other!=nodes[0] and other!=nodes[-1]:continue
			var box:=Repair._node_rect(s,other).grow(radius+GAP)
			if s.has("ring_city_gap") and s.sites.has(other):
				box=Repair._node_rect(s,other).grow(radius+int(s.ring_city_gap));box.size-=Vector2.ONE
			elif s.has("ring_gap") and s.rings.has(other):
				box=Repair._node_rect(s,other).grow(radius+int(s.ring_gap));box.size-=Vector2.ONE
			if pin>=box.position[axis] and pin<=box.end[axis]:_block(blocked,lo,box.position[along],box.end[along])
		for edge in s["traces"].size():
			if edges.has(edge):continue
			var f: Array=s["traces"][edge]
			for j in range(0,f.size()-2,2):
				var box:=Rect2(Vector2(f[j],f[j+1]),Vector2.ZERO).expand(Vector2(f[j+2],f[j+3])).grow(radius+4)
				if pin>=box.position[axis] and pin<=box.end[axis]:_block(blocked,lo,box.position[along],box.end[along])
		var current:=PackedFloat64Array();current.resize(count);current.fill(INF)
		var parent:=PackedInt32Array();parent.resize(count);parent.fill(-1)
		var best:=INF;var best_at:=-1;var gap:=previous_radius+radius+maxi(GAP+1,int(s.get("ring_gap",0))+1)
		for t in count:
			if k>0 and t-gap>=0 and previous[t-gap]<best:best=previous[t-gap];best_at=t-gap
			if blocked[t]!=0:continue
			var cost:=pow(float(lo+t)-_at(s,id)[along],2)
			if k==0:current[t]=cost
			elif best_at>=0:current[t]=best+cost;parent[t]=best_at
		parents.append(parent);previous=current;previous_radius=radius
	var best:=INF;var at:=-1
	for t in count:
		if previous[t]<best:best=previous[t];at=t
	if at<0:return []
	var positions:=[];positions.resize(number)
	for k in range(number-1,-1,-1):positions[k]=lo+at;at=parents[k][at]
	return positions


static func _block(blocked: PackedByteArray,lo: int,start: float,finish: float) -> void:
	for t in range(maxi(0,ceili(start)-lo),mini(blocked.size(),floori(finish)-lo+1)):blocked[t]=1


## The candidate loop usually consumes only a small prefix. Heapify stable
## indices in linear time instead of sorting every unused route first.
## Original insertion order breaks equal visible-turn/length ties exactly
## as in the stable merge-sort reference.
static func _option_heap(options:Array,abort:Callable=Callable())->Array:
	if abort.is_valid() and abort.call():return []
	var heap:=range(options.size())
	for root in range(heap.size()/2-1,-1,-1):
		if root%128==0 and abort.is_valid() and abort.call():return []
		var at:int=root;var item:int=heap[at]
		while at*2+1<heap.size():
			var child:int=at*2+1
			if child+1<heap.size() and _option_before(options,heap[child+1],heap[child]):child+=1
			if not _option_before(options,heap[child],item):break
			heap[at]=heap[child];at=child
		heap[at]=item
	return heap


static func _take_option(options:Array,heap:Array)->int:
	var first:int=heap[0];var item:int=heap.pop_back()
	if heap.is_empty():return first
	var at:=0
	while at*2+1<heap.size():
		var child:int=at*2+1
		if child+1<heap.size() and _option_before(options,heap[child+1],heap[child]):child+=1
		if not _option_before(options,heap[child],item):break
		heap[at]=heap[child];at=child
	heap[at]=item
	return first


static func _option_before(options:Array,a:int,b:int)->bool:
	return options[a][2]<options[b][2] if options[a][2]!=options[b][2] else (options[a][3]<options[b][3] if options[a][3]!=options[b][3] else a<b)
