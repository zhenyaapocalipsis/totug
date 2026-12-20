extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")

## Repair a nearly complete board as a small fan. Keep all remote compiled
## cores and accepted roads; remove one competing whole connection, place
## the missing connections first, then rebuild the removed connection.
static func run(builder:RefCounted,source:Dictionary,until:int,diagnostics:Dictionary={})->Dictionary:
	var missing:Array=[]
	for index:int in builder.chains.size():
		var edge:int=builder.chains[index].edges[0]
		if source.trace_ends[edge].size()!=2:missing.append(index)
	if missing.is_empty():return source
	if missing.size()>4:return {}
	var old_priority:Dictionary=builder.priority.duplicate();var old_attempt:int=builder.attempt_deadline;var nearby:Array=[];var terminals:Dictionary={};var area:=Rect2();var first:=true
	for index:int in missing:
		for id:String in [builder.chains[index].nodes[0],builder.chains[index].nodes[-1]]:
			terminals[id]=true;var box:Rect2=Router.Chains.Repair._node_rect(source,id);area=box if first else area.merge(box);first=false
	for index:int in builder.chains.size():
		if missing.has(index):continue
		var chain:Dictionary=builder.chains[index];var shared:bool=terminals.has(chain.nodes[0]) or terminals.has(chain.nodes[-1]);var close:=false
		for edge:int in chain.edges:
			var path:Array=source.traces[edge]
			for k:int in range(0,path.size()-2,2):
				var bounds:=Rect2(Vector2(path[k],path[k+1]),Vector2.ONE).expand(Vector2(path[k+2],path[k+3]))
				if area.grow(16).intersects(bounds):close=true;break
		nearby.append({"index":index,"rank":(100 if shared else 0)+(10 if close else 0)})
	nearby.sort_custom(func(a,b):return a.rank>b.rank if a.rank!=b.rank else a.index<b.index)
	var plans:Array=[[]];var tries:=0;diagnostics.attempts=[]
	while tries<plans.size():
		var removed:Array=plans[tries]
		if Time.get_ticks_msec()>=until:break
		var view:Dictionary=source.duplicate(true);var remaining:Array=missing.duplicate()
		for index:int in removed:Router.Chains._hide(view,builder.chains[index]);remaining.append(index)
		builder.priority=old_priority.duplicate()
		for index:int in missing:builder.priority[index]=100000+int(builder.priority.get(index,0))
		var began:int=Time.get_ticks_msec();var available:int=until-began
		# Completing existing corridors comes before speculative rip-up.
		# Equal 1/N slices starved this proof even when the remaining total
		# budget could finish it (e.g. 250ms slice vs ~600ms for two roads).
		# Keep some time for repairs, without enlarging the board deadline.
		var allowance:int=maxi(650,available/2) if removed.is_empty() else maxi(350,available/maxi(1,mini(3,plans.size()-tries)))
		builder.attempt_deadline=until if builder.unlimited_time else mini(until,began+allowance);tries+=1
		var result:Dictionary=builder._search(view,remaining,builder.chains.size()-remaining.size())
		diagnostics.attempts.append({"removed":removed.duplicate(),"allowance_ms":null if builder.unlimited_time else mini(available,allowance),"ms":Time.get_ticks_msec()-began,"complete":not result.is_empty(),"slice_expired":Time.get_ticks_msec()>=builder.attempt_deadline})
		if not result.is_empty():
			builder.priority=old_priority;builder.attempt_deadline=old_attempt;diagnostics.tries=tries;diagnostics.removed=removed;return result
		if removed.is_empty():
			# Ask the geometry oracle which accepted connections actually
			# obstruct a legal route in the immutable core. A nearby-box rank
			# alone can spend the remaining budget removing unrelated roads.
			var blockers:Array=_blockers(builder,source,missing,until if builder.unlimited_time else mini(until,Time.get_ticks_msec()+250),diagnostics)
			for group:Array in blockers:
				if not plans.has(group):plans.append(group)
			for row:Dictionary in nearby.slice(0,8):
				if not plans.has([row.index]):plans.append([row.index])
	builder.priority=old_priority;builder.attempt_deadline=old_attempt;diagnostics.tries=tries;diagnostics.missing=missing;return {}

static func _blockers(builder:RefCounted,source:Dictionary,missing:Array,until:int,diagnostics:Dictionary)->Array:
	var core:Dictionary=source.duplicate(true);var edge_owner:Dictionary={};var node_owner:Dictionary={}
	for index:int in builder.chains.size():
		var chain:Dictionary=builder.chains[index]
		for edge:int in chain.edges:edge_owner[edge]=index
		for id:String in chain.nodes.slice(1,-1):node_owner[id]=index
		Router.Chains._hide(core,chain)
	var groups:Array=[];diagnostics.blocker_proofs=[]
	for index:int in missing:
		if Time.get_ticks_msec()>=until:break
		var chain:Dictionary=builder.chains[index];var options:Array=builder._proposals(core,index,[],until)
		if options.is_empty():continue
		var probe:Dictionary=source.duplicate(true);var proposed:Dictionary=options[0]
		for id:String in chain.nodes.slice(1,-1):probe.rings[id]=proposed.rings[id];probe.slots[id]=proposed.slots[id]
		for edge:int in chain.edges:probe.traces[edge]=proposed.traces[edge];probe.trace_ends[edge]=proposed.trace_ends[edge]
		var quality:Dictionary=Router.Quality.inspect(probe);var blockers:Dictionary={}
		for edge:Variant in quality.bad_traces:
			var owner:int=int(edge_owner.get(int(edge),-1))
			if owner>=0 and not missing.has(owner):blockers[owner]=true
		for pair:Array in quality.overlap_nodes+quality.close_nodes:
			for id:String in pair:
				var owner:int=int(node_owner.get(id,-1))
				if owner>=0 and not missing.has(owner):blockers[owner]=true
		var group:Array=blockers.keys();group.sort()
		diagnostics.blocker_proofs.append({"missing_connection":index,"blocking_connections":group,"foreign_hits":quality.foreign_hits,"bad_traces":quality.bad_traces,"overlaps":quality.overlap_nodes,"close_nodes":quality.close_nodes})
		if not group.is_empty() and group.size()<=3:groups.append(group)
	return groups
