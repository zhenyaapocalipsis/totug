extends RefCounted
const Base=preload("res://core/map/constructor/boundary_router.gd")
const Compatibility=preload("res://core/map/constructor/joint_compatibility.gd")
const Visibility=preload("res://core/map/constructor/visibility_complete.gd")
const Router=Base.Router
const FOREVER:int=9223372036854775807
var base:=Base.new()
var solver:=Compatibility.new()
var proposals:int=0
var exhausted_contexts:Dictionary={}
var face_trials:Dictionary={}
var core_started:int=0
var core_rounds:int=0

## Persistent complete-connection domains and simultaneous compatibility
## solving. A new alternative supplements an earlier legal route; a later
## conflict never discards the earlier choice or freezes it permanently.
func build(state:GameState)->Dictionary:
	var began:int=Time.get_ticks_msec();base.unlimited_time=true;base.deadline=FOREVER
	var prepared:Dictionary=base.assembler.prepare(state,FOREVER,true)
	if not prepared.complete:return {"complete":false,"reason":prepared.reason}
	var assignments:Array=base.assembler.assignments(1)
	if assignments.is_empty():
		prepared=base.assembler.prepare(state,FOREVER,true,true)
		if not prepared.complete:return {"complete":false,"reason":prepared.reason}
		assignments=base.assembler.assignments(1)
	if assignments.is_empty():return {"complete":false,"reason":"incompatible_cores"}
	base.chains=base.assembler.boundary_chains;base.original_ends=base.assembler.original_ends
	var seen:Dictionary={base._assignment_key(assignments[0]):true};var active:Array=[];var attempts:Array=[];var started:int=0;var total_proposals:int=0
	# Keep two complete search states live, rather than exhausting every
	# pin variation of one frozen module selection before trying another.
	# This is a memory/work scheduler, not a time or search cutoff: pending
	# assignments and all successful route alternatives remain available.
	while not assignments.is_empty() or not active.is_empty():
		if active.size()<2 and not assignments.is_empty():
			var assignment:Dictionary=assignments.pop_front();var worker:RefCounted=get_script().new()
			worker.base.assembler=base.assembler;worker.base.chains=base.chains;worker.base.original_ends=base.original_ends;worker.base.unlimited_time=true;worker.base.deadline=FOREVER
			active.append({"assignment":assignment,"core":base.assembler.drawing_for(assignment),"worker":worker});started+=1
		var job:Dictionary=active.pop_front();var worker:RefCounted=job.worker;var before:int=worker.proposals
		var result:Dictionary=worker._build_core(state,job.core,true);total_proposals+=worker.proposals-before
		if result.complete:
			base=worker.base;solver=worker.solver;result.ms=Time.get_ticks_msec()-began;result.module_assignments=started;result.modules_discovered=seen.size();result.total_proposals=total_proposals;return result
		var witnesses:Array=result.get("empty_domains",[]).duplicate()
		if result.get("pending",false):witnesses.append(int(result.conflict))
		elif witnesses.is_empty():witnesses=worker.solver.conflicts.keys()
		for index:int in witnesses:
			var alternatives:Array=[];base._alternative_modules(job.assignment,index,alternatives,seen)
			for alternative:Dictionary in alternatives:
				var key:String=base._assignment_key(alternative)
				if seen.has(key):continue
				seen[key]=true;assignments.append(alternative)
		if result.get("pending",false):active.append(job)
		else:attempts.append({"module_choices":job.core.module_choices,"reason":result.reason,"empty_domains":result.get("empty_domains",[])})
	# Exhaustion of these candidate families is not an impossibility proof.
	# Reuse the existing coherent whole-connection search and rip-up repair
	# before rejecting the board. It builds from the same native state and
	# module library, never from a saved seed drawing, and keeps every hard
	# geometry/topology audit. Successful joint searches are unchanged.
	var recovery:=Base.new();var recovered:Dictionary=recovery.build(state,0)
	if recovered.complete:
		base=recovery;recovered.ms=Time.get_ticks_msec()-began;recovered.module_assignments=started+int(recovered.get("assignments",0));recovered.time_limit_ms=null
		recovered.joint_frontier_exhausted=true;recovered.joint_module_assignments=started
		return recovered
	return {"complete":false,"reason":"joint_and_whole_connection_frontiers","recovery_reason":recovered.get("reason","unknown"),"ms":Time.get_ticks_msec()-began,"module_assignments":started,"attempts":attempts}

func _build_core(state:GameState,core:Dictionary,one_step:bool=false)->Dictionary:
	if core_started==0:
		core_started=Time.get_ticks_msec();core.node_rotation={};core.normal_city_entries=true;solver.context=core;solver.source=core.duplicate(true);solver.deadline=FOREVER;solver.connections=base.chains
		for chain:Dictionary in base.chains:solver.source=base._restore(solver.source,chain);solver.bank.append([])
		for index:int in base.chains.size():
			_collect(index,[]);print("JOINT DOMAIN ",index+1,"/",base.chains.size()," choices=",solver.bank[index].size())
		var empty_domains:Array=[]
		for index:int in base.chains.size():
			if solver.bank[index].is_empty():empty_domains.append(index)
		# No amount of moving unrelated roads can fill an empty domain
		# against this immutable core. Revise the responsible module shape.
		if not empty_domains.is_empty():return {"complete":false,"reason":"joint_empty_core_domain","empty_domains":empty_domains}
	var began:int=core_started;var rounds:int=core_rounds
	while true:
		solver.conflicts={};solver.blockers={};solver.best_prefix={}
		var domains:Array=solver.bank.map(func(options):return range(options.size()));var answer:Dictionary=solver._solve(domains,{})
		if not answer.is_empty():
			var s:Dictionary=core.duplicate(true)
			for index:int in answer:solver._apply(s,index,solver.bank[index][answer[index]])
			var score:Array=Router.System.score(s);var valid:bool=s.sites==core.sites and s.trace_ends==base.original_ends and Router.new()._valid(s) and Router.Quality.rendered_entry_issues(s,false).is_empty() and Router.Quality.topology_issues(s,state.graph).is_empty() and score.slice(0,3)==[0,0,0]
			if not valid:return {"complete":false,"reason":"joint_final_audit","score":score}
			s.printed_rotation_required=false;s.grid_routed=true;s.frame_seed_only=false;s.system_routing={"complete":true,"after":score};s.joint_boundary={"complete":true,"rounds":rounds,"choices":solver.bank.map(func(options):return options.size())}
			return {"complete":true,"drawing":s,"ms":Time.get_ticks_msec()-began,"score":score,"rounds":rounds,"choices":solver.bank.map(func(options):return options.size()),"pair_checks":solver.checks,"proposals":proposals,"time_limit_ms":null}
		solver._collect_pair_conflicts();_conflict_closure();var expansion:Array=_next_domain_expansion()
		if expansion.is_empty():return {"complete":false,"reason":"joint_candidate_frontier","ms":Time.get_ticks_msec()-began,"rounds":rounds,"choices":solver.bank.map(func(options):return options.size()),"conflicts":solver.conflicts}
		var index:int=expansion[0];var blockers:Array=expansion[1];var before:int=solver.bank[index].size();_collect(index,blockers)
		# Retain a successful context but share work fairly with the other
		# conflict witnesses. Resetting its count to zero starved later
		# contexts while enumerating tiny variations of the same route.
		var context_key:String=str([index,blockers])
		solver.expanded[context_key]=int(solver.expanded.get(context_key,0))+1
		if solver.bank[index].size()==before:exhausted_contexts[context_key]=true
		rounds+=1
		core_rounds=rounds
		print("JOINT EXPAND ",rounds," road=",index," blockers=",blockers," choices=",before," -> ",solver.bank[index].size()," assigned=",solver.best_prefix.size(),"/",base.chains.size())
		if one_step:return {"complete":false,"pending":true,"conflict":index,"rounds":rounds}
	return {}

func _next_domain_expansion()->Array:
	var choices:Array=[]
	for index:int in solver.conflicts:
		for context:Array in solver.blockers.get(index,[[]]):
			var key:String=str([index,context])
			if exhausted_contexts.has(key):continue
			choices.append({"index":index,"context":context,"attempts":int(solver.expanded.get(key,0)),"size":solver.bank[index].size(),"weight":int(solver.conflicts[index])})
	choices.sort_custom(func(a,b):
		if a.attempts!=b.attempts:return a.attempts<b.attempts
		if a.size!=b.size:return a.size<b.size
		if a.weight!=b.weight:return a.weight>b.weight
		if a.index!=b.index:return a.index<b.index
		return str(a.context)<str(b.context))
	return [] if choices.is_empty() else [choices[0].index,choices[0].context]

func _conflict_closure()->void:
	# A failed pair can be forced by an earlier third road. Include the
	# actual blocking choices in the repair set instead of endlessly moving
	# only the last two victims while freezing their common obstruction.
	var queue:Array=solver.conflicts.keys();var seen:Dictionary={}
	while not queue.is_empty():
		var index:int=queue.pop_front()
		if seen.has(index):continue
		seen[index]=true
		for context:Array in solver.blockers.get(index,[]).duplicate(true):
			for pair:Array in context:
				var other:int=int(pair[0]);solver.conflicts[other]=int(solver.conflicts.get(other,0))+1
				if not solver.bank[index].is_empty():solver._add_witness(other,{index:0})
				if not seen.has(other):queue.append(other)

func _collect(index:int,blockers:Array)->void:
	proposals+=1;var chain:Dictionary=base.chains[index];var view:Dictionary=solver.context.duplicate(true)
	for pair:Array in blockers:solver._apply(view,int(pair[0]),solver.bank[int(pair[0])][int(pair[1])])
	view=base._restore(view,chain)
	# A disconnected free-space component cannot be repaired by adding
	# more bends to this one road. Reuse the same necessary connectivity
	# proof already audited against complete boards, before constructing
	# the much larger two/three-bend candidate families.
	var clearance_view:Dictionary=view.duplicate(true);Router.Chains._hide(clearance_view,chain)
	if not Router.new()._valid(clearance_view) or not base._future_space(clearance_view,[index],FOREVER):return
	# Repeated pin shifts on the same pair of terminal faces can starve
	# a different embedding of the whole road. Prefer unused legal face
	# pairs once the bank already contains alternatives; retain the free
	# search afterwards, so no face or fine pin variation is forbidden.
	if solver.bank[index].size()>=2:
		var used:Dictionary={}
		for package:Dictionary in solver.bank[index]:
			var probe:Dictionary=solver.context.duplicate(true);solver._apply(probe,index,package)
			var faces:Array=[]
			for end:int in 2:
				var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var edge:int=int(chain.edges[0] if end==0 else chain.edges[-1])
				faces.append(Router.Quality.city_exit_side(probe,edge,id) if probe.sites.has(id) else Router.Quality.ring_exit_side(probe,edge,id))
			used[str(faces)]=true
		var endpoint_view:Dictionary=view.duplicate(false);endpoint_view.external_contract={"nodes":{chain.nodes[0]:{"windows":[]},chain.nodes[-1]:{"windows":[]}}};Base.Parameters.refresh_contract(endpoint_view)
		var available:Dictionary=Base.Interfaces.available(endpoint_view,endpoint_view.external_contract.nodes);var plans:Array=[];var seen:Dictionary={}
		for first:Dictionary in available[chain.nodes[0]].windows:
			for last:Dictionary in available[chain.nodes[-1]].windows:
				var pair:Array=[int(first.side),int(last.side)];var key:String=str([index,blockers,pair])
				if used.has(str(pair)) or seen.has(key) or face_trials.has(key):continue
				seen[key]=true;plans.append({"faces":pair,"key":key})
		for plan:Dictionary in plans:
			face_trials[plan.key]=true;var before:int=solver.bank[index].size()
			_generate(view,index,{chain.nodes[0]:plan.faces[0],chain.nodes[-1]:plan.faces[1]})
			if solver.bank[index].size()>before:return
	_generate(view,index,{})

func _generate(view:Dictionary,index:int,sides:Dictionary)->void:
	var chain:Dictionary=base.chains[index]
	var accept:Callable=func(candidate):
		if not Router.new()._valid(candidate) or not Router.Quality.rendered_entry_issues(candidate,false).is_empty() or Router.System.local_score(candidate,chain)[0]!=0 or Router.Entries.style_issues(candidate,chain)!=0:return false
		for id:String in sides:
			var edge:int=int(chain.edges[0] if id==chain.nodes[0] else chain.edges[-1]);var face:int=Router.Quality.city_exit_side(candidate,edge,id) if candidate.sites.has(id) else Router.Quality.ring_exit_side(candidate,edge,id)
			if face!=int(sides[id]):return false
		return solver._record(index,candidate)
	for bias:Vector2 in [Vector2.ZERO,Vector2(-1,-1),Vector2(1,1)]:
		var straight:Dictionary=Router.Chains.straight(view,chain,bias)
		if not straight.is_empty() and accept.call(straight):return
	var a:Rect2=Router.Chains.Repair._node_rect(view,chain.nodes[0]);var b:Rect2=Router.Chains.Repair._node_rect(view,chain.nodes[-1]);var rank:Callable=func(path):return Router.Chains.visible_shape(path,a,b,view.sites.has(chain.nodes[0]),view.sites.has(chain.nodes[-1]))
	var before:int=solver.bank[index].size()
	Router.Chains.reroute(view,chain,{"left":0},true,accept,sides,Callable(),1,false,rank)
	if solver.bank[index].size()>before:return
	var masks:Dictionary={};var accept_path:Callable=func(path):
		var candidate:Dictionary=Router.Chains._place_path(view,chain,path,true,masks,true,true)
		return not candidate.is_empty() and accept.call(candidate)
	Visibility.route(view,chain,sides, {},accept_path,Callable(),false,true)
	if solver.bank[index].size()>before:return
	# A cheap one-pixel stair can dominate every label of a visibility
	# state, then fail marker/rounding checks. The independent two-bend
	# corridor family retains the wider legal stair instead of mistaking
	# those rejected shortest labels for exhaustion of physical routes.
	Router.Chains.reroute(view,chain,{"left":0},true,accept,sides,Callable(),2)
	if solver.bank[index].size()>before:return
	# A shortest label per lattice state does not enumerate every route
	# rejected by the later ordered-marker audit. Search the independent
	# three-bend normal-entry family before declaring this domain empty.
	var endpoint_view:Dictionary=view.duplicate(false)
	endpoint_view.external_contract={"nodes":{chain.nodes[0]:{"windows":[]},chain.nodes[-1]:{"windows":[]}}}
	Base.Parameters.refresh_contract(endpoint_view)
	var available:Dictionary=Base.Interfaces.available(endpoint_view,endpoint_view.external_contract.nodes)
	for id:String in sides:available[id].windows=available[id].windows.filter(func(window):return int(window.side)==int(sides[id]))
	Base.Doglegs.route(view,chain,available,accept,FOREVER)
