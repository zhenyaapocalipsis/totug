extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")
const Cleanup=preload("res://core/map/board_route_cleanup.gd")
const Entries=preload("res://core/map/board_entry_routes.gd")
const Cities=preload("res://core/map/board_city_alignment.gd")
const Junctions=preload("res://core/map/board_junction_layout.gd")
const CitySpacing=preload("res://core/map/board_city_spacing.gd")


## One ordering governs every candidate: legal visible entries, straight
## leads, marker-covered turns, total turns, then wire length. City, marker
## and whole-road changes are revisited until none improves that ordering.
## Strict descent over finite integer drawings prevents adjustment cycles.
static func optimise(s: Dictionary) -> Dictionary:
	s=s.duplicate(true)
	s["parallel_trace_gap"]=Chains.Metrics.PARALLEL_TRACE_GAP
	s["city_trace_gap"]=Chains.Metrics.CITY_TRACE_GAP
	s["ring_trace_gap"]=Chains.Metrics.RING_TRACE_GAP
	var phase_started:=Time.get_ticks_msec()
	var result:=CitySpacing.repair(s)
	trace_time("city spacing",phase_started)
	if not Chains._valid(result):
		result["system_routing"]={"before":score(result),"after":score(result),"complete":false,"violations":{"geometry":Chains.Quality.inspect(result)}}
		return result
	phase_started=Time.get_ticks_msec();result=Entries.repair(result)
	trace_time("initial entries",phase_started)
	var initial:=score(result);var current:=initial
	var city_reference:={}
	for id: String in result.sites:city_reference[id]=result.sites[id].rect.slice(0,2)
	var work:={"left":20000};var accepted:=0;var passes:=0
	var failed_lanes:={};var failed_moves:={}
	while true:
		var started:=Time.get_ticks_msec()
		passes+=1;var changed:=false;var deferred_fans:=[];var deferred_routes:=[]
		var ordered:=Chains.chains(result)
		ordered.sort_custom(func(a,b):return priority(local_key(result,a))>priority(local_key(result,b)))
		for chain: Dictionary in ordered:
			var old:=local_score(result,chain)
			var old_key:=local_key(result,chain)
			if old_key[0]==0 and old[0]==0 and old[1]==0:continue
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("SYSTEM CHAIN ",chain.nodes," ",old_key)
			var chain_started:=Time.get_ticks_msec()
			var candidate:=Chains.straight(result,chain)
			if not candidate.is_empty() and (Entries.style_issues(candidate,chain)>0 or not better(local_key(candidate,chain),old_key)):candidate={}
			if candidate.is_empty() and Chains._shared_straight_pin(result,chain):
				if old_key[0]>0 or old[0]>0:
					candidate=Chains.straighten_cluster(result,chain,Chains.chains(result),true,func(view):return Entries.style_issues(view,chain)==0 and better(local_key(view,chain),old_key),true,work)
					if not candidate.is_empty():candidate=Entries.repair(candidate)
				else:deferred_fans.append(chain)
			trace_time("straight fan",chain_started)
			chain_started=Time.get_ticks_msec()
			if candidate.is_empty() and old[0]>0:
				candidate=Chains._place_path(result,chain,Entries.joined(result,chain),false,{},true,true)
				if not candidate.is_empty() and (Entries.style_issues(candidate,chain)>0 or not better(local_key(candidate,chain),old_key)):candidate={}
			if candidate.is_empty() and old[0]>0:candidate=compact_turns(result,chain,current)
			if candidate.is_empty() and (old_key[0]>0 or old[0]>0):candidate=move_lane_cached(result,chain,old_key,failed_moves)
			trace_time("corner repair",chain_started)
			chain_started=Time.get_ticks_msec()
			if candidate.is_empty() and not shortest_one_turn(result,chain,old_key):
				var budget: Dictionary=work if old[1]>=3 else {"left":0}
				# Covered short roads first exhaust all fewer-bend lanes. Refine
				# equal-bend wire length by sliding their existing complete lanes,
				# rather than rebuilding every two-face cross product each pass.
				var maximum:=1 if old_key[0]==0 and old[0]==0 else -1
				if maximum==1 and old[1]>2:deferred_routes.append(chain)
				var signature:=lane_signature(result,chain,old_key) if maximum==1 else ""
				var cache_key:=str(chain.nodes)
				if signature.is_empty() or failed_lanes.get(cache_key,"")!=signature:
					var a:=Chains.Repair._node_rect(result,chain.nodes[0]);var b:=Chains.Repair._node_rect(result,chain.nodes[-1])
					var city_a: bool=result.sites.has(chain.nodes[0]);var city_b: bool=result.sites.has(chain.nodes[-1])
					var rank: Callable=func(path):return Chains.visible_shape(path,a,b,city_a,city_b)
					candidate=Chains.reroute(result,chain,budget,true,func(view):return Entries.style_issues(view,chain)==0 and better(local_key(view,chain),old_key) and better(score(view),current),{},func(path):return old_key[0]>0 or old[0]>0 or better(rank.call(path),old),maximum,false,rank if old_key[0]==0 and old[0]==0 else Callable())
					if candidate.is_empty() and not signature.is_empty():failed_lanes[cache_key]=signature
			trace_time("reroute",chain_started)
			chain_started=Time.get_ticks_msec()
			if candidate.is_empty() and old[0]>0:candidate=negotiate_blockers(result,chain,old_key,current)
			if candidate.is_empty() and old[0]>0:candidate=open_city_turn(result,chain,current,city_reference)
			if candidate.is_empty() and old[1]>=2 and old_key[0]==0 and old[0]==0:candidate=move_lane_cached(result,chain,old_key,failed_moves)
			if candidate.is_empty() and (old_key[0]>0 or old[0]>0):
				candidate=Chains.straighten_cluster(result,chain,Chains.chains(result),false,func(view):return Entries.style_issues(view,chain)==0 and better(local_key(view,chain),old_key),true,work)
				if not candidate.is_empty():candidate=Entries.repair(candidate)
			if candidate.is_empty() and (old_key[0]>0 or old[0]>0):
				for id: String in [chain.nodes[0],chain.nodes[-1]]:
					if not result.rings.has(id):continue
					candidate=Junctions.relocate(result,chain,id,func(view):return Entries.style_issues(view,chain)==0 and better(score(view),current))
					if not candidate.is_empty():break
			trace_time("final joint",chain_started)
			if candidate.is_empty():continue
			var next:=score(candidate)
			if better(next,current):
				var graph_changed: bool=candidate.trace_ends!=result.trace_ends
				result=candidate;current=next;accepted+=1;changed=true
				# Contracting invisible joins renumbers drawing edges. Rebuild
				# complete connections before consuming any remaining old index.
				if graph_changed:break
		# Exhaust cheap/hard improvements before optional global compaction.
		if not changed:
			if OS.get_environment("SYSTEM_DETAIL")=="1":print("SYSTEM CITY ALIGNMENT")
			var candidate:=Cities.optimise(result,city_reference)
			if candidate.sites!=result.sites or candidate.traces!=result.traces:
				candidate=Entries.repair(candidate);var next:=score(candidate)
				if better(next,current):result=candidate;current=next;accepted+=1;changed=true
		if not changed:
			for chain: Dictionary in ordered:
				if local_score(result,chain)[1]<2:continue
				if OS.get_environment("SYSTEM_DETAIL")=="1":print("SYSTEM GLOBAL L ",chain.nodes)
				var candidate:=compact_connection(result,chain,current,false,true)
				if candidate.is_empty():continue
				result=candidate;current=score(result);accepted+=1;changed=true;break
		if not changed and (current[0]>0 or current[1]>0):
			var candidate:=Entries.repair(result);var next:=score(candidate)
			if better(next,current):result=candidate;current=next;accepted+=1;changed=true
		if not changed:
			# Exhaust inexpensive fewer-bend corridors across the whole drawing
			# before a multi-bend search. Another road often releases the same
			# corridor, making the expensive search unnecessary on the next pass.
			for chain: Dictionary in deferred_routes:
				if OS.get_environment("SYSTEM_DETAIL")=="1":print("SYSTEM MULTI ROUTE ",chain.nodes)
				var old_key:=local_key(result,chain)
				var a:=Chains.Repair._node_rect(result,chain.nodes[0]);var b:=Chains.Repair._node_rect(result,chain.nodes[-1])
				var rank: Callable=func(path):return Chains.visible_shape(path,a,b,result.sites.has(chain.nodes[0]),result.sites.has(chain.nodes[-1]))
				var candidate:=Chains.reroute(result,chain,{"left":0},true,func(view):return Entries.style_issues(view,chain)==0 and better(local_key(view,chain),old_key) and better(score(view),current),{},func(path):return rank.call(path)[2]<=old_key[3] and better(rank.call(path),old_key.slice(1)),-1,false,rank)
				if candidate.is_empty():continue
				var next:=score(candidate)
				if better(next,current):result=candidate;current=next;accepted+=1;changed=true;break
		if not changed:
			for chain: Dictionary in deferred_fans:
				if OS.get_environment("SYSTEM_DETAIL")=="1":print("SYSTEM GLOBAL STRAIGHT ",chain.nodes)
				var candidate:=compact_connection(result,chain,current,true)
				if candidate.is_empty():continue
				candidate=Entries.repair(candidate);var next:=score(candidate)
				if better(next,current):result=candidate;current=next;accepted+=1;changed=true;break
		if OS.get_environment("CLEANUP_TIMING")=="1":print("SYSTEM PASS ",passes," ms=",Time.get_ticks_msec()-started," key=",current," accepted=",accepted)
		if not changed:break
	var violations:={"entries":Chains.Quality.rendered_entry_issues(result,false),"leads":[],"markers":[]}
	for chain: Dictionary in Chains.chains(result):
		if Entries.style_issues(result,chain)>0:violations.leads.append(chain.nodes)
		if local_score(result,chain)[0]>0:violations.markers.append(chain.nodes)
	result["system_routing"]={"before":initial,"after":current,"passes":passes,"accepted":accepted,"work_left":work["left"],"city_reference":city_reference,"city_move_limit":Cities.MAX_SHIFT,"violations":violations,"complete":current[0]==0 and current[1]==0 and current[2]==0 and Chains._valid(result)}
	return result


static func trace_time(label: String,started: int) -> void:
	if OS.get_environment("SYSTEM_DETAIL")=="1" and Time.get_ticks_msec()-started>50:print("SYSTEM TIME ",label," ms=",Time.get_ticks_msec()-started)


## Reserve a whole connection's marker turns first, then compact every
## foreign lane and city with the same exact global constraints. Temporary
## overlaps are search constraints; only a fully audited drawing is returned.
static func compact_turns(s: Dictionary,main: Dictionary,current: Array) -> Dictionary:
	return compact_connection(s,main,current,false)


static func compact_connection(s: Dictionary,main: Dictionary,current: Array,straight: bool,reroute := false) -> Dictionary:
	var view:=s.duplicate(true)
	for id: String in view.sites.keys():
		if not main.nodes.has(id):view.sites.erase(id)
	for id: String in view.rings.keys():
		if not main.nodes.has(id):view.rings.erase(id);view.slots.erase(id)
	for edge in view.traces.size():
		if not main.edges.has(edge):view.traces[edge]=[];view.trace_ends[edge]=[]
	for key: String in ["column_axes","column_by_hex","column_anchors","edge_sites","boundary_rows","fixed_sites","tile_zones","tile_cells","zone_grid","row_by_hex"]:view.erase(key)
	view["grid"]=false
	var placed: Dictionary
	if reroute:
		var old:=local_score(s,main);var a:=Chains.Repair._node_rect(view,main.nodes[0]);var b:=Chains.Repair._node_rect(view,main.nodes[-1])
		var rank: Callable=func(path):return Chains.visible_shape(path,a,b,view.sites.has(main.nodes[0]),view.sites.has(main.nodes[-1]))
		# Global proposals reserve a zero/one-bend corridor; the complete
		# obstacle-aware search below handles multi-bend alternatives. An
		# empty partial board must not enumerate millions of free HVH pins.
		placed=Chains.reroute(view,main,{"left":0},true,Callable(),{},func(path):return rank.call(path)[2]<=old[2] and better(rank.call(path),old),1,false,rank)
	else:placed=Chains.straight(view,main) if straight else Chains._place_path(view,main,Entries.joined(s,main),true,{},true,true)
	if placed.is_empty():
		if OS.get_environment("SYSTEM_DETAIL")=="1":print("COMPACT RESERVATION NO FIT ",main.nodes)
		return {}
	var reserved:=s.duplicate(true)
	for id: String in main.nodes:
		if reserved.rings.has(id):reserved.rings[id]=placed.rings[id];reserved.slots[id]=placed.slots[id]
	for edge: int in main.edges:reserved.traces[edge]=placed.traces[edge]
	var result:=CitySpacing.try_joint(reserved,{},2 if straight or reroute else 256)
	if OS.get_environment("SYSTEM_DETAIL")=="1" and result.is_empty():print("COMPACT RESERVATION WIRES NO FIT ",main.nodes)
	if result.is_empty() or not Chains._valid(result) or not better(score(result),current):return {}
	return result


static func priority(key: Array) -> float:
	return key[0]*1000000+key[1]*10000+key[2]*100+key[3]*0.001


## Reserve the physical footprint of an uncovered turn against nearby
## city frames too. Critical shifts come from rectangle support lines;
## include all incident/displaced roads and preserve column constraints.
static func open_city_turn(s: Dictionary,main: Dictionary,current: Array,reference: Dictionary) -> Dictionary:
	var path:=Cleanup._chain_visible_path(s,main);var proposals:=[];var seen:={}
	var clearance:=int(s.get("ring_city_gap",2))
	for k in range(2,path.size()-2,2):
		var point:=Vector2(path[k],path[k+1]);var covered:=false
		for id: String in main.nodes:
			if s.rings.has(id) and Chains._at(s,id)==point:covered=true
		if covered:continue
		var footprint:=Rect2(point-Vector2(Chains.Metrics.RADIUS,Chains.Metrics.RADIUS),Vector2(Chains.Metrics.DIAMETER,Chains.Metrics.DIAMETER))
		for id: String in s.sites:
			var box:=Chains.Repair._node_rect(s,id)
			if not footprint.grow(clearance).intersects(box):continue
			for axis in 2:
				if CitySpacing._locked(s,id,axis):continue
				for target in [point[axis]-Chains.Metrics.RADIUS-clearance-box.size[axis],point[axis]+Chains.Metrics.RADIUS+clearance+1]:
					var delta:=roundi(target-box.position[axis]);var key: Array=[id,axis,delta]
					if delta==0 or absi(delta)>Cities.MAX_SHIFT or seen.has(key):continue
					if reference.has(id) and absf(target-float(reference[id][axis]))>maxf(Cities.MAX_SHIFT,absf(box.position[axis]-float(reference[id][axis]))):continue
					seen[key]=true;proposals.append([id,axis,delta,absi(delta)])
	proposals.sort_custom(func(a,b):return a[3]<b[3])
	for item: Array in proposals:
		if OS.get_environment("SYSTEM_DETAIL")=="1":print("OPEN CITY ",item)
		var delta:=Vector2.ZERO;delta[item[1]]=item[2]
		var candidate:=Cities.move(s,[item[0]],delta,main,false)
		if candidate.is_empty():
			var at:=Chains.Repair._node_rect(s,item[0]).position+delta
			candidate=CitySpacing.repair(s,{item[0]:at})
			if not candidate.get("city_spacing",{}).get("complete",false) or not Chains._valid(candidate):continue
			var active:=find_connection(candidate,main)
			if active.is_empty():continue
			var placed:=Chains._place_path(candidate,active,Entries.joined(candidate,active),true,{},false,true)
			if placed.is_empty():placed=Chains.reroute(candidate,active,{"left":0},true)
			candidate=placed
		if candidate.is_empty():continue
		var bounded:=true
		for id: String in reference:
			for axis in 2:
				var limit:=maxf(Cities.MAX_SHIFT,absf(float(s.sites[id].rect[axis])-float(reference[id][axis])))
				if absf(float(candidate.sites[id].rect[axis])-float(reference[id][axis]))>limit:bounded=false
		if not bounded:continue
		candidate=Entries.repair(candidate)
		if better(score(candidate),current):return candidate
	return {}


static func find_connection(s: Dictionary,before: Dictionary) -> Dictionary:
	for chain: Dictionary in Chains.chains(s):
		if (chain.nodes[0]==before.nodes[0] and chain.nodes[-1]==before.nodes[-1]) or (chain.nodes[0]==before.nodes[-1] and chain.nodes[-1]==before.nodes[0]):return chain
	return {}


## The obstruction can belong to an unrelated road, not just the endpoint
## city's fan. Reserve a required turn first, then reroute the complete
## connections whose strokes/markers occupy its physical footprint.
static func negotiate_blockers(s: Dictionary,main: Dictionary,old: Array,current: Array) -> Dictionary:
	var all:=Chains.chains(s);var by_edge:={}
	for chain: Dictionary in all:
		for edge: int in chain.edges:by_edge[edge]=chain
	var blockers:=[];var path:=Cleanup._chain_visible_path(s,main)
	for k in range(2,path.size()-2,2):
		var point:=Vector2(path[k],path[k+1]);var occupied:=false
		for id: String in main.nodes:
			if s.rings.has(id) and Vector2(s.rings[id][0],s.rings[id][1])==point:occupied=true
		if occupied:continue
		var footprint:=Rect2(point-Vector2(Chains.Metrics.RADIUS,Chains.Metrics.RADIUS),Vector2(Chains.Metrics.DIAMETER,Chains.Metrics.DIAMETER))
		var margin:=footprint.grow(1);margin.position-=Vector2(0.5,0.5)
		for edge in s.traces.size():
			if main.edges.has(edge) or not by_edge.has(edge):continue
			var flat: Array=s.traces[edge];var hit:=false
			for j in range(0,flat.size()-2,2):
				if margin.intersects(Rect2(Vector2(flat[j],flat[j+1]),Vector2.ZERO).expand(Vector2(flat[j+2],flat[j+3])).grow(0.01)):hit=true;break
			if hit and not blockers.has(by_edge[edge]):blockers.append(by_edge[edge])
		for id: String in s.rings:
			if main.nodes.has(id) or not footprint.grow(1).intersects(Chains.Repair._node_rect(s,id)):continue
			for chain: Dictionary in all:
				if chain.nodes.has(id) and not blockers.has(chain):blockers.append(chain)
	if blockers.is_empty() or blockers.size()>10:return {}
	var candidate:=reserve_existing_turns(s,main,blockers,old)
	if candidate.is_empty():candidate=Chains._try_fan(s,main,blockers,Vector2.ZERO,false,func(view):return Entries.style_issues(view,main)==0 and better(local_key(view,main),old),true)
	if not candidate.is_empty():
		candidate=Entries.repair(candidate)
		if better(score(candidate),current):return candidate
	# A blocking road may itself terminate at a movable junction. Move that
	# foreign junction together with its fan AND the reserved main connection.
	var junctions:={}
	for blocker: Dictionary in blockers:
		for id: String in [blocker.nodes[0],blocker.nodes[-1]]:
			if s.rings.has(id):junctions[id]=true
	for id: String in junctions:
		candidate=Junctions.relocate(s,main,id,func(view):return Entries.style_issues(view,main)==0 and better(score(view),current),func(view,road):return Entries.style_issues(view,road)==0)
		if not candidate.is_empty():
			candidate=Entries.repair(candidate)
			if better(score(candidate),current):return candidate
	return {}


static func reserve_existing_turns(s: Dictionary,main: Dictionary,blockers: Array,old: Array) -> Dictionary:
	for reverse_order in [false,true]:
		var order:=blockers.duplicate()
		if reverse_order:order.reverse()
		var view:=s.duplicate(true)
		for blocker: Dictionary in order:Chains._hide(view,blocker)
		var candidate:=Chains._place_path(view,main,Entries.joined(s,main),true,{},false,true)
		if candidate.is_empty() or Entries.style_issues(candidate,main)>0 or not better(local_key(candidate,main),old):continue
		var complete:=true
		for blocker: Dictionary in order:
			Chains._restore(candidate,s,blocker)
			if Chains._valid(candidate) and Entries.style_issues(candidate,blocker)==0:continue
			var routed:=Chains.reroute(candidate,blocker,{"left":0},true,func(next):return Entries.style_issues(next,blocker)==0)
			if routed.is_empty():complete=false;break
			candidate=routed
		if complete and Chains._valid(candidate):return candidate
	return {}


## An existing route may need three or more turns. Slide its complete
## collinear lanes too, rather than replacing only L/HVH/VHV candidates.
## This lets a circle occupy an obstructed corner without moving a city.
static func move_lane_cached(s: Dictionary,chain: Dictionary,old: Array,cache: Dictionary) -> Dictionary:
	var region:=Cleanup._path_bounds(Entries.joined(s,chain))
	for id: String in [chain.nodes[0],chain.nodes[-1]]:region=region.merge(Chains.Repair._node_rect(s,id))
	region=region.grow(Cities.MAX_SHIFT+Chains.Metrics.DIAMETER+4)
	var key:=str(chain.nodes);var signature:=lane_signature(s,chain,old,region)
	if cache.get(key,"")==signature:return {}
	var result:=move_lane(s,chain,old)
	if result.is_empty():cache[key]=signature
	return result


static func move_lane(s: Dictionary,chain: Dictionary,old: Array) -> Dictionary:
	var path:=Entries.joined(s,chain);var masks:={};var best:={};var best_key:=old;var seen:={}
	for corner in range(2,path.size()-2,2):
		for axis in 2:
			var deltas:={}
			for distance in range(1,25):deltas[distance]=true;deltas[-distance]=true
			for id: String in [chain.nodes[0],chain.nodes[-1]]:
				if not s.sites.has(id):continue
				var box:=Chains.Repair._node_rect(s,id)
				for value in [box.position[axis]+Chains.Metrics.CITY_PIN_INSET,box.end[axis]-Chains.Metrics.CITY_PIN_INSET-1]:deltas[roundi(value-path[corner+axis])]=true
			var ordered: Array=deltas.keys();ordered.sort_custom(func(a,b):return absi(a)<absi(b) if absi(a)!=absi(b) else a<b)
			for delta: int in ordered:
				if delta==0:continue
				var moved:=Entries.shift_lane(s,chain,path,corner,axis,delta)
				if moved.is_empty():continue
				if seen.has(moved):continue
				seen[moved]=true
				if old[0]==0 and old[1]==0 and not better(path_score(s,chain,moved),old.slice(1)):continue
				if Entries.endpoint_issues(s,chain,moved)>0:continue
				var candidate:=Chains._place_path(s,chain,moved,false,masks,true,true)
				if not candidate.is_empty() and better(local_key(candidate,chain),best_key):
					best=candidate;best_key=local_key(candidate,chain)
					if best_key[0]<old[0] or best_key[1]<old[1] or best_key[2]<old[2]:return best
	return best


static func local_key(s: Dictionary,chain: Dictionary) -> Array:
	var result: Array=[Entries.style_issues(s,chain)];result.append_array(local_score(s,chain));return result


## With disjoint endpoint projections a normal one-bend connection must
## cover both interval gaps, plus the entry inset on each city face.
## Once a covered road attains this bound, no alternative local lane can
## improve it. Joint city/fan operations are still considered separately.
static func shortest_one_turn(s: Dictionary,chain: Dictionary,key: Array) -> bool:
	if key[0]!=0 or key[1]!=0 or key[2]!=1:return false
	var boxes:=[];var inset:=0.0
	for id: String in [chain.nodes[0],chain.nodes[-1]]:
		if s.sites.has(id):
			var box:=Chains.Repair._node_rect(s,id);box.size-=Vector2.ONE
			boxes.append(box);inset+=Chains.Metrics.CITY_PIN_INSET
		else:boxes.append(Rect2(Chains._at(s,id),Vector2.ZERO))
	var gap:=Vector2.ZERO
	for axis in 2:gap[axis]=maxf(0,maxf(boxes[0].position[axis]-boxes[1].end[axis],boxes[1].position[axis]-boxes[0].end[axis]))
	if gap.x<=0 or gap.y<=0:return false
	return key[3]<=gap.x+gap.y+inset


static func local_score(s: Dictionary,chain: Dictionary) -> Array:
	var path:=Cleanup._chain_visible_path(s,chain);var turns:=maxi(0,path.size()/2-2)
	var rings:=0;var covered:=0
	for id: String in chain.nodes.slice(1,-1):
		if not s.rings.has(id):continue
		rings+=1
		for k in range(2,path.size()-2,2):
			if Vector2(s.rings[id][0],s.rings[id][1])==Vector2(path[k],path[k+1]):covered+=1
	return [mini(rings,turns)-covered,turns,Chains._length(path)]


## A placement cannot change its polyline's visible turn count or length.
## Reject dominated lanes before marker DP and a full geometry audit.
static func path_score(s: Dictionary,chain: Dictionary,path: Array) -> Array:
	return Chains.visible_shape(path,Chains.Repair._node_rect(s,chain.nodes[0]),Chains.Repair._node_rect(s,chain.nodes[-1]),s.sites.has(chain.nodes[0]),s.sites.has(chain.nodes[-1]))


## Every one-bend candidate lies within its two terminal frames' envelope.
## Exact nearby geometry equality permits reusing a negative local search;
## any changed obstacle/road in that region invalidates it immediately.
static func lane_signature(s: Dictionary,chain: Dictionary,key: Array,region: Rect2 = Rect2()) -> String:
	if not region.has_area():region=Chains.Repair._node_rect(s,chain.nodes[0]).merge(Chains.Repair._node_rect(s,chain.nodes[-1])).grow(Chains.Metrics.RADIUS+5)
	var nodes:=[];var paths:=[]
	for id: String in s.sites.keys()+s.rings.keys()+s.ports.keys():
		var rect:=Rect2(Vector2(s.ports[id][0],s.ports[id][1]),Vector2.ZERO) if s.ports.has(id) else Chains.Repair._node_rect(s,id)
		if chain.nodes.has(id) or region.intersects(rect):nodes.append([id,rect])
	for edge in s.traces.size():
		var flat: Array=s.traces[edge]
		if flat.is_empty():continue
		if region.intersects(Cleanup._path_bounds(flat)):paths.append([edge,flat])
	return JSON.stringify([key,nodes,paths,s.get("frame_bounds",[]),s.get("city_gap",0)])


static func score(s: Dictionary) -> Array:
	var entries:=Entries.style_key(s);var geometry:=Junctions.shape(s)
	return [entries[0],entries[1],geometry[0],geometry[1],geometry[2]]


static func better(a: Array,b: Array) -> bool:
	for k in a.size():
		if a[k]!=b[k]:return a[k]<b[k]
	return false
