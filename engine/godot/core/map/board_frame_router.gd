extends RefCounted

const Zones=preload("res://core/map/board_tile_zones.gd")
const Cities=preload("res://core/map/board_city_spacing.gd")
const Topology=preload("res://core/map/board_boundary_topology.gd")
const Joint=preload("res://core/map/board_joint_compaction.gd")
const Chains=preload("res://core/map/board_chain_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")
const System=preload("res://core/map/board_system_routing.gd")
const Entries=preload("res://core/map/board_entry_routes.gd")
const Groups=preload("res://core/map/board_connection_groups.gd")
const Visibility=preload("res://core/map/board_visibility_routes.gd")
enum SearchOrder {DIRECT,BALANCED}
var search_order:=SearchOrder.BALANCED
var source: Dictionary
var context: Dictionary
var connections: Array
var bank:=[]
var indexed_candidate_keys:=false
var candidate_key_indexes:Dictionary={}
var expanded:={}
var cache:={}
var conflicts:={}
var blockers:={}
var deadline:=0
var checks:=0
var weights:={}
var debug_profile:=false
var extra_port_seed:=false
var proposal_deadline:=0
var pair_weights:={}
var merges:=0
var best_prefix:={}
var finish_seen:={}
var finish_calls:=0
var finish_best:=1000000
var finish_min_seen:=1000000
var learned_cache:={}
var fan_profile:={}
var visibility_work:={}
var fan_attempt_id:=0
var recording_extra:=false
var extension_trial:=false

## Experimental whole-frame router. Only a fully audited result includes
## a drawing. A bounded search failure is not an infeasibility proof.
## This component is not connected to the game's board builder yet.
# The deadline includes final geometry audits. Keep 200ms for publishing
# the already audited drawing within the owner's strict ten-second limit.
func build(state: GameState,budget_ms:=9800) -> Dictionary:
	var started:=Time.get_ticks_msec();deadline=started+budget_ms
	bank=[];expanded={};cache={};conflicts={};blockers={};checks=0;weights={};proposal_deadline=0;pair_weights={};merges=0
	best_prefix={};finish_seen={};finish_calls=0;finish_best=1000000;finish_min_seen=1000000
	learned_cache={}
	fan_profile={}
	visibility_work={}
	fan_attempt_id=0;recording_extra=false;extension_trial=false
	if _expired():return {"complete":false,"reason":"deadline","ms":Time.get_ticks_msec()-started}
	var selected:=Topology.arrange(Cities.separate(Zones.attach(BoardSchematic.frame_seed(state))))
	if not selected.complete:return {"complete":false,"reason":"frame_"+selected.reason,"ms":Time.get_ticks_msec()-started}
	if _expired():return {"complete":false,"reason":"deadline","ms":Time.get_ticks_msec()-started}
	source=Joint.rebuild_connections(selected.drawing,true,0,{},0,{},Joint.CityPortsMode.FREE,func():return _expired())
	if _expired():return {"complete":false,"reason":"deadline","ms":Time.get_ticks_msec()-started}
	connections=Groups.split(source);context=source.duplicate(true)
	for chain: Dictionary in connections:Chains._hide(context,chain)
	context.rings.clear()
	for key: String in ["column_axes","column_by_hex","column_anchors","edge_sites","boundary_rows","fixed_sites","tile_zones","tile_cells","zone_grid","row_by_hex","row_axes"]:context.erase(key)
	context.grid=false;context.city_trace_gap=2;context.parallel_trace_gap=2;context.ring_gap=4;context.ring_city_gap=4;context.ring_trace_gap=Chains.Metrics.RING_TRACE_GAP
	if not _valid(context):return {"complete":false,"reason":"context","ms":Time.get_ticks_msec()-started}
	for i in connections.size():bank.append([]);_record(i,source)
	# The plane rotation's city-face assignment and the unconstrained
	# normal-face search offer complementary complete-connection choices.
	# Harvest only individually certified groups from the extra seed; it
	# cannot publish a partly constructed board or change any city frame.
	var seed_deadline:=mini(deadline,started+2500)
	if extra_port_seed and Time.get_ticks_msec()<seed_deadline:
		var planned:=Joint.rebuild_connections(selected.drawing,true,0,{},0,{},Joint.CityPortsMode.PLANNED,func():return Time.get_ticks_msec()>=seed_deadline)
		for i in connections.size():_record(i,planned)
	var rounds:=0;var next_merge:=8
	while not _expired():
		var domains:=[]
		for options: Array in bank:domains.append(range(options.size()))
		conflicts={};blockers={};best_prefix={};var assignment:=_solve_with_extensions(domains)
		if not assignment.is_empty():
			var result:=source.duplicate(true)
			for i: int in assignment:_apply(result,i,bank[i][assignment[i]])
			var score:=System.score(result)
			if _valid(result) and Quality.rendered_entry_issues(result,false).is_empty() and Quality.topology_issues(result,state.graph).is_empty() and score[0]==0 and score[1]==0 and score[2]==0 and not _expired():
				result.frame_seed_only=false;result.grid_routed=true
				result.erase("connection_rebuild")
				result["frame_routing"]={"complete":true,"ms":Time.get_ticks_msec()-started,"groups":connections.size(),"expansions":rounds,"pair_checks":checks,"merges":merges,"score":score}
				return {"complete":true,"drawing":result,"ms":Time.get_ticks_msec()-started}
			return {"complete":false,"reason":"final_audit","ms":Time.get_ticks_msec()-started,"score":score}
		if rounds>=4 and finish_calls<3 and not _expired():
			var finished:=_joint_finish(state)
			if not finished.is_empty():
				finished.frame_seed_only=false;finished.grid_routed=true;finished.erase("connection_rebuild")
				finished["frame_routing"]={"complete":true,"ms":Time.get_ticks_msec()-started,"groups":connections.size(),"expansions":rounds,"pair_checks":checks,"merges":merges,"joint_finish":true,"score":System.score(finished)}
				return {"complete":true,"drawing":finished,"ms":Time.get_ticks_msec()-started}
		if rounds>=next_merge and merges<3:
			next_merge=rounds+8
			var pair:=_merge_choice()
			if pair.x>=0:
				_merge_groups(pair.x,pair.y)
				continue
		# A single difficult fan must not consume the whole board budget.
		# Try every fresh conflict briefly before revisiting truncated work
		# with a larger allowance. Search exhaustion is never a proof of
		# geometric infeasibility and never publishes a partial drawing.
		var expansion:=_next_expansion()
		if expansion.is_empty():
			# Keep the normal search order. Scan independent empty pairs only
			# before declaring its finite candidate frontier exhausted.
			_collect_pair_conflicts();expansion=_next_expansion()
		if expansion.is_empty():break
		var chosen: int=expansion[0];var blocker: Array=expansion[1];var stage: int=expansion[2]
		var before: int=bank[chosen].size();proposal_deadline=mini(deadline,Time.get_ticks_msec()+[200,700,1800][stage])
		_collect(chosen,blocker)
		if bank[chosen].size()==before and stage>=1:next_merge=mini(next_merge,rounds+1)
		# Finding one legal connection is not exhaustive enumeration of this
		# obstacle context. The same context may need a second route shape
		# to coexist with a later neighbour. Revisit it in the next fair round
		# instead of permanently sealing its domain after the first success.
		proposal_deadline=0;expanded[str([chosen,blocker])]=3 if search_order==SearchOrder.DIRECT and bank[chosen].size()>before else stage+1;rounds+=1
	return {"complete":false,"reason":"deadline" if _expired() else "no_candidate","ms":Time.get_ticks_msec()-started,"expansions":rounds,"pair_checks":checks,"merges":merges}

func _expired() -> bool:return Time.get_ticks_msec()>=mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)



func _valid(s: Dictionary) -> bool:
	return _raw_valid(s) and Quality.TraceGeometry.visible_strokes(s).issues.is_empty()


func _raw_valid(s: Dictionary) -> bool:
	var q:=Quality.inspect(s)
	return Chains._quality_valid(q) and q.get("city_entries",[]).is_empty() and q.get("ring_entries",[]).is_empty()


func _record(index: int,drawing: Dictionary) -> bool:
	var chain: Dictionary=connections[index];var package:={"rings":{},"traces":{},"key":""}
	drawing=Chains.Repair.trim_terminal_loops(drawing,chain.edges)
	for id: String in chain.nodes:
		if drawing.rings.has(id):
			var pixel:=[]
			for value in drawing.rings[id]:
				if absf(float(value)-roundf(float(value)))>0.0001:return false
				pixel.append(roundi(float(value)))
			package.rings[id]=pixel
	for edge: int in chain.edges:
		var pixels:=[]
		for value in drawing.traces[edge]:
			if absf(float(value)-roundf(float(value)))>0.0001:return false
			pixels.append(roundi(float(value)))
		package.traces[edge]=pixels
	# JSON distinguishes 60 from 60.0 even though both name the same native
	# pixel. Without this canonical form a repeated route falsely enlarged
	# the domain and ended a proposal before trying a new physical shape.
	package.key=JSON.stringify([package.rings,package.traces])
	var duplicate:int=-1
	if indexed_candidate_keys:
		var table:Dictionary=candidate_key_indexes.get(index,{})
		if int(table.get("size",-1))!=bank[index].size():
			var by_key:Dictionary={}
			for i:int in bank[index].size():by_key[bank[index][i].key]=i
			table={"size":bank[index].size(),"by_key":by_key};candidate_key_indexes[index]=table
		duplicate=int(table.by_key.get(package.key,-1))
	else:
		for i:int in bank[index].size():
			if bank[index][i].key==package.key:duplicate=i;break
	if duplicate>=0:
		if not recording_extra:bank[index][duplicate]["extra"]=false
		return false
	var view:=context.duplicate(true);_apply(view,index,package)
	if not _raw_valid(view) or not Quality.rendered_entry_issues(view).is_empty():return false
	for leg: Dictionary in chain.get("legs",[chain]):
		if System.local_score(view,leg)[0]!=0 or Entries.style_issues(view,leg)!=0:return false
	if not Quality.rendered_entry_issues(view,false).is_empty():return false
	var footprint:=Quality.TraceGeometry.visible_strokes(view)
	if not footprint.issues.is_empty():return false
	package["pixels"]=footprint.pixels
	var bounds:=Rect2();var have_bounds:=false
	for id: String in package.rings:
		var at: Array=package.rings[id];var box:=Rect2(at[0]-Chains.Metrics.RADIUS,at[1]-Chains.Metrics.RADIUS,Chains.Metrics.DIAMETER,Chains.Metrics.DIAMETER)
		bounds=bounds.merge(box) if have_bounds else box;have_bounds=true
	for path: Array in package.traces.values():
		for k in range(0,path.size(),2):
			var point:=Vector2(path[k],path[k+1]);bounds=bounds.expand(point) if have_bounds else Rect2(point,Vector2(0.01,0.01));have_bounds=true
	package["bounds"]=bounds.grow(4.01)
	package["extra"]=recording_extra
	bank[index].append(package)
	if indexed_candidate_keys:
		candidate_key_indexes[index].by_key[package.key]=bank[index].size()-1;candidate_key_indexes[index].size=bank[index].size()
	return true


func _apply(drawing: Dictionary,_index: int,package: Dictionary) -> void:
	for id: String in package.rings:
		drawing.rings[id]=package.rings[id].duplicate();drawing.slots[id].x=package.rings[id][0];drawing.slots[id].y=package.rings[id][1]
	for edge: int in package.traces:
		drawing.traces[edge]=package.traces[edge].duplicate();drawing.trace_ends[edge]=source.trace_ends[edge].duplicate()


func _compatible(a: int,x: int,b: int,y: int,learn:=true) -> bool:
	if a>b:var swap:=a;a=b;b=swap;swap=x;x=y;y=swap
	var key:=Vector4i(a,x,b,y)
	if cache.has(key):
		if learn and not cache[key]:_learn_incompatibility(a,b,key)
		return cache[key]
	for id: String in bank[a][x].rings:
		if bank[b][y].rings.has(id) and Vector2(bank[a][x].rings[id][0],bank[a][x].rings[id][1])!=Vector2(bank[b][y].rings[id][0],bank[b][y].rings[id][1]):
			cache[key]=false
			if learn:_learn_incompatibility(a,b,key)
			return false
	# Independent certification already includes every immutable city.
	# Disjoint expanded footprints cannot add a cross-package collision.
	if not (bank[a][x].bounds as Rect2).intersects(bank[b][y].bounds):cache[key]=true;return true
	var view:=context.duplicate(true);_apply(view,a,bank[a][x]);_apply(view,b,bank[b][y]);checks+=1
	# Each package is already certified against the immutable city context,
	# with complete unprotected entry rasters and its whole marker fan.
	# Adding B can only introduce interactions touching B's nodes or roads.
	# Unprotected rounding of an A trace does not depend on other packages.
	var nodes:={};var edges:={}
	for id: String in bank[b][y].rings:nodes[id]=true
	for edge: int in bank[b][y].traces:edges[edge]=true
	var q:=Quality.inspect(view,Chains.Metrics.RADIUS,nodes,edges)
	var valid: bool=Chains._quality_valid(q) and q.get("city_entries",[]).is_empty() and q.get("ring_entries",[]).is_empty()
	if valid:valid=not Quality.TraceGeometry.pixel_conflict(bank[a][x].pixels,bank[b][y].pixels)
	if not valid and learn:_learn_incompatibility(a,b,key)
	cache[key]=valid;return valid


func _learn_incompatibility(a: int,b: int,key: Vector4i) -> void:
	if extension_trial:return
	if learned_cache.has(key):return
	learned_cache[key]=true;weights[a]=int(weights.get(a,0))+1;weights[b]=int(weights.get(b,0))+1
	var pair:=Vector2i(a,b);pair_weights[pair]=int(pair_weights.get(pair,0))+1


## Repeatedly conflicting complete connections can require coordinated
## movement even without a shared junction. Merge small conflict clusters
## instead of alternately freezing one whole road while moving the other.
func _merge_choice() -> Vector2i:
	var best:=Vector2i(-1,-1);var score:=0
	for pair: Vector2i in pair_weights:
		var count: int=pair_weights[pair]
		# Learned weights describe historical candidate pairs. A road may
		# already have acquired a compatible alternative; do not merge it
		# while the current failed search names two other roads instead.
		if not conflicts.has(pair.x) or not conflicts.has(pair.y):continue
		# One immutable bad pair is learned only once. Repeated failed
		# reroutes do not create new candidate pairs and used to leave that
		# conflict permanently below the merge threshold.
		if count<2:
			var a_depth:=_retry_depth(pair.x,pair.y);var b_depth:=_retry_depth(pair.y,pair.x)
			if mini(a_depth,b_depth)>=1 and maxi(a_depth,b_depth)>=2:count=2
		if count<2 or count<=score:continue
		var a: Dictionary=connections[pair.x];var b: Dictionary=connections[pair.y]
		if a.get("legs",[a]).size()+b.get("legs",[b]).size()>6:continue
		best=pair;score=count
	return best


func _retry_depth(index: int,other: int) -> int:
	var depth:=0
	for key: String in expanded:
		var attempt: Variant=JSON.parse_string(key)
		if not attempt is Array or attempt.size()!=2 or int(attempt[0])!=index:continue
		for blocker: Array in attempt[1]:
			if int(blocker[0])==other:depth=maxi(depth,int(expanded[key]));break
	return depth


func _merge_groups(a: int,b: int) -> void:
	candidate_key_indexes.clear()
	var first: Dictionary=connections[a];var second: Dictionary=connections[b]
	var merged:={"legs":[],"junctions":{},"nodes":[],"edges":[]}
	for group: Dictionary in [first,second]:
		merged.legs.append_array(group.get("legs",[group]));merged.junctions.merge(group.get("junctions",{}));merged.edges.append_array(group.edges)
		for id: String in group.nodes:
			if not merged.nodes.has(id):merged.nodes.append(id)
	var options_a: Array=bank[a];var options_b: Array=bank[b];var kept:=[];var kept_bank:=[];var renumber:={}
	for i in connections.size():
		if i in [a,b]:continue
		renumber[i]=kept.size()
		kept.append(connections[i]);kept_bank.append(bank[i])
	connections=kept;bank=kept_bank;var index:=connections.size();connections.append(merged);bank.append([])
	_retain_unaffected_work(renumber)
	learned_cache={};conflicts={};blockers={};weights={};pair_weights={};merges+=1
	# Group indices and candidate domains have just changed. An assignment
	# from the previous partition does not name these new groups; retaining
	# it can silently combine unrelated packages in the joint finisher.
	best_prefix={}
	for x: Dictionary in options_a:
		for y: Dictionary in options_b:
			if _expired():return
			var view:=context.duplicate(true);_apply(view,index,x);_apply(view,index,y)
			recording_extra=x.get("extra",false) or y.get("extra",false)
			var added:=_record(index,view)
			if added and ((x.get("face_extra",false) and x.get("extra",false)) or (y.get("face_extra",false) and y.get("extra",false))):bank[index][-1]["face_extra"]=true
			recording_extra=false
	if debug_profile:print("ROUTE MERGED ",[a,b]," legs=",merged.legs.size()," inherited=",bank[index].size())


## Surviving packages and their immutable city context have not changed.
## Reindex their pair audits and retries instead of rebuilding them. Any
## context touching either merged group is discarded; the merged domain
## needs its own fresh search. Visibility also verifies its geometry hash.
func _retain_unaffected_work(renumber: Dictionary) -> void:
	var kept_cache:={}
	for pair: Vector4i in cache:
		if renumber.has(pair.x) and renumber.has(pair.z):kept_cache[Vector4i(renumber[pair.x],pair.y,renumber[pair.z],pair.w)]=cache[pair]
	cache=kept_cache
	var kept_expanded:={}
	for key: String in expanded:
		var old: Variant=JSON.parse_string(key)
		if not old is Array or old.size()!=2:continue
		var context_key:=_remap_context(int(old[0]),old[1],renumber)
		if not context_key.is_empty():kept_expanded[str(context_key)]=expanded[key]
	expanded=kept_expanded
	var kept_visibility:={}
	for key: String in visibility_work:
		var old: Variant=JSON.parse_string(key)
		if not old is Array:continue
		if old.size() in [6,7] and old[0] is String and old[0]=="fan":
			var id:=int(old[1])
			if renumber.has(id):kept_visibility[str(["fan",renumber[id],(old[2] as Array).map(func(value):return int(value)),int(old[3]),bool(old[4]),bool(old[5])]+([String(old[6])] if old.size()==7 else []))]=visibility_work[key]
		elif old.size()==4:
			var context_key:=_remap_context(int(old[0]),old[1],renumber)
			if not context_key.is_empty():kept_visibility[str(context_key+[bool(old[2]),bool(old[3])])]=visibility_work[key]
	visibility_work=kept_visibility


func _remap_context(index: int,neighbors: Array,renumber: Dictionary) -> Array:
	if not renumber.has(index):return []
	var next:=[]
	for pair: Array in neighbors:
		var other:=int(pair[0])
		if not renumber.has(other):return []
		next.append([int(renumber[other]),int(pair[1])])
	return [int(renumber[index]),next]


func _solve(domains: Array,assignment: Dictionary) -> Dictionary:
	if _expired():return {}
	if assignment.size()>best_prefix.size():best_prefix=assignment.duplicate()
	if assignment.size()==connections.size():return assignment
	var chosen:=-1
	for i in domains.size():
		if assignment.has(i):continue
		if domains[i].is_empty():conflicts[i]=int(conflicts.get(i,0))+1;return {}
		if chosen<0 or _domain_size(i,domains[i])<_domain_size(chosen,domains[chosen]) or _domain_size(i,domains[i])==_domain_size(chosen,domains[chosen]) and int(weights.get(i,0))>int(weights.get(chosen,0)):chosen=i
	for candidate: int in domains[chosen]:
		if _expired():return {}
		var next:=domains.duplicate(true);var valid:=true
		for i in domains.size():
			if _expired():return {}
			if i==chosen or assignment.has(i):continue
			next[i]=[]
			for option: int in domains[i]:
				if _expired():return {}
				if _compatible(chosen,candidate,i,option):next[i].append(option)
			if next[i].is_empty():
				conflicts[chosen]=int(conflicts.get(chosen,0))+1;conflicts[i]=int(conflicts.get(i,0))+1
				var prefix:=assignment.duplicate();prefix[chosen]=candidate
				_add_witness(i,prefix)
				if not domains[i].is_empty():prefix.erase(chosen);prefix[i]=domains[i][0];_add_witness(chosen,prefix)
				valid=false;break
		if not valid:continue
		var selected:=assignment.duplicate();selected[chosen]=candidate
		var found:=_solve(next,selected)
		if not found.is_empty():return found
	return {}


## The inspection candidate is not a result. Keep its construction pure:
## diagnostic inspection must not change conflict learning or future search.
func _finish_candidate(check_deadline:=false) -> Dictionary:
	var assignment:=best_prefix.duplicate()
	for i in connections.size():
		if check_deadline and _expired():return {}
		if assignment.has(i) or bank[i].is_empty():continue
		var chosen:=-1;var minimum:=1000000
		for option in bank[i].size():
			if check_deadline and _expired():return {}
			var cost:=0
			for other: int in assignment:
				if check_deadline and _expired():return {}
				if not _compatible(i,option,other,assignment[other],false):cost+=1
			if cost<minimum:minimum=cost;chosen=option
		assignment[i]=chosen
	var candidate:=source.duplicate(true)
	for i: int in assignment:_apply(candidate,i,bank[i][assignment[i]])
	return candidate


func _joint_finish(state: GameState) -> Dictionary:
	if _expired():return {}
	var candidate:=_finish_candidate(true)
	if candidate.is_empty() or _expired():return {}
	var q:=Quality.inspect(candidate)
	var defects: int=int(q.overlaps)*100+int(q.crossings)*10+int(q.foreign_hits)*10+q.close_nodes.size()*5
	if defects<finish_min_seen:
		finish_min_seen=defects
		if debug_profile:print("ROUTE JOINT CANDIDATE defects=",defects)
	if defects>300 or defects>finish_best or int(q.diagonals)>0 or int(q.outside)>0:return {}
	var key:=JSON.stringify([candidate.rings,candidate.traces])
	if finish_seen.has(key):return {}
	finish_seen[key]=true;finish_best=mini(finish_best,defects)
	var local_deadline:=mini(deadline,Time.get_ticks_msec()+[200,500,1000][finish_calls]);finish_calls+=1
	var diagnostics:={};var result:=Cities.try_joint_budgeted(candidate,local_deadline,diagnostics)
	if debug_profile:print("ROUTE JOINT FINISH defects=",defects," complete=",not result.is_empty()," diagnostics=",diagnostics)
	if result.is_empty() or _expired():return {}
	var score:=System.score(result)
	if not _valid(result) or not Zones.issues(result).is_empty() or not Quality.rendered_entry_issues(result,false).is_empty() or not Quality.topology_issues(result,state.graph).is_empty() or score[0]!=0 or score[1]!=0 or score[2]!=0:return {}
	if _expired():return {}
	return result


func _add_witness(index: int,assignment: Dictionary) -> void:
	var selected:={}
	for option in bank[index].size():
		for other: int in assignment:
			if not _compatible(index,option,other,assignment[other]):selected[other]=assignment[other];break
	var context_pairs:=[];var ids:=selected.keys();ids.sort()
	for other: int in ids:context_pairs.append([other,selected[other]])
	if not blockers.has(index):blockers[index]=[]
	if not blockers[index].has(context_pairs):blockers[index].append(context_pairs)


func _next_expansion() -> Array:
	var options:=conflicts.keys()
	for i in bank.size():
		if bank[i].is_empty() and not options.has(i):options.append(i);conflicts[i]=1000
	options.sort_custom(func(a,b):
		if _primary_bank_size(a)!=_primary_bank_size(b):return _primary_bank_size(a)<_primary_bank_size(b)
		return conflicts[a]>conflicts[b] if conflicts[a]!=conflicts[b] else a<b)
	for stage in 3:
		for i: int in options:
			for other: Array in blockers.get(i,[[]]):
				if int(expanded.get(str([i,other]),0))<=stage:return [i,other,stage]
	return []


## Forward checking stops at its first empty domain. Other independent
## empty pairs still need repair: otherwise one difficult fan can consume
## every retry while trivial conflicting roads are never even scheduled.
## Collect only proven empty pairs in the existing candidate bank. This
## does not reject a geometry outside that bank or relax any drawing rule.
func _collect_pair_conflicts() -> void:
	for a in bank.size():
		if bank[a].is_empty():continue
		for b in range(a+1,bank.size()):
			if _expired():return
			if bank[b].is_empty():continue
			var supported:=false
			for x in bank[a].size():
				for y in bank[b].size():
					if _expired():return
					if _compatible(a,x,b,y,false):supported=true;break
				if supported:break
			if supported:continue
			conflicts[a]=int(conflicts.get(a,0))+1;conflicts[b]=int(conflicts.get(b,0))+1
			_add_witness(a,{b:0});_add_witness(b,{a:0})


func _collect_single(index: int,blocker: Array=[]) -> void:
	var chain: Dictionary=connections[index];var view:=context.duplicate(true)
	for pair: Array in blocker:_apply(view,pair[0],bank[pair[0]][pair[1]])
	for id: String in chain.nodes:
		if source.rings.has(id) and not view.rings.has(id):view.rings[id]=source.rings[id].duplicate()
	for edge: int in chain.edges:view.traces[edge]=source.traces[edge].duplicate();view.trace_ends[edge]=source.trace_ends[edge].duplicate()
	view["terminal_pins"]={}
	view["terminal_windows"]={}
	var before: int=bank[index].size()
	var accept: Callable=func(candidate):
		if _valid(candidate) and Quality.rendered_entry_issues(candidate).is_empty():_record(index,candidate)
		return bank[index].size()>before or _expired()
	var phase:=Time.get_ticks_msec()
	# A historical face heuristic is not an entry constraint. Searching it
	# first can spend seconds rejecting detours before the free normal-face
	# search immediately finds a shorter legal whole connection.
	var simple_ms:=clampi((proposal_deadline-Time.get_ticks_msec())/2,50,600) if proposal_deadline>0 else 50
	if search_order==SearchOrder.DIRECT:simple_ms=maxi(0,proposal_deadline-Time.get_ticks_msec())
	var simple_deadline:=mini(deadline,Time.get_ticks_msec()+simple_ms)
	Chains.reroute(view,chain,{"left":0},true,accept,{},Callable(),2,false,Callable(),func():return _expired() or Time.get_ticks_msec()>=simple_deadline)
	# Construct an initially missing road with both proposal orders. Keep
	# the established route in the domain, then add the visible-cost choice
	# while this same proposal still has time. Global compatibility can
	# select either; changing the preferred route must not remove the old
	# feasible basis or perturb every later joint backtracking attempt.
	if before==0 and not bank[index].is_empty() and not _expired():
		recording_extra=true
		Chains.reroute(view,chain,{"left":0,"visible_rank":true},true,accept,{},Callable(),2,false,Callable(),func():return _expired())
		recording_extra=false
	if debug_profile:print("ROUTE PHASE ",index," free ",Time.get_ticks_msec()-phase)
	if bank[index].size()==before and not _expired():
		var placement_masks:={}
		var accept_path: Callable=func(path):
			var candidate:=Chains._place_path(view,chain,path,true,placement_masks,true,true,func():return _expired())
			if not candidate.is_empty() and _valid(candidate) and Quality.rendered_entry_issues(candidate).is_empty():_record(index,candidate)
			return bank[index].size()>before or _expired()
		if chain.nodes.size()>2:
			phase=Time.get_ticks_msec()
			# Wires can use a narrow straight passage even when a circle
			# cannot fit there. Reserve marker clearance at candidate turns
			# without inflating every straight segment to circle width.
			var family_deadline:=mini(mini(deadline,proposal_deadline if proposal_deadline>0 else deadline),Time.get_ticks_msec()+maxi(20,(mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)-Time.get_ticks_msec())/3))
			Visibility.route(view,chain,{}, {},accept_path,func():return _expired() or Time.get_ticks_msec()>=family_deadline,false,true,_visibility_resume(index,blocker,false,true))
			if debug_profile:print("ROUTE PHASE ",index," wide_corners ",Time.get_ticks_msec()-phase)
		var families: Array=[true,false] if chain.nodes.size()>2 else [false,true]
		for family in families.size():
			var wide: bool=families[family]
			if bank[index].size()>before or _expired():break
			phase=Time.get_ticks_msec()
			var family_deadline:=mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)
			if family==0:family_deadline=Time.get_ticks_msec()+maxi(20,(family_deadline-Time.get_ticks_msec())/2)
			Visibility.route(view,chain,{}, {},accept_path,func():return _expired() or Time.get_ticks_msec()>=family_deadline,wide,false,_visibility_resume(index,blocker,wide,false))
			if debug_profile:print("ROUTE PHASE ",index," visibility ",wide," ",Time.get_ticks_msec()-phase)
			if bank[index].size()>before or _expired():break

	if before>0 and bank[index].size()>before and int(expanded.get(str([index,blocker]),0))>0 and not _expired():
		if blocker.all(func(pair):return not connections[int(pair[0])].has("legs")) and _new_empty_pair(index,before):
			_collect_new_faces(index,view)


func _collect_new_faces(index:int,view:Dictionary)->void:
	var chain:Dictionary=connections[index];var used:={};var sample:=view.duplicate(true)
	for package:Dictionary in bank[index]:
		_apply(sample,index,package)
		for end in 2:
			var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var edge:int=chain.edges[0] if end==0 else chain.edges[-1]
			var side:=Quality.city_exit_side(sample,edge,id) if sample.sites.has(id) else Quality.ring_exit_side(sample,edge,id)
			used[[id,side]]=true
	var choices:=[]
	for end in 2:
		var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var other:String=chain.nodes[-1] if end==0 else chain.nodes[0]
		var towards:=Chains.Repair._node_rect(view,other).get_center()-Chains.Repair._node_rect(view,id).get_center()
		for side in 4:
			if not used.has([id,side]):choices.append([id,side,towards.dot(Vector2(Visibility.DIRECTIONS[side])),end])
	choices.sort_custom(func(a,b):return a[2]>b[2] if a[2]!=b[2] else (a[3]<b[3] if a[3]!=b[3] else a[1]<b[1]))
	var before:int=bank[index].size();recording_extra=true
	for choice:Array in choices:
		if _expired():break
		var local_deadline:=mini(deadline,Time.get_ticks_msec()+200)
		var expired:Callable=func():return _expired() or Time.get_ticks_msec()>=local_deadline
		var masks:={};var accept:Callable=func(path):
			if expired.call():return false
			var candidate:=Chains._place_path(view,chain,path,true,masks,true,true,expired)
			return not candidate.is_empty() and _record(index,candidate)
		Visibility.route(view,chain,{choice[0]:choice[1]}, {},accept,expired,false,true)
		if bank[index].size()>before:bank[index][-1]["face_extra"]=true;break
	recording_extra=false


## The geometry signature inside Visibility invalidates labels if the
## selected neighbouring package changes. Group merges clear the cache.
func _visibility_resume(index: int,blocker: Array,wide: bool,corners: bool) -> Dictionary:
	var key:=str([index,blocker,wide,corners])
	if not visibility_work.has(key):visibility_work[key]={"resume":true}
	return visibility_work[key]


func _fan_visibility_resume(index: int,order: Array,at: int,wide: bool,corners: bool,scope:Array=[]) -> Dictionary:
	# Scope moving fans by their junction pose and fixed gate plan. The
	# visibility geometry signature still invalidates changed obstacles or
	# earlier leg paths. Hash the binary scope: gate keys are [node,edge]
	# arrays and their debug string is not a JSON object we can reindex.
	var key:=str(["fan",index,order,at,wide,corners]+([var_to_bytes(scope).hex_encode().sha256_text()] if not scope.is_empty() else []))
	if not visibility_work.has(key):visibility_work[key]={"resume":true}
	# A later leg's bounded search is not a permanent geometric rejection
	# of this leg. Its deferred leaves must be eligible on the next slice.
	visibility_work[key]["retry_rejections"]=true
	visibility_work[key]["retry_epoch"]=fan_attempt_id
	return visibility_work[key]


## A group can contain several branching markers. Freezing all of them
## whenever their count exceeded one made those complete fans impossible
## to improve, even though their individual junctions were movable.
func _junction_placements(group: Dictionary) -> Array:
	var placements:=[{}]
	for id: String in group.junctions:placements[0][id]=Vector2i(source.rings[id][0],source.rings[id][1])
	var initial: Dictionary=placements[0]
	var supports:={}
	for id: String in group.junctions:
		var at: Vector2i=initial[id];var xs:={at.x:true};var ys:={at.y:true}
		for step in [8,16,24,32,48,64]:
			for axis in 2:
				var coords: Dictionary=xs if axis==0 else ys;coords[at[axis]-step]=true;coords[at[axis]+step]=true
		for city: String in source.sites:
			var box:=Chains.Repair._node_rect(source,city)
			if not box.grow(72).has_point(at):continue
			for axis in 2:
				var coords: Dictionary=xs if axis==0 else ys
				var reach:=Chains.Metrics.RADIUS+Chains.Metrics.RING_CITY_GAP
				var lead:=Quality.TraceGeometry.CITY_BEND_LEAD
				# Junctions can share an axis with the first legal bend of a
				# city lead while lying beyond its corner. Circle-clearance
				# supports alone miss that axis unless an arbitrary step hits it.
				for value in [int(box.position[axis])-reach-1,int(box.end[axis])+reach,int(box.position[axis])-lead,int(box.end[axis])+lead-1,floori(box.get_center()[axis])]:
					if abs(value-at[axis])<=72:coords[value]=true
				for value in [int(box.position[axis])-reach-1,int(box.end[axis])+reach,int(box.position[axis])-lead,int(box.end[axis])+lead-1]:
					var point:=at;point[axis]=value;var pose:=initial.duplicate();pose[id]=point;supports[str(pose)]=true
		for x: int in xs:
			for y: int in ys:
				var point:=Vector2i(x,y)
				if point!=at:
					var next:=initial.duplicate();next[id]=point;placements.append(next)
	if group.junctions.size()>1:
		for step in [8,16,24,32]:
			for axis in 2:
				for sign in [-1,1]:
					var together:=initial.duplicate();var apart:=initial.duplicate();var k:=0
					for id: String in group.junctions:
						var delta:=Vector2i.ZERO;delta[axis]=sign*step
						together[id]+=delta;apart[id]+=delta*(1 if k%2==0 else -1);k+=1
					placements.append(together);placements.append(apart)
	# Clearance/normal-lead supports change the available corridors.
	# Nearer arbitrary shifts can leave exactly the same obstruction in
	# place and consume every short retry before a useful support is tried.
	# Keep the original pose first, then supports, then the remaining grid.
	var ranked:=[]
	for pose: Dictionary in placements:
		var tier:=0 if pose==initial else (1 if supports.has(str(pose)) else 2);var distance:=0
		for id: String in initial:distance+=pose[id].distance_squared_to(initial[id])
		ranked.append([pose,tier,distance,ranked.size()])
	ranked.sort_custom(func(a,b):return a[1]<b[1] if a[1]!=b[1] else (a[2]<b[2] if a[2]!=b[2] else a[3]<b[3]))
	return ranked.map(func(item):return item[0])


## Backtrack whole legs inside a branch fan. Merely trying different leg
## orders still freezes the first route of each leg: a later failure must
## also be able to request another normal face/path for that earlier leg.
func _collect_legs(index: int,group: Dictionary,order: Array,at: int,view: Dictionary,until: int,gates: Dictionary={}) -> bool:
	if _expired() or Time.get_ticks_msec()>=until:return false
	if debug_profile:fan_profile[index].depth[at]=int(fan_profile[index].depth.get(at,0))+1
	if at==order.size():return _record(index,view)
	var committed_before: int=bank[index].size()
	var chain: Dictionary=group.legs[order[at]];var placed:=view.duplicate(true);var seen:={}
	for id: String in chain.nodes:
		if source.rings.has(id) and not placed.rings.has(id):placed.rings[id]=source.rings[id].duplicate()
	for edge: int in chain.edges:placed.traces[edge]=source.traces[edge].duplicate();placed.trace_ends[edge]=source.trace_ends[edge].duplicate()
	placed.terminal_windows={};placed.terminal_pins={}
	var sides:={}
	for end in 2:
		var id: String=chain.nodes[0] if end==0 else chain.nodes[-1];var edge: int=chain.edges[0] if end==0 else chain.edges[-1]
		if gates.has([id,edge]):sides[id]=gates[[id,edge]]
	var expired: Callable=func():return _expired() or Time.get_ticks_msec()>=until
	var accept: Callable=func(candidate):
		if expired.call():return false
		for id: String in sides:
			var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
			if Quality.ring_exit_side(candidate,edge,id)!=sides[id]:return false
		var paths:=[]
		for edge: int in chain.edges:paths.append(candidate.traces[edge])
		var coordinates:=[]
		for id: String in chain.nodes:
			if candidate.rings.has(id):coordinates.append(candidate.rings[id])
		var key:=str([paths,coordinates])
		if seen.has(key):return false
		seen[key]=true
		if not _valid(candidate) or not Quality.rendered_entry_issues(candidate,false).is_empty() or Entries.style_issues(candidate,chain)!=0 or System.local_score(candidate,chain)[0]!=0:return false
		if debug_profile:fan_profile[index].accepted[order[at]]=int(fan_profile[index].accepted.get(order[at],0))+1
		return _collect_legs(index,group,order,at+1,candidate,until,gates)
	var straight:=Chains.straight(placed,chain)
	if not straight.is_empty() and accept.call(straight):return true
	if bank[index].size()>committed_before:return true
	if expired.call():return false
	var simple_deadline:=mini(until,Time.get_ticks_msec()+maxi(20,(until-Time.get_ticks_msec())/2))
	var routed:=Chains.reroute(placed,chain,{"left":0},true,accept,sides,Callable(),2,false,Callable(),func():return expired.call() or Time.get_ticks_msec()>=simple_deadline)
	if not routed.is_empty() or bank[index].size()>committed_before:return true
	if expired.call():return false
	var masks:={};var accept_path: Callable=func(path):
		var candidate:=Chains._place_path(placed,chain,path,true,masks,true,true,expired)
		return not candidate.is_empty() and accept.call(candidate)
	var families: Array=[[false,true],[false,false],[true,false]] if chain.nodes.size()>2 else [[false,false],[true,false]]
	for family in families.size():
		if expired.call():return false
		var family_deadline:=mini(until,Time.get_ticks_msec()+maxi(20,(until-Time.get_ticks_msec())/(families.size()-family)))
		var scope:=[]
		if not group.junctions.is_empty():
			var pose:=[]
			for id:String in group.junctions:pose.append([id,placed.rings[id]])
			scope=[pose,gates]
		var work:=_fan_visibility_resume(index,order,at,families[family][0],families[family][1],scope)
		var path:=Visibility.route(placed,chain,sides,{},accept_path,func():return expired.call() or Time.get_ticks_msec()>=family_deadline,families[family][0],families[family][1],work)
		# A recursive acceptance can finish the entire group after this
		# ancestor's shorter family slice expired. Visibility correctly
		# refuses to accept a possibly interrupted local callback, but the
		# fully audited bank entry is already committed. Propagate that
		# success instead of enumerating more legs until the whole budget.
		if not path.is_empty() or bank[index].size()>committed_before:return true
	return false


func _collect(index: int,blocker: Array=[]) -> void:
	var group: Dictionary=connections[index]
	if not group.has("legs"):_collect_single(index,blocker);return
	fan_attempt_id+=1
	var base:=context.duplicate(true)
	for pair: Array in blocker:_apply(base,pair[0],bank[pair[0]][pair[1]])
	var placements:=_junction_placements(group)
	if debug_profile:fan_profile[index]={"poses":placements.size(),"legal_poses":0,"depth":{},"accepted":{}}
	var known_placements:=[];var known_keys:={}
	for package: Dictionary in bank[index]:
		var placement:={};var complete:=true
		for id: String in group.junctions:
			if not package.rings.has(id):complete=false;break
			placement[id]=Vector2i(package.rings[id][0],package.rings[id][1])
		var key:=str(placement)
		if complete and not known_keys.has(key):known_keys[key]=true;known_placements.append(placement)
	# Previously certified fan positions remain useful when neighbouring
	# roads change or two conflict groups merge. Do not bury those positions
	# under a fresh enumeration around an obsolete initial pose.
	for placement: Dictionary in placements:
		if not known_keys.has(str(placement)):known_placements.append(placement)
	placements=known_placements
	var priority:=range(group.legs.size())
	priority.sort_custom(func(a,b):
		var first: Dictionary=group.legs[a];var last: Dictionary=group.legs[b]
		if first.nodes.size()!=last.nodes.size():return first.nodes.size()<last.nodes.size()
		var a0:=Chains.Repair._node_rect(source,first.nodes[0]).get_center();var a1:=Chains.Repair._node_rect(source,first.nodes[-1]).get_center()
		var b0:=Chains.Repair._node_rect(source,last.nodes[0]).get_center();var b1:=Chains.Repair._node_rect(source,last.nodes[-1]).get_center()
		return a0.distance_squared_to(a1)<b0.distance_squared_to(b1))
	var orders: Array=preload("res://core/map/board_tile_packing.gd")._permutations(priority) if group.legs.size()<=4 else [priority]
	if group.legs.size()>4:
		orders=[]
		for first in group.legs.size():
			var order:=[]
			for k in group.legs.size():order.append(priority[(first+k)%group.legs.size()])
			orders.append(order);var reverse:=order.duplicate();reverse.reverse();orders.append(reverse)
	if search_order==SearchOrder.BALANCED:
		# Explore new branch positions before exhausting every permutation
		# at the first pose. Otherwise every larger retry restarts at that
		# same blocked pose and the movable junction never actually moves.
		var remaining:=mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)-Time.get_ticks_msec()
		var trial_ms:=clampi(remaining/10,80,180)
		# A merged set of ordinary roads has one placement, not a cloud
		# of junction poses. Divide its actual allowance among leg orders.
		# The old 180ms ceiling restarted a 215ms feasible Council pair
		# forever, even when the retry had 700/1800ms available.
		if group.junctions.is_empty():trial_ms=maxi(1,remaining/maxi(1,orders.size()))
		# Rebuild already assigns distinct planar junction gates. An empty
		# fan used to discard them and greedily occupy the wrong face with
		# its first short leg. Try that existing complete gate plan first;
		# On retries reserve half the allowance for unconstrained search.
		# A short first attempt may just have run out of time, while replaying
		# the plan for the entire larger allowance would starve the fallback.
		var gates:=_junction_gate_plan(group) if bank[index].is_empty() else {}
		if not gates.is_empty():
			var hint_deadline:=mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)
			if expanded.has(str([index,blocker])):hint_deadline=mini(hint_deadline,Time.get_ticks_msec()+maxi(1,remaining/2))
			for placement: Dictionary in placements:
				if _expired():return
				if Time.get_ticks_msec()>=hint_deadline:break
				var view:=base.duplicate(true)
				for id: String in placement:view.rings[id]=[placement[id].x,placement[id].y]
				if not _valid(view):continue
				if not _junction_gates_clear(group,view,gates):continue
				if debug_profile:fan_profile[index].legal_poses+=1
				if _collect_legs(index,group,priority,0,view,mini(Time.get_ticks_msec()+trial_ms,hint_deadline),gates):return
		for order: Array in orders:
			for placement: Dictionary in placements:
				if _expired():return
				var view:=base.duplicate(true)
				for id: String in placement:view.rings[id]=[placement[id].x,placement[id].y]
				if not _valid(view):continue
				if debug_profile:fan_profile[index].legal_poses+=1
				var attempt_ms:=trial_ms
				# An already certified pose can need a longer detour around a
				# new neighbour. Growing the proposal but keeping every trial
				# below 180ms can interrupt that same feasible search forever.
				# Give its first order half this retry; retain the other half
				# for alternative poses/orders within the unchanged deadline.
				if not group.junctions.is_empty() and not bank[index].is_empty() and expanded.has(str([index,blocker])) and order==orders[0] and placement==placements[0]:
					attempt_ms=maxi(attempt_ms,(mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)-Time.get_ticks_msec())/2)
				if _collect_legs(index,group,order,0,view,mini(Time.get_ticks_msec()+attempt_ms,mini(deadline,proposal_deadline if proposal_deadline>0 else deadline))):return
		return
	for placement: Dictionary in placements:
		if _expired():return
		var view:=base.duplicate(true)
		for id: String in placement:view.rings[id]=[placement[id].x,placement[id].y]
		if not _valid(view):continue
		if debug_profile:fan_profile[index].legal_poses+=1
		for order: Array in orders:
			var placed:=view.duplicate(true);var complete:=true
			for leg_index: int in order:
				if _expired():return
				var chain: Dictionary=group.legs[leg_index]
				for id: String in chain.nodes:
					if source.rings.has(id) and not placed.rings.has(id):placed.rings[id]=source.rings[id].duplicate()
				for edge: int in chain.edges:placed.traces[edge]=source.traces[edge].duplicate();placed.trace_ends[edge]=source.trace_ends[edge].duplicate()
				placed.terminal_windows={};placed.terminal_pins={}
				var accept: Callable=func(candidate):return _valid(candidate) and Quality.rendered_entry_issues(candidate,false).is_empty() and Entries.style_issues(candidate,chain)==0 and System.local_score(candidate,chain)[0]==0
				var next:=Chains.straight(placed,chain)
				if not next.is_empty() and not accept.call(next):next={}
				if next.is_empty():
					var simple_ms:=clampi((proposal_deadline-Time.get_ticks_msec())/2,50,600) if proposal_deadline>0 else 50
					if search_order==SearchOrder.DIRECT:simple_ms=maxi(0,proposal_deadline-Time.get_ticks_msec())
					var simple_deadline:=mini(deadline,Time.get_ticks_msec()+simple_ms)
					next=Chains.reroute(placed,chain,{"left":0},true,accept,{},Callable(),2,false,Callable(),func():return _expired() or Time.get_ticks_msec()>=simple_deadline)
				if next.is_empty() and not _expired():
					var answer: Array=[{}];var masks:={}
					var accept_path: Callable=func(path):
						var candidate:=Chains._place_path(placed,chain,path,true,masks,true,true,func():return _expired())
						if candidate.is_empty() or not accept.call(candidate):return false
						answer[0]=candidate;return true
					if chain.nodes.size()>2 and search_order!=SearchOrder.DIRECT:
						var family_deadline:=Time.get_ticks_msec()+maxi(20,(mini(deadline,proposal_deadline if proposal_deadline>0 else deadline)-Time.get_ticks_msec())/3)
						Visibility.route(placed,chain,{}, {},accept_path,func():return _expired() or Time.get_ticks_msec()>=family_deadline,false,true)
					if answer[0].is_empty() and not _expired():Visibility.route(placed,chain,{}, {},accept_path,func():return _expired())
					next=answer[0]
				if next.is_empty():complete=false;break
				placed=next
			if complete and _record(index,placed):return


func _junction_gate_plan(group: Dictionary) -> Dictionary:
	var gates:={};var used:={}
	var planned:={}
	for gate: Array in source.get("junction_gate_plan",[]):planned[[String(gate[0]),int(gate[1])]]=int(gate[2])
	for leg: Dictionary in group.legs:
		for end in 2:
			var id: String=leg.nodes[0] if end==0 else leg.nodes[-1]
			if not group.junctions.has(id):continue
			var edge: int=leg.edges[0] if end==0 else leg.edges[-1]
			var face: int=planned.get([id,edge],Quality.ring_exit_side(source,edge,id))
			if face<0 or int(used.get(id,0))&(1<<face):return {}
			used[id]=int(used.get(id,0))|(1<<face);gates[[id,edge]]=face
	# A three-leg junction has a free side: its old omitted face is not a
	# routing constraint. Keep that choice in the free search; the initial
	# gate-plan attempt is useful only when all four sides are occupied.
	for mask: int in used.values():
		if mask!=15:return {}
	return gates


## A fixed gate cannot bend before its mandatory normal lead has cleared
## the circle. Reject city/corner collisions on that lead before spending
## a whole fan trial on an impossible placement. Free gate search remains
## available and has no such source-plan restriction.
func _junction_gates_clear(group: Dictionary,view: Dictionary,gates: Dictionary) -> bool:
	for leg: Dictionary in group.legs:
		for end in 2:
			var id: String=leg.nodes[0] if end==0 else leg.nodes[-1]
			var edge: int=leg.edges[0] if end==0 else leg.edges[-1]
			if not gates.has([id,edge]):continue
			var side: int=gates[[id,edge]];var at: Array=view.rings[id]
			var target: String=leg.nodes[-1] if end==0 else leg.nodes[0]
			if not Joint._junction_lead_clear(view,Vector2(at[0],at[1]),Visibility.DIRECTIONS[side],target):return false
	return true

func _domain_size(index:int,options:Array)->int:
	# Derived visible-cost alternatives remain searchable, but do not make
	# a previously constrained road appear easier in the MRV ordering.
	var count:=0
	for option:int in options:
		if not bank[index][option].get("extra",false):count+=1
	return count
func _primary_bank_size(index:int)->int:
	var count:=0
	for package:Dictionary in bank[index]:
		if not package.get("extra",false):count+=1
	return count


## Broaden a normal road's face choices only when its new detour removes
## an existing independent pair support. These are geometric oracle reads,
## never learned failures or a substitute for the full-board solver.
func _new_empty_pair(index:int,before:int)->bool:
	for other in bank.size():
		if _expired():return false
		if other==index or bank[other].is_empty():continue
		var new_supported:=false
		for option in bank[other].size():
			if _compatible(index,before,other,option,false):new_supported=true;break
		if new_supported:continue
		for old in before:
			for option in bank[other].size():
				if _expired():return false
				if _compatible(index,old,other,option,false):return true
	return false


## Supplementary port choices may solve the board, but failed supplementary
## branches must not replace the ordinary solver's conflict witnesses or
## learned repair priorities. Preserve its partial board as a fallback too.
func _solve_with_extensions(domains:Array)->Dictionary:
	var ordinary:=[];var have_extension:=false
	for index in domains.size():
		var choices:=[]
		for option:int in domains[index]:
			var package:Dictionary=bank[index][option]
			if package.get("face_extra",false) and package.get("extra",false):have_extension=true
			else:choices.append(option)
		ordinary.append(choices)
	var answer:=_solve(ordinary,{})
	if not answer.is_empty() or not have_extension or _expired():return answer
	var saved_conflicts:=conflicts.duplicate(true);var saved_blockers:=blockers.duplicate(true);var saved_prefix:=best_prefix.duplicate()
	best_prefix={};extension_trial=true
	answer=_solve(domains,{})
	extension_trial=false
	if not answer.is_empty():return answer
	conflicts=saved_conflicts;blockers=saved_blockers
	if _expired():best_prefix=saved_prefix;return {}
	var extended_prefix:=best_prefix.duplicate()
	var extended:=_finish_candidate(true)
	best_prefix=saved_prefix
	var original:=_finish_candidate(true)
	if not extended.is_empty() and not original.is_empty() and not _expired():
		var a:=Quality.inspect(extended);var b:=Quality.inspect(original)
		var a_defects:int=int(a.overlaps)*100+int(a.crossings)*10+int(a.foreign_hits)*10+a.close_nodes.size()*5
		var b_defects:int=int(b.overlaps)*100+int(b.crossings)*10+int(b.foreign_hits)*10+b.close_nodes.size()*5
		if a_defects<b_defects:best_prefix=extended_prefix
	return {}
