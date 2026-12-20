extends RefCounted
const Fan=preload("res://../../hs_unity/render/board_connector_joint_fan_optimizer.gd")
const Tensor=Fan.Tensor
const Rules=Fan.Rules
const Chains=Fan.Chains
const System=Fan.Router.System
static var stats:Dictionary={}

# One connected amendment owns BOTH junctions and every incident road.
# No arm must improve on its own. The complete unchanged native graph
# pays one lexicographic bend/length budget before publication.
# This neighbourhood straightens a junction-to-junction connection;
# it does not claim exhaustive enumeration of all planar embeddings.
static func improve(source:Dictionary,abort:Callable=Callable(),steps_only:bool=false)->Dictionary:
	stats={"pairs":0,"poses":0,"attempts":0,"orders":0,"arms":0,"complete_plans":0,"truncated":false,"failed_arms":{},"rejected_complete":{},"empty_corridors":0,"relaxed_empty":0}
	if Tensor.bank.is_empty():Tensor.bank=JSON.parse_string(FileAccess.get_file_as_string(Tensor.Runtime.Prepared.ROOT+"prepared_road_tensor.json"))
	var pairs:Array=components(source,steps_only)
	stats.pairs=pairs.size()
	for pair:Dictionary in pairs:
		if expired(abort):return {}
		var opened:Dictionary=source.duplicate(true)
		for chain:Dictionary in pair.plan:Chains._hide(opened,chain)
		opened._offline_native_degrees=Fan.native_degrees(source)
		var poses:Array=placements(source,pair,abort)
		if expired(abort):return {}
		stats.poses+=poses.size()
		var relaxed_cache:Dictionary={}
		for pose:Dictionary in poses:
			if expired(abort):return {}
			var possible:bool=true
			for endpoint:int in 2:
				var p:Vector2i=pose.points[endpoint];var side:int=pose.faces[endpoint];var key:Array=[endpoint,p,side]
				if not relaxed_cache.has(key):relaxed_cache[key]=relaxed_clear(source,pair.nodes[endpoint],pair.fan[endpoint],p,side,abort)
				if not relaxed_cache[key]:possible=false;break
			if not possible:continue
			var view:Dictionary=opened.duplicate(true)
			for endpoint:int in 2:
				var id:String=pair.nodes[endpoint];var p:Vector2i=pose.points[endpoint]
				view.rings[id]=[p.x,p.y];view.slots[id].x=p.x;view.slots[id].y=p.y
			if not Fan.Router.System.Junctions._junction_fits(view,pair.nodes[0]) or not Fan.Router.System.Junctions._junction_fits(view,pair.nodes[1]):continue
			if not Tensor.Runtime.raw_valid(view) or not Tensor.Runtime.Pixels.inspect_context(view,source).is_empty():continue
			stats.attempts+=1
			var candidate:Dictionary=decode(source,view,pair,pose,abort)
			if candidate.is_empty():continue
			candidate.erase("_offline_native_degrees")
			if candidate.sites!=source.sites or candidate.trace_ends!=source.trace_ends:rejected("identity");continue
			if not System.better(Rules.score(candidate),Rules.score(source)):rejected("score");continue
			if not Fan.Policy.issues(candidate).is_empty():rejected("policy");continue
			if not Tensor.Runtime.valid(candidate):rejected("runtime");continue
			if not Tensor.Runtime.no_shoulders(candidate):rejected("shoulders");continue
			# Independent complete painted gate; partial caches cannot publish.
			if not Rules.Rendering.inspect(candidate).is_empty() or not Rules.Rendering.entry_issues(candidate).is_empty():continue
			candidate.prepared_joint_amendment={"junctions":pair.nodes,"before":Rules.score(source),"after":Rules.score(candidate),"statistics":stats.duplicate(true)}
			return candidate
	return {}

static func rejected(reason:String):stats.rejected_complete[reason]=int(stats.rejected_complete.get(reason,0))+1

static func expired(abort:Callable)->bool:
	if abort.is_valid() and abort.call():stats.truncated=true;return true
	return false

static func components(source:Dictionary,steps_only:bool=false)->Array:
	var roads:Array=Chains.chains(source);var incident:Dictionary={};var bridges:Dictionary={}
	for chain:Dictionary in roads:
		for node:String in [chain.nodes[0],chain.nodes[-1]]:
			if not source.rings.has(node):continue
			if not incident.has(node):incident[node]=[]
			incident[node].append(chain)
		if not source.rings.has(chain.nodes[0]) or not source.rings.has(chain.nodes[-1]):continue
		var ids:Array=[chain.nodes[0],chain.nodes[-1]];ids.sort();var key:String=JSON.stringify(ids)
		if not bridges.has(key):bridges[key]=[]
		bridges[key].append(chain)
	var result:Array=[]
	for key:String in bridges:
		if bridges[key].size()!=1:continue
		var bridge:Dictionary=bridges[key][0];var nodes:Array=[bridge.nodes[0],bridge.nodes[-1]]
		if steps_only and int(Rules.local_score(source,bridge)[1])==0:continue
		if nodes.any(func(node):return incident[node].size()<3 or incident[node].size()>4):continue
		var plan:Array=[];var seen:Dictionary={};var fan:Array=[[],[]];var cost:Array=[0,0,0.0]
		for endpoint:int in 2:
			for chain:Dictionary in incident[nodes[endpoint]]:
				if chain.edges!=bridge.edges:fan[endpoint].append(chain)
				var token:String=JSON.stringify(chain.edges)
				if seen.has(token):continue
				seen[token]=true;plan.append(chain)
				var local:Array=Rules.local_score(source,chain);cost[1]+=int(local[1]);cost[2]+=float(local[2])
		if plan.any(func(chain):return not Rules.adapter_points(source,chain).is_empty()):continue
		result.append({"nodes":nodes,"bridge":bridge,"fan":fan,"plan":plan,"cost":cost})
	result.sort_custom(func(a,b):return int(a.cost[1])>int(b.cost[1]))
	return result

static func placements(source:Dictionary,pair:Dictionary,abort:Callable)->Array:
	var centres:Array=[]
	for endpoint:int in 2:
		if expired(abort):return []
		var fan:Array=pair.fan[endpoint].duplicate();fan.append(pair.bridge)
		centres.append(Fan.centres(source,pair.nodes[endpoint],fan))
	Fan.prepare_city_margins(source)
	var result:Array=[];var scores:Dictionary={};var seen:Dictionary={}
	for axis:int in 2:
		var columns:Dictionary={}
		for p:Vector2i in centres[1]:
			if not columns.has(p[1-axis]):columns[p[1-axis]]=[]
			columns[p[1-axis]].append(p)
		for a:Vector2i in centres[0]:
			if expired(abort):return []
			for b:Vector2i in columns.get(a[1-axis],[]):
				if expired(abort):return []
				var length:int=absi(a[axis]-b[axis]);var pitch:int=2*Chains.Metrics.RADIUS+int(source.ring_gap)+1
				if length<pitch or not Tensor.marker_capacity([a.x,a.y,b.x,b.y],pair.bridge.nodes.size()-2,pitch,pitch,pitch):continue
				var side:int=axis+(0 if b[axis]>a[axis] else 2);var opposite:int=(side+2)%4
				var ka:=Vector3i(a.x,a.y,side);var kb:=Vector3i(b.x,b.y,opposite)
				if not scores.has([0,ka]):scores[[0,ka]]=external_bound(source,pair.nodes[0],pair.fan[0],a,side,abort)
				if not scores.has([1,kb]):scores[[1,kb]]=external_bound(source,pair.nodes[1],pair.fan[1],b,opposite,abort)
				var left:Array=scores[[0,ka]];var right:Array=scores[[1,kb]]
				var bound:Array=[0,int(left[0])+int(right[0]),float(left[1])+float(right[1])+length]
				if not System.better(bound,pair.cost):continue
				var token:Array=[a,b]
				if seen.has(token):continue
				seen[token]=true
				var old_a:Array=source.rings[pair.nodes[0]];var old_b:Array=source.rings[pair.nodes[1]]
				var motion:int=absi(a.x-int(old_a[0]))+absi(a.y-int(old_a[1]))+absi(b.x-int(old_b[0]))+absi(b.y-int(old_b[1]))
				result.append({"points":[a,b],"faces":[side,opposite],"bound":bound,"motion":motion})
	result.sort_custom(func(a,b):return a.motion<b.motion or a.motion==b.motion and System.better(a.bound,b.bound))
	# First align the old bridge with the smallest normal displacement.
	# A very optimistic distant pose must not postpone a one-pixel repair
	# until hundreds of lower-bound-only poses have failed physical checks.
	var near:Array=[];var rest:Array=[]
	var old_a:Array=source.rings[pair.nodes[0]];var old_b:Array=source.rings[pair.nodes[1]]
	for pose:Dictionary in result:
		var axis:int=int(pose.faces[0])%2;var a:Vector2i=pose.points[0];var b:Vector2i=pose.points[1]
		if a[axis]==int(old_a[axis]) and b[axis]==int(old_b[axis]) and (a[1-axis]==int(old_a[1-axis]) or a[1-axis]==int(old_b[1-axis])):near.append(pose)
		else:rest.append(pose)
	near.sort_custom(func(a,b):return a.motion<b.motion)
	return near+rest

# Independent external arms must use distinct cardinal faces, excluding
# the face reserved for their common bridge. Ignore all foreign roads
# and rings here: this bound may be optimistic, never a feasibility claim.
static func relaxed_clear(source:Dictionary,node:String,fan:Array,centre:Vector2i,reserved:int,abort:Callable)->bool:
	for chain:Dictionary in fan:
		if expired(abort):return false
		# Remove every foreign ring and road. If even this relaxed city-only
		# context has no member of the decoder's finite route family, moving
		# the partner junction or adding other arms cannot rescue this pose.
		# Cache this test once per centre/reserved face, before forming pairs.
		var relaxed:Dictionary=source.duplicate(false);relaxed.rings={};relaxed.traces=[];relaxed.trace_ends=[]
		for member:String in chain.nodes:
			if source.rings.has(member):relaxed.rings[member]=source.rings[member]
		relaxed.rings[node]=[centre.x,centre.y]
		for edge:int in source.traces.size():
			relaxed.traces.append(source.traces[edge] if chain.edges.has(edge) else [])
			relaxed.trace_ends.append(source.trace_ends[edge] if chain.edges.has(edge) else [])
		var allowed:Array=[0,1,2,3];allowed.erase(reserved)
		if Tensor.corridor(relaxed,chain,abort,{node:allowed}).is_empty():stats.relaxed_empty+=1;return false
	return true

static func external_bound(source:Dictionary,node:String,fan:Array,centre:Vector2i,reserved:int,_abort:Callable)->Array:
	var costs:Array=[]
	for chain:Dictionary in fan:
		var other:String=chain.nodes[-1] if chain.nodes[0]==node else chain.nodes[0]
		var box:Rect2=Chains.Repair._node_rect(source,other);var lo:Vector2;var hi:Vector2
		if source.sites.has(other):lo=box.position+Vector2(3,3);hi=box.end-Vector2(4,4)
		else:lo=Vector2(source.rings[other][0],source.rings[other][1]);hi=lo
		var row:Array=[]
		for side:int in 4:row.append(Fan.lead_bound(source,other,box,lo,hi,centre,side,chain.nodes.size()-2))
		costs.append(row)
	var available:Array=[0,1,2,3];available.erase(reserved);var turns:int=1000000
	for faces:Array in Fan.permutations(available):
		var total:int=0
		for i:int in fan.size():total+=int(costs[i][faces[i]])
		turns=mini(turns,total)
	return [turns,Fan.generated_length_bound(source,node,fan,centre)]

static func decode(source:Dictionary,opened:Dictionary,pair:Dictionary,pose:Dictionary,abort:Callable)->Dictionary:
	var view:Dictionary=opened.duplicate(true);Chains._restore(view,source,pair.bridge)
	var domains:Dictionary={pair.nodes[0]:[pose.faces[0]],pair.nodes[1]:[pose.faces[1]]}
	var bridged:Dictionary=Tensor.best_choice(view,pair.bridge,[0,0,INF],true,abort,opened,domains)
	if bridged.is_empty():return {}
	var plan:Array=pair.fan[0]+pair.fan[1];var orders:Array=[]
	# A missing raw 0/1/2-turn corridor in this fixed outside context
	# cannot be created by adding other arms. Reject the entire pose once,
	# before repeating the same impossible arm in many routing orders.
	for chain:Dictionary in plan:
		if expired(abort):return {}
		var probe:Dictionary=bridged.duplicate(true);Chains._restore(probe,source,chain)
		if Tensor.corridor(probe,chain,abort).is_empty():stats.empty_corridors+=1;return {}
	plan.sort_custom(func(a,b):return Rules.local_score(source,a)[1]<Rules.local_score(source,b)[1])
	for offset:int in plan.size():orders.append(plan.slice(offset)+plan.slice(0,offset))
	var reversed:Array=plan.duplicate();reversed.reverse();orders.append(reversed)
	var cache:Dictionary={}
	for order:Array in orders:
		if expired(abort):return {}
		stats.orders+=1;view=bridged.duplicate(true)
		var spent_turns:int=0;var spent_length:float=float(Rules.local_score(bridged,pair.bridge)[2]);var complete:bool=true
		for arm:int in order.size():
			if expired(abort):return {}
			var chain:Dictionary=order[arm];var physical:Dictionary=view.duplicate(false);physical.traces=view.traces.duplicate();physical.trace_ends=view.trace_ends.duplicate();physical.rings=view.rings.duplicate()
			Chains._restore(view,source,chain)
			var budget:int=int(pair.cost[1])-spent_turns
			var bound:Array=[0,3,INF] if budget>2 else [0,budget,float(pair.cost[2])-spent_length]
			var key:String=JSON.stringify([view.rings,view.traces,view.trace_ends,chain.edges,bound])
			var candidate:Dictionary
			if cache.has(key):candidate=cache[key].duplicate(true)
			else:
				stats.arms+=1;candidate=Tensor.best_choice(view,chain,bound,true,abort,physical)
				cache[key]=candidate.duplicate(true)
			if candidate.is_empty():
				var label:String=JSON.stringify([chain.nodes[0],chain.nodes[-1]])
				stats.failed_arms[label]=int(stats.failed_arms.get(label,0))+1
				complete=false;break
			view=candidate;var cost:Array=Rules.local_score(view,chain);spent_turns+=int(cost[1]);spent_length+=float(cost[2])
		if complete:
			stats.complete_plans+=1
			if System.better([0,spent_turns,spent_length],pair.cost):return view
	return {}
