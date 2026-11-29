extends RefCounted

const Metrics = preload("res://core/map/board_metrics.gd")
const Repair = preload("res://core/map/board_route_repair.gd")
const Quality = preload("res://core/map/board_quality.gd")
const GAP := 3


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
		var lo:=ceili(maxf(first.position[axis]+3,last.position[axis]+3))
		var hi:=floori(minf(first.end[axis]-4,last.end[axis]-4))
		for id: String in [nodes[0],nodes[-1]]:
			if s["rings"].has(id):lo=maxi(lo,int(s["rings"][id][axis]));hi=mini(hi,int(s["rings"][id][axis]))
		if lo>hi:continue
		var order:=nodes.duplicate();var edges: Array=chain["edges"].duplicate()
		var along:=1-axis
		if first.get_center()[along]>last.get_center()[along]:order.reverse();edges.reverse()
		var a:=Repair._node_rect(s,order[0]);var b:=Repair._node_rect(s,order[-1])
		if a.end[along]+6>=b.position[along]-6:continue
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
static func straighten_cluster(s: Dictionary,main: Dictionary,all: Array,straight_only := true) -> Dictionary:
	var rings:=0
	for id: String in main["nodes"]:
		if s["rings"].has(id):rings+=1
	if rings<2:return {}
	for anchor: String in [main["nodes"][0],main["nodes"][-1]]:
		var neighbours:=[];var direction:=Vector2.ZERO
		for chain: Dictionary in all:
			if chain==main or not chain["nodes"].has(anchor):continue
			neighbours.append(chain)
			var other: String=chain["nodes"][-1] if chain["nodes"][0]==anchor else chain["nodes"][0]
			direction+=Repair._node_rect(s,other).get_center()-Repair._node_rect(s,anchor).get_center()
		if neighbours.is_empty() or neighbours.size()>4:continue
		var bias:=Vector2(-signf(direction.x),-signf(direction.y))
		var plans:=[neighbours]
		var expanded:=neighbours.duplicate();var near:={}
		for chain: Dictionary in neighbours:near[chain["nodes"][0]]=true;near[chain["nodes"][-1]]=true
		for chain: Dictionary in all:
			if chain!=main and not expanded.has(chain) and (near.has(chain["nodes"][0]) or near.has(chain["nodes"][-1])):expanded.append(chain)
		if expanded.size()<=10 and expanded.size()>neighbours.size():plans.append(expanded)
		for plan: Array in plans:
			var found:=_try_fan(s,main,plan,bias,straight_only)
			if not found.is_empty():return found
	return {}


static func _try_fan(s: Dictionary,main: Dictionary,neighbours: Array,bias: Vector2,straight_only := true) -> Dictionary:
	for reversed in [false,true]:
			var work:={"left":20000}
			var order:=neighbours.duplicate()
			if reversed:order.reverse()
			var view:=s.duplicate(true)
			for chain: Dictionary in order:_hide(view,chain)
			var candidate:=straight(view,main,bias)
			if candidate.is_empty() and not straight_only:candidate=reroute(view,main,work)
			if candidate.is_empty():continue
			var complete:=true
			for chain: Dictionary in order:
				_restore(candidate,s,chain)
				var routed:=reroute(candidate,chain,work)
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


static func reroute(s: Dictionary,chain: Dictionary,work: Dictionary, require_turns := false) -> Dictionary:
	var placement_masks:={}
	var view:=s.duplicate(true);_hide(view,chain)
	var nodes: Array=chain["nodes"];var edge: int=chain["edges"][0]
	var a:=Repair._node_rect(s,nodes[0]).get_center().floor()
	var b:=Repair._node_rect(s,nodes[-1]).get_center().floor()
	view["trace_ends"][edge]=[nodes[0],nodes[-1]];view["traces"][edge]=[a.x,a.y,b.x,b.y]
	# Try whole-connection L lanes before weighted pixel routing.
	for corner: Vector2 in [Vector2(a.x,b.y),Vector2(b.x,a.y)]:
		var path:=Repair._simplify_path([a.x,a.y,corner.x,corner.y,b.x,b.y])
		if not _has_capacity(s,chain,path) or not _polyline_clear(s,chain,path):continue
		var placed:=_place_path(s,chain,path,require_turns,placement_masks)
		if not placed.is_empty():return placed
	# A shortest wire through a narrow gap may have no room for its troop
	# marker. Enumerate two-bend corridors with full marker-width clearance.
	var xs:={};var ys:={}
	for id: String in s["sites"].keys()+s["rings"].keys():
		var box:=Repair._node_rect(s,id)
		for gap in [4,Metrics.RADIUS+GAP+1,Metrics.DIAMETER+GAP]:
			xs[box.position.x-gap]=true;xs[box.end.x+gap]=true
			ys[box.position.y-gap]=true;ys[box.end.y+gap]=true
	var options:=[]
	var ar:=Repair._node_rect(s,nodes[0]);var br:=Repair._node_rect(s,nodes[-1])
	if require_turns:
		# A city face is an interval, not just its centre and one clamped pin.
		# Enumerate integer face pins so neighbouring roads can use distinct
		# normal exits while their circles occupy the actual corners.
		for x: int in range(int(ar.position.x)+3,int(ar.end.x)-3):
			if s["rings"].has(nodes[0]) and x!=int(a.x):continue
			for y: int in range(int(br.position.y)+3,int(br.end.y)-3):
				if s["rings"].has(nodes[-1]) and y!=int(b.y):continue
				var lane:=Repair._simplify_path([x,a.y,x,y,b.x,y])
				options.append([lane,_length(lane)])
		for y: int in range(int(ar.position.y)+3,int(ar.end.y)-3):
			if s["rings"].has(nodes[0]) and y!=int(a.y):continue
			for x: int in range(int(br.position.x)+3,int(br.end.x)-3):
				if s["rings"].has(nodes[-1]) and x!=int(b.x):continue
				var lane:=Repair._simplify_path([a.x,y,x,y,x,b.y])
				options.append([lane,_length(lane)])
	var ax:=[a.x,clampf(b.x,ar.position.x+3,ar.end.x-4)]
	var bx:=[b.x,clampf(a.x,br.position.x+3,br.end.x-4)]
	var ay:=[a.y,clampf(b.y,ar.position.y+3,ar.end.y-4)]
	var by:=[b.y,clampf(a.y,br.position.y+3,br.end.y-4)]
	for x: float in xs:
		for y_a: float in ay:
			for y_b: float in by:
				var path:=Repair._simplify_path([a.x,y_a,x,y_a,x,y_b,b.x,y_b])
				options.append([path,_length(path)])
	for y: float in ys:
		for x_a: float in ax:
			for x_b: float in bx:
				var path:=Repair._simplify_path([x_a,a.y,x_a,y,x_b,y,x_b,b.y])
				options.append([path,_length(path)])
	options.sort_custom(func(x,y):return x[1]<y[1])
	var tested:=0;var seen:={}
	for option: Array in options:
		var key:=str(option[0])
		if seen.has(key):continue
		seen[key]=true
		if not _has_capacity(s,chain,option[0]) or not _polyline_clear(s,chain,option[0]):continue
		var placed:=_place_path(s,chain,option[0],require_turns,placement_masks)
		if not placed.is_empty():return placed
		tested+=1
		if tested>=128:break
	var path:=Repair._route(view,edge,[],GAP,4,20000,6,true,work)
	if path.is_empty():return {}
	return _place_path(s,chain,path,require_turns,placement_masks)


static func _length(path: Array) -> float:
	var length:=0.0
	for k in range(0,path.size()-2,2):length+=absf(path[k+2]-path[k])+absf(path[k+3]-path[k+1])
	return length


static func _has_capacity(s: Dictionary,chain: Dictionary,path: Array) -> bool:
	var nodes: Array=chain["nodes"]
	var required: float=GAP*(nodes.size()-1)
	for id: String in nodes.slice(1,-1):
		if s["rings"].has(id):required+=Metrics.RADIUS*2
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


static func _polyline_clear(s: Dictionary,chain: Dictionary,path: Array) -> bool:
	var nodes: Array=chain["nodes"];var own: Array=chain["edges"]
	var f: Array=s.get("frame_bounds",[0,0,s["size"][0],s["size"][1]])
	var frame:=Rect2(f[0],f[1],f[2],f[3])
	for k in range(0,path.size()-2,2):
		if not frame.has_point(Vector2(path[k],path[k+1])) or not frame.has_point(Vector2(path[k+2],path[k+3])):return false
		var line:=Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).expand(Vector2(path[k+2],path[k+3])).grow(0.01)
		for id: String in s["sites"].keys()+s["rings"].keys():
			if not nodes.has(id) and line.intersects(Repair._node_rect(s,id).grow(GAP)):return false
		for edge in s["traces"].size():
			if own.has(edge):continue
			var flat: Array=s["traces"][edge]
			for j in range(0,flat.size()-2,2):
				var segment:=Rect2(Vector2(flat[j],flat[j+1]),Vector2.ZERO).expand(Vector2(flat[j+2],flat[j+3])).grow(4)
				if not line.intersects(segment):continue
				var shared:=false
				for endpoint: String in [nodes[0],nodes[-1]]:
					if s["trace_ends"][edge].has(endpoint) and Repair._node_rect(s,endpoint).grow(4).encloses(line.intersection(segment)):shared=true
				if not shared:return false
	return true


## Ordered placement on a fixed polyline. Prefix minima solve
## min sum_i |p(t_i)-old_i|^2 subject to t_(i+1)-t_i >= separation_i,
## forbidden obstacle intervals and no off-centre turns inside a marker.
static func _place_path(s: Dictionary,chain: Dictionary,path: Array, require_turns := false, masks: Dictionary = {}) -> Dictionary:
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
		return candidate if _valid(candidate) else {}
	var parents:=[];var previous:=PackedFloat64Array();var previous_radius:=0
	var previous_turns:=PackedInt32Array()
	var dimensions:=Vector2i(s["size"][0],s["size"][1])
	for k in number:
		var id: String=nodes[k+1];var radius:=Metrics.RADIUS if s["rings"].has(id) else 0
		if not masks.has(radius):
			var grid:=Image.create(dimensions.x,dimensions.y,false,Image.FORMAT_L8);grid.fill(Color.WHITE)
			var f: Array=s.get("frame_bounds",[0,0,dimensions.x,dimensions.y])
			grid.fill_rect(Rect2i(f[0]+radius,f[1]+radius,f[2]-radius*2,f[3]-radius*2),Color.BLACK)
			for other: String in s["sites"].keys()+s["rings"].keys():
				if nodes.has(other) and other!=nodes[0] and other!=nodes[-1]:continue
				Repair._mark(grid,dimensions,Repair._node_rect(s,other).grow(maxi(radius+GAP,6)))
			for other in s["traces"].size():
				if edges.has(other):continue
				var flat: Array=s["traces"][other]
				for j in range(0,flat.size()-2,2):Repair._mark(grid,dimensions,Rect2(Vector2(flat[j],flat[j+1]),Vector2.ZERO).expand(Vector2(flat[j+2],flat[j+3])).grow(radius+4))
			masks[radius]=grid.get_data()
		var mask: PackedByteArray=masks[radius]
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
		var best:=INF;var best_at:=-1;var best_turns:=-1;var gap:=previous_radius+radius+GAP+1
		for t in count:
			if k>0 and t-gap>=0 and (previous_turns[t-gap]>best_turns or (previous_turns[t-gap]==best_turns and previous[t-gap]<best)):
				best=previous[t-gap];best_at=t-gap;best_turns=previous_turns[t-gap]
			var p: Vector2i=points[t]
			if p.x<0 or p.y<0 or p.x>=dimensions.x or p.y>=dimensions.y or mask[p.y*dimensions.x+p.x]!=0:continue
			var near_turn:=false
			for turn: int in turns:
				if (radius==0 and absi(t-turn)<=1) or (radius>0 and t!=turn and absi(t-turn)<radius+GAP+1):near_turn=true
			if near_turn:continue
			var cost:=Vector2(p).distance_squared_to(_at(s,id))
			var covered:=1 if require_turns and radius>0 and visible_turns.has(t) else 0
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
	return candidate if _valid(candidate) else {}


static func _valid(s: Dictionary) -> bool:
	var q:=Quality.inspect(s)
	return q["layout_issues"].is_empty() and q["crossings"]==0 and q["foreign_hits"]==0 and q["overlaps"]==0 and q["outside"]==0 and q["diagonals"]==0 and q["close_nodes"].is_empty()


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
	var lo:=ceili(a.end[along]+6);var hi:=floori(b.position[along]-6)
	var count:=hi-lo+1;var number:=nodes.size()-2
	if count<=0 or number==0:return []
	var parents:=[];var previous:=PackedFloat64Array();var previous_radius:=0
	for k in number:
		var id: String=nodes[k+1];var radius:=Metrics.RADIUS if s["rings"].has(id) else 0
		var blocked:=PackedByteArray();blocked.resize(count)
		for other: String in s["sites"].keys()+s["rings"].keys():
			if nodes.has(other) and other!=nodes[0] and other!=nodes[-1]:continue
			var box:=Repair._node_rect(s,other).grow(radius+GAP)
			if pin>=box.position[axis] and pin<=box.end[axis]:_block(blocked,lo,box.position[along],box.end[along])
		for edge in s["traces"].size():
			if edges.has(edge):continue
			var f: Array=s["traces"][edge]
			for j in range(0,f.size()-2,2):
				var box:=Rect2(Vector2(f[j],f[j+1]),Vector2.ZERO).expand(Vector2(f[j+2],f[j+3])).grow(radius+4)
				if pin>=box.position[axis] and pin<=box.end[axis]:_block(blocked,lo,box.position[along],box.end[along])
		var current:=PackedFloat64Array();current.resize(count);current.fill(INF)
		var parent:=PackedInt32Array();parent.resize(count);parent.fill(-1)
		var best:=INF;var best_at:=-1;var gap:=previous_radius+radius+GAP+1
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
