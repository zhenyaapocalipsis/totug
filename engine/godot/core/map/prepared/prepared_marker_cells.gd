extends RefCounted
const Runtime=preload("res://core/map/prepared/scored_choice.gd")
const Components=preload("res://core/map/prepared/prepared_components.gd")
const Rules=Runtime.Rules
const Chains=Rules.Router.Chains
static var pool:Dictionary={}
static var last_stats:Dictionary={}
static var topology_key:String=""
static var topology_value:Array=[]
static var classification_key:String=""
static var classification:Dictionary={}
static var validation_profile:Dictionary={}

static func measured(key:String,began:int):validation_profile[key]=int(validation_profile.get(key,0))+Time.get_ticks_usec()-began

static func topology(source:Dictionary)->Array:
	var key:String=JSON.stringify([source.sites.keys(),source.rings.keys(),source.trace_ends])
	if key!=topology_key:topology_key=key;topology_value=Chains.chains(source)
	return topology_value

static func movable_nodes(source:Dictionary)->Dictionary:
	return classify(source).movable

static func classify(source:Dictionary)->Dictionary:
	var key:String=JSON.stringify([source.sites,source.rings,source.traces,source.trace_ends,source.get("short_diagonal_ring_nodes",[])])
	if key==classification_key:return classification
	var result:Dictionary={};var forced:Array=[]
	for chain:Dictionary in topology(source):
		var path:Array=Rules.Router.System.Cleanup._chain_visible_path(source,chain);var rings:Array=chain.nodes.slice(1,-1).filter(func(node):return source.rings.has(node))
		# The stored radial-adapter road is not eligible for same-line
		# marker rebinding. Its circles must remain real obstacles here,
		# just as rebind_blockers already requires for that exact chain.
		if not Rules.adapter_points(source,chain).is_empty():continue
		# Equal counts force every marker onto its respective existing turn.
		# It cannot slide without changing this prepared polyline.
		if rings.size()==maxi(0,path.size()/2-2):continue
		for node:String in rings:result[node]=true
		if rings.size()>maxi(0,path.size()/2-2):
			var points:Array=[]
			for i:int in range(2,path.size()-2,2):points.append(Vector2(path[i],path[i+1]))
			forced.append({"edges":chain.edges,"points":points})
	classification_key=key;classification={"movable":result,"forced":forced}
	return classification

static func mandatory_turns(source:Dictionary,main:Dictionary)->Array:
	var result:Array=[]
	# Exact same classification reused while the complete drawing stays
	# unchanged. Exclude the main road, whose circles are being assigned.
	for road:Dictionary in classify(source).forced:
		if not road.edges.any(func(edge):return main.edges.has(edge)):result.append_array(road.points)
	return result

static func workspace(source:Dictionary,chain:Dictionary,freeze_foreign:bool=false,radius:int=Chains.Metrics.RADIUS)->Dictionary:
	var degree:Dictionary={}
	for ends:Array in source.trace_ends:
		for node:String in ends:degree[node]=int(degree.get(node,0))+1
	var movable:Dictionary={} if freeze_foreign else movable_nodes(source);var forced:Array=[] if freeze_foreign else mandatory_turns(source,chain);var partial:Dictionary=source.duplicate(false);partial.rings={};partial.traces=[];partial.trace_ends=[]
	for node:String in source.rings:
		if chain.nodes.has(node) or not movable.has(node):partial.rings[node]=source.rings[node]
	for edge:int in source.traces.size():
		partial.traces.append(source.traces[edge] if chain.edges.has(edge) else [])
		partial.trace_ends.append(source.trace_ends[edge] if chain.edges.has(edge) else [])
	var dimensions:=Vector2i(source.size[0],source.size[1]);var grid:=Image.create(dimensions.x,dimensions.y,false,Image.FORMAT_L8);grid.fill(Color.WHITE);var frame:Array=source.frame_bounds
	grid.fill_rect(Rect2i(int(frame[0])+radius,int(frame[1])+radius,int(frame[2])-2*radius,int(frame[3])-2*radius),Color.BLACK)
	for point:Vector2 in forced:Chains.Repair._mark(grid,dimensions,Rect2(point,Vector2.ZERO).grow(2*radius+int(source.ring_gap)))
	for node:String in source.sites.keys()+partial.rings.keys():
		if chain.nodes.slice(1,-1).has(node):continue
		var gap:int=int(source.ring_city_gap) if source.sites.has(node) else int(source.ring_gap)
		var box:=Chains.Repair._node_rect(source,node).grow(radius+gap);box.size-=Vector2.ONE;Chains.Repair._mark(grid,dimensions,box)
	for edge:int in source.traces.size():
		if chain.edges.has(edge):continue
		var path:Array=source.traces[edge]
		for i:int in range(0,path.size()-2,2):Chains.Repair._mark(grid,dimensions,Rect2(Vector2(path[i],path[i+1]),Vector2.ZERO).expand(Vector2(path[i+2],path[i+3])).grow(radius+int(source.ring_trace_gap)))
	last_stats={"calls":0,"empty":0,"placement_ms":0,"raw_ms":0,"raw_rejected":0,"validation_ms":0,"rebind_ms":0}
	return {"partial":partial,"masks":{Vector2i(radius,1):grid.get_data(),"__valid_base":true},"degree":degree,"movable":movable,"forced_turns":forced,"foreign_domains":{},"stats":last_stats}

# A marker on an unchanged straight road may slide, but only through its
# finite free cells. Reject a line which covers ALL of those cells before
# constructing a board and running the independent full audit. Ignoring
# other movable rings here gives a superset, so this cannot discard a
# feasible coordinated marker assignment.
static func marker_space_clear(source:Dictionary,main:Dictionary,path:Array,work:Dictionary,moved:Dictionary={})->bool:
	var segments:Array=[];var reach:int=Chains.Metrics.RADIUS+int(source.ring_trace_gap)
	for i:int in range(0,path.size()-2,2):
		var box:=Rect2(Vector2(path[i],path[i+1]),Vector2.ZERO).expand(Vector2(path[i+2],path[i+3])).grow(reach+0.01);segments.append(box)
	var separation:int=2*Chains.Metrics.RADIUS+int(source.ring_gap)
	for node:String in main.nodes.slice(1,-1):
		if moved.has(node):segments.append(Rect2(Vector2(moved[node][0],moved[node][1]),Vector2.ZERO).grow(separation+0.01))
	var targets:Dictionary={};var unknown:bool=false
	for node:String in work.movable:
		if main.nodes.has(node):continue
		var point:=Vector2(source.rings[node][0],source.rings[node][1])
		if not segments.any(func(box):return box.has_point(point)):continue
		if not work.foreign_domains.has(node):
			var plan:Dictionary=ordered_marker_plan(source,main,node,work.movable)
			if plan.is_empty():work.foreign_domains[node]={}
			else:
				for member:String in plan.nodes:work.foreign_domains[member]=plan
		var plan:Dictionary=work.foreign_domains[node]
		if plan.is_empty():unknown=true;continue
		targets[plan.key]=plan
	for key:String in targets:
		var plan:Dictionary=targets[key]
		if targets.size()==1 and not unknown:
			# The existing rebinder moves only chains actually hit by the
			# proposed road. Other movable circles remain at their old cells;
			# treating ALL of them as absent invents impossible escape cells.
			if not plan.has("locked"):plan.locked=ordered_marker_plan(source,main,plan.nodes[0],work.movable,true)
			plan=plan.locked
		if not plan.is_empty() and not ordered_cells_feasible(plan,segments):return false
	return true

# Necessary placement condition for EVERY ordered native marker on one
# unchanged stored polyline. A chain with spare markers cannot be tested
# one marker at a time: after covering its turns it still needs enough
# separated free cells for all the remaining troop spaces.
static func ordered_marker_plan(source:Dictionary,main:Dictionary,node:String,movable:Dictionary,freeze_others:bool=false)->Dictionary:
	var owner:Dictionary={}
	for chain:Dictionary in topology(source):
		if chain.nodes.slice(1,-1).has(node):owner=chain;break
	if owner.is_empty() or not owner.nodes.slice(1,-1).all(func(id):return source.rings.has(id)) or not Rules.adapter_points(source,owner).is_empty():return {}
	var path:Array=Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(source,owner));var points:Array=[];var turns:Array=[]
	for i:int in range(0,path.size()-2,2):
		var a:=Vector2i(path[i],path[i+1]);var b:=Vector2i(path[i+2],path[i+3])
		if a.x!=b.x and a.y!=b.y:return {}
		var delta:=Vector2i(signi(b.x-a.x),signi(b.y-a.y))
		for step:int in absi(b.x-a.x)+absi(b.y-a.y):points.append(a+delta*step)
		turns.append(points.size())
	if points.is_empty():return {}
	points.append(Vector2i(path[-2],path[-1]));turns.pop_back()
	var visible:Dictionary={}
	for turn:int in turns:
		var hidden:bool=false
		for endpoint:String in [owner.nodes[0],owner.nodes[-1]]:
			if source.sites.has(endpoint) and Chains.Repair._node_rect(source,endpoint).has_point(Vector2(points[turn])):hidden=true
		if not hidden:visible[turn]=true
	var dimensions:=Vector2i(source.size[0],source.size[1]);var grid:=Image.create(dimensions.x,dimensions.y,false,Image.FORMAT_L8);grid.fill(Color.WHITE);var radius:int=Chains.Metrics.RADIUS;var frame:Array=source.frame_bounds
	grid.fill_rect(Rect2i(int(frame[0])+radius,int(frame[1])+radius,int(frame[2])-2*radius,int(frame[3])-2*radius),Color.BLACK)
	for other:String in source.sites.keys()+source.rings.keys():
		if owner.nodes.slice(1,-1).has(other) or main.nodes.slice(1,-1).has(other) or movable.has(other) and not freeze_others:continue
		var gap:int=int(source.ring_city_gap) if source.sites.has(other) else int(source.ring_gap)
		var box:=Chains.Repair._node_rect(source,other).grow(radius+gap);box.size-=Vector2.ONE;Chains.Repair._mark(grid,dimensions,box)
	for edge:int in source.traces.size():
		if main.edges.has(edge) or owner.edges.has(edge):continue
		var flat:Array=source.traces[edge]
		for i:int in range(0,flat.size()-2,2):Chains.Repair._mark(grid,dimensions,Rect2(Vector2(flat[i],flat[i+1]),Vector2.ZERO).expand(Vector2(flat[i+2],flat[i+3])).grow(radius+int(source.ring_trace_gap)))
	var mask:PackedByteArray=grid.get_data();var cells:Array=[]
	for t:int in points.size():
		var p:Vector2i=points[t]
		if p.x<0 or p.y<0 or p.x>=dimensions.x or p.y>=dimensions.y or mask[p.y*dimensions.x+p.x]!=0:continue
		var near:bool=false
		for turn:int in turns:
			if t!=turn and absi(t-turn)<radius+Rules.Router.Quality.TraceGeometry.CITY_BEND_LEAD:near=true;break
		if not near:cells.append(Vector4i(p.x,p.y,t,int(visible.has(t))))
	var nodes:Array=owner.nodes.slice(1,-1)
	return {"key":nodes[0],"nodes":nodes,"cells":cells,"number":nodes.size(),"turns":mini(nodes.size(),visible.size()),"gap":2*radius+maxi(2,int(source.ring_gap))+1}

static func ordered_cells_feasible(plan:Dictionary,blocked:Array)->bool:
	var cells:Array=plan.cells;var available:=PackedByteArray();available.resize(cells.size());var free:int=0
	for i:int in cells.size():
		var p:=Vector2(cells[i].x,cells[i].y)
		if not blocked.any(func(box):return box.has_point(p)):available[i]=1;free+=1
	if free<int(plan.number):return false
	var previous:=PackedInt32Array();previous.resize(cells.size());previous.fill(-1)
	for marker:int in int(plan.number):
		var current:=PackedInt32Array();current.resize(cells.size());current.fill(-1);var best:int=-1;var prefix:int=0
		for i:int in cells.size():
			if marker>0:
				while prefix<i and cells[prefix].z<=cells[i].z-int(plan.gap):best=maxi(best,previous[prefix]);prefix+=1
			if available[i]==0:continue
			if marker==0:current[i]=cells[i].w
			elif best>=0:current[i]=best+cells[i].w
		previous=current
	for covered:int in previous:
		if covered>=int(plan.turns):return true
	return false

static func straight_marker_domain(source:Dictionary,main:Dictionary,node:String,movable:Dictionary)->Array:
	var owner:Dictionary={}
	for chain:Dictionary in topology(source):
		if chain.nodes.size()==3 and chain.nodes[1]==node:owner=chain;break
	if owner.is_empty():return []
	var path:Array=Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(source,owner))
	if path.size()<4:return []
	for i:int in range(0,path.size()-2,2):
		if path[i]!=path[i+2] and path[i+1]!=path[i+3]:return []
	var radius:int=Chains.Metrics.RADIUS;var blocked:Array=[];var frame:Array=source.frame_bounds
	for other:String in source.sites.keys()+source.rings.keys():
		if other==node or main.nodes.slice(1,-1).has(other) or movable.has(other):continue
		var gap:int=int(source.ring_city_gap) if source.sites.has(other) else int(source.ring_gap)
		var box:=Chains.Repair._node_rect(source,other).grow(radius+gap);box.size-=Vector2.ONE;blocked.append(box)
	for edge:int in source.traces.size():
		if main.edges.has(edge) or owner.edges.has(edge):continue
		var flat:Array=source.traces[edge]
		for i:int in range(0,flat.size()-2,2):blocked.append(Rect2(Vector2(flat[i],flat[i+1]),Vector2.ZERO).expand(Vector2(flat[i+2],flat[i+3])).grow(radius+int(source.ring_trace_gap)))
	var result:Array=[];var cells:Array=[];var bounds:=Rect2(frame[0]+radius,frame[1]+radius,frame[2]-2*radius,frame[3]-2*radius)
	if path.size()>4:
		# With one marker and at least one ordinary turn, the owner rule
		# forces that marker onto one of these turns, never an arbitrary cell.
		for i:int in range(2,path.size()-2,2):cells.append(Vector2(path[i],path[i+1]))
	else:
		var a:=Vector2i(path[0],path[1]);var b:=Vector2i(path[2],path[3]);var delta:=Vector2i(signi(b.x-a.x),signi(b.y-a.y))
		for step:int in absi(b.x-a.x)+absi(b.y-a.y)+1:cells.append(Vector2(a+delta*step))
	for point:Vector2 in cells:
		# Repair._mark includes floor(rect.end); Rect2.has_point alone is
		# end-exclusive and would invent one extra row beside a city.
		if bounds.has_point(point) and not blocked.any(func(box):return box.grow(0.01).has_point(point)):result.append(point)
	return result

static func place(source:Dictionary,chain:Dictionary,path:Array,work:Dictionary)->Dictionary:
	if not work.get("adapters",{}).is_empty():return place_adapter(source,chain,path,work)
	work.stats.calls+=1;var started:int=Time.get_ticks_msec()
	if not marker_space_clear(source,chain,path,work):work.stats.empty+=1;return {}
	if int(work.stats.calls)%500==0:print("TENSOR CELL PROGRESS ",chain.nodes," ",work.stats)
	var radius: int = work.get("ring_radius", Chains.Metrics.RADIUS)
	var partial:Dictionary=Chains._place_path(work.partial,chain,path,true,work.masks,false,true,Callable(),radius)
	work.stats.placement_ms+=Time.get_ticks_msec()-started
	if partial.is_empty():work.stats.empty+=1;return {}
	if not marker_space_clear(source,chain,path,work,partial.rings):work.stats.empty+=1;return {}
	if not Components.same_points(Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(partial,chain)),Chains.Repair._simplify_path(path)):return {}
	var candidate:Dictionary=source.duplicate(false);candidate.rings=source.rings.duplicate();candidate.slots=source.slots.duplicate();candidate.traces=source.traces.duplicate()
	for node:String in chain.nodes.slice(1,-1):
		candidate.rings[node]=partial.rings[node];candidate.slots[node]=partial.slots[node]
	for edge:int in chain.edges:candidate.traces[edge]=partial.traces[edge]
	if not Runtime.EntryPolicy.straight_lead_issues(candidate,chain.edges).is_empty():return {}
	var nodes:Dictionary={};var edges:Dictionary={}
	for node:String in chain.nodes.slice(1,-1):nodes[node]=true
	for edge:int in chain.edges:edges[edge]=true
	started=Time.get_ticks_msec();var raw:Dictionary=Rules.Router.Quality.inspect(candidate,radius,nodes,edges);work.stats.raw_ms+=Time.get_ticks_msec()-started
	if not Chains._quality_valid(raw):
		if work.get("intermediate",false):work.stats.raw_rejected+=1;return {}
		if not work.stats.has("first_raw_rejection"):work.stats.first_raw_rejection=raw
		work.stats.raw_rejected+=1;started=Time.get_ticks_msec();var replacement:Dictionary=rebind_blockers(source,candidate,chain,raw);work.stats.rebind_ms+=Time.get_ticks_msec()-started;return replacement
	# Offline atomic fan construction may need a locally longer arm before
	# the complete fan improves. Physical/entry validity still applies; only
	# the strict cost descent is deferred to that complete native amendment.
	var reference:Dictionary=work.get("painted_reference",{})
	# The incremental raw audit above already covers every new marker and
	# changed edge, including all sibling entry faces. Reuse it only for a
	# verified pure addition to a raw-valid unchanged outside context.
	var raw_addition:bool=work.get("intermediate",false) and raw.get("city_entries",[]).is_empty() and raw.get("ring_entries",[]).is_empty() and Runtime.Pixels.compatible_addition(candidate,reference) and Runtime.raw_valid(reference)
	started=Time.get_ticks_msec();var valid:bool=intermediate_valid(candidate,chain,reference,raw_addition) if work.get("intermediate",false) else Runtime.admissible(candidate,source);work.stats.validation_ms+=Time.get_ticks_msec()-started
	if valid:return candidate
	if work.get("intermediate",false):return {}
	if not work.stats.has("first_pixel_rejection"):work.stats.first_pixel_rejection={"score":Rules.score(candidate),"entries":Rules.Rendering.entry_issues(candidate),"pixels":Rules.Rendering.inspect(candidate).slice(0,4)}
	started=Time.get_ticks_msec();var rebound:Dictionary=rebind_blockers(source,candidate,chain);work.stats.rebind_ms+=Time.get_ticks_msec()-started;return rebound

static func place_adapter(source:Dictionary,chain:Dictionary,path:Array,work:Dictionary)->Dictionary:
	# Marker DP receives an orthogonal path only. Its temporary endpoint is
	# the radial anchor; no temporary node or edge escapes this function.
	var partial:Dictionary=work.partial.duplicate(true)
	for end:int in work.adapters:
		var adapter:Dictionary=work.adapters[end];var node:String=adapter.node
		partial.rings[node]=adapter.anchor.duplicate()
		partial.slots[node]=partial.slots[node].duplicate();partial.slots[node].x=adapter.anchor[0];partial.slots[node].y=adapter.anchor[1]
	var assigned:Dictionary=Chains._place_path(partial,chain,path,true,work.masks,false,true,Callable(),int(work.get("ring_radius", Chains.Metrics.RADIUS)))
	if assigned.is_empty():return {}
	var candidate:Dictionary=source.duplicate(true)
	for node:String in chain.nodes.slice(1,-1):
		candidate.rings[node]=assigned.rings[node];candidate.slots[node]=assigned.slots[node]
	for edge:int in chain.edges:candidate.traces[edge]=assigned.traces[edge]
	for end:int in work.adapters:
		var adapter:Dictionary=work.adapters[end];var edge:int=chain.edges[0] if end==0 else chain.edges[-1]
		var flat:Array=candidate.traces[edge]
		if candidate.trace_ends[edge][0]!=adapter.node:flat=Chains.Repair._reverse_path(flat)
		flat=adapter.radial.slice(0,-2)+flat
		candidate.traces[edge]=flat if candidate.trace_ends[edge][0]==adapter.node else Chains.Repair._reverse_path(flat)
	var reference:Dictionary=work.get("painted_reference",{})
	if not Runtime.EntryPolicy.straight_lead_issues(candidate,chain.edges).is_empty():return {}
	return candidate if (intermediate_valid(candidate,chain,reference) if work.get("intermediate",false) else Runtime.admissible(candidate,source)) else {}

static func intermediate_valid(view:Dictionary,chain:Dictionary,painted_reference:Dictionary={},raw_addition:bool=false)->bool:
	# Hiding unfinished fan arms can temporarily turn a real junction into
	# a degree-two node. Do not apply marker coverage to that false merged
	# chain. The actual arm's coverage and every physical/entry gate stay
	# strict; complete-fan validation restores the real native incidence.
	var began:int=Time.get_ticks_usec();var issues:Array=Runtime.EntryPolicy.issues(view);measured("policy_us",began)
	for issue:Array in issues:
		if int(view.get("_offline_native_degrees",{}).get(issue[1],0))!=5:return false
	began=Time.get_ticks_usec();var style:bool=Rules.local_score(view,chain)[0]==0 and Rules.Router.System.Entries.style_issues(view,chain)==0;measured("style_us",began)
	if not style:return false
	began=Time.get_ticks_usec();var raw:bool=raw_addition or Runtime.raw_valid(view);measured("raw_us",began)
	if not raw:return false
	began=Time.get_ticks_usec();var entries:bool=Runtime.Pixels.entry_addition(view,painted_reference).is_empty();measured("entries_us",began)
	if not entries:return false
	began=Time.get_ticks_usec();var pixels:bool=Runtime.Pixels.inspect_addition(view,painted_reference).is_empty();measured("pixels_us",began)
	if not pixels:return false
	began=Time.get_ticks_usec();var shoulders:bool=Runtime.no_shoulders(view);measured("shoulders_us",began)
	return shoulders

# Factorised marker choices: the line is already prepared. Select ordered
# cells on that SAME line instead of storing its identical geometry once
# for every combination of troop positions. No routing method is called.
static func rebind_blockers(source:Dictionary,candidate:Dictionary,main:Dictionary,raw:Dictionary={})->Dictionary:
	if pool.is_empty():
		var path:String=Runtime.Prepared.ROOT+"prepared_coordinate_pool.json"
		if not FileAccess.file_exists(path):return {}
		pool=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not pool.get("complete",false) or int(source.size[0])!=int(pool.size[0]) or int(source.size[1])!=int(pool.size[1]):return {}
	if raw.is_empty():raw=Rules.Router.Quality.inspect(candidate)
	var blocked:Dictionary={}
	for pair:Array in raw.overlap_nodes+raw.close_nodes:
		for node:String in pair:
			if candidate.rings.has(node) and not main.nodes.has(node):blocked[node]=true
	for hit:Array in raw.ring_hits:
		if not main.nodes.has(hit[1]):blocked[hit[1]]=true
	if blocked.is_empty():return {}
	var selected:Array=[]
	for chain:Dictionary in topology(source):
		if not chain.nodes.any(func(node):return blocked.has(node)):continue
		if blocked.has(chain.nodes[0]) or blocked.has(chain.nodes[-1]):return {}
		if not Rules.adapter_points(source,chain).is_empty():return {}
		selected.append(chain)
	if selected.is_empty():return {}
	var result:Dictionary=candidate.duplicate(true)
	for chain:Dictionary in selected:Chains._hide(result,chain)
	for chain:Dictionary in selected:
		for edge:int in chain.edges:result.traces[edge]=source.traces[edge];result.trace_ends[edge]=source.trace_ends[edge]
		for node:String in chain.nodes.slice(1,-1):result.rings[node]=source.rings[node];result.slots[node]=source.slots[node]
		var path:Array=Rules.Router.System.Entries.joined(source,chain)
		for i:int in range(0,path.size(),2):
			var x:int=int(path[i]);var y:int=int(path[i+1])
			if x<0 or y<0 or x>=pool.x.size() or y>=pool.y.size() or pool.x[x]!=path[i] or pool.y[y]!=path[i+1]:return {}
		result=Chains._place_path(result,chain,path,true,{},false,true)
		if result.is_empty():return {}
		if not Components.same_points(Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(result,chain)),Chains.Repair._simplify_path(path)):return {}
	return result if Runtime.admissible(result,source) else {}
