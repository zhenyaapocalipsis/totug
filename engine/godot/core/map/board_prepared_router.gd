extends 'res://core/map/board_frame_router.gd'
# Reuse the current whole-frame search with immutable prepared city frames.
# No native rule or original router file is changed.
const PARENT_SHA='3c4c1ecd2158b712dfcbf96913d882de6377ef7e6cf4425edd68016c4d67d18c'
var timings:Dictionary={}

func build_prepared(state: GameState,prepared_seed: Dictionary,budget_ms:=30000) -> Dictionary:
	var started:=Time.get_ticks_msec();deadline=started+budget_ms
	timings={};var phase_started:int=Time.get_ticks_msec()
	bank=[];expanded={};cache={};conflicts={};blockers={};checks=0;weights={};proposal_deadline=0;pair_weights={};merges=0
	best_prefix={};finish_seen={};finish_calls=0;finish_best=1000000;finish_min_seen=1000000
	learned_cache={}
	fan_profile={}
	visibility_work={}
	fan_attempt_id=0;recording_extra=false;extension_trial=false
	if _expired():return {"complete":false,"reason":"deadline","ms":Time.get_ticks_msec()-started}
	var selected:Dictionary={'complete':true,'drawing':prepared_seed}
	if not selected.complete:return {"complete":false,"reason":"frame_"+selected.reason,"ms":Time.get_ticks_msec()-started}
	if _expired():return {"complete":false,"reason":"deadline","ms":Time.get_ticks_msec()-started}
	# The legacy seed planner has four cardinal direction slots and cannot
	# rebuild a retained degree-five C8 fan. Keep its audited prepared fan.
	var has_fifth:bool=false
	for node:String in prepared_seed.get("short_diagonal_ring_nodes",[]):
		var degree:int=0
		for ends:Array in prepared_seed.trace_ends:
			if ends.has(node):degree+=1
		if degree==5:has_fifth=true
	source=prepared_seed.duplicate(true) if has_fifth else Joint.rebuild_connections(selected.drawing,true,0,{},0,{},Joint.CityPortsMode.FREE,func():return _expired())
	timings.initial_routes=Time.get_ticks_msec()-phase_started;phase_started=Time.get_ticks_msec()
	if _expired():return {"complete":false,"reason":"deadline","ms":Time.get_ticks_msec()-started}
	connections=Groups.split(source);context=source.duplicate(true)
	for chain: Dictionary in connections:Chains._hide(context,chain)
	context.rings.clear()
	for key: String in ["column_axes","column_by_hex","column_anchors","edge_sites","boundary_rows","fixed_sites","tile_zones","tile_cells","zone_grid","row_by_hex","row_axes"]:context.erase(key)
	context.grid=false;context.city_trace_gap=2;context.parallel_trace_gap=2;context.ring_gap=4;context.ring_city_gap=4;context.ring_trace_gap=Chains.Metrics.RING_TRACE_GAP
	if not _valid(context):return {"complete":false,"reason":"context","ms":Time.get_ticks_msec()-started}
	for i in connections.size():
		bank.append([]);_record(i,source);_record(i,selected.drawing)
	timings.initial_packages=Time.get_ticks_msec()-phase_started;phase_started=Time.get_ticks_msec()
	# The plane rotation's city-face assignment and the unconstrained
	# normal-face search offer complementary complete-connection choices.
	# Harvest only individually certified groups from the extra seed; it
	# cannot publish a partly constructed board or change any city frame.
	var seed_deadline:=mini(deadline,started+2500)
	if extra_port_seed and not has_fifth and Time.get_ticks_msec()<seed_deadline:
		var planned:=Joint.rebuild_connections(selected.drawing,true,0,{},0,{},Joint.CityPortsMode.PLANNED,func():return Time.get_ticks_msec()>=seed_deadline)
		for i in connections.size():_record(i,planned)
	timings.planned_seed=Time.get_ticks_msec()-phase_started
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
		if rounds>=next_merge and merges<8:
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
		if expansion.is_empty():
			var pair:=_merge_choice()
			if pair.x>=0 and merges<8:
				_merge_groups(pair.x,pair.y);rounds+=1;continue
			break
		var chosen: int=expansion[0];var blocker: Array=expansion[1];var stage: int=expansion[2]
		var before: int=bank[chosen].size();proposal_deadline=mini(deadline,Time.get_ticks_msec()+[500,2000,8000][stage])
		_collect(chosen,blocker)
		if bank[chosen].size()==before and stage>=1:next_merge=mini(next_merge,rounds+1)
		# Finding one legal connection is not exhaustive enumeration of this
		# obstacle context. The same context may need a second route shape
		# to coexist with a later neighbour. Revisit it in the next fair round
		# instead of permanently sealing its domain after the first success.
		proposal_deadline=0;expanded[str([chosen,blocker])]=3 if search_order==SearchOrder.DIRECT and bank[chosen].size()>before else stage+1;rounds+=1
	return {"complete":false,"reason":"deadline" if _expired() else "no_candidate","ms":Time.get_ticks_msec()-started,"expansions":rounds,"pair_checks":checks,"merges":merges}

# A forward-checking failure need name only one of two incompatible groups.
# Merge on an actual empty compatibility relation, rather than requiring
# both groups to appear in that last diagnostic set. Prefer small clusters.
func _merge_choice()->Vector2i:
	var best:=Vector2i(-1,-1);var best_size:int=100000
	for pair:Vector2i in pair_weights:
		var size:int=connections[pair.x].get("legs",[connections[pair.x]]).size()+connections[pair.y].get("legs",[connections[pair.y]]).size()
		if size>10 or size>=best_size:continue
		var supported:bool=false
		for x:int in bank[pair.x].size():
			for y:int in bank[pair.y].size():
				if _compatible(pair.x,x,pair.y,y,false):supported=true;break
			if supported:break
		if not supported:best=pair;best_size=size
	return best

func _next_expansion()->Array:
	for i:int in bank.size():
		if bank[i].is_empty() and blockers.get(i,[]).is_empty():blockers[i]=[[]]
	return super._next_expansion()

func _collect(index:int,blocker:Array=[]) -> void:
	var at:int=Time.get_ticks_msec();super._collect(index,blocker)
	timings.collect=int(timings.get("collect",0))+Time.get_ticks_msec()-at

func _joint_finish(state:GameState)->Dictionary:
	var at:int=Time.get_ticks_msec();var answer:Dictionary=super._joint_finish(state)
	timings.joint_finish=int(timings.get("joint_finish",0))+Time.get_ticks_msec()-at
	return answer

func _solve_with_extensions(domains:Array)->Dictionary:
	var at:int=Time.get_ticks_msec();var answer:Dictionary=super._solve_with_extensions(domains)
	timings.solve=int(timings.get("solve",0))+Time.get_ticks_msec()-at
	return answer
