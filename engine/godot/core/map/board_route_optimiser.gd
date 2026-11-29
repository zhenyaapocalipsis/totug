extends RefCounted

## Experimental: deliberately not called by BoardSchematic.build yet.
## Several regression layouts still violate marker-on-turn placement, and
## the current joint search exceeds the existing startup time contract.

const Chains=preload("res://core/map/board_chain_layout.gd")
const Cleanup=preload("res://core/map/board_route_cleanup.gd")
const Boundary=preload("res://core/map/board_boundary_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")


## Optimise complete connections, including their ordered troop spaces.
## A route is ranked by unoccupied available turns, then actual turns, then
## length. Marker movement is the final tie-break inside the placement DP.
static func optimise(s: Dictionary) -> Dictionary:
	var started:=Time.get_ticks_msec()
	var result:=s.duplicate(true);result["normal_city_entries"]=true
	result=normalise_entries(result)
	var before:=inspect(result);var changes:=0
	for iteration in 2:
		var changed:=false
		for chain: Dictionary in Chains.chains(result):
			var old:=shape(result,chain)
			if old[0]==0:continue
			var candidate:=Chains.straight(result,chain)
			if candidate.is_empty() and old[0]>1 and old[1]==0:candidate=Chains.reroute(result,chain,{"left":0})
			var placed:=Chains._place_path(result,chain,path(result,chain),true)
			var strict:={}
			if old[1]>0 and (placed.is_empty() or shape(placed,chain)[1]>0):strict=Chains.reroute(result,chain,{"left":0},true)
			for option: Dictionary in [candidate,placed,strict]:
				if option.is_empty():continue
				if better(shape(option,chain),shape(result,chain)):
					result=option;changes+=1;changed=true
		if not changed:break
	var lanes_done:=Time.get_ticks_msec()
	for chain: Dictionary in Chains.chains(result):
		if shape(result,chain)[1]==0:continue
		var candidate:=strict_fan(result,chain)
		if candidate.is_empty():candidate=move_junction(result,chain)
		if not candidate.is_empty():result=candidate;changes+=1
	var fans_done:=Time.get_ticks_msec()
	result=align_cities(result)
	if OS.get_environment("CLEANUP_TIMING")=="1":print("OPT PHASE lanes=",lanes_done-started," fans=",fans_done-lanes_done," cities=",Time.get_ticks_msec()-fans_done)
	result["route_optimisation"]={"before":before,"after":inspect(result),"changes":changes}
	return result


static func normalise_entries(s: Dictionary) -> Dictionary:
	var issues: Array=Quality.inspect(s).city_entries
	if issues.is_empty():return s
	var plan:=[]
	for chain: Dictionary in Chains.chains(s):
		for issue: Array in issues:
			if chain.edges.has(issue[1]) and not plan.has(chain):plan.append(chain)
	var view:=s.duplicate(true)
	for chain: Dictionary in plan:Chains._hide(view,chain)
	for chain: Dictionary in plan:
		Chains._restore(view,s,chain)
		var candidate:=Chains.straight(view,chain)
		if candidate.is_empty():candidate=Chains.reroute(view,chain,{"left":0})
		if candidate.is_empty():return Chains.Repair.repair(s,true,false,{"left":40000},true)
		view=candidate
	return view


static func strict_fan(s: Dictionary,main: Dictionary) -> Dictionary:
	var all:=Chains.chains(s)
	for anchor: String in [main.nodes[0],main.nodes[-1]]:
		var neighbours:=[]
		for chain: Dictionary in all:
			if chain!=main and chain.nodes.has(anchor):neighbours.append(chain)
		if neighbours.is_empty() or neighbours.size()>4:continue
		for chain: Dictionary in all:
			if chain!=main and not neighbours.has(chain) and (chain.nodes.has(main.nodes[0]) or chain.nodes.has(main.nodes[-1])):neighbours.append(chain)
		for reversed in [false,true]:
			var order:=neighbours.duplicate()
			if reversed:order.reverse()
			order.push_front(main)
			var view:=s.duplicate(true)
			for chain: Dictionary in order:Chains._hide(view,chain)
			var complete:=true
			for chain: Dictionary in order:
				Chains._restore(view,s,chain)
				if chain!=main and Chains._valid(view):continue
				var routed:=Chains.straight(view,chain)
				if routed.is_empty():routed=Chains.reroute(view,chain,{"left":0},chain==main)
				if routed.is_empty():complete=false;break
				view=routed
			if complete and Chains._valid(view):
				var old:=inspect(s);var next:=inspect(view)
				if better([next.turns,next.unoccupied_turns,next.length],[old.turns,old.unoccupied_turns,old.length]):return view
	return {}


static func move_junction(s: Dictionary,main: Dictionary) -> Dictionary:
	for id: String in [main.nodes[0],main.nodes[-1]]:
		if not s.rings.has(id):continue
		var plan:=[]
		for chain: Dictionary in Chains.chains(s):
			if chain.nodes.has(id):plan.append(chain)
		if plan.size()<3 or plan.size()>4:continue
		var at:=Vector2(s.rings[id][0],s.rings[id][1]);var points:=[]
		for chain: Dictionary in plan:
			var flat:=Cleanup._chain_visible_path(s,chain)
			for k in range(2,flat.size()-2,2):
				var p:=Vector2(flat[k],flat[k+1])
				if p.distance_to(at)<=32 and p!=at and not points.has(p):points.append(p)
		for step in [8,16,24]:
			for delta: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:points.append(at+delta*step)
		for point: Vector2 in points:
			var moved:=s.duplicate(true);moved.rings[id]=[point.x,point.y];moved.slots[id].x=point.x;moved.slots[id].y=point.y
			for chain: Dictionary in plan:
				var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
				var flat: Array=moved.traces[edge];var end:=0 if moved.trace_ends[edge][0]==id else flat.size()-2
				flat[end]=point.x;flat[end+1]=point.y
			var view:=moved.duplicate(true)
			for chain: Dictionary in plan:Chains._hide(view,chain)
			if Quality.inspect(view).overlaps>0:continue
			var complete:=true
			for chain: Dictionary in plan:
				Chains._restore(view,moved,chain)
				var candidate:=Chains.straight(view,chain)
				if candidate.is_empty():candidate=Chains.reroute(view,chain,{"left":0},true)
				if candidate.is_empty():complete=false;break
				view=candidate
			if complete and Chains._valid(view):
				var old:=inspect(s);var next:=inspect(view)
				if better([next.turns,next.unoccupied_turns,next.length],[old.turns,old.unoccupied_turns,old.length]):return view
	return {}


static func path(s: Dictionary,chain: Dictionary) -> Array:
	var flat:=[]
	for k in chain.edges.size():
		var part: Array=s.traces[chain.edges[k]]
		if s.trace_ends[chain.edges[k]][0]!=chain.nodes[k]:part=Cleanup._reverse(part)
		flat.append_array(part if flat.is_empty() else part.slice(2))
	return Chains.Repair._simplify_path(flat)


static func shape(s: Dictionary,chain: Dictionary) -> Array:
	var visible:=Cleanup._chain_visible_path(s,chain)
	var turns:=maxi(0,visible.size()/2-2);var rings:=0;var covered:=0
	for id: String in chain.nodes.slice(1,-1):
		if not s.rings.has(id):continue
		rings+=1
		for k in range(2,visible.size()-2,2):
			if Vector2(s.rings[id][0],s.rings[id][1])==Vector2(visible[k],visible[k+1]):covered+=1
	return [turns,mini(turns,rings)-covered,Chains._length(visible)]


static func better(a: Array,b: Array) -> bool:
	for k in [1,0,2]:
		if a[k]!=b[k]:return a[k]<b[k]
	return false


static func inspect(s: Dictionary) -> Dictionary:
	var turns:=0;var uncovered:=0;var length:=0.0;var failures:=[]
	for chain: Dictionary in Chains.chains(s):
		var cost:=shape(s,chain);turns+=int(cost[0]);uncovered+=int(cost[1]);length+=cost[2]
		if cost[1]>0:failures.append([chain.nodes[0],chain.nodes[-1],cost[1]])
	return {"turns":turns,"unoccupied_turns":uncovered,"length":length,"marker_turn_issues":failures}


## Small vertical moves are proposed from neighbouring face intervals,
## not from city names or seeds. Keep every fixed/pinned axis and column.
static func align_cities(s: Dictionary) -> Dictionary:
	var result:=s
	for iteration in 2:
		var changed:=false
		for main: Dictionary in Chains.chains(result):
			if shape(result,main)[0]<1:continue
			var a: String=main.nodes[0];var b: String=main.nodes[-1]
			if not result.sites.has(a) or not result.sites.has(b):continue
			for city: String in [a,b]:
				if result.get("fixed_sites",[]).has(city) or result.get("edge_sites",{}).get(city,[false,false])[1]:continue
				var own:=Chains.Repair._node_rect(result,city)
				var other:=Chains.Repair._node_rect(result,b if city==a else a)
				if minf(own.end.y,other.end.y)-maxf(own.position.y,other.position.y)>=8:continue
				var shifts:={}
				for delta in [other.position.y+4-(own.end.y-4),other.end.y-4-(own.position.y+4),other.get_center().y-own.get_center().y]:
					var step:=roundi(delta)
					if step!=0 and absi(step)<=24:shifts[step]=true
				for delta: int in shifts:
					var moved:=move_city(result,city,Vector2(0,delta),main)
					if moved.is_empty():continue
					var old:=inspect(result);var next:=inspect(moved)
					if better([next.turns,next.unoccupied_turns,next.length],[old.turns,old.unoccupied_turns,old.length]):
						result=moved;changed=true;break
		if not changed:break
	return result


## Move a frame and reroute all roads incident to it or occupying its new
## footprint together. An old marker is movable, not a placement obstacle.
static func move_city(s: Dictionary,city: String,shift: Vector2,main: Dictionary) -> Dictionary:
	var moved:=s.duplicate(true);Boundary._translate(moved,{city:shift})
	if not Boundary.frames_fit(moved) or not Quality.layout_issues(moved).is_empty():return {}
	var target:=Chains.Repair._node_rect(moved,city).grow(2);var plan:=[main]
	for chain: Dictionary in Chains.chains(s):
		if chain==main:continue
		var affected: bool=chain.nodes.has(city)
		for id: String in chain.nodes:
			if moved.rings.has(id) and target.intersects(Chains.Repair._node_rect(moved,id)):affected=true
		for edge: int in chain.edges:
			var flat: Array=moved.traces[edge]
			for k in range(0,flat.size()-2,2):
				if target.intersects(Rect2(Vector2(flat[k],flat[k+1]),Vector2.ZERO).expand(Vector2(flat[k+2],flat[k+3])).grow(0.01)):affected=true
		if affected:plan.append(chain)
	if plan.size()>8:return {}
	for reversed in [false,true]:
		var order: Array=plan.slice(1)
		if reversed:order.reverse()
		order.push_front(main)
		var view:=moved.duplicate(true)
		for chain: Dictionary in plan:Chains._hide(view,chain)
		var complete:=true
		for chain: Dictionary in order:
			Chains._restore(view,moved,chain)
			var routed:=Chains.straight(view,chain)
			if routed.is_empty() and chain==main:complete=false;break
			if routed.is_empty():routed=Chains.reroute(view,chain,{"left":0},true)
			if routed.is_empty():complete=false;break
			view=routed
		if complete and Chains._valid(view):return view
	return {}
