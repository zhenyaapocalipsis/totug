extends RefCounted

const Metrics=preload("res://core/map/board_metrics.gd")
const Boundary=preload("res://core/map/board_boundary_layout.gd")
const Integers=preload("res://core/map/board_integer_constraints.gd")
const Joint=preload("res://core/map/board_joint_compaction.gd")
const MAX_SHIFT:=24


static func repair(s: Dictionary,forced: Dictionary = {}) -> Dictionary:
	# The assembly solver may already have certified the complete geometry.
	# Do not choose a second city assignment for that same drawing.
	if forced.is_empty() and int(s.get("city_gap",0))>=Metrics.CITY_GAP and int(s.get("ring_gap",0))>=Metrics.RING_GAP and int(s.get("ring_city_gap",0))>=Metrics.RING_CITY_GAP and int(s.get("city_trace_gap",0))>=Metrics.CITY_TRACE_GAP and int(s.get("ring_trace_gap",0))>=Metrics.RING_TRACE_GAP and int(s.get("parallel_trace_gap",0))>=Metrics.PARALLEL_TRACE_GAP and Boundary.Chains.Quality.city_spacing_issues(s).is_empty() and Joint._valid(s):return s
	var joint:=try_joint(s,forced)
	if not joint.is_empty():return joint
	return _fallback(s,forced)


static func try_reframed(s: Dictionary,forced: Dictionary = {},state_limit := 4) -> Dictionary:
	var frames:=separate(s,forced)
	if not frames.get("city_spacing",{}).get("complete",false):return {}
	return try_joint(frames,forced,state_limit)


## A failed orthogonal representation returns immediately so the caller can
## try another tile embedding before invoking legacy local wire repair.
static func try_joint(s: Dictionary,forced: Dictionary = {},state_limit := 512,diagnostics: Dictionary = {}) -> Dictionary:
	s=Joint.prepare_source(s)
	return _try_representation(s,s,forced,state_limit,diagnostics)


## The caller already supplies complete normal connection shapes. Compact
## their lanes and city envelopes together under one absolute deadline;
## avoid the legacy unbounded preparation/repair fallback on this path.
static func try_joint_budgeted(s: Dictionary,deadline: int,diagnostics: Dictionary = {}) -> Dictionary:
	if Time.get_ticks_msec()>=deadline:return {}
	var template:=Joint._model(s,s,true)
	if template.is_empty() or Time.get_ticks_msec()>=deadline:return {}
	var fixed_deadline:=mini(deadline,Time.get_ticks_msec()+maxi(20,(deadline-Time.get_ticks_msec())/3))
	var fixed:=Joint.search_fixed(s,fixed_deadline,diagnostics,template)
	if not fixed.is_empty():return fixed
	# This entry point receives a nearly complete but colliding drawing;
	# its old geometric separation order is not a certified embedding.
	# Do not spend the entire short budget preserving that invalid order
	# before considering the other legal separation directions.
	return _joint_search(s,{},32,diagnostics,template,true,deadline)


## Keep the original normal faces and lane directions while assigning a
## new city layout. Re-inferring an embedding after moving only its city
## pins can collapse short edges or reverse their exits.
static func try_joint_placement(source: Dictionary,placement: Dictionary,forced: Dictionary = {},state_limit := 512,diagnostics: Dictionary = {}) -> Dictionary:
	var prepared:=Joint.prepare_source(source)
	prepared=preload("res://core/map/board_embedding_repair.gd").boundary(prepared,placement)
	diagnostics["boundary_connections_rebuilt"]=prepared.get("boundary_connections_rebuilt",0)
	return _try_representation(prepared,placement,forced,state_limit,diagnostics)


static func _try_representation(source: Dictionary,placement: Dictionary,forced: Dictionary,state_limit: int,diagnostics: Dictionary,deadline:=9223372036854775807) -> Dictionary:
	if Time.get_ticks_msec()>=deadline:return {}
	var template:=Joint._model(source,placement,true)
	if template.is_empty():return {}
	var stable:=_joint_search(placement,forced,state_limit,diagnostics,template,false,deadline)
	if not stable.is_empty():return stable
	return _joint_search(placement,forced,state_limit,diagnostics,template,true,deadline)


static func search_lanes(source:Dictionary,placement:Dictionary,faces:Dictionary,accept:Callable,deadline:int,cancelled:Callable,ring_centres:Dictionary={},horizontal_lanes:Dictionary={},state_limit:int=128)->Dictionary:
	if Time.get_ticks_msec()>=deadline or cancelled.call():return {}
	var template:=Joint._model(source,placement,true,faces)
	if template.is_empty():return {}
	for id:String in ring_centres:
		if not template.ring_points.has(id):return {}
		var point:int=template.ring_points[id]
		for axis:int in 2:
			var variable:int=template.point_vars[axis][point]
			if not Joint.Difference.fix(template.graph[axis],variable,ring_centres[id][axis]):return {}
	for edge:int in horizontal_lanes:
		var line:Array=template.lines[edge]
		if line.size()!=2:return {}
		var variable:int=template.point_vars[1][line[0]]
		if variable!=template.point_vars[1][line[1]] or not Joint.Difference.fix(template.graph[1],variable,horizontal_lanes[edge]):return {}
	return _joint_search(placement,{},state_limit,{},template,true,deadline,cancelled,accept)


static func _joint_search(s: Dictionary,forced: Dictionary,state_limit: int,diagnostics: Dictionary,template: Dictionary,allow_reorder: bool,deadline:=9223372036854775807,cancelled:Callable=Callable(),accept:Callable=Callable()) -> Dictionary:
	var pending: Array=[[]];var visited:={};var work:=state_limit
	while not pending.is_empty() and work>0:
		if Time.get_ticks_msec()>=deadline or cancelled.is_valid() and cancelled.call():return {}
		var cuts: Array=pending.pop_back();var keys:=[]
		for cut: Array in cuts:keys.append(str(cut))
		keys.sort();var signature:=str(keys)
		if visited.has(signature):continue
		visited[signature]=true;work-=1
		var projection:=Joint.project(s,cuts,template)
		if projection.is_empty():
			diagnostics["projection_failures"]=int(diagnostics.get("projection_failures",0))+1
			continue
		if state_limit<512:projection["choice_limit"]=4096
		projection["deadline"]=deadline
		var frames:=separate(s,forced,[],projection)
		if not frames.get("city_spacing",{}).get("complete",false):
			diagnostics["frame_conflict"]=frames.get("city_spacing",{}).get("conflict",[])
			continue
		var failure:={};var solved:=Joint.repair(s,frames,cuts,failure,template,allow_reorder,deadline,cancelled)
		if not solved.is_empty() and (not accept.is_valid() or accept.call(solved)):
			solved.city_spacing["joint_states"]=visited.size()
			return solved
		if not diagnostics.has("hexes"):diagnostics["hexes"]={}
		for id: String in failure.get("nodes",[]):
			var hex:=id.get_slice(":",0)
			diagnostics.hexes[hex]=int(diagnostics.hexes.get(hex,0))+1
		# A separation which fit fixed city coordinates can block a later
		# road. Backtrack those earlier disjunctions too, rather than freezing
		# the first locally legal axis and rebuilding individual segments.
		pending.append_array(failure.get("branches",[]))
		var previous: Array=failure.get("cuts",cuts);var options: Array=failure.get("options",[])
		for i in range(options.size()-1,-1,-1):
			var option: Array=options[i]
			var next:=previous.duplicate(true);next.append(option.slice(0,4))
			pending.append(next)
	return {}


static func _fallback(s: Dictionary,forced: Dictionary) -> Dictionary:
	var result:=separate(s,forced)
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("CITY FRAMES ",result.get("city_spacing",{}))
	if not result.get("city_spacing",{}).get("complete",false):return result
	if result.sites==s.sites:return result
	# Separating city frames can require a different normal exit, not just
	# translating its old lane. Re-reserve complete affected connections in
	# that placement and solve all lanes together before local backtracking.
	var reframed:=try_joint(result)
	if not reframed.is_empty():return reframed
	var compact:=preload("res://core/map/board_joint_compaction.gd").repair(s,result)
	if not compact.is_empty():return compact
	var compaction_source:=s
	var basis:=s.duplicate(true)
	if not Boundary.Chains.Quality.city_spacing_issues(basis).is_empty():basis.erase("city_gap")
	if Boundary.Chains._valid(basis):
		var normal:=preload("res://core/map/board_entry_routes.gd").repair(basis)
		compaction_source=normal
		compact=preload("res://core/map/board_joint_compaction.gd").repair(normal,result)
		if not compact.is_empty():return compact
	# Lazy obstacle constraints first preserve existing complete roads. Only
	# a newly discovered city/stroke obstruction adds a disjunction, so the
	# same collision cannot trigger repeated coordinate nudges.
	var restrictions:=[];var seen:={}
	while true:
		var added:=false
		for obstruction: Dictionary in _obstructions(s,result):
			var key:=str(obstruction)
			if not seen.has(key):seen[key]=true;restrictions.append(obstruction);added=true
		if not added:break
		if OS.get_environment("SYSTEM_DETAIL")=="1":print("CITY OBSTACLES ",restrictions.size())
		var candidate:=separate(s,forced,restrictions)
		if OS.get_environment("SYSTEM_DETAIL")=="1":print("CITY OBSTACLE FRAMES ",candidate.get("city_spacing",{}))
		if not candidate.get("city_spacing",{}).get("complete",false):break
		result=candidate
		compact=preload("res://core/map/board_joint_compaction.gd").repair(compaction_source,result)
		if not compact.is_empty():return compact
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("CITY WIRING ",Boundary.Chains.Quality.inspect(result))
	var wired:=preload("res://core/map/board_initial_routes.gd").repair(result)
	if not wired.is_empty():return wired
	result=Boundary.Chains.Repair.repair(result,false,false,{"left":20000},true)
	return result


## Rectangle separation is a disjunction of four difference constraints.
## Preserve the old relative order and try the least displacement axis
## first. Bounds propagation solves each chosen system exactly; an
## infeasible axis is backtracked, rather than pushing cities cyclically.
static func separate(s: Dictionary,forced: Dictionary = {},obstacles: Array = [],projection: Dictionary = {}) -> Dictionary:
	if s.has("tile_zones") and forced.is_empty() and obstacles.is_empty() and projection.is_empty() and not _current_frames_fit(s,forced,projection):
		s=preload("res://core/map/board_tile_packing.gd").arrange(s)
	if obstacles.is_empty() and _current_frames_fit(s,forced,projection):
		var unchanged:=s.duplicate(true)
		unchanged["city_gap"]=Metrics.CITY_GAP;unchanged["ring_gap"]=Metrics.RING_GAP;unchanged["ring_city_gap"]=Metrics.RING_CITY_GAP;unchanged["city_corner_gap"]=Metrics.CITY_CORNER_GAP
		unchanged["ring_trace_gap"]=Metrics.RING_TRACE_GAP
		unchanged["city_spacing"]={"moved":0,"moved_ids":[],"work_left":0,"move_limit":MAX_SHIFT,"complete":true}
		return unchanged
	var result:={}
	for limit in ([MAX_SHIFT] if not forced.is_empty() else [MAX_SHIFT,MAX_SHIFT*2,MAX_SHIFT*4]):
		if Time.get_ticks_msec()>=int(projection.get("deadline",9223372036854775807)):return _failed(s,"placement_budget","expired")
		result=_separate(s,forced,obstacles,limit,projection)
		if result.get("city_spacing",{}).get("complete",false):return result
		if s.has("tile_zones") and not projection.is_empty():
			if Time.get_ticks_msec()>=int(projection.get("deadline",9223372036854775807)):return _failed(s,"placement_budget","expired")
			result=_separate(s,forced,obstacles,limit,projection,true)
			if result.get("city_spacing",{}).get("complete",false):return result
	return result


## Zero displacement is already the minimum city-movement objective.
## Certify this feasible point against every projected wire inequality
## before constructing and closing the larger signed city matrix.
static func _current_frames_fit(s: Dictionary,forced: Dictionary,projection: Dictionary) -> bool:
	if s.get("frame_bounds",[]).size()!=4:return false
	if not Boundary.Chains.Quality.city_spacing_issues(s).is_empty() or not Boundary.Chains.Quality.layout_issues(s).is_empty():return false
	for id: String in forced:
		if not s.sites.has(id) or Vector2(s.sites[id].rect[0],s.sites[id].rect[1])!=forced[id]:return false
	for id: String in projection.get("lower",{}):
		if not s.sites.has(id) or not projection.get("upper",{}).has(id):return false
		for axis in 2:
			var value: float=s.sites[id].rect[axis]
			if value<projection.lower[id][axis] or value>projection.upper[id][axis]:return false
	for edge: Array in projection.get("edges",[]):
		if not s.sites.has(edge[0]) or not s.sites.has(edge[1]):return false
		if s.sites[edge[1]].rect[edge[2]]-s.sites[edge[0]].rect[edge[2]]<edge[3]:return false
	return true


static func _separate(s: Dictionary,forced: Dictionary,obstacles: Array,limit: int,projection: Dictionary,flexible_centres:=false) -> Dictionary:
	var frame: Array=s.get("frame_bounds",[])
	if frame.size()!=4:return s
	var ids: Array=s.sites.keys();var boxes:=[];var lower:=[];var upper:=[];var choices:=[];var roles:=[]
	for id: String in ids:
		var r: Array=s.sites[id].rect;var box:=Rect2(r[0],r[1],r[2],r[3]);boxes.append(box)
		var lo:=box.position-Vector2(limit,limit);var hi:=box.position+Vector2(limit,limit)
		for axis in 2:
			lo[axis]=maxf(lo[axis],frame[axis]);hi[axis]=minf(hi[axis],frame[axis]+frame[axis+2]-box.size[axis])
			var zone: Array=preload("res://core/map/board_tile_zones.gd").city_bounds(s,id)
			if s.has("tile_zones"):
				if zone.size()!=4:return _failed(s,id,"missing_tile_zone")
				lo[axis]=maxf(lo[axis],ceili(zone[axis]));hi[axis]=minf(hi[axis],floori(zone[axis]+zone[axis+2]-box.size[axis]))
			if _locked(s,id,axis):
				if box.position[axis]<lo[axis] or box.position[axis]>hi[axis]:return _failed(s,id,"locked_outside_domain")
				lo[axis]=box.position[axis];hi[axis]=box.position[axis]
			elif s.has("edge_snap"):
				lo[axis]=maxf(lo[axis],frame[axis]+float(s.edge_snap)+1)
				hi[axis]=minf(hi[axis],frame[axis]+frame[axis+2]-box.size[axis]-float(s.edge_snap)-1)
			if forced.has(id):
				var target: float=forced[id][axis]
				if target<lo[axis] or target>hi[axis]:return _failed(s,id,"fixed_coordinate")
				lo[axis]=target;hi[axis]=target
			if projection.get("lower",{}).has(id):
				lo[axis]=maxf(lo[axis],projection.lower[id][axis]);hi[axis]=minf(hi[axis],projection.upper[id][axis])
			if lo[axis]>hi[axis]:return _failed(s,id,"coordinate_domain")
		lower.append(lo);upper.append(hi)
	for a in ids.size():
		for b in range(a+1,ids.size()):
			var gap:=Vector2.ZERO;var options:=[]
			for axis in 2:gap[axis]=maxf(boxes[b].position[axis]-boxes[a].end[axis],boxes[a].position[axis]-boxes[b].end[axis])
			var separated:=false
			for axis in 2:
				if lower[b][axis]-upper[a][axis]>=boxes[a].size[axis]+Metrics.CITY_GAP or lower[a][axis]-upper[b][axis]>=boxes[b].size[axis]+Metrics.CITY_GAP:separated=true
			if separated:continue
			var axes: Array=[0,1] if gap.x>=gap.y else [1,0]
			for axis: int in axes:
				var from: int=a if boxes[a].get_center()[axis]<=boxes[b].get_center()[axis] else b
				var to: int=b if from==a else a
				var distance: float=boxes[from].size[axis]+Metrics.CITY_GAP
				if upper[to][axis]-lower[from][axis]>=distance:options.append([from,to,axis,distance])
			# Cell boundaries can make the old order infeasible. A city may
			# change order inside its own tile; keep both separating signs.
			if s.has("tile_zones"):
				for axis: int in axes:
					var from: int=b if boxes[a].get_center()[axis]<=boxes[b].get_center()[axis] else a
					var to: int=b if from==a else a
					var distance: float=boxes[from].size[axis]+Metrics.CITY_GAP
					if upper[to][axis]-lower[from][axis]>=distance:options.append([from,to,axis,distance])
			if options.is_empty():return _failed(s,ids[a],ids[b])
			choices.append(options)
	var centres: Array=[[],[]];var constraints:=[];var groups:={}
	var origin:=lower.size();lower.append(Vector2.ZERO);upper.append(Vector2.ZERO)
	for obstacle: Dictionary in obstacles:
		var city: int=ids.find(obstacle.city)
		if city<0:continue
		var box: Rect2=obstacle.box;var options:=[]
		for axis in 2:
			var before:=floorf(box.position[axis]-boxes[city].size[axis]-obstacle.gap)
			var after:=ceilf(box.end[axis]+obstacle.gap)
			if lower[city][axis]<=before:options.append([city,origin,axis,-before])
			if upper[city][axis]>=after:options.append([origin,city,axis,after])
		if options.is_empty():return _failed(s,obstacle.city,"stroke_clearance")
		choices.append(options)
	for i in ids.size():
		var hex: String=ids[i].get_slice(":",0)
		if not s.get("column_by_hex",{}).has(hex):continue
		if not s.has("tile_zones") and not s.get("column_anchors",{}).get(hex,"").is_empty():continue
		if not s.has("tile_zones") and s.column_by_hex[hex] in [0,4]:continue
		if not groups.has(hex):groups[hex]=[]
		groups[hex].append(i)
	for hex: String in groups:
		var centred: Array=preload("res://core/map/board_tile_zones.gd").centred_axes(s,hex) if s.has("tile_zones") else [true,false]
		for axis in 2:
			if not centred[axis]:continue
			if flexible_centres:
				var zone: Array=s.tile_zones[hex]
				roles.append({"ids":groups[hex],"axis":axis,"centre":float(zone[axis])+float(zone[axis+2])*0.5})
				continue
			var left: int=groups[hex][0];var right:=left
			for i: int in groups[hex]:
				if boxes[i].position[axis]<boxes[left].position[axis]:left=i
				if boxes[i].end[axis]>boxes[right].end[axis]:right=i
			var sum: float=boxes[left].position[axis]+boxes[right].position[axis]
			if s.has("tile_zones"):
				var zone: Array=s.tile_zones[hex];var centre: float=zone[axis]+zone[axis+2]*0.5
				# Whole city envelopes use integer bounds and half-pixel centres.
				sum=roundi(2.0*centre-boxes[right].size[axis])
				if left==right:sum=2*roundi(centre-boxes[right].size[axis]*0.5)
			elif s.get("column_axes",[]).size()==5:
				var column:=int(s.column_by_hex[hex]);var envelope_sum:=roundi(sum+boxes[right].size.x)
				sum=2.0*float(s.column_axes[column])+posmod(envelope_sum,2)-boxes[right].size.x
			centres[axis].append([left,right,sum,boxes[left].position[axis]])
			for i: int in groups[hex]:
				if i!=left:constraints.append([left,i,axis,0.0])
				if i!=right:constraints.append([i,right,axis,boxes[i].size[axis]-boxes[right].size[axis]])
	for edge: Array in projection.get("edges",[]):
		var from:=ids.find(edge[0]);var to:=ids.find(edge[1])
		if from>=0 and to>=0:constraints.append([from,to,edge[2],edge[3]])
	if not _propagate(constraints,lower,upper):return _failed(s,"projected_wires","incompatible")
	choices.sort_custom(func(a,b):return a.size()<b.size() if a.size()!=b.size() else _choice_need(a,boxes)>_choice_need(b,boxes))
	var matrix: Array=[Integers.create(lower,upper,centres[0]),{}]
	if not centres[1].is_empty() or flexible_centres:matrix[1]=Integers.create(lower,upper,centres[1],1)
	if matrix[0].is_empty() or ((not centres[1].is_empty() or flexible_centres) and matrix[1].is_empty()):return _failed(s,"axis_constraints","incompatible")
	for c: Array in constraints:
		if not matrix[c[2]].is_empty() and not Integers.impose(matrix[c[2]],c[0],c[1],int(c[3])):return _failed(s,"axis_constraints","incompatible")
	var allowance:=16384 if forced.is_empty() and obstacles.is_empty() else choices.size()+128
	var work:={"left":mini(allowance,int(projection.get("choice_limit",allowance)))}
	if projection.has("deadline"):work["deadline"]=int(projection.deadline)
	if flexible_centres:work["deadline"]=mini(int(projection.get("deadline",Time.get_ticks_msec()+150)),Time.get_ticks_msec()+150)
	var solution:=_choose_roles(roles,0,boxes,choices,constraints,lower,upper,work,matrix) if flexible_centres else _choose(choices,0,constraints,lower,upper,work,matrix)
	if solution.is_empty():return _failed(s,"placement_budget" if Time.get_ticks_msec()>int(work.get("deadline",9223372036854775807)) else "constraints",str(work.left))
	var bounds_lo: Array=solution.lower;var bounds_hi: Array=solution.upper;constraints=solution.constraints;matrix=solution.matrix
	for i in ids.size():
		for axis in 2:
			var interval:=Integers.bounds(matrix[axis],i) if not matrix[axis].is_empty() else Vector2i(ceili(bounds_lo[i][axis]),floori(bounds_hi[i][axis]))
			var value:=clampf(boxes[i].position[axis],interval.x,interval.y)
			if not matrix[axis].is_empty() and not Integers.fix(matrix[axis],i,int(value)):return _failed(s,"integer_assignment",ids[i])
			bounds_lo[i][axis]=value;bounds_hi[i][axis]=value
			if not _propagate(constraints,bounds_lo,bounds_hi):return _failed(s,"assignment",ids[i])
	var result:=s.duplicate(true);var shifts:={}
	for i in ids.size():
		var shift: Vector2=bounds_lo[i]-boxes[i].position
		if shift!=Vector2.ZERO:shifts[ids[i]]=shift
	Boundary._translate(result,shifts)
	result["city_gap"]=Metrics.CITY_GAP
	result["ring_gap"]=Metrics.RING_GAP;result["ring_city_gap"]=Metrics.RING_CITY_GAP
	result["ring_trace_gap"]=Metrics.RING_TRACE_GAP
	result["city_corner_gap"]=Metrics.CITY_CORNER_GAP
	result["city_spacing"]={"moved":shifts.size(),"moved_ids":shifts.keys(),"work_left":work.left,"move_limit":limit,"complete":true}
	if not Boundary.Chains.Quality.city_spacing_issues(result).is_empty() or not Boundary.Chains.Quality.layout_issues(result).is_empty():return _failed(s,"placement_audit",str(Boundary.Chains.Quality.layout_issues(result)))
	return result


## The city envelope's extrema are discrete choices. Wire projection can
## force a different city to become an extremum after relocation, so the
## old picture's extrema cannot be imposed as permanent inequalities.
## Each branch adds exact signed sums and complete envelope bounds.
static func _choose_roles(roles: Array,at: int,boxes: Array,choices: Array,constraints: Array,lower: Array,upper: Array,work: Dictionary,matrix: Array) -> Dictionary:
	if int(work.left)<=0 or Time.get_ticks_msec()>int(work.get("deadline",9223372036854775807)):return {}
	if at==roles.size():
		if roles.is_empty():return _choose(choices,0,constraints,lower,upper,work,matrix)
		# One fixed choice of envelope extrema must not spend the entire
		# branch budget before another legal left/right or top/bottom pair
		# is tried. Road projection often makes that first choice infeasible.
		var allowance:=mini(int(work.left),64)
		var leaf:={"left":allowance,"deadline":int(work.get("deadline",9223372036854775807))}
		var found:=_choose(choices,0,constraints,lower,upper,leaf,matrix)
		work.left-=allowance-maxi(0,int(leaf.left))
		return found
	var role: Dictionary=roles[at];var axis: int=role.axis;var pairs:=[]
	for left: int in role.ids:
		for right: int in role.ids:
			var possible:=true
			for other: int in role.ids:
				if other!=left and Integers.implies(matrix[axis],other,left,1):possible=false;break
				if other!=right and Integers.implies(matrix[axis],right,other,int(boxes[right].size[axis]-boxes[other].size[axis])+1):possible=false;break
			if possible:pairs.append([left,right])
	pairs.sort_custom(func(a,b):
		var x:=absf(boxes[a[0]].position[axis]+boxes[a[1]].end[axis]-2*float(role.centre));var y:=absf(boxes[b[0]].position[axis]+boxes[b[1]].end[axis]-2*float(role.centre))
		return x<y if x!=y else (a[0]<b[0] if a[0]!=b[0] else a[1]<b[1]))
	for pair: Array in pairs:
		var left: int=pair[0];var right: int=pair[1];var target: float=2*float(role.centre)-boxes[right].size[axis];var sums: Array=[roundi(target)]
		for value in [floori(target),ceili(target),roundi(target)-1,roundi(target)+1]:
			if not sums.has(value) and absf(value-target)<=1.0001:sums.append(value)
		if left==right:
			sums=[]
			for value in range(ceili(target-1.00001),floori(target+1.00001)+1):
				if value%2==0:sums.append(value)
		for total: int in sums:
			if int(work.left)<=0 or Time.get_ticks_msec()>int(work.get("deadline",9223372036854775807)):return {}
			work.left-=1;var graph:=Integers.fork(matrix[axis])
			if not Integers.sum_equals(graph,left,right,total):continue
			var rules:=constraints.duplicate();var possible:=true
			for other: int in role.ids:
				for rule: Array in [[left,other,axis,0],[other,right,axis,int(boxes[other].size[axis]-boxes[right].size[axis])]]:
					if not Integers.impose(graph,rule[0],rule[1],rule[3]):possible=false;break
					rules.append(rule)
				if not possible:break
			if not possible:continue
			var lo:=lower.duplicate();var hi:=upper.duplicate()
			for i in lo.size():
				var interval:=Integers.bounds(graph,i);lo[i][axis]=maxf(lo[i][axis],interval.x);hi[i][axis]=minf(hi[i][axis],interval.y)
			if not _propagate(rules,lo,hi):continue
			var next:=matrix.duplicate();next[axis]=graph
			var found:=_choose_roles(roles,at+1,boxes,choices,rules,lo,hi,work,next)
			if not found.is_empty():return found
	return {}


static func _choose(choices: Array,at: int,constraints: Array,lower: Array,upper: Array,work: Dictionary,matrix: Array) -> Dictionary:
	work.left-=1
	if work.left<0 or Time.get_ticks_msec()>int(work.get("deadline",9223372036854775807)):return {}
	# Most distant pairs are already separated by lane projection, fixed
	# columns or previously chosen inequalities. Certify and skip them;
	# copying the complete signed matrix for such pairs adds no constraint.
	while at<choices.size():
		var implied:=false
		for c: Array in choices[at]:
			if (not matrix[c[2]].is_empty() and Integers.implies(matrix[c[2]],c[0],c[1],int(c[3]))) or lower[c[1]][c[2]]-upper[c[0]][c[2]]>=c[3]:implied=true;break
			if matrix[c[2]].is_empty():
				for known: Array in constraints:
					if known[2]==c[2] and known[0]==c[0] and known[1]==c[1] and known[3]>=c[3]:implied=true;break
			if implied:break
		if not implied:break
		at+=1
	if at==choices.size():return {"lower":lower,"upper":upper,"constraints":constraints,"matrix":matrix}
	for constraint: Array in choices[at]:
		var next:=constraints.duplicate();next.append(constraint)
		var lo:=lower.duplicate();var hi:=upper.duplicate()
		var next_matrix:=matrix.duplicate();var axis: int=constraint[2]
		if not matrix[axis].is_empty():
			# Packed arrays are shared by a shallow dictionary copy. A failed
			# branch must never tighten the parent's shortest-path matrix.
			next_matrix[axis]=Integers.fork(matrix[axis])
			if not Integers.impose(next_matrix[axis],constraint[0],constraint[1],int(constraint[3])):continue
			for i in lo.size():
				var interval:=Integers.bounds(next_matrix[axis],i);lo[i][axis]=interval.x;hi[i][axis]=interval.y
		if not _propagate(next,lo,hi):continue
		var result:=_choose(choices,at+1,next,lo,hi,work,next_matrix)
		if not result.is_empty():return result
	return {}


static func _choice_need(options: Array,boxes: Array) -> float:
	var need:=INF
	for c: Array in options:
		var a: float=boxes[c[0]].position[c[2]] if c[0]<boxes.size() else 0.0
		var b: float=boxes[c[1]].position[c[2]] if c[1]<boxes.size() else 0.0
		need=minf(need,maxf(0,c[3]-(b-a)))
	return need


## Keep a group's two bounding frames symmetric about its existing column
## axis. Enumerating the bounded integer left coordinate eliminates the
## equality x_left+x_right=constant exactly, then propagation handles all
## remaining difference constraints. Satellites can move without drift.
static func _centres(groups: Array,at: int,constraints: Array,lower: Array,upper: Array,work: Dictionary) -> Dictionary:
	work.left-=1
	if work.left<0:return {}
	if at==groups.size():return {"lower":lower,"upper":upper,"constraints":constraints}
	var group: Array=groups[at];var left: int=group[0];var right: int=group[1]
	var candidates:=[]
	for x in range(ceili(lower[left].x),floori(upper[left].x)+1):candidates.append(x)
	candidates.sort_custom(func(a,b):return absf(a-group[3])<absf(b-group[3]) if absf(a-group[3])!=absf(b-group[3]) else a<b)
	for x: int in candidates:
		var y: float=group[2]-x
		if y<lower[right].x or y>upper[right].x or (left==right and y!=x):continue
		var lo:=lower.duplicate();var hi:=upper.duplicate()
		lo[left].x=x;hi[left].x=x;lo[right].x=y;hi[right].x=y
		if not _propagate(constraints,lo,hi):continue
		var result:=_centres(groups,at+1,constraints,lo,hi,work)
		if not result.is_empty():return result
	return {}


static func _propagate(constraints: Array,lower: Array,upper: Array) -> bool:
	for pass_index in range(lower.size()+1):
		var changed:=false
		for c: Array in constraints:
			var a: int=c[0];var b: int=c[1];var axis: int=c[2];var distance: float=c[3]
			var lo: float=maxf(lower[b][axis],lower[a][axis]+distance)
			var hi: float=minf(upper[a][axis],upper[b][axis]-distance)
			if lo>upper[b][axis] or hi<lower[a][axis]:return false
			if lo!=lower[b][axis]:lower[b][axis]=lo;changed=true
			if hi!=upper[a][axis]:upper[a][axis]=hi;changed=true
		if not changed:return true
	return false


static func _locked(s: Dictionary,id: String,axis: int) -> bool:
	if s.get("fixed_sites",[]).has(id) or s.get("edge_sites",{}).get(id,[false,false])[axis]:return true
	# The centre is enforced by the paired envelope equality, not by
	# freezing an arbitrary anchor city. Native rigid diagrams and actual
	# border frames retain their explicit locks.
	if s.has("tile_zones"):return false
	if axis==1 and s.get("boundary_rows",{}).has(id.get_slice(":",0)):return true
	if axis!=0:return false
	var hex:=id.get_slice(":",0);var anchor: String=s.get("column_anchors",{}).get(hex,"")
	if not anchor.is_empty():return anchor==id
	if s.get("column_by_hex",{}).get(hex,-1) in [0,4]:return false
	return false


static func _obstructions(source: Dictionary,moved: Dictionary) -> Array:
	var own:={};var result:=[]
	for chain: Dictionary in Boundary.Chains.chains(source):
		for id: String in [chain.nodes[0],chain.nodes[-1]]:
			if not source.sites.has(id):continue
			if not own.has(id):own[id]={}
			for edge: int in chain.edges:own[id][edge]=true
	for id: String in moved.sites:
		if source.sites[id].rect==moved.sites[id].rect:continue
		var box:=Boundary.Chains.Repair._node_rect(moved,id)
		for ring: String in source.rings:
			var obstacle:=Boundary.Chains.Repair._node_rect(source,ring)
			if box.grow(2).intersects(obstacle):result.append({"city":id,"box":obstacle,"gap":2})
		for edge in source.traces.size():
			if own.get(id,{}).has(edge):continue
			var flat: Array=source.traces[edge]
			for k in range(0,flat.size()-2,2):
				var a:=Vector2(flat[k],flat[k+1]);var b:=Vector2(flat[k+2],flat[k+3])
				var obstacle:=Rect2(a.min(b),(b-a).abs()+Vector2.ONE)
				if box.grow(1).intersects(obstacle):result.append({"city":id,"box":obstacle,"gap":1})
	return result


static func _failed(s: Dictionary,a: String,b: String) -> Dictionary:
	if OS.get_environment("SYSTEM_DETAIL")=="1":print("CITY DOMAIN FAILURE ",a," ",b)
	var result:=s.duplicate(true);result["city_gap"]=Metrics.CITY_GAP
	result["city_spacing"]={"complete":false,"conflict":[a,b]}
	return result
