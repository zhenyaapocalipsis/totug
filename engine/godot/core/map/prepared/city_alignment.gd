extends RefCounted
const Fan=preload("res://core/map/prepared/joint_fan_optimizer.gd")
const Tensor=Fan.Tensor
const Rules=Fan.Rules
const Chains=Fan.Chains
const Policy=preload("res://core/map/prepared/city_policy.gd")
static var stats:Dictionary={}
static var bound_cache:Dictionary={}
static var atomic_stats:Dictionary={}

static func timed(key:String,started:int):stats[key]=int(stats.get(key,0))+Time.get_ticks_usec()-started

# The affected roads pay only the remaining length needed to beat the
# incumbent complete drawing. A bend reduction keeps priority over length.
static func incumbent_length(before:Array,best:Array,old_plan_length:float)->float:
	if int(before[3])!=int(best[3]):return old_plan_length
	return old_plan_length-maxf(0.0,float(before[4])-float(best[4]))

# Initial construction may still need lead repair. A city amendment must
# not introduce a new defect that the publication gate would reject.
static func lead_safe(source:Dictionary,candidate:Dictionary)->bool:
	var issues:Array=Tensor.Runtime.EntryPolicy.straight_lead_issues(candidate)
	if issues.is_empty():return true
	var previous:Array=Tensor.Runtime.EntryPolicy.straight_lead_issues(source)
	return issues.all(func(issue):return previous.has(issue))

static func priority_groups(source:Dictionary)->Array:
	var priorities:Dictionary={}
	for node:String in source.sites:priorities[node.get_slice(":",0)]=0
	for chain:Dictionary in Chains.chains(source):
		var group:String=chain.nodes[0].get_slice(":",0)
		if not source.sites.has(chain.nodes[0]) or not source.sites.has(chain.nodes[-1]) or chain.nodes[-1].get_slice(":",0)!=group:continue
		var a:Rect2=Chains.Repair._node_rect(source,chain.nodes[0]);var b:Rect2=Chains.Repair._node_rect(source,chain.nodes[-1])
		var aligned:bool=a.position.x<b.end.x and b.position.x<a.end.x or a.position.y<b.end.y and b.position.y<a.end.y
		priorities[group]+=maxi(0,int(Rules.local_score(source,chain)[1])-(0 if aligned else 1))
	var ordered:Array=priorities.keys();ordered.sort_custom(func(a,b):return int(priorities[a])>int(priorities[b]))
	return ordered

# Offline prepared-body refinement. Balanced small displacements preserve
# the tile group's two centre axes and every externally pinned direction.
# No city, seed or tile ID is singled out by this optimizer.
static func improve(source:Dictionary,zones:Dictionary,target_group:String="",abort:Callable=Callable())->Dictionary:
	stats={"moves":0,"orders":0,"arms":0,"incumbent_prunes":0,"tensor_us":0,"raw_us":0,"bounds_us":0,"fallback_us":0,"final_us":0,"copy_us":0,"key_us":0}
	if Tensor.bank.is_empty():Tensor.bank=JSON.parse_string(FileAccess.get_file_as_string(Tensor.Runtime.Prepared.ROOT+"prepared_road_tensor.json"))
	var groups:Dictionary={};var roads:Array=Chains.chains(source);var before:Array=Rules.score(source);var best:Array=before;var selected:Dictionary={}
	for node:String in source.sites:
		var group:String=node.get_slice(":",0)
		if not groups.has(group):groups[group]=[]
		groups[group].append(node)
	var priorities:Dictionary={}
	for group:String in groups:
		var value:int=0
		for chain:Dictionary in roads:
			if chain.nodes[0].get_slice(":",0)!=group or chain.nodes[-1].get_slice(":",0)!=group:continue
			var a:Rect2=Chains.Repair._node_rect(source,chain.nodes[0]);var b:Rect2=Chains.Repair._node_rect(source,chain.nodes[-1])
			var aligned:bool=a.position.x<b.end.x and b.position.x<a.end.x or a.position.y<b.end.y and b.position.y<a.end.y
			value+=maxi(0,int(Rules.local_score(source,chain)[1])-(0 if aligned else 1))
		priorities[group]=value
	var ordered_groups:Array=groups.keys();ordered_groups.sort_custom(func(a,b):return int(priorities[a])>int(priorities[b]))
	for group:String in ordered_groups:
		if abort.is_valid() and abort.call():return selected
		if not target_group.is_empty() and group!=target_group:continue
		var cities:Array=groups[group]
		# Central web forms are a separately authored library constraint.
		if group=="a" or cities.size()<2 or not zones.has(group):continue
		var relevant:bool=roads.any(func(chain):return (chain.nodes[0] in cities or chain.nodes[-1] in cities) and int(Rules.local_score(source,chain)[1])>0)
		if not relevant:continue
		var old_box:Rect2=group_box(source,cities)
		var tested_moves:Dictionary={}
		for distance:int in range(1,5):
			for axis:int in 2:
				for sign:int in [-1,1]:
					for i:int in cities.size():
						for j:int in range(-1,cities.size()):
							if abort.is_valid() and abort.call():return selected
							if j==i:continue
							var movements:Dictionary={cities[i]:Vector2i.ZERO};movements[cities[i]][axis]=distance*sign
							if j>=0:movements[cities[j]]=-movements[cities[i]]
							var move_key:Array=[]
							for city:String in cities:move_key.append(movements.get(city,Vector2i.ZERO))
							var move_token:String=var_to_str(move_key)
							if tested_moves.has(move_token):continue
							tested_moves[move_token]=true
							var clock:int=Time.get_ticks_usec()
							var moved:Dictionary=move(source,movements)
							timed("copy_us",clock)
							if not placement_valid(source,moved,cities,old_box,zones[group]):continue
							stats.moves+=1
							var plan:Array=roads.filter(func(chain):return movements.has(chain.nodes[0]) or movements.has(chain.nodes[-1]))
							var plan_turns:int=0;var plan_length:float=0.0
							for chain:Dictionary in plan:
								var cost:Array=Rules.local_score(source,chain);plan_turns+=int(cost[1]);plan_length+=float(cost[2])
							var opened:Dictionary=moved.duplicate(true)
							for chain:Dictionary in plan:Chains._hide(opened,chain)
							opened._offline_native_degrees=Fan.native_degrees(source)
							# Every affected arm must pay its independent geometric
							# lower bound. If their sum cannot improve the original
							# complete plan, no ordering/placement can rescue it.
							var optimistic_turns:int=0;var optimistic_length:float=0.0
							for chain:Dictionary in plan:
								var optimistic:Array=arm_bound(opened,chain,not Rules.adapter_points(source,chain).is_empty());optimistic_turns+=int(optimistic[0]);optimistic_length+=float(optimistic[1])
							var plan_ceiling:float=incumbent_length(before,best,plan_length)
							if optimistic_turns>plan_turns or optimistic_turns==plan_turns and optimistic_length>=plan_ceiling:
								stats.incumbent_prunes+=1;continue
							# Every retained body must already fit the changed city
							# frames. Hidden affected circles are reassigned below.
							clock=Time.get_ticks_usec();var raw_ok:bool=Rules.Router.new()._raw_valid(opened);timed("raw_us",clock)
							if not raw_ok:continue
							if not Tensor.Runtime.Pixels.inspect_context(opened,source).is_empty():continue
							plan.sort_custom(func(a,b):return Rules.local_score(source,a)[1]<Rules.local_score(source,b)[1])
							var orders:Array=[plan]
							var reversed:Array=plan.duplicate();reversed.reverse();orders.append(reversed)
							for first:int in range(1,plan.size()):orders.append(plan.slice(first)+plan.slice(0,first))
							var cache:Dictionary={}
							var tested_orders:Dictionary={}
							for order:Array in orders:
								if abort.is_valid() and abort.call():return selected
								var order_token:String=JSON.stringify(order.map(func(chain):return chain.nodes))
								if tested_orders.has(order_token):continue
								tested_orders[order_token]=true
								stats.orders+=1
								plan_ceiling=incumbent_length(before,best,plan_length)
								var view:Dictionary=opened.duplicate(true);var complete:bool=true;var spent_turns:int=0;var spent_length:float=0.0
								for arm:int in order.size():
									stats.arms+=1;clock=Time.get_ticks_usec()
									var chain:Dictionary=order[arm];var remaining_turns:int=0;var remaining_length:float=0.0
									# Bound future arms before restoring this arm's old
									# trace. Its old face must not become a false obstacle.
									for later:int in range(arm+1,order.size()):
										var lower:Array=arm_bound(view,order[later],not Rules.adapter_points(source,order[later]).is_empty());remaining_turns+=int(lower[0]);remaining_length+=float(lower[1])
									timed("bounds_us",clock)
									var budget:int=plan_turns-spent_turns-remaining_turns
									if budget<0:complete=false;break
									var bound:Array=[0,3,INF] if budget>2 else [0,budget,plan_ceiling-spent_length-remaining_length]
									var physical_base:Dictionary=view.duplicate(false)
									physical_base.traces=view.traces.duplicate();physical_base.trace_ends=view.trace_ends.duplicate();physical_base.rings=view.rings.duplicate()
									Chains._restore(view,moved,chain)
									clock=Time.get_ticks_usec();var token:String=JSON.stringify([view.rings,view.traces,view.trace_ends,chain.nodes]);var next:Dictionary;timed("key_us",clock)
									var reusable:bool=false
									if cache.has(token):
										var record:Dictionary=cache[token]
										if not record.drawing.is_empty():
											reusable=true
											if Rules.Router.System.better(Rules.local_score(record.drawing,chain),bound):next=record.drawing.duplicate(true)
										elif not Rules.Router.System.better(record.bound,bound):reusable=true
									if not reusable:
										clock=Time.get_ticks_usec();next=Tensor.best_choice(view,chain,bound,true,abort,physical_base);timed("tensor_us",clock)
										# A found minimum remains the same minimum under a
										# different admissible cost ceiling. An empty search
										# is reusable only for an equal or tighter ceiling.
										cache[token]={"drawing":next.duplicate(true),"bound":bound.duplicate()}
										clock=Time.get_ticks_usec()
									if next.is_empty() and Rules.Router.System.better(Rules.local_score(view,chain),bound) and Tensor.Cells.intermediate_valid(view,chain,physical_base):next=view.duplicate(true)
									timed("fallback_us",clock)
									if next.is_empty():complete=false;break
									view=next;var cost:Array=Rules.local_score(view,chain);spent_turns+=int(cost[1]);spent_length+=float(cost[2])
								if complete and Policy.valid(source,view,zones) and Tensor.Runtime.valid(view) and Tensor.Runtime.no_shoulders(view):
									if not lead_safe(source,view):continue
									view.erase("_offline_native_degrees")
									var cost:Array=Rules.score(view)
									if Rules.Router.System.better(cost,best):selected=view;best=cost
									if int(cost[3])<int(before[3]):return extend_translation(source,view,zones,abort)
	return extend_translation(source,selected,zones,abort) if not selected.is_empty() else {}

# First try the existing road topology under the balanced translation.
# No lane search is necessary when shifting the endpoint and its first
# orthogonal corner already removes the step. The general rerouter remains
# available for moves which need a genuinely different corridor.
static func translate_roads(source:Dictionary,movements:Dictionary,plan:Array,abort:Callable=Callable())->Dictionary:
	var result:Dictionary=move(source,movements)
	for chain:Dictionary in plan:
		if abort.is_valid() and abort.call():return {}
		if not Rules.adapter_points(source,chain).is_empty():return {}
		var path:Array=Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(source,chain))
		if path.size()<4:return {}
		var old:Array=path.duplicate()
		for endpoint:int in 2:
			var node:String=chain.nodes[0] if endpoint==0 else chain.nodes[-1]
			var delta:Vector2i=movements.get(node,Vector2i.ZERO)
			var at:int=0 if endpoint==0 else path.size()-2;var next:int=2 if endpoint==0 else path.size()-4
			path[at]+=delta.x;path[at+1]+=delta.y
			if path.size()==4:continue
			if old[at]==old[next]:path[next]+=delta.x
			else:path[next+1]+=delta.y
		if path.size()==4 and path[0]!=path[2] and path[1]!=path[3]:return {}
		path=Chains.Repair._simplify_path(path)
		# Restore precisely the original chain and ordered troop markers.
		# Placement masks see every other (possibly already amended) road.
		var next:Dictionary=Chains._place_path(result,chain,path,true,{},true,true,abort)
		if next.is_empty():return {}
		result=next
	return result

static func quick_improve(source:Dictionary,zones:Dictionary,abort:Callable=Callable())->Dictionary:
	var groups:Dictionary={};var roads:Array=Chains.chains(source);var original:Array=Rules.score(source)
	for node:String in source.sites:
		var group:String=node.get_slice(":",0)
		if not groups.has(group):groups[group]=[]
		groups[group].append(node)
	for group:String in priority_groups(source):
		if group=="a" or not zones.has(group) or groups[group].size()<2:continue
		var cities:Array=groups[group];var box:Rect2=group_box(source,cities);var seen:Dictionary={}
		for axis:int in 2:
			for distance:int in [1,-1,2,-2,3,-3,4,-4]:
				for i:int in cities.size():
					for j:int in range(-1,cities.size()):
						if abort.is_valid() and abort.call():return {}
						if i==j:continue
						var delta:Vector2i;delta[axis]=distance
						var movement:Dictionary={cities[i]:delta}
						if j>=0:movement[cities[j]]=-delta
						var token:Array=[]
						for city:String in cities:token.append(movement.get(city,Vector2i.ZERO))
						var key:String=var_to_str(token)
						if seen.has(key):continue
						seen[key]=true
						var moved:Dictionary=move(source,movement)
						if not placement_valid(source,moved,cities,box,zones[group]):continue
						var plan:Array=roads.filter(func(chain):return movement.has(chain.nodes[0]) or movement.has(chain.nodes[-1]))
						var candidate:Dictionary=translate_roads(source,movement,plan,abort)
						if candidate.is_empty() or not Rules.Router.System.better(Rules.score(candidate),original):continue
						if Policy.valid(source,candidate,zones) and Tensor.Runtime.valid(candidate) and Tensor.Runtime.no_shoulders(candidate) and lead_safe(source,candidate):return extend_translation(source,candidate,zones,abort)
	return {}

# A city's best immediate move can be neutral or slightly longer while it
# opens the only legal marker cell for a FOREIGN road. Evaluate that move
# and all resulting road shortenings atomically; publish strict descent only.
static func clearance_improve(source:Dictionary,zones:Dictionary,abort:Callable=Callable())->Dictionary:
	var roads:Array=Chains.chains(source);var groups:Dictionary={};var targets:Dictionary={}
	for node:String in source.sites:
		var group:String=node.get_slice(":",0)
		if not groups.has(group):groups[group]=[]
		groups[group].append(node)
	for chain:Dictionary in roads:
		var path:Array=Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(source,chain))
		if path.size()<8:continue
		for endpoint:int in [0,path.size()-2]:
			var next:int=2 if endpoint==0 else path.size()-4
			if Vector2(path[endpoint],path[endpoint+1]).distance_to(Vector2(path[next],path[next+1]))>Rules.Router.Quality.TraceGeometry.CITY_BEND_LEAD:continue
			for k:int in range(2,path.size()-2,2):
				var area:=Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).grow(2*Chains.Metrics.RADIUS+int(source.ring_city_gap)+Rules.Router.Quality.TraceGeometry.ENTRY_LEAD)
				for node:String in source.sites:
					if chain.nodes.has(node):continue
					if area.intersects(Chains.Repair._node_rect(source,node)):
						var group:String=node.get_slice(":",0)
						if not targets.has(group):targets[group]=[]
						if not targets[group].has(chain):targets[group].append(chain)
	var before:Array=Rules.score(source)
	for group:String in targets:
		if group=="a" or not zones.has(group) or groups[group].size()<2:continue
		var cities:Array=groups[group];var box:Rect2=group_box(source,cities)
		# Try the clearance-sized displacement first: sub-clearance nudges
		# cannot release a circle cell and used to exhaust the whole slice.
		for distance:int in range(Chains.Metrics.RADIUS+int(source.ring_trace_gap),0,-1):
			for axis:int in 2:
				for direction:int in [-1,1]:
					for i:int in cities.size():
						for j:int in range(-1,cities.size()):
							if abort.is_valid() and abort.call():return {}
							if i==j:continue
							var delta:=Vector2i.ZERO;delta[axis]=distance*direction
							var movement:Dictionary={cities[i]:delta}
							if j>=0:movement[cities[j]]=-delta
							var moved:Dictionary=move(source,movement)
							if not placement_valid(source,moved,cities,box,zones[group]):continue
							var plan:Array=roads.filter(func(chain):return movement.has(chain.nodes[0]) or movement.has(chain.nodes[-1]))
							for foreign:Dictionary in targets[group]:
								if not plan.has(foreign):plan.append(foreign)
							var candidate:Dictionary=atomic_plan(source,movement,plan,abort)
							if candidate.is_empty() or not Tensor.Runtime.valid(candidate):continue
							candidate=Tensor.select(candidate,abort)
							if Policy.valid(source,candidate,zones) and Rules.Router.System.better(Rules.score(candidate),before) and Tensor.Runtime.valid(candidate) and Tensor.Runtime.no_shoulders(candidate) and lead_safe(source,candidate):return candidate
	return {}

static func atomic_plan(source:Dictionary,movement:Dictionary,plan:Array,abort:Callable)->Dictionary:
	atomic_stats={}
	var moved:Dictionary=move(source,movement);var opened:Dictionary=moved.duplicate(true)
	for chain:Dictionary in plan:Chains._hide(opened,chain)
	opened._offline_native_degrees=Fan.native_degrees(source)
	if not Tensor.Runtime.raw_valid(opened):atomic_stats.raw=Rules.Router.Quality.inspect(opened);return {}
	for first:int in plan.size():
		if abort.is_valid() and abort.call():return {}
		var view:Dictionary=opened.duplicate(true);var good:bool=true
		for chain:Dictionary in plan.slice(first)+plan.slice(0,first):
			var physical:Dictionary=view.duplicate(true)
			Chains._restore(view,moved,chain)
			var next:Dictionary=Tensor.best_choice(view,chain,[0,3,INF],true,abort,physical)
			if next.is_empty():atomic_stats.empty=chain.nodes;atomic_stats.cells=Tensor.Cells.last_stats.duplicate(true);good=false;break
			view=next
		if good:
			view.erase("_offline_native_degrees")
			if Tensor.Runtime.valid(view) and Tensor.Runtime.no_shoulders(view):return view
			atomic_stats.complete_invalid=Rules.Router.Quality.inspect(view)
	return {}

# Opening a corridor beside a multi-arm junction can require moving one
# city to the next visibility-critical coordinate, then changing sibling
# entry faces together. It need not improve either arm in isolation.
static func junction_clearance(source:Dictionary,zones:Dictionary,abort:Callable=Callable())->Dictionary:
	var roads:Array=Chains.chains(source);var fans:Dictionary={};var groups:Dictionary={}
	for node:String in source.sites:
		var group:String=node.get_slice(":",0)
		if not groups.has(group):groups[group]=[]
		groups[group].append(node)
	for chain:Dictionary in roads:
		for node:String in [chain.nodes[0],chain.nodes[-1]]:
			if not source.rings.has(node):continue
			if not fans.has(node):fans[node]=[]
			fans[node].append(chain)
	for node:String in fans:
		var fan:Array=fans[node]
		if fan.size()<3 or fan.size()>5:continue
		if not fan.any(func(chain):return Rules.local_score(source,chain)[1]>=3):continue
		for chain:Dictionary in fan:
			var city:String=chain.nodes[-1] if chain.nodes[0]==node else chain.nodes[0]
			if not source.sites.has(city):continue
			var group:String=city.get_slice(":",0)
			if group=="a" or not zones.has(group):continue
			var cities:Array=groups[group];var box:Rect2=group_box(source,cities);var r:Array=source.sites[city].rect
			for axis:int in 2:
				var coordinates:Dictionary={}
				var centre:int=int(source.rings[node][axis]);var gap:int=int(source.city_trace_gap)+1
				for delta:int in [centre-int(r[axis]+r[axis+2])-gap,centre-int(r[axis])+gap]:coordinates[delta]=true
				for value:int in coordinates:
					if value==0:continue
					if abort.is_valid() and abort.call():return {}
					var delta:=Vector2i.ZERO;delta[axis]=value
					var movement:Dictionary={city:delta}
					# A nearby sibling city may itself leave less than the
					# established three-pixel painted lead. Open that clearance
					# in the same amendment, rather than locking an invalid arm.
					var lead:int=Rules.Router.Quality.TraceGeometry.CITY_BEND_LEAD
					for sibling:String in cities:
						if sibling==city:continue
						var bounds:Array=source.sites[sibling].rect;var shift:=Vector2i.ZERO
						for coordinate:int in 2:
							var point:int=int(source.rings[node][coordinate])
							var lo:int=int(bounds[coordinate]);var hi:int=int(bounds[coordinate]+bounds[coordinate+2]-1)
							if point>hi and point-hi<lead:shift[coordinate]=point-hi-lead
							elif point<lo and lo-point<lead:shift[coordinate]=lead-(lo-point)
						if shift!=Vector2i.ZERO:movement[sibling]=shift
					var moved:Dictionary=move(source,movement)
					if not placement_valid(source,moved,cities,box,zones[group]):continue
					var plan:Array=roads.filter(func(road):return movement.has(road.nodes[0]) or movement.has(road.nodes[-1]) or road.nodes[0]==node or road.nodes[-1]==node)
					var candidate:Dictionary=atomic_plan(source,movement,plan,abort)
					if candidate.is_empty():continue
					candidate=Tensor.select(candidate,abort)
					if Policy.valid(source,candidate,zones) and Rules.Router.System.better(Rules.score(candidate),Rules.score(source)) and Tensor.Runtime.valid(candidate) and Tensor.Runtime.no_shoulders(candidate) and lead_safe(source,candidate):return candidate
	return {}

# A successful small translation often lies on a long straight interval
# of the same layout. Compile that entire finite interval now, instead of
# rebuilding every arm again after each four-pixel step. Only corresponding
# existing vertices translate; no vertex, circle or native edge is created.
# Every tested integer factor still passes the complete policy and raster
# gates. Different vertex counts are left to the ordinary amendment search.
static func extend_translation(source:Dictionary,choice:Dictionary,zones:Dictionary,abort:Callable=Callable())->Dictionary:
	for edge:int in source.traces.size():
		if source.traces[edge].size()!=choice.traces[edge].size():return choice
	var movements:Dictionary={};var maximum:int=2147483647
	for node:String in source.sites:
		var a:Array=source.sites[node].rect;var b:Array=choice.sites[node].rect
		var delta:=Vector2i(int(b[0]-a[0]),int(b[1]-a[1]))
		if delta==Vector2i.ZERO:continue
		var group:String=node.get_slice(":",0)
		if not zones.has(group):return choice
		movements[node]=delta;var zone:Array=zones[group]
		for axis:int in 2:
			if delta[axis]>0:maximum=mini(maximum,floori(float(zone[axis]+zone[axis+2]-a[axis]-a[axis+2])/delta[axis]))
			elif delta[axis]<0:maximum=mini(maximum,floori(float(a[axis]-zone[axis])/-delta[axis]))
	if movements.is_empty() or maximum<2:return choice
	var selected:Dictionary=choice;var best:Array=Rules.score(choice)
	for factor:int in range(2,maximum+1):
		if abort.is_valid() and abort.call():return selected
		var scaled:Dictionary={}
		for node:String in movements:scaled[node]=movements[node]*factor
		var candidate:Dictionary=Policy.move(source,scaled)
		for node:String in source.rings:
			var a:Array=source.rings[node];var b:Array=choice.rings[node]
			var point:Array=[a[0]+factor*(b[0]-a[0]),a[1]+factor*(b[1]-a[1])]
			candidate.rings[node]=point;candidate.slots[node].x=point[0];candidate.slots[node].y=point[1]
		for edge:int in source.traces.size():
			var path:Array=[]
			for k:int in source.traces[edge].size():path.append(source.traces[edge][k]+factor*(choice.traces[edge][k]-source.traces[edge][k]))
			candidate.traces[edge]=path
		if not Policy.valid(source,candidate,zones) or not Tensor.Runtime.raw_valid(candidate):continue
		var cost:Array=Rules.score(candidate)
		if not Rules.Router.System.better(cost,best):continue
		if Tensor.Runtime.valid(candidate) and Tensor.Runtime.no_shoulders(candidate) and lead_safe(source,candidate):selected=candidate;best=cost
	return selected

# Optimistic endpoint bound for a still hidden arm. No foreign body,
# trace or marker-placement condition is assumed here. The budget can
# only eliminate a partial group which cannot improve the whole score.
static func arm_bound(view:Dictionary,chain:Dictionary,adapter:bool=false)->Array:
	if adapter:return [0,0.0]
	if Tensor.bank.is_empty():Tensor.bank=JSON.parse_string(FileAccess.get_file_as_string(Tensor.Runtime.Prepared.ROOT+"prepared_road_tensor.json"))
	var first:Array=Tensor.faces(view,chain.nodes[0],chain.edges);var last:Array=Tensor.faces(view,chain.nodes[-1],chain.edges)
	# The bound ignores retained roads and foreign rings. Endpoint face
	# domains already encode occupied entry sides; unrelated traces must
	# not invalidate an identical geometric bound for the next arm order.
	var key:String=JSON.stringify([view.sites,first,last,chain.nodes,view.rings.has(chain.nodes[0]),view.rings.has(chain.nodes[-1]),view.get("city_trace_gap",2),view.get("ring_gap",4)]).sha256_text()
	if bound_cache.has(key):return bound_cache[key]
	if first.is_empty() or last.is_empty():return [1000000,INF]
	var turns:int=2
	var marker_count:int=chain.nodes.slice(1,-1).size()
	var first_lead:int=int(first[0].marker_lead);var last_lead:int=int(last[0].marker_lead);var pitch:int=2*Chains.Metrics.RADIUS+int(view.ring_gap)+1
	var short_length:float=INF
	var boxes:Array=[]
	for node:String in view.sites:
		if node==chain.nodes[0] or node==chain.nodes[-1]:continue
		var r:Array=view.sites[node].rect;var box:=Rect2(r[0],r[1],r[2],r[3]).grow(int(view.get("city_trace_gap",2)));box.position-=Vector2(0.5,0.5);boxes.append(box)
	for a:Dictionary in first:
		for b:Dictionary in last:
			if int(a.axis)==int(b.axis):
				if int(a.sign)!=int(b.sign) and (int(b.fixed)-int(a.fixed))*int(a.sign)>0:
					for pin:int in a.pins:
						if not b.pins.has(pin):continue
						var path:Array=Tensor.flat(int(a.axis),[[a.fixed,pin],[b.fixed,pin]])
						if not Tensor.marker_capacity(path,marker_count,first_lead,last_lead,pitch):continue
						if relaxed_clear(path,boxes):turns=0;short_length=minf(short_length,Chains._length(path));break
			else:
				if turns<=1:continue
				for ap:int in a.pins:
					if (ap-int(b.fixed))*int(b.sign)<=0:continue
					for bp:int in b.pins:
						if (bp-int(a.fixed))*int(a.sign)<=0:continue
						var path:Array=Tensor.flat(int(a.axis),[[a.fixed,ap],[bp,ap],[bp,b.fixed]])
						if not Tensor.marker_capacity(path,marker_count,first_lead,last_lead,pitch):continue
						if relaxed_clear(path,boxes):turns=mini(turns,1);break
					if turns==1:break
	# Retained native strokes may terminate anywhere inside their circle,
	# rather than at its centre. That hidden radial stub is not part of the
	# measured length. Use the whole admissible contact extent in the bound.
	var length:float=short_length if turns==0 else Tensor.distance_bound(first,last)
	if marker_count>0:length=maxf(length,first_lead+last_lead+(marker_count-1)*pitch)
	for node:String in [chain.nodes[0],chain.nodes[-1]]:
		if view.rings.has(node):length-=Chains.Metrics.RADIUS
	var result:Array=[turns,maxf(0.0,length)]
	if bound_cache.size()>=2048:bound_cache.clear()
	bound_cache[key]=result;return result

static func relaxed_clear(path:Array,boxes:Array)->bool:
	for k:int in range(0,path.size()-2,2):
		var segment:=Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).expand(Vector2(path[k+2],path[k+3])).grow(0.01)
		if boxes.any(func(box):return box.intersects(segment)):return false
	return true


static func group_box(view:Dictionary,cities:Array)->Rect2:
	var result:Rect2;var first:bool=true
	for node:String in cities:
		var r:Array=view.sites[node].rect;var box:=Rect2(r[0],r[1],r[2],r[3]);result=box if first else result.merge(box);first=false
	return result

static func move(source:Dictionary,movements:Dictionary)->Dictionary:
	var result:Dictionary=source.duplicate(true)
	for node:String in movements:
		var delta:Vector2i=movements[node];var city:Dictionary=result.sites[node]
		city.rect[0]+=delta.x;city.rect[1]+=delta.y
		if city.has("icons_at"):city.icons_at[0]+=delta.x;city.icons_at[1]+=delta.y
		for slot:String in city.slots:
			city.slots[slot][0]+=delta.x;city.slots[slot][1]+=delta.y;result.slots[slot].x+=delta.x;result.slots[slot].y+=delta.y
	return result

static func placement_valid(source:Dictionary,moved:Dictionary,cities:Array,old_box:Rect2,zone:Array)->bool:
	return Policy.placement_valid(source,moved,cities,old_box,zone)
