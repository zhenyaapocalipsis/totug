extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")
const Cleanup=preload("res://core/map/board_route_cleanup.gd")
const Boundary=preload("res://core/map/board_boundary_layout.gd")
const Junctions=preload("res://core/map/board_junction_layout.gd")
const MAX_SHIFT:=24
const PIN:=Chains.Metrics.CITY_PIN_INSET


## Propose city positions from face-interval boundaries and neighbouring
## city centres. Test the city and every displaced road/marker together.
## No seed, city name or manually supplied coordinate participates.
static func optimise(s: Dictionary,reference: Dictionary = {}) -> Dictionary:
	if reference.is_empty():
		reference={}
		for id: String in s.sites:reference[id]=s.sites[id].rect.slice(0,2)
	var result:=s
	while true:
		var candidate:=improve_once(result,reference)
		if candidate.is_empty():break
		result=candidate
	return result


static func improve_once(s: Dictionary,reference: Dictionary = {}) -> Dictionary:
	var proposals:=[];var seen:={}
	for main: Dictionary in Chains.chains(s):
		var path:=Cleanup._chain_visible_path(s,main)
		if path.size()<=4:continue
		var a: String=main.nodes[0];var b: String=main.nodes[-1]
		if not s.sites.has(a) and not s.sites.has(b):continue
		for city: String in [a,b]:
			if not s.sites.has(city):continue
			if s.get("fixed_sites",[]).has(city):continue
			var own:=Chains.Repair._node_rect(s,city)
			var other_id: String=b if city==a else a
			var other:=Chains.Repair._node_rect(s,other_id)
			var locked: Array=s.get("edge_sites",{}).get(city,[false,false])
			for axis in 2:
				if locked[axis]:continue
				var shifts:={}
				var values: Array=[other.position[axis]+(PIN*2+1)-own.end[axis],other.end[axis]-(PIN*2+1)-own.position[axis],other.get_center()[axis]-own.get_center()[axis],other.position[axis]-own.position[axis],other.end[axis]-own.end[axis]]
				if s.rings.has(other_id):
					var pin: float=s.rings[other_id][axis]
					values=[pin-(own.end[axis]-PIN-1),pin-(own.position[axis]+PIN),pin-own.get_center()[axis]]
				for value in values:
					var delta:=roundi(value)
					if delta!=0 and absi(delta)<=MAX_SHIFT:shifts[delta]=true
				for delta: int in shifts:
					var key: Array=[city,axis,delta,main.nodes[0],main.nodes[-1]]
					if seen.has(key):continue
					seen[key]=true;proposals.append([city,axis,delta,main,absi(delta),path.size()])
	# Exhaust the smallest adjustments first; prefer repairing more bends at
	# the same displacement. Strict global improvement makes restarts finite.
	proposals.sort_custom(func(a,b):return a[4]<b[4] if a[4]!=b[4] else a[5]>b[5])
	for item: Array in proposals:
		var shift:=Vector2.ZERO;shift[item[1]]=item[2]
		if reference.has(item[0]):
			var proposed: float=s.sites[item[0]].rect[item[1]]+item[2]
			var distance:=absf(proposed-float(reference[item[0]][item[1]]))
			if distance>MAX_SHIFT:continue
		var started:=Time.get_ticks_msec()
		var moved:=move(s,[item[0]],shift,item[3])
		if OS.get_environment("SYSTEM_DETAIL")=="1" and Time.get_ticks_msec()-started>100:print("CITY PROPOSAL ",item.slice(0,3)," ",item[3].nodes," ms=",Time.get_ticks_msec()-started," fit=",not moved.is_empty())
		if not moved.is_empty() and improves_layout(s,moved):return moved
	return {}


static func improves(next: Array,before: Array) -> bool:
	# Keep the board's placement stable. A city moves to legalise marker
	# turns or remove bends, never merely to save one pixel of wire length.
	return next[0]<before[0] or (next[0]==before[0] and next[1]<before[1])


static func improves_layout(before: Dictionary,next: Dictionary) -> bool:
	return improves(Junctions.shape(next),Junctions.shape(before))


## The main road is reserved first. Old markers in the destination frame
## are released with their full connections instead of rejecting the frame
## against coordinates which were supposed to move in this same proposal.
static func move(s: Dictionary,cities: Array,shift: Vector2,main: Dictionary,straight_main := true) -> Dictionary:
	var moved:=s.duplicate(true);var shifts:={};var targets:=[]
	for city: String in cities:
		for axis in 2:
			if shift[axis]!=0 and preload("res://core/map/board_city_spacing.gd")._locked(s,city,axis):return {}
		shifts[city]=shift
	Boundary._translate(moved,shifts)
	# A tentative city shift may require its column partner or an obstacle
	# to move too. Audit the complete solved placement, not this half-step.
	if not straight_main and (not Boundary.frames_fit(moved) or not Chains.Quality.layout_issues(moved).is_empty()):return {}
	if straight_main:
		var view:=moved.duplicate(true)
		for chain: Dictionary in Chains.chains(moved):
			if chain!=main:Chains._hide(view,chain)
		for id: String in view.sites.keys():
			if not main.nodes.has(id):view.sites.erase(id)
		for key: String in ["column_axes","column_by_hex","column_anchors","edge_sites","boundary_rows","fixed_sites","tile_zones","tile_cells","zone_grid","row_by_hex"]:view.erase(key)
		view["grid"]=false
		var placed:=Chains.straight(view,main)
		if not placed.is_empty():
			var reserved:=moved.duplicate(true);var forced:={}
			for id: String in main.nodes:
				if reserved.rings.has(id):reserved.rings[id]=placed.rings[id];reserved.slots[id]=placed.slots[id]
			for edge: int in main.edges:reserved.traces[edge]=placed.traces[edge]
			for city: String in cities:forced[city]=Chains.Repair._node_rect(moved,city).position
			var compact:=preload("res://core/map/board_city_spacing.gd").try_joint(reserved,forced,2)
			if not compact.is_empty() and improves_layout(s,compact):return compact
		# Optional face alignment uses the global lane model. Retain local
		# fan reconstruction below for required blocked-turn moves only.
		return {}
	for city: String in cities:targets.append(Chains.Repair._node_rect(moved,city).grow(2))
	var plan:=[main]
	for chain: Dictionary in Chains.chains(s):
		if chain==main:continue
		var affected:=false
		for city: String in cities:
			if chain.nodes.has(city):affected=true
		for target: Rect2 in targets:
			for id: String in chain.nodes:
				if moved.rings.has(id) and target.intersects(Chains.Repair._node_rect(moved,id)):affected=true
			for edge: int in chain.edges:
				var flat: Array=moved.traces[edge]
				for k in range(0,flat.size()-2,2):
					if target.intersects(Rect2(Vector2(flat[k],flat[k+1]),Vector2.ZERO).expand(Vector2(flat[k+2],flat[k+3])).grow(0.01)):affected=true
		if affected:plan.append(chain)
	if plan.size()>10:return {}
	var shape:=Junctions.shape(s);var turn_budget:=-1
	if shape[0]==0:
		turn_budget=-1
		for chain: Dictionary in plan:turn_budget+=maxi(0,Cleanup._chain_visible_path(s,chain).size()/2-2)
	for reverse_order in [false,true]:
		var remaining:=turn_budget
		var order: Array=plan.slice(1)
		if reverse_order:order.reverse()
		order.push_front(main)
		var view:=moved.duplicate(true)
		for chain: Dictionary in plan:Chains._hide(view,chain)
		var complete:=true
		for chain: Dictionary in order:
			var chain_started:=Time.get_ticks_msec()
			Chains._restore(view,moved,chain)
			var candidate:=Chains.straight(view,chain)
			# Face alignment is an exact zero-turn proposal. Don't spend time
			# rerouting a city move which cannot realise its proposed corridor.
			if candidate.is_empty() and chain==main:
				if straight_main:complete=false;break
				candidate=Chains._place_path(view,chain,Cleanup._chain_visible_path(moved,chain),true,{},false,true)
				if candidate.is_empty():candidate=Chains.reroute(view,chain,{"left":0},true)
			if candidate.is_empty() and Chains._valid(view):candidate=view
			if candidate.is_empty():
				var a:=Chains.Repair._node_rect(view,chain.nodes[0]);var b:=Chains.Repair._node_rect(view,chain.nodes[-1])
				var rank: Callable=func(path):return Chains.visible_shape(path,a,b,view.sites.has(chain.nodes[0]),view.sites.has(chain.nodes[-1]))
				candidate=Chains.reroute(view,chain,{"left":0},true,Callable(),{},func(path):return remaining<0 or rank.call(path)[1]<=remaining,1 if turn_budget>=0 and remaining<=1 else -1,false,rank)
			if OS.get_environment("SYSTEM_DETAIL")=="1" and Time.get_ticks_msec()-chain_started>100:print("CITY FAN ",chain.nodes," ms=",Time.get_ticks_msec()-chain_started," fit=",not candidate.is_empty())
			if candidate.is_empty():complete=false;break
			if turn_budget>=0:
				remaining-=maxi(0,Cleanup._chain_visible_path(candidate,chain).size()/2-2)
				if remaining<0:complete=false;break
			view=candidate
		if complete and Chains._valid(view):return view
	return {}
