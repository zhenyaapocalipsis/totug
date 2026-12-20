extends RefCounted
const Assembly=preload("res://core/map/constructor/compact_assembly.gd")
const Interfaces=preload("res://core/map/constructor/interfaces.gd")
const Connectivity=preload("res://core/map/constructor/corridor_connectivity.gd")
const Parameters=preload("res://core/map/constructor/port_parameters.gd")
const RotationWindows=preload("res://core/map/constructor/rotation_windows.gd")
const Doglegs=preload("res://core/map/constructor/dogleg_routes.gd")
const Finish=preload("res://core/map/constructor/boundary_finish.gd")
const CompleteVisibility=preload("res://core/map/constructor/visibility_complete.gd")
const Router=Assembly.Router
var assembler:=Assembly.new()
var deadline:int=0
var chains:Array=[]
var original_ends:Array=[]
var expansions:int=0
var route_calls:int=0
var checks:int=0
var best_count:int=0
var best_partial:Dictionary={}
var failures:Dictionary={}
var priority:Dictionary={}
var attempt_deadline:int=0
var option_limit:int=1
var last_failed:int=-1
var pruning_failures:Dictionary={}
var visibility_searches:Dictionary={}
var finish_attempts:Array=[]
var proposal_profiles:Array=[]
var unlimited_time:bool=false
## Printed rotation is a search hint, not an additional game rule. The
## explicit graph, physical noncrossing embedding, city cell/orientation
## rules and raster clearances are the authoritative correctness checks.
var preserve_printed_rotation:bool=false
const NO_DEADLINE:int=9223372036854775807

func _until(ordinary:int)->int:
	return NO_DEADLINE if unlimited_time else ordinary

## Cities, closed tile connections and genuine branching markers form the
## compiled core. An OPEN whole connection owns its ordered degree-two
## markers, including its original per-tile end spokes. Those markers and
## all original chain edges are placed jointly; city cell rules stay fixed.
func build(state:GameState,budget_ms:int=0)->Dictionary:
	unlimited_time=budget_ms<=0
	var began:int=Time.get_ticks_msec();deadline=NO_DEADLINE if unlimited_time else began+budget_ms;expansions=0;route_calls=0;checks=0;best_count=0;best_partial={};failures={};priority={};pruning_failures={};visibility_searches={};finish_attempts=[];proposal_profiles=[]
	var prepared:Dictionary=assembler.prepare(state,_until(mini(deadline-100,began+1700)),true)
	if not prepared.complete:return {"complete":false,"reason":prepared.reason,"detail":prepared,"ms":Time.get_ticks_msec()-began}
	var assignments:Array=assembler.assignments(1)
	if assignments.is_empty():
		prepared=assembler.prepare(state,deadline,true,true)
		if not prepared.complete:return {"complete":false,"reason":prepared.reason,"detail":prepared}
		assignments=assembler.assignments(1)
	if assignments.is_empty():return {"complete":false,"reason":"incompatible_cores","unsupported":assembler.unsupported_pairs(),"ms":Time.get_ticks_msec()-began}
	chains=assembler.boundary_chains;original_ends=assembler.original_ends;var tried:=0;var seen_assignments:Dictionary={};var cursor:=0;assembler.deadline=deadline-100
	while cursor<assignments.size():
		var assignment:Dictionary=assignments[cursor];cursor+=1;var assignment_key:String=_assignment_key(assignment)
		if seen_assignments.has(assignment_key):continue
		seen_assignments[assignment_key]=true
		if Time.get_ticks_msec()>=deadline-100:break
		tried+=1;var core:Dictionary=assembler.drawing_for(assignment);core.normal_city_entries=true;var result:Dictionary={}
		if not preserve_printed_rotation:core.node_rotation={}
		# A failed complete connection is a conflict witness. Rebuild the
		# prefix with that connection first instead of exhausting tiny pin
		# variations of unrelated early roads. No board/seed-specific order.
		for round:int in 6:
			if Time.get_ticks_msec()>=deadline-150:break
			if round>0 and preserve_printed_rotation:core.node_rotation=assembler.source.board_node_rotation.duplicate(true)
			last_failed=-1;option_limit=1;attempt_deadline=_until(deadline-2000)
			result=_search(core,range(chains.size()),0)
			if not result.is_empty():break
			if not best_partial.is_empty() and best_partial.module_choices==core.module_choices:
				if best_count>=chains.size()-4:
					var diagnostics:Dictionary={};result=Finish.run(self,best_partial,_until(mini(deadline-100,Time.get_ticks_msec()+1800)),diagnostics)
					finish_attempts.append(diagnostics.duplicate(true))
					if not result.is_empty():result.boundary_finish=diagnostics;break
				elif Time.get_ticks_msec()>=attempt_deadline:
					var remaining:Array=[]
					for index:int in chains.size():
						if best_partial.trace_ends[chains[index].edges[0]].size()!=2:remaining.append(index)
					attempt_deadline=deadline-100;result=_search(best_partial,remaining,best_count)
					if not result.is_empty():break
			if last_failed>=0:priority[last_failed]=int(priority.get(last_failed,0))+1000
		if result.is_empty():
			if last_failed>=0:_alternative_modules(assignment,last_failed,assignments,seen_assignments)
			continue
		result.node_rotation=assembler.source.board_node_rotation.duplicate(true) if preserve_printed_rotation else {}
		result.printed_rotation_required=preserve_printed_rotation
		var score:Array=Router.System.score(result);var topology:Array=Router.Quality.topology_issues(result,state.graph)
		var immutable:bool=result.sites==core.sites
		for id:String in core.rings:
			if result.rings[id]!=core.rings[id]:immutable=false
		for edge:int in original_ends.size():
			if not assembler.boundary_edges.has(edge) and result.traces[edge]!=core.traces[edge]:immutable=false
		var rotation_ok:bool=result.get("node_rotation",{}).keys().all(func(id):return RotationWindows.node_ok(result,id))
		var valid:bool=immutable and rotation_ok and Time.get_ticks_msec()<deadline and result.trace_ends==original_ends and topology.is_empty() and Router.new()._valid(result) and Router.Quality.rendered_entry_issues(result,false).is_empty() and score.slice(0,3)==[0,0,0]
		if not valid:continue
		result.grid_routed=true;result.frame_seed_only=false;result.system_routing={"complete":true,"after":score};result.constructor_boundary={"complete":true,"fixed_core_preserved":true,"whole_connections":chains.size(),"ms":Time.get_ticks_msec()-began}
		return {"complete":true,"drawing":result,"ms":Time.get_ticks_msec()-began,"assignments":tried,"expansions":expansions,"route_calls":route_calls,"checks":checks,"score":score,"finish":result.get("boundary_finish",{}),"scope":"complete audited boundary-chain prototype, not connected to gameplay"}
	return {"complete":false,"reason":"deadline" if Time.get_ticks_msec()>=deadline-100 else "candidate_frontier","ms":Time.get_ticks_msec()-began,"assignments":tried,"expansions":expansions,"route_calls":route_calls,"checks":checks,"best_connections":best_count,"total_connections":chains.size(),"failures":failures,"pruning_failures":pruning_failures,"finish_attempts":finish_attempts,"proposal_profiles":proposal_profiles}

func _assignment_key(assignment:Dictionary)->String:
	var names:Array=assignment.keys();names.sort();var values:Array=[]
	for hex:String in names:values.append([hex,int(assignment[hex])])
	return JSON.stringify(values)

func _alternative_modules(current:Dictionary,index:int,queue:Array,seen:Dictionary)->void:
	var endpoints:Array=[chains[index].nodes[0],chains[index].nodes[-1]]
	# A fixed junction with a blocked outer wedge is a template conflict,
	# not a reason to vary unrelated tiles at the end of a Cartesian list.
	endpoints.sort_custom(func(a,b):return best_partial.get("rings",{}).has(a) and not best_partial.get("rings",{}).has(b))
	for id:String in endpoints:
		var hex:String=id.get_slice(":",0)
		for option:int in assembler.domains[hex].size():
			if Time.get_ticks_msec()>=deadline-100:return
			if option==int(current[hex]):continue
			var next:Dictionary=current.duplicate();next[hex]=option
			if seen.has(_assignment_key(next)):continue
			var compatible:=true
			for other:String in next:
				if other!=hex and not assembler.compatible(hex,option,other,int(next[other])):compatible=false;break
			if compatible:queue.append(next)

func _restore(s:Dictionary,chain:Dictionary)->Dictionary:
	var view:Dictionary=s.duplicate(true)
	# Face windows belong to ONE search attempt, never to the city itself.
	# Retaining a previous road's window forced subsequent roads at that
	# city to reuse the same pin band and rejected legal normal exits.
	view.erase("terminal_windows");view.erase("terminal_pins")
	for id:String in chain.nodes.slice(1,-1):
		view.rings[id]=s.marker_seeds[id].duplicate();view.slots[id].x=view.rings[id][0];view.slots[id].y=view.rings[id][1]
	for edge:int in chain.edges:
		view.trace_ends[edge]=original_ends[edge].duplicate();var a:Vector2=Router.Chains.Repair._node_rect(view,original_ends[edge][0]).get_center().floor();var b:Vector2=Router.Chains.Repair._node_rect(view,original_ends[edge][1]).get_center().floor();view.traces[edge]=[a.x,a.y,b.x,b.y]
	return view

func _search(s:Dictionary,remaining:Array,depth:int)->Dictionary:
	if Time.get_ticks_msec()>=mini(deadline-100,attempt_deadline) or (not unlimited_time and expansions>=400):return {}
	if remaining.is_empty():return s
	expansions+=1
	if best_partial.is_empty() or depth>best_count:
		best_count=depth;best_partial=s.duplicate(true)
		if unlimited_time:print("UNLIMITED PROGRESS ",depth,"/",chains.size()," expansions=",expansions)
	var order:Array=remaining.duplicate();order.sort_custom(func(a,b):
		var ca:int=int(priority.get(a,0))+_difficulty(s,chains[a]);var cb:int=int(priority.get(b,0))+_difficulty(s,chains[b])
		return ca>cb if ca!=cb else a<b)
	var index:int=order[0];var next:Array=remaining.duplicate();next.erase(index);pruning_failures.erase(index);var options:Array=_proposals(s,index,next,_until(mini(attempt_deadline,Time.get_ticks_msec()+900)))
	if options.is_empty():
		failures[index]=chains[index].nodes;last_failed=int(pruning_failures.get(index,{}).get("edge",index));return {}
	for option:Dictionary in options:
		var result:Dictionary=_search(option,next,depth+1)
		if not result.is_empty():return result
	return {}

func _difficulty(s:Dictionary,chain:Dictionary)->int:
	var a:Rect2=Router.Chains.Repair._node_rect(s,chain.nodes[0]);var b:Rect2=Router.Chains.Repair._node_rect(s,chain.nodes[-1]);var markers:int=chain.nodes.size()-2;var straight_gap:float=-1
	for axis:int in 2:
		if minf(a.end[axis],b.end[axis])-maxf(a.position[axis],b.position[axis])<7:continue
		straight_gap=maxf(straight_gap,maxf(b.position[1-axis]-a.end[1-axis],a.position[1-axis]-b.end[1-axis]))
	var detour:int=100 if straight_gap>=0 and markers>0 and straight_gap<markers*13+(markers+1)*4 else 0
	return detour+(40 if s.rings.has(chain.nodes[0]) or s.rings.has(chain.nodes[-1]) else 0)

func _proposals(s:Dictionary,index:int,remaining:Array,until:int)->Array:
	var began:int=Time.get_ticks_msec();var profile:Dictionary={"index":index,"allowance_ms":null if unlimited_time else until-began};var result:Array=_generate(s,index,remaining,until,profile);profile.ms=Time.get_ticks_msec()-began;profile.options=result.size();proposal_profiles.append(profile);return result

func _generate(s:Dictionary,index:int,remaining:Array,until:int,profile:Dictionary)->Array:
	route_calls+=1;var chain:Dictionary=chains[index];var view:Dictionary=_restore(s,chain);var proposals:Array=[];var seen:Dictionary={}
	var accept:Callable=func(candidate):
		if Time.get_ticks_msec()>=until:return false
		candidate.erase("terminal_windows");candidate.erase("terminal_pins")
		var signature:Array=[]
		for id:String in chain.nodes.slice(1,-1):signature.append(candidate.rings[id].map(func(value):return roundi(value)))
		for edge:int in chain.edges:signature.append(candidate.traces[edge].map(func(value):return roundi(value)))
		var key:String=JSON.stringify(signature)
		if seen.has(key):return false
		seen[key]=true;checks+=1
		if not RotationWindows.chain_ok(candidate,chain) or not Router.new()._valid(candidate) or not Router.Quality.rendered_entry_issues(candidate,false).is_empty() or Router.System.local_score(candidate,chain)[0]!=0 or Router.Entries.style_issues(candidate,chain)!=0:return false
		var diagnostics:Dictionary={}
		if not _future_space(candidate,remaining,until,diagnostics):pruning_failures[index]=diagnostics;return false
		proposals.append(candidate.duplicate(true));return proposals.size()>=option_limit
	var stamp:int=Time.get_ticks_msec();var straight:Dictionary=Router.Chains.straight(view,chain);profile.straight_ms=Time.get_ticks_msec()-stamp
	if not straight.is_empty() and accept.call(straight):return proposals
	var a:Rect2=Router.Chains.Repair._node_rect(view,chain.nodes[0]);var b:Rect2=Router.Chains.Repair._node_rect(view,chain.nodes[-1]);var rank:Callable=func(path):return Router.Chains.visible_shape(path,a,b,view.sites.has(chain.nodes[0]),view.sites.has(chain.nodes[-1]))
	var initial_until:int=_until(mini(until,Time.get_ticks_msec()+110))
	if unlimited_time:
		# Finish the finite zero/one-bend family before constructing the
		# much larger two-bend product. This is bend-first enumeration,
		# independent of machine speed and without a timer cutoff.
		Router.Chains.reroute(view,chain,{"left":0},true,accept,{},Callable(),1,false,rank)
		if proposals.size()>=option_limit:return proposals
		# Best-first visibility search visits short low-bend routes before
		# constructing a Cartesian product of every remote obstacle lane.
		_visibility(view,chain,{},remaining,index,accept,until)
		if proposals.size()>=option_limit:return proposals
		# A single shortest label per lattice state can be a one-pixel
		# stair rejected by the later circle/rounded-entry audit. Rejection
		# of those labels does not exhaust wider legal two/three-bend roads.
		Router.Chains.reroute(view,chain,{"left":0},true,accept,{},Callable(),2)
		if proposals.size()>=option_limit:return proposals
		var endpoints:Dictionary=view.duplicate(false);endpoints.external_contract={"nodes":{chain.nodes[0]:{"windows":[]},chain.nodes[-1]:{"windows":[]}}};Parameters.refresh_contract(endpoints)
		var available_windows:Dictionary=Interfaces.available(endpoints,endpoints.external_contract.nodes)
		Doglegs.route(view,chain,RotationWindows.windows(view,chain,available_windows,original_ends),accept,until)
		return proposals
	Router.Chains.reroute(view,chain,{"left":0},true,accept,{},Callable(),2,unlimited_time,rank,func():return Time.get_ticks_msec()>=initial_until)
	profile.after_simple_ms=Time.get_ticks_msec()-stamp
	if proposals.size()>=option_limit:return proposals
	var endpoint_view:Dictionary=s.duplicate(false);endpoint_view.external_contract={"nodes":{chain.nodes[0]:{"windows":[]},chain.nodes[-1]:{"windows":[]}}};Parameters.refresh_contract(endpoint_view)
	var available:Dictionary=Interfaces.available(endpoint_view,endpoint_view.external_contract.nodes);var allowed:Dictionary=RotationWindows.windows(s,chain,available,original_ends)
	Doglegs.route(view,chain,allowed,accept,_until(mini(until,Time.get_ticks_msec()+250)))
	profile.after_doglegs_ms=Time.get_ticks_msec()-stamp
	if proposals.size()>=option_limit:return proposals
	# Search all normal target faces together. Splitting a small allowance
	# over 16 face pairs repeatedly rebuilt the same visibility lattice and
	# often left no time for an actual search.
	var global_until:int=_until(mini(until,Time.get_ticks_msec()+maxi(1,(until-Time.get_ticks_msec())*2/3)))
	_visibility(view,chain,{},remaining,index,accept,global_until)
	if proposals.size()>=option_limit:return proposals
	var plans:Array=[]
	for first:Dictionary in allowed[chain.nodes[0]].windows:
		for last:Dictionary in allowed[chain.nodes[-1]].windows:
			var cost:int=Router.Visibility._turn_bound(Vector2i(b.get_center()-a.get_center()),int(first.side),(int(last.side)+2)%4);plans.append({"first":first,"last":last,"cost":cost})
	plans.sort_custom(func(x,y):return x.cost<y.cost)
	for plan_index:int in plans.size():
		if proposals.size()>=option_limit or Time.get_ticks_msec()>=until:break
		var plan:Dictionary=plans[plan_index];var sides:Dictionary={};view.terminal_windows={}
		for end:int in 2:
			var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var window:Dictionary=plan.first if end==0 else plan.last;sides[id]=int(window.side);view.terminal_windows[id]=[int(window.across),int(window.first),int(window.last)]
		var slice_until:int=_until(mini(until,Time.get_ticks_msec()+maxi(50,(until-Time.get_ticks_msec())/maxi(1,plans.size()-plan_index))))
		_visibility(view,chain,sides,remaining,index,accept,slice_until)
	return proposals

func _visibility(view:Dictionary,chain:Dictionary,sides:Dictionary,remaining:Array,index:int,accept:Callable,until:int)->void:
	if Time.get_ticks_msec()>=until:return
	var key:String=var_to_bytes([view.sites,view.rings,view.traces,view.trace_ends,view.get("terminal_windows",{}),sides,index,remaining]).hex_encode().sha256_text()
	if not visibility_searches.has(key):
		if visibility_searches.size()>=8:visibility_searches.erase(visibility_searches.keys()[0])
		visibility_searches[key]={"resume":true,"retry_rejections":not unlimited_time,"candidate_limit":0 if unlimited_time else 24}
	var masks:Dictionary={}
	var accept_path:Callable=func(path):
		if not RotationWindows.path_ok(view,chain,path):return false
		var candidate:Dictionary=Router.Chains._place_path(view,chain,path,true,masks,true,true,func():return Time.get_ticks_msec()>=until)
		return not candidate.is_empty() and accept.call(candidate)
	if unlimited_time:CompleteVisibility.route(view,chain,sides,{},accept_path,Callable(),false,true,visibility_searches[key])
	else:Router.Visibility.route(view,chain,sides,{},accept_path,func():return Time.get_ticks_msec()>=until,false,true,visibility_searches[key])

func _future_space(s:Dictionary,remaining:Array,until:int,diagnostics:Dictionary={})->bool:
	if remaining.is_empty():return true
	var nodes:Dictionary={};var pairs:Array=[];var counts:Dictionary={}
	for chain:Dictionary in chains:pairs.append([chain.nodes[0],chain.nodes[-1]])
	for index:int in remaining:
		for id:String in pairs[index]:nodes[id]={"windows":[],"internal_sides":0};counts[id]=int(counts.get(id,0))+1
	var view:Dictionary=s.duplicate(false);view.external_contract={"nodes":nodes};Parameters.refresh_contract(view);var available:Dictionary=Interfaces.available(view,view.external_contract.nodes)
	var direct_cache:Dictionary={}
	var short:Callable=func(drawing,pair,index):
		if direct_cache.has(index):return direct_cache[index]
		var candidate:Dictionary={};var chain:Dictionary=chains[index]
		if Router.Chains._shared_straight_pin(drawing,chain):
			candidate=Router.Chains.straight(_restore(drawing,chain),chain)
		var valid:bool=not candidate.is_empty() and Router.new()._valid(candidate) and Router.Quality.rendered_entry_issues(candidate,false).is_empty() and Router.Entries.style_issues(candidate,chain)==0
		direct_cache[index]=valid;return valid
	for id:String in counts:
		var faces:Dictionary={};var capacity:=0
		for window:Dictionary in available[id].windows:faces[int(window.side)]=true;capacity+=1+floori((window.last-window.first)/3.0)
		var needed:int=int(counts[id]);var actual:int=faces.size() if s.rings.has(id) else capacity
		if actual>=needed:continue
		for index:int in remaining:
			if pairs[index].has(id) and short.call(s,pairs[index],index):needed-=1
		if actual<needed:diagnostics.capacity={"node":id,"available":actual,"required":needed};return false
	return Connectivity.compatible(s,remaining,pairs,available,_until(mini(until,Time.get_ticks_msec()+40)),diagnostics,short)
