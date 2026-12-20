extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")
const Cleanup=preload("res://core/map/board_route_cleanup.gd")


## A branching troop space is movable together with ALL its incident roads.
## Fixing it first can trap an otherwise simple road in a long staircase.
static func optimise(s: Dictionary) -> Dictionary:
	var result:=s;var candidates:=[];var tried:={}
	for chain: Dictionary in Chains.chains(s):
		var p:=Cleanup._chain_visible_path(s,chain)
		if p.size()>=10 and Cleanup._excess(p)>0:candidates.append([chain,p.size()])
	candidates.sort_custom(func(a,b):return a[1]>b[1])
	for item: Array in candidates:
		var chain: Dictionary=item[0]
		for id: String in [chain.nodes[0],chain.nodes[-1]]:
			if not result.rings.has(id) or tried.has(id):continue
			tried[id]=true
			var candidate:=relocate(result,chain,id)
			if not candidate.is_empty():result=candidate
	return result


static func relocate(s: Dictionary,main: Dictionary,id: String, accept: Callable = Callable(),road_accept: Callable = Callable()) -> Dictionary:
	var plan:=[main]
	for chain: Dictionary in Chains.chains(s):
		if chain!=main and chain.nodes.has(id):plan.append(chain)
	if plan.size()<3 or plan.size()>5:return {}
	var at:=Vector2(s.rings[id][0],s.rings[id][1]);var points:=[]
	for chain: Dictionary in plan:
		var flat:=Cleanup._chain_visible_path(s,chain)
		for k in range(2,flat.size()-2,2):
			var p:=Vector2(flat[k],flat[k+1])
			if p.distance_to(at)<=32 and p!=at and not points.has(p):points.append(p)
	for step in [8,16,24]:
		for delta: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:points.append(at+delta*step)
	var xs:={at.x:true};var ys:={at.y:true}
	for node: String in s["sites"].keys()+s["rings"].keys():
		if node==id:continue
		var box:=Chains.Repair._node_rect(s,node)
		if not box.grow(40).has_point(at):continue
		for axis in 2:
			var gap:=int(s.get("ring_city_gap",2) if s.sites.has(node) else s.get("ring_gap",0))
			for value in [box.position[axis]-Chains.Metrics.RADIUS-gap-1,box.end[axis]+Chains.Metrics.RADIUS+gap]:
				if absf(value-at[axis])>32:continue
				if axis==0:xs[value]=true
				else:ys[value]=true
	for x: float in xs:
		for y: float in ys:
			var point:=Vector2(x,y)
			if point!=at and not points.has(point):points.append(point)
	points.sort_custom(func(a,b):return a.distance_squared_to(at)<b.distance_squared_to(at))
	var before:=shape(s);var old_main:=Cleanup._chain_visible_path(s,main)
	var main_edge: int=(main.edges[0] if main.nodes[0]==id else main.edges[-1]) if main.nodes.has(id) else -1
	var old_side:=Chains.Quality.ring_exit_side(s,main_edge,id) if main_edge>=0 else -1
	for point: Vector2 in points:
		var moved:=s.duplicate(true);moved.rings[id]=[point.x,point.y];moved.slots[id].x=point.x;moved.slots[id].y=point.y
		for chain: Dictionary in plan:
			if not chain.nodes.has(id):continue
			var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
			var flat: Array=moved.traces[edge];var end:=0 if moved.trace_ends[edge][0]==id else flat.size()-2
			flat[end]=point.x;flat[end+1]=point.y
		var view:=moved.duplicate(true)
		for chain: Dictionary in plan:Chains._hide(view,chain)
		if not _junction_fits(view,id):continue
		if accept.is_valid():
			var reserved:=_reserve_plan(moved,main,plan,id,main_edge,old_side,accept,road_accept)
			if not reserved.is_empty():return reserved
		var complete:=true
		for chain: Dictionary in plan:
			Chains._restore(view,moved,chain)
			if chain!=main and Chains._valid(view) and (not road_accept.is_valid() or road_accept.call(view,chain)):continue
			var candidate:=Chains.straight(view,chain)
			var gate: Callable=Callable()
			if chain==main:
				gate=func(next):return (old_side<0 or Chains.Quality.ring_exit_side(next,main_edge,id)==old_side) and (not accept.is_valid() or accept.call(next))
				if not candidate.is_empty() and not gate.call(candidate):candidate={}
			elif road_accept.is_valid():
				gate=func(next):return road_accept.call(next,chain)
				if not candidate.is_empty() and not gate.call(candidate):candidate={}
			if candidate.is_empty():candidate=Chains.reroute(view,chain,{"left":0},true,gate,{id:old_side} if chain==main and old_side>=0 else {})
			if candidate.is_empty():complete=false;break
			view=candidate
			if chain==main:
				if accept.is_valid():
					if not accept.call(view):complete=false;break
					continue
				var next:=Cleanup._chain_visible_path(view,main)
				if next.size()>old_main.size() or (next.size()==old_main.size() and Chains._length(next)>=Chains._length(old_main)):complete=false;break
		if complete and Chains._valid(view):
			if accept.is_valid() and accept.call(view):return view
			var next:=shape(view)
			if next[0]<=before[0] and (next[1]<before[1] or (next[1]==before[1] and next[2]<before[2])):return view
	return {}


## Backtrack over the main route too: its existing topology with newly
## reserved corner circles can fit where the first shortest L lane traps
## the remaining roads. A foreign moved junction needn't lie on main.
static func _reserve_plan(s: Dictionary,main: Dictionary,plan: Array,id: String,main_edge: int,old_side: int,accept: Callable,road_accept: Callable) -> Dictionary:
	var path:=[]
	for k in main.edges.size():
		var part: Array=s.traces[main.edges[k]]
		if s.trace_ends[main.edges[k]][0]!=main.nodes[k]:
			var flipped:=[]
			for j in range(part.size()-2,-1,-2):flipped.append_array([part[j],part[j+1]])
			part=flipped
		path.append_array(part if path.is_empty() else part.slice(2))
	path=Chains.Repair._simplify_path(path)
	for k in range(0,path.size()-2,2):
		if path[k]!=path[k+2] and path[k+1]!=path[k+3]:return {}
	for reverse_order in [false,true]:
		var order: Array=plan.slice(1)
		if reverse_order:order.reverse()
		var view:=s.duplicate(true)
		for chain: Dictionary in plan:Chains._hide(view,chain)
		Chains._restore(view,s,main)
		var candidate:=Chains._place_path(view,main,path,true,{},false,true)
		if candidate.is_empty() or (old_side>=0 and Chains.Quality.ring_exit_side(candidate,main_edge,id)!=old_side) or not accept.call(candidate):continue
		var complete:=true
		for chain: Dictionary in order:
			Chains._restore(candidate,s,chain)
			if Chains._valid(candidate) and (not road_accept.is_valid() or road_accept.call(candidate,chain)):continue
			var gate: Callable=func(next):return not road_accept.is_valid() or road_accept.call(next,chain)
			var routed:=Chains.reroute(candidate,chain,{"left":0},true,gate)
			if routed.is_empty():complete=false;break
			candidate=routed
		if complete and Chains._valid(candidate) and accept.call(candidate):return candidate
	return {}


static func _junction_fits(s: Dictionary,id: String) -> bool:
	var box:=Chains.Repair._node_rect(s,id)
	var f: Array=s.get("frame_bounds",[0,0,s["size"][0],s["size"][1]])
	if not Rect2(f[0],f[1],f[2],f[3]).encloses(box):return false
	for other: String in s["sites"].keys()+s["rings"].keys():
		if other==id:continue
		if box.grow(float(s.get("ring_city_gap",2) if s["sites"].has(other) else s.get("ring_gap",0))).intersects(Chains.Repair._node_rect(s,other)):return false
	var margin:=box.grow(1);margin.position-=Vector2(0.5,0.5)
	for path: Array in s["traces"]:
		for k in range(0,path.size()-2,2):
			if margin.intersects(Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).expand(Vector2(path[k+2],path[k+3])).grow(0.01)):return false
	return true


## Hard acceptance: don't worsen occupied-turn placement or geometry, and
## strictly reduce total turns (then length), including neighbouring roads.
static func shape(s: Dictionary) -> Array:
	var missing:=0;var turns:=0;var length:=0.0
	for chain: Dictionary in Chains.chains(s):
		var path:=Cleanup._chain_visible_path(s,chain)
		var count:=maxi(0,path.size()/2-2);var rings:=0;var covered:=0
		for id: String in chain.nodes.slice(1,-1):
			if not s.rings.has(id):continue
			rings+=1
			for k in range(2,path.size()-2,2):
				if Vector2(s.rings[id][0],s.rings[id][1])==Vector2(path[k],path[k+1]):covered+=1
		missing+=mini(count,rings)-covered;turns+=count;length+=Chains._length(path)
	return [missing,turns,length]
