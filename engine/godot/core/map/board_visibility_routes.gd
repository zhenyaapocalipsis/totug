extends RefCounted

const Metrics=preload("res://core/map/board_metrics.gd")
const Quality=preload("res://core/map/board_quality.gd")
const Geometry=preload("res://core/map/board_trace_geometry.gd")
const DIRECTIONS: Array[Vector2i]=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const LARGE:=900000000000000000


## Search a finite orthogonal visibility lattice. Obstacle boundaries and
## legal face pins define its coordinates; no viewport-sized pixel flood
## is needed. The cost orders bends before length. The caller checks full
## ordered marker placement and may reject a path and continue the search.
## work.retry_rejections opts recursive, budget-dependent predicates into
## reconsidering rejected leaves after the unexplored frontier. Pure audits
## retain the default finite-rejection cache and 24-candidate limit.
static func route(s: Dictionary,chain: Dictionary,sides: Dictionary,occupied: Dictionary,accept: Callable,abort: Callable = Callable(),marker_clearance := false,corner_clearance:=false,work: Dictionary={}) -> Array:
	if abort.is_valid() and abort.call():return []
	# A caller may retain an unfinished search only for the same geometry
	# and acceptance policy. A changed obstacle, terminal or mode invalidates
	# all labels; completed candidates still go through the caller's audit.
	if work.get("resume",false):
		var key:=var_to_bytes([s,chain,sides,occupied,marker_clearance,corner_clearance,work.get("retry_rejections",false)]).hex_encode().sha256_text()
		if work.get("key","")!=key:
			var retry_rejections:bool=work.get("retry_rejections",false)
			var retry_epoch:Variant=work.get("retry_epoch")
			work.clear();work.resume=true;work.key=key
			if retry_rejections:work.retry_rejections=true
			if retry_epoch!=null:work.retry_epoch=retry_epoch
		if work.get("done",false):return []
		if work.has("retry_epoch") and work.get("paused_epoch",-1)==work.retry_epoch:return []
		if work.has("state"):
			var saved:Dictionary=work.state
			# A recursive predicate can reject only because a later leg ran
			# out of its slice. Drain the new frontier before revisiting old
			# leaves; otherwise repeated early rejections starve new paths.
			if work.get("retry_rejections",false):
				if saved.heap.is_empty():
					for leaf:Array in saved.get("deferred",[]):
						_push(saved.heap,leaf[0]);saved.tested_paths.erase(leaf[1])
					saved.deferred=[]
				saved.tested=0
			return _search(saved,accept,abort,work)
	var f: Array=s.frame_bounds;var frame:=Rect2i(f[0],f[1],f[2],f[3])
	var xs:={frame.position.x:true,frame.end.x-1:true};var ys:={frame.position.y:true,frame.end.y-1:true};var obstacles:=[];var corner_obstacles:=[]
	var marker_bounds:Array=s.get("marker_center_bounds",[])
	if marker_bounds.size()==4:
		xs[int(marker_bounds[0])]=true;xs[int(marker_bounds[0]+marker_bounds[2])-1]=true
		ys[int(marker_bounds[1])]=true;ys[int(marker_bounds[1]+marker_bounds[3])-1]=true
	for id: String in s.sites.keys()+s.rings.keys():
		if chain.nodes.slice(1,-1).has(id):continue
		var r:=_box(s,id);var gap:=int(s.get("city_trace_gap",Metrics.CITY_TRACE_GAP)) if s.sites.has(id) else int(s.get("ring_trace_gap",Metrics.RING_TRACE_GAP))
		if marker_clearance:gap=Metrics.RADIUS+(Metrics.RING_CITY_GAP if s.sites.has(id) else Metrics.RING_GAP)
		var lo:=r.position-Vector2i.ONE*gap;var hi:=r.end-Vector2i.ONE+Vector2i.ONE*gap
		obstacles.append([id,lo,hi])
		if corner_clearance:
			var radius_gap:=Metrics.RADIUS+(Metrics.RING_CITY_GAP if s.sites.has(id) else Metrics.RING_GAP)
			corner_obstacles.append([id,r.position-Vector2i.ONE*radius_gap,r.end-Vector2i.ONE+Vector2i.ONE*radius_gap])
		for axis in 2:
			var coords: Dictionary=xs if axis==0 else ys
			for value in [lo[axis]-1,lo[axis],hi[axis],hi[axis]+1,r.position[axis]-Metrics.RADIUS-Metrics.RING_CITY_GAP-1,r.end[axis]+Metrics.RADIUS+Metrics.RING_CITY_GAP]:coords[value]=true
	for edge in s.traces.size():
		if abort.is_valid() and abort.call():return []
		if chain.edges.has(edge):continue
		var path: Array=s.traces[edge];var gap:=Metrics.RADIUS+Metrics.RING_TRACE_GAP if marker_clearance else Metrics.PARALLEL_TRACE_GAP
		for k in range(0,path.size()-2,2):
			var a:=Vector2i(path[k],path[k+1]);var b:=Vector2i(path[k+2],path[k+3])
			var lo:=a.min(b)-Vector2i.ONE*gap;var hi:=a.max(b)+Vector2i.ONE*gap
			obstacles.append(["@edge"+str(edge),lo,hi,s.trace_ends[edge],a.min(b),a.max(b),a.x==b.x])
			if corner_clearance:
				var padding:=Vector2i.ONE*(Metrics.RADIUS+Metrics.RING_TRACE_GAP)
				var corner_lo:=a.min(b)-padding;var corner_hi:=a.max(b)+padding
				corner_obstacles.append(["@edge"+str(edge),corner_lo,corner_hi])
				for axis in 2:
					var coords: Dictionary=xs if axis==0 else ys
					coords[corner_lo[axis]-1]=true;coords[corner_hi[axis]+1]=true
			for axis in 2:
				var coords: Dictionary=xs if axis==0 else ys
				for value in [lo[axis]-1,lo[axis],hi[axis],hi[axis]+1]:coords[value]=true
				# Transverse parallel clearance does not forbid approaching a
				# perpendicular endpoint by one distinct native pixel. Retain
				# the raw endpoints as supports for these legal narrow passages.
				for value in [mini(a[axis],b[axis])-1,mini(a[axis],b[axis]),maxi(a[axis],b[axis]),maxi(a[axis],b[axis])+1]:coords[value]=true
	for id: String in [chain.nodes[0],chain.nodes[-1]]:
		var r:=_box(s,id)
		for axis in 2:
			var coords: Dictionary=xs if axis==0 else ys
			for value in [r.position[axis]+Metrics.CITY_PIN_INSET,r.end[axis]-Metrics.CITY_PIN_INSET-1,floori(r.get_center()[axis])]:coords[value]=true
		# A port band can lie strictly between all obstacle supports. It is
		# part of the visibility lattice, rather than only a filter applied
		# after the lattice has already discarded every legal entry pin.
		var window: Array=s.get("terminal_windows",{}).get(id,[])
		if window.size()==3:
			var coords: Dictionary=xs if window[0]==0 else ys
			for value in [int(window[1]),int(window[2]),floori((window[1]+window[2])*0.5)]:coords[value]=true
		if s.get("terminal_pins",{}).has(id):
			var pin: Vector2=s.terminal_pins[id]
			xs[roundi(pin.x)]=true;ys[roundi(pin.y)]=true
	var used:=occupied.duplicate()
	for id: String in [chain.nodes[0],chain.nodes[-1]]:
		if not s.rings.has(id):continue
		for edge in s.trace_ends.size():
			if chain.edges.has(edge) or not s.trace_ends[edge].has(id):continue
			var face:=Quality.ring_exit_side(s,edge,id)
			if face>=0:used[id]=int(used.get(id,0))|(1<<face)
	var starts:=_gates(s,chain.nodes[0],xs,ys,frame,obstacles,sides,used,marker_clearance)
	var finishes:=_gates(s,chain.nodes[-1],xs,ys,frame,obstacles,sides,used,marker_clearance)
	if starts.is_empty() or finishes.is_empty():return []
	var goal_groups:=_goal_groups(finishes)
	for gate: Array in starts+finishes:xs[gate[1].x]=true;ys[gate[1].y]=true
	var xx: Array=xs.keys().filter(func(x):return x>=frame.position.x and x<frame.end.x);xx.sort()
	var yy: Array=ys.keys().filter(func(y):return y>=frame.position.y and y<frame.end.y);yy.sort()
	var width:=xx.size();var height:=yy.size();var cells:=width*height
	var marker_count:=0
	if corner_clearance:
		for id: String in chain.nodes.slice(1,-1):
			if s.rings.has(id):marker_count+=1
	var run_levels:int=maxi(1,int(s.get("minimum_bend_run",0))+1)
	var mode_count:int=(marker_count+1)*2 if marker_count>0 else 1
	# Optional offline labels retain distinct ways around fixed cities.
	# Merging those paths solely by endpoint/direction discarded a longer
	# usable route after the shorter route failed complete marker audits.
	var cuts:Array=[]
	if s.get("retain_city_homotopies",false):
		for id:String in s.sites:
			if chain.nodes.has(id):continue
			var box:=_box(s,id)
			if frame.intersects(box):cuts.append([4*(box.position.x+box.size.x/2)+1,box.position.y])
	var topology_states:int=1<<cuts.size()
	var crossing_bits:=PackedInt32Array();crossing_bits.resize(cells);crossing_bits.fill(0)
	for index:int in cuts.size():
		var cut:Array=cuts[index]
		for x:int in range(width-1):
			if not (4*int(xx[x])<int(cut[0]) and int(cut[0])<4*int(xx[x+1])):continue
			for y:int in height:
				if int(yy[y])>=int(cut[1]):break
				crossing_bits[y*width+x]|=1<<index
	var stride:int=4*mode_count*run_levels*topology_states
	var xi:={};var yi:={}
	for i in width:xi[xx[i]]=i
	for i in height:yi[yy[i]]=i
	var blocked:=[]
	for axis in 2:
		var mask:=Image.create(width,height,false,Image.FORMAT_L8);mask.fill(Color.BLACK)
		for obstacle: Array in obstacles:
			if abort.is_valid() and abort.call():return []
			var bounds:=_motion_bounds(obstacle,axis,marker_clearance)
			_block_lattice(mask,xx,yy,bounds[0],bounds[1])
		blocked.append(mask.get_data())
	var corner_blocked:=PackedByteArray()
	if corner_clearance:
		var mask:=Image.create(width,height,false,Image.FORMAT_L8);mask.fill(Color.BLACK)
		for obstacle: Array in corner_obstacles:
			if abort.is_valid() and abort.call():return []
			_block_lattice(mask,xx,yy,obstacle[1],obstacle[2])
		if marker_bounds.size()==4:
			var left:int=xx.bsearch(int(marker_bounds[0]));var right:int=xx.bsearch(int(marker_bounds[0]+marker_bounds[2]))
			var top:int=yy.bsearch(int(marker_bounds[1]));var bottom:int=yy.bsearch(int(marker_bounds[1]+marker_bounds[3]))
			if left>0:mask.fill_rect(Rect2i(0,0,left,height),Color.WHITE)
			if right<width:mask.fill_rect(Rect2i(right,0,width-right,height),Color.WHITE)
			if top>0:mask.fill_rect(Rect2i(0,0,width,top),Color.WHITE)
			if bottom<height:mask.fill_rect(Rect2i(0,bottom,width,height-bottom),Color.WHITE)
		corner_blocked=mask.get_data()
	# Opposite arrivals at the same lattice point are different states.
	# Merging them by axis loses a legal approach when the cheaper arrival
	# points back out of the destination's normal entry lead.
	var distance:=PackedInt64Array();distance.resize(cells*stride);distance.fill(LARGE)
	var parent:=PackedInt32Array();parent.resize(cells*stride);parent.fill(-2)
	var roots:=PackedInt32Array();roots.resize(cells*stride);roots.fill(-1)
	var heuristic:=PackedInt64Array();heuristic.resize(cells*4);heuristic.fill(-1)
	var heap:=[];var targets:={};var leaves:=[]
	var bend_cost:=2*(frame.size.x*height+frame.size.y*width)+1
	for i in starts.size():
		var gate: Array=starts[i];var point: Vector2i=gate[1];var cell: int=yi[point.y]*width+xi[point.x]
		var cost:=absi(point.x-gate[0].x)+absi(point.y-gate[0].y)
		var state: int=cell*stride+mini(cost,run_levels-1)*4+gate[2];var estimate_index: int=cell*4+gate[2]
		if blocked[int(gate[2])%2][cell] or cost>=distance[state]:continue
		distance[state]=cost;parent[state]=-1;roots[state]=i
		heuristic[estimate_index]=_estimate(point,gate[2],goal_groups,bend_cost);_queue(heap,cost+heuristic[estimate_index],state,cost)
	for i in finishes.size():
		var point: Vector2i=finishes[i][1];var cell: int=yi[point.y]*width+xi[point.x]
		if blocked[int(finishes[i][2])%2][cell]:continue
		if not targets.has(cell):targets[cell]=[]
		targets[cell].append(i)
	var search:={"xx":xx,"yy":yy,"width":width,"height":height,"stride":stride,"run_levels":run_levels,"mode_count":mode_count,"crossing_bits":crossing_bits,"candidate_limit":int(s.get("visibility_candidate_limit",24)),"marker_count":marker_count,"required_markers":int(s.get("minimum_marker_turns",0)),"starts":starts,"finishes":finishes,"goal_groups":goal_groups,"blocked":blocked,"corner_blocked":corner_blocked,"bend_cost":bend_cost,"distance":distance,"parent":parent,"roots":roots,"heuristic":heuristic,"heap":heap,"targets":targets,"leaves":leaves,"tested":0,"tested_paths":{}}
	# Release the local packed-array aliases before the resumable search
	# mutates labels; otherwise copy-on-write would clone every label plane.
	distance=PackedInt64Array();parent=PackedInt32Array();roots=PackedInt32Array();heuristic=PackedInt64Array()
	return _search(search,accept,abort,work)


static func _search(search: Dictionary,accept: Callable,abort: Callable,work: Dictionary) -> Array:
	# Transitions depend only on marker mode and turn clearance. Reuse
	# their small immutable arrays without changing successor order.
	if not search.has("mode_table"):search.mode_table=_mode_table(int(search.marker_count))
	var mode_table:Array=search.mode_table
	var run_levels:int=int(search.get("run_levels",1))
	var mode_count:int=int(search.mode_count);var crossing_bits:PackedInt32Array=search.crossing_bits
	var resumable: bool=work.get("resume",false)
	var xx: Array=search.xx;var yy: Array=search.yy;var width: int=search.width;var height: int=search.height;var stride: int=search.stride;var marker_count: int=search.marker_count
	var starts: Array=search.starts;var finishes: Array=search.finishes;var goal_groups: Array=search.goal_groups;var blocked: Array=search.blocked;var corner_blocked: PackedByteArray=search.corner_blocked;var bend_cost: int=search.bend_cost
	var distance: PackedInt64Array=search.distance;var parent: PackedInt32Array=search.parent;var roots: PackedInt32Array=search.roots;var heuristic: PackedInt64Array=search.heuristic
	search.erase("distance");search.erase("parent");search.erase("roots");search.erase("heuristic")
	var deferred:Array=search.get("deferred",[]);search["deferred"]=deferred
	var heap: Array=search.heap;var targets: Dictionary=search.targets;var leaves: Array=search.leaves;var tested: int=search.tested;var tested_paths: Dictionary=search.tested_paths
	while not heap.is_empty():
		if abort.is_valid() and abort.call():
			if work.get("resume",false):
				search.distance=distance;search.parent=parent;search.roots=roots;search.heuristic=heuristic;search.tested=tested;work.state=search
			return []
		var item:Variant=_pop(heap);var state: int=item[1]
		if resumable:work.steps=int(work.get("steps",0))+1
		if state<0:
			var leaf: Array=leaves[-state-1]
			var path:=_path(leaf[0],parent,roots,starts,finishes[leaf[1]],xx,yy,width,stride)
			var path_key:=str(path)
			if tested_paths.has(path_key):continue
			var accepted: bool=not path.is_empty() and (not accept.is_valid() or accept.call(path))
			# Some older callers return true to stop enumeration on timeout.
			# A resumable search must retain that interrupted audit even when
			# the callback used this cancellation signal instead of false.
			if accepted and not (resumable and abort.is_valid() and abort.call()):
				work.erase("state");return path
			# An interrupted marker placement/audit has not rejected this
			# path. Put its leaf back so a later allowance can check it fully.
			if abort.is_valid() and abort.call():
				_push(heap,item)
				if work.get("resume",false):
					search.distance=distance;search.parent=parent;search.roots=roots;search.heuristic=heuristic;search.tested=tested;work.state=search
				return []
			if work.get("retry_rejections",false):deferred.append([item,path_key])
			tested_paths[path_key]=true
			tested+=1
			if int(search.candidate_limit)>0 and tested>=int(search.candidate_limit):
				if work.get("retry_rejections",false):
					search.distance=distance;search.parent=parent;search.roots=roots;search.heuristic=heuristic;search.tested=tested;work.state=search
					if work.has("retry_epoch"):work.paused_epoch=work.retry_epoch
				else:
					work.erase("state");work.done=true
				return []
			continue
		if item[2]!=distance[state]:continue
		var cell:=state/stride;var label:int=(state%stride)/4;var mode:int=(label/run_levels)%mode_count;var topology:int=label/(run_levels*mode_count);var run:int=label%run_levels;var incoming:=state%4;var axis:=incoming%2;var x:=cell%width;var y:=cell/width
		var point:=Vector2i(xx[x],yy[y])
		for index: int in targets.get(cell,[]):
			var gate: Array=finishes[index];var target_axis:=0 if gate[2] in [0,2] else 1
			if incoming==gate[2]:continue
			if gate.size()>3 and gate[3] and incoming!=(int(gate[2])+2)%4:continue
			if axis!=target_axis and run<run_levels-1:continue
			if marker_count>0:
				var final_modes:=_marker_modes(mode,axis!=target_axis,not corner_blocked[cell],marker_count)
				if not final_modes.any(func(next_mode: int):return next_mode/2>=int(search.get("required_markers",0)) and (next_mode%2==0 or next_mode/2==marker_count)):continue
			var cost: int=item[2]+absi(point.x-gate[0].x)+absi(point.y-gate[0].y)+(bend_cost if axis!=target_axis else 0)
			leaves.append([state,index]);_queue(heap,cost,-leaves.size(),cost)
		for side in 4:
			if side==(incoming+2)%4:continue
			var nx: int=x+DIRECTIONS[side].x;var ny: int=y+DIRECTIONS[side].y
			if nx<0 or ny<0 or nx>=width or ny>=height:continue
			var other:=ny*width+nx
			if blocked[side%2][other] or blocked[side%2][cell]:continue
			if parent[state]==-1 and side==(starts[roots[state]][2]+2)%4:continue
			if parent[state]==-1 and starts[roots[state]].size()>3 and starts[roots[state]][3] and side!=starts[roots[state]][2]:continue
			var next_axis:=side%2
			if axis!=next_axis and run<run_levels-1:continue
			var modes:Array=mode_table[mode][0 if axis==next_axis else (2 if not corner_blocked[cell] else 1)] if marker_count>0 else mode_table[0][0]
			var step:=absi(xx[nx]-xx[x])+absi(yy[ny]-yy[y])
			var cost: int=item[2]+step+(bend_cost if axis!=next_axis else 0)
			for next_mode: int in modes:
				var next_run:int=mini(run_levels-1,step+(run if axis==next_axis else 0))
				var next_topology:int=topology^(crossing_bits[cell if side==0 else other] if next_axis==0 else 0)
				var next:=other*stride+((next_topology*mode_count+next_mode)*run_levels+next_run)*4+side
				if cost>=distance[next]:continue
				distance[next]=cost;parent[next]=state;roots[next]=roots[state]
				var estimate_index:=other*4+side
				if heuristic[estimate_index]<0:heuristic[estimate_index]=_estimate(Vector2i(xx[nx],yy[ny]),side,goal_groups,bend_cost)
				var bound: int=heuristic[estimate_index]
				if next_mode%2!=0:bound=maxi(bound,(marker_count-next_mode/2)*bend_cost)
				_queue(heap,cost+bound,next,cost)
	if work.get("retry_rejections",false) and not deferred.is_empty():
		search.distance=distance;search.parent=parent;search.roots=roots;search.heuristic=heuristic;search.tested=tested;work.state=search
		if work.has("retry_epoch"):work.paused_epoch=work.retry_epoch
	else:
		work.erase("state");work.done=true
	return []


## The mode records marked turns and whether any plain bend was used.
## With fewer turns than markers every turn must be occupied; once a plain
## bend is used all remaining markers must occupy later/earlier turns.
## Straight-pass marker placement and all exact gaps are still certified
## by the caller's complete ordered-marker placement, never by this state.
static func _marker_modes(mode: int,turn: bool,clear: bool,count: int) -> Array:
	if not turn:return [mode]
	var result:=[];var marked:=mode/2
	if marked<count and clear:result.append((marked+1)*2+mode%2)
	result.append(marked*2+1)
	return result


## Lower bounds ignore all obstacles but retain the destination's normal
## direction. Searching by axis alone, or by distance alone with a large
## bend cost, needlessly exhausts whole low-turn layers of the lattice.
## Labels may reopen; only the full route/marker audit can accept a path.
static func _estimate(point: Vector2i,incoming: int,groups: Array,bend_cost: int) -> int:
	var best:=LARGE
	# On one normal face every goal has the same along coordinate and
	# lead length. The closest pin on either side of the current across
	# coordinate minimises both the turn/sign cases and Manhattan length.
	for group: Array in groups:
		var side: int=group[0];var axis:=side%2;var across:=1-axis
		var values: PackedInt32Array=group[1];var at:=values.bsearch(point[across])
		var outgoing: int=(side+2)%4
		var along_delta: int=group[3]-point[axis]
		for i in range(maxi(0,at-1),mini(values.size(),at+1)):
			var across_delta:=values[i]-point[across]
			var forward: int=along_delta if incoming%2==axis else across_delta
			if incoming>=2:forward=-forward
			var turns:=2
			if incoming==outgoing:
				turns=4 if forward<0 else (0 if across_delta==0 else 2)
			elif (incoming+2)%4!=outgoing:
				var finish_forward:=along_delta if outgoing<2 else -along_delta
				turns=1 if forward>=0 and finish_forward>=0 else 3
			var cost: int=turns*bend_cost+absi(along_delta)+absi(across_delta)+group[4]
			best=mini(best,cost)
	return best


static func _goal_groups(finishes: Array) -> Array:
	var sides:={}
	for gate: Array in finishes:
		if not sides.has(gate[2]):sides[gate[2]]=[]
		sides[gate[2]].append(gate)
	var result:=[]
	for side: int in sides:
		var gates: Array=sides[side];var across:=1-side%2
		gates.sort_custom(func(a,b):return a[1][across]<b[1][across])
		var values:=PackedInt32Array()
		for gate: Array in gates:values.append(gate[1][across])
		# A normal face has one along coordinate and lead length. Hoist
		# these invariants out of every A-star label's heuristic evaluation.
		var axis:=side%2;var gate: Array=gates[0]
		result.append([side,values,gates,gate[1][axis],absi(gate[1][axis]-gate[0][axis])])
	return result


static func _turn_bound(delta: Vector2i,incoming: int,outgoing: int) -> int:
	var along: int=delta.x*DIRECTIONS[incoming].x+delta.y*DIRECTIONS[incoming].y
	if incoming==outgoing:
		if along<0:return 4
		return 0 if delta[1-incoming%2]==0 else 2
	if (incoming+2)%4==outgoing:return 2
	return 1 if along>=0 and delta.x*DIRECTIONS[outgoing].x+delta.y*DIRECTIONS[outgoing].y>=0 else 3


static func _box(s: Dictionary,id: String) -> Rect2i:
	if s.get("ports",{}).has(id):
		var point:Array=s.ports[id];return Rect2i(int(point[0]),int(point[1]),0,0)
	if s.sites.has(id):
		var r: Array=s.sites[id].rect
		return Rect2i(r[0],r[1],r[2],r[3])
	var at: Array=s.rings[id]
	return Rect2i(at[0]-Metrics.RADIUS,at[1]-Metrics.RADIUS,Metrics.DIAMETER,Metrics.DIAMETER)


## Parallel strokes include their nearby ends/corners. Perpendicular
## non-touching approaches retain a separate direction-dependent mask.
static func _motion_bounds(obstacle: Array,axis: int,marker_clearance: bool) -> Array:
	if obstacle.size()<7 or marker_clearance:return [obstacle[1],obstacle[2]]
	var lo: Vector2i=obstacle[4];var hi: Vector2i=obstacle[5]
	if axis==(1 if obstacle[6] else 0):
		lo-=Vector2i.ONE*Metrics.PARALLEL_TRACE_GAP;hi+=Vector2i.ONE*Metrics.PARALLEL_TRACE_GAP
	return [lo,hi]


## The compressed lattice uses rectangle index ranges. Fill those ranges
## natively instead of visiting every covered cell in GDScript for every
## obstacle and both motion axes. Search reads zero/nonzero mask values.
static func _block_lattice(mask: Image,xs: Array,ys: Array,lo: Vector2i,hi: Vector2i) -> void:
	var x0:=xs.bsearch(lo.x);var x1:=xs.bsearch(hi.x+1)
	var y0:=ys.bsearch(lo.y);var y1:=ys.bsearch(hi.y+1)
	if x1>x0 and y1>y0:mask.fill_rect(Rect2i(x0,y0,x1-x0,y1-y0),Color.WHITE)


static func _gates(s: Dictionary,id: String,xs: Dictionary,ys: Dictionary,frame: Rect2i,obstacles: Array,sides: Dictionary,occupied: Dictionary,marker_clearance: bool) -> Array:
	var result:=[];var box:=_box(s,id);var centre:=Vector2i(box.get_center())
	if s.get("ports",{}).has(id):
		# A technical socket has no city/circle body and no invented lead.
		# The caller fixes its arrival direction and audits the joined road.
		for side:int in 4:
			if sides.has(id) and int(sides[id])!=side:continue
			if not frame.has_point(centre):continue
			result.append([centre,centre,side,true])
		return result
	if s.rings.has(id):centre=Vector2i(s.rings[id][0],s.rings[id][1])
	for side in 4:
		if sides.has(id) and int(sides[id])!=side:continue
		if int(occupied.get(id,0))&(1<<side):continue
		var axis:=0 if side in [0,2] else 1;var across:=1-axis
		var checks:=[]
		for obstacle: Array in obstacles:checks.append([obstacle,_motion_bounds(obstacle,axis,marker_clearance)])
		var pins:=[]
		if s.rings.has(id):pins=[centre[across]]
		elif s.get("terminal_pins",{}).has(id):pins=[roundi(s.terminal_pins[id][across])]
		else:
			var coords: Dictionary=xs if across==0 else ys
			for value: int in coords:
				if value>=box.position[across]+Metrics.CITY_PIN_INSET and value<box.end[across]-Metrics.CITY_PIN_INSET:pins.append(value)
		for pin: int in pins:
			var window: Array=s.get("terminal_windows",{}).get(id,[])
			if window.size()==3 and (window[0]!=across or pin<window[1] or pin>window[2]):continue
			var inside:=centre;inside[across]=pin;var outside:=inside
			if s.sites.has(id):
				inside[axis]=box.end[axis]-4 if side in [0,1] else box.position[axis]+3
				var lead:=maxi(Metrics.RADIUS+Metrics.RING_CITY_GAP+1,Geometry.CITY_BEND_LEAD) if marker_clearance else Geometry.CITY_BEND_LEAD
				outside[axis]=box.end[axis]+lead-1 if side in [0,1] else box.position[axis]-lead
			else:outside+=DIRECTIONS[side]*(maxi(Metrics.DIAMETER+Metrics.RING_GAP,Geometry.RING_BEND_LEAD) if marker_clearance else Geometry.RING_BEND_LEAD)
			if not frame.has_point(outside):continue
			var clear:=true
			for check: Array in checks:
				var obstacle: Array=check[0]
				if obstacle[0]==id:continue
				# Hidden contacts inside a shared city/circle are legal. The
				# visibility lattice still blocks the foreign visible stroke.
				var first:=mini(inside[axis],outside[axis]);var last:=maxi(inside[axis],outside[axis])
				if obstacle.size()>3 and obstacle[3].has(id):
					if side in [0,1]:first=maxi(first,box.end[axis])
					else:last=mini(last,box.position[axis]-1)
				var lo: Vector2i=check[1][0];var hi: Vector2i=check[1][1]
				if pin<lo[across] or pin>hi[across]:continue
				if last>=lo[axis] and first<=hi[axis]:clear=false;break
			if clear:result.append([inside,outside,side])
	return result


static func _path(state: int,parent: PackedInt32Array,roots: PackedInt32Array,starts: Array,finish: Array,xs: Array,ys: Array,width: int,stride:=4) -> Array:
	var points:=[];var root:=-1
	while state>=0:
		var cell:=state/stride;points.append(Vector2i(xs[cell%width],ys[cell/width]))
		# A cheaper arrival can re-parent an ancestor after this descendant
		# was queued. Its cached root is then stale: recover the root of the
		# ACTUAL parent chain or the first segment can become a diagonal.
		if parent[state]==-1:root=roots[state]
		state=parent[state]
	if root<0:return []
	points.reverse();points.push_front(starts[root][0]);points.append(finish[0])
	var result:=[]
	for point: Vector2i in points:
		if not result.is_empty() and point==result[-1]:continue
		if result.size()>1 and (result[-1].x==result[-2].x and point.x==result[-1].x or result[-1].y==result[-2].y and point.y==result[-1].y):result[-1]=point
		else:result.append(point)
	var flat:=[]
	for point: Vector2i in result:flat.append_array([point.x,point.y])
	return flat


static func _push(heap:Array,item:Variant)->void:
	_queue(heap,int(item[0]),int(item[1]),int(item[2]) if item is Vector3i or item.size()>2 else 0)


static func _queue(heap:Array,priority:int,state:int,cost:int)->void:
	# Value triples avoid one heap-allocated Array for every A-star label.
	# Large keys retain all 64 bits instead of overflowing Vector3i.
	var bits:int=priority|absi(state)|cost
	var item:Variant=Vector3i(priority,state,cost) if bits>=0 and bits<=2147483647 else [priority,state,cost]
	var i:=heap.size();heap.append(item)
	while i>0:
		var p:int=(i-1)/2
		if heap[p][0]<priority or heap[p][0]==priority and heap[p][2]>=cost:break
		heap[i]=heap[p];i=p
	heap[i]=item


static func _pop(heap:Array)->Variant:
	var result:Variant=heap[0];var last:Variant=heap.pop_back()
	if heap.is_empty():return result
	var i:=0
	while i*2+1<heap.size():
		var child:=i*2+1
		if child+1<heap.size() and (heap[child+1][0]<heap[child][0] or heap[child+1][0]==heap[child][0] and heap[child+1][2]>heap[child][2]):child+=1
		if last[0]<heap[child][0] or last[0]==heap[child][0] and last[2]>=heap[child][2]:break
		heap[i]=heap[child];i=child
	heap[i]=last
	return result

static func _mode_table(count:int)->Array:
	if count==0:return [[[0],[0],[0]]]
	var result:=[]
	for mode in 2*(count+1):result.append([[mode],_marker_modes(mode,true,false,count),_marker_modes(mode,true,true,count)])
	return result
