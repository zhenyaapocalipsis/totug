extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")


## Tile assembly can leave several mutually blocking connections. Release
## that complete set before routing, rather than searching pixel detours
## against the old positions of the same roads that need to move together.
## The existing fallback remains available if none of the orders fits.
static func repair(s: Dictionary,limits: Dictionary = {}) -> Dictionary:
	var options:=limits.duplicate();var released: Array=options.get("release_edges",[]).duplicate()
	for expansion in 6:
		if options.get("deadline",0)>0 and Time.get_ticks_msec()>=options.deadline:return {}
		var report:={"blockers":[]};options["report"]=report;options["release_edges"]=released
		var result:=_wire(s,options)
		if not result.is_empty():return result
		var added:=false
		for edge: int in report.blockers:
			if not released.has(edge):released.append(edge);added=true
		if not added:return {}
	return {}


static func _wire(s: Dictionary,limits: Dictionary) -> Dictionary:
	# Internal markers/joins are variables of their complete connections.
	# Moving them individually before releasing those connections can choose
	# the wrong side of a city and destroy an otherwise feasible embedding.
	var source:=s.duplicate(true)
	var quality:=Chains.Quality.inspect(source);var plan:=[]
	for chain: Dictionary in Chains.chains(source):
		var broken:=false
		for edge: int in chain.edges:
			if quality.bad_traces.has(edge):broken=true
		for pair: Array in quality.overlap_nodes+quality.close_nodes:
			for id: String in chain.nodes.slice(1,-1):
				if pair.has(id):broken=true
		if broken:plan.append(chain)
	for chain: Dictionary in Chains.chains(source):
		if plan.has(chain):continue
		for edge: int in chain.edges:
			if limits.get("release_edges",[]).has(edge):plan.append(chain);break
	if limits.get("rebuild_all",false):plan=Chains.chains(source)
	if plan.is_empty():return source if Chains._valid(source) else {}
	# A changed entry at a branching circle may require rotating its other
	# roads onto different free faces. Release the whole incident fan; keeping
	# those valid old roads fixed would reject the new entry before routing.
	var terminals:={}
	for chain: Dictionary in plan:
		for id: String in [chain.nodes[0],chain.nodes[-1]]:
			if source.rings.has(id) or limits.get("expand_cities",false):terminals[id]=true
	if limits.get("expand_cities",false):
		for id: String in source.get("city_spacing",{}).get("moved_ids",[]):terminals[id]=true
	for chain: Dictionary in Chains.chains(source):
		if not plan.has(chain) and (terminals.has(chain.nodes[0]) or terminals.has(chain.nodes[-1])):plan.append(chain)
	var length_order:=plan.duplicate()
	length_order.sort_custom(func(a,b):return _length(source,a)>_length(source,b))
	var reversed:=length_order.duplicate();reversed.reverse()
	# Fail on the tightest complete connection first, rather than routing
	# many easy roads before discovering that one terminal fan is trapped.
	var skeleton:=source.duplicate(true)
	for chain: Dictionary in plan:Chains._hide(skeleton,chain)
	var ranked:=[]
	for chain: Dictionary in plan:
		var view:=skeleton.duplicate(true);Chains._restore(view,source,chain)
		var options:=0
		if Chains._valid(view):options+=1
		if not Chains.straight(view,chain).is_empty():options+=1
		var freedom:=0
		for id: String in [chain.nodes[0],chain.nodes[-1]]:
			if not source.rings.has(id):freedom+=4;continue
			var degree:=0
			for ends: Array in source.trace_ends:
				if ends.has(id):degree+=1
			freedom+=5-degree
		ranked.append([chain,options,freedom,_length(source,chain),ranked.size()])
	ranked.sort_custom(func(a,b):
		if a[1]!=b[1]:return a[1]<b[1]
		if a[2]!=b[2]:return a[2]<b[2]
		return a[3]>b[3] if a[3]!=b[3] else a[4]<b[4])
	var constrained:=[]
	for item: Array in ranked:constrained.append(item[0])
	var work:={"left":int(limits.get("pixel_work",50000))}
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("INITIAL PLAN ",plan.size())
	for order: Array in [constrained,length_order,reversed]:
		var search:={"left":int(limits.get("states",plan.size()*4+16)),"deadline":int(limits.get("deadline",0))}
		search["blockers"]=[];search["frozen"]=[]
		if limits.get("expand_frozen",s.has("tile_zones")):
			for chain: Dictionary in Chains.chains(source):
				if not plan.has(chain):search.frozen.append(chain)
		if _expired(search):return {}
		var view:=source.duplicate(true)
		for chain: Dictionary in order:Chains._hide(view,chain)
		if not Chains._valid(view):
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("INITIAL SKELETON ",Chains.Quality.inspect(view))
			continue
		var found:=_search(view,source,order,0,work,search)
		if not found.is_empty():return found
		if not search.blockers.is_empty():
			limits.report.blockers=search.blockers
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("INITIAL RELEASE BLOCKERS ",search.blockers)
			return {}
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("INITIAL NO FIT")
	return {}


## Backtrack a previous complete connection when a later road is trapped.
## The budget counts joint candidates as well as pixel-router expansions.
static func _search(s: Dictionary,source: Dictionary,order: Array,at: int,work: Dictionary,search: Dictionary) -> Dictionary:
	search.left-=1
	if _expired(search):return {}
	if at==order.size():return s
	var chain: Dictionary=order[at];var restored:=s.duplicate(true)
	Chains._restore(restored,source,chain)
	var seen:={}
	if Chains._valid(restored):
		seen[_signature(restored,chain)]=true
		var found:=_search(restored,source,order,at+1,work,search)
		if not found.is_empty():return found
	var old_path:=_joined(source,chain)
	var paths:=[old_path]
	var frame: Array=source.get("frame_bounds",[])
	if frame.size()==4:
		var clipped:=old_path.duplicate()
		for k in range(0,clipped.size(),2):
			clipped[k]=clampf(clipped[k],frame[0],frame[0]+frame[2]-1)
			clipped[k+1]=clampf(clipped[k+1],frame[1],frame[1]+frame[3]-1)
		clipped=Chains.Repair._simplify_path(clipped)
		if clipped!=old_path:paths.append(clipped)
	for path: Array in paths:
		var original:=Chains._place_path(restored,chain,path,false,{},false,true)
		if original.is_empty() or seen.has(_signature(original,chain)):continue
		seen[_signature(original,chain)]=true
		var found:=_search(original,source,order,at+1,work,search)
		if not found.is_empty():return found
	var straight:=Chains.straight(restored,chain)
	if not straight.is_empty() and not seen.has(_signature(straight,chain)):
		seen[_signature(straight,chain)]=true
		var found:=_search(straight,source,order,at+1,work,search)
		if not found.is_empty():return found
	if _expired(search):return {}
	var answer: Array=[{}]
	var occupied:={}
	for id: String in [chain.nodes[0],chain.nodes[-1]]:
		if not restored.rings.has(id):continue
		var mask:=0
		for edge in restored.trace_ends.size():
			if chain.edges.has(edge) or not restored.trace_ends[edge].has(id):continue
			var face:=Chains.Quality.ring_exit_side(restored,edge,id)
			if face>=0:mask|=1<<face
		occupied[id]=mask
	for wide in [false,true]:
		preload("res://core/map/board_visibility_routes.gd").route(restored,chain,{},occupied,func(path):
			var candidate:=Chains._place_path(restored,chain,path,true,{},true,true)
			if candidate.is_empty():return false
			var signature:=_signature(candidate,chain)
			if seen.has(signature):return false
			seen[signature]=true
			var found:=_search(candidate,source,order,at+1,work,search)
			if found.is_empty():return false
			answer[0]=found;return true,func():return _expired(search),wide)
		if not answer[0].is_empty():return answer[0]
		if _expired(search):return {}
	if not search.get("frozen",[]).is_empty():
		var blockers:=_blocking_plan(restored,source,chain,search)
		if not blockers.is_empty():search.blockers=blockers;return {}
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("INITIAL ROUTE depth=",at," left=",search.left," ",chain.nodes)
	Chains.reroute(restored,chain,work,false,func(candidate):
		if _expired(search):return false
		var signature:=_signature(candidate,chain)
		if seen.has(signature):return false
		seen[signature]=true
		var found:=_search(candidate,source,order,at+1,work,search)
		if found.is_empty():return false
		answer[0]=found
		return true,{},Callable(),-1,false,Callable(),func():return _expired(search))
	return answer[0]


static func _expired(search: Dictionary) -> bool:
	return search.left<0 or not search.get("blockers",[]).is_empty() or (search.get("deadline",0)>0 and Time.get_ticks_msec()>=search.deadline)


## Identify actual fixed connections blocking a legal replacement, rather
## than freeing every road of every moved city. Keep already chosen search
## roads in place: those can be backtracked normally inside this plan.
static func _blocking_plan(s: Dictionary,source: Dictionary,chain: Dictionary,search: Dictionary) -> Array:
	var view:=s.duplicate(true)
	for fixed: Dictionary in search.frozen:Chains._hide(view,fixed)
	var answer: Array=[{}]
	var accept: Callable=func(path):
		var placed:=Chains._place_path(view,chain,path,true,{},true,true)
		if placed.is_empty():return false
		answer[0]=placed;return true
	var straight:=Chains.straight(view,chain)
	if not straight.is_empty():answer[0]=straight
	else:
		var occupied:={}
		for id: String in [chain.nodes[0],chain.nodes[-1]]:
			if not view.rings.has(id):continue
			var mask:=0
			for edge in view.trace_ends.size():
				if chain.edges.has(edge) or not view.trace_ends[edge].has(id):continue
				var face:=Chains.Quality.ring_exit_side(view,edge,id)
				if face>=0:mask|=1<<face
			occupied[id]=mask
		for wide in [false,true]:
			preload("res://core/map/board_visibility_routes.gd").route(view,chain,{},occupied,accept,func():return _expired(search),wide)
			if not answer[0].is_empty():break
	if answer[0].is_empty():return []
	var result:=[]
	for fixed: Dictionary in search.frozen:
		var restored: Dictionary=answer[0].duplicate(true);Chains._restore(restored,source,fixed)
		if not Chains._valid(restored):result.append_array(fixed.edges)
	return result


static func _signature(s: Dictionary,chain: Dictionary) -> String:
	var geometry:=[]
	for edge: int in chain.edges:geometry.append(s.traces[edge])
	return JSON.stringify(geometry)


static func _joined(s: Dictionary,chain: Dictionary) -> Array:
	var path:=[]
	for k in chain.edges.size():
		var edge: int=chain.edges[k];var part: Array=s.traces[edge]
		if s.trace_ends[edge][0]!=chain.nodes[k]:
			var reverse:=[]
			for j in range(part.size()-2,-1,-2):reverse.append_array([part[j],part[j+1]])
			part=reverse
		path.append_array(part if path.is_empty() else part.slice(2))
	return Chains.Repair._simplify_path(path)


static func _length(s: Dictionary,chain: Dictionary) -> float:
	var length:=0.0
	for edge: int in chain.edges:length+=Chains._length(s.traces[edge])
	return length
