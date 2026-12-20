extends RefCounted
const Fan=preload("res://../../hs_unity/render/board_connector_joint_fan_optimizer.gd")
const Tensor=Fan.Tensor
const Rules=Fan.Rules
const Chains=Fan.Chains
const Policy=preload("res://../../hs_unity/render/board_connector_city_policy.gd")

# Offline prepared-body refinement. Balanced small displacements preserve
# the tile group's two centre axes and every externally pinned direction.
# No city, seed or tile ID is singled out by this optimizer.
static func improve(source:Dictionary,zones:Dictionary,target_group:String="",abort:Callable=Callable())->Dictionary:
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
							var moved:Dictionary=move(source,movements)
							if not placement_valid(source,moved,cities,old_box,zones[group]):continue
							var plan:Array=roads.filter(func(chain):return movements.has(chain.nodes[0]) or movements.has(chain.nodes[-1]))
							var plan_turns:int=0;var plan_length:float=0.0
							for chain:Dictionary in plan:
								var cost:Array=Rules.local_score(source,chain);plan_turns+=int(cost[1]);plan_length+=float(cost[2])
							var opened:Dictionary=moved.duplicate(true)
							for chain:Dictionary in plan:Chains._hide(opened,chain)
							opened._offline_native_degrees=Fan.native_degrees(source)
							# Every retained body must already fit the changed city
							# frames. Hidden affected circles are reassigned below.
							if not Rules.Router.new()._raw_valid(opened):continue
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
								var view:Dictionary=opened.duplicate(true);var complete:bool=true;var spent_turns:int=0;var spent_length:float=0.0
								for arm:int in order.size():
									var chain:Dictionary=order[arm];var remaining_turns:int=0;var remaining_length:float=0.0
									# Bound future arms before restoring this arm's old
									# trace. Its old face must not become a false obstacle.
									for later:int in range(arm+1,order.size()):
										var lower:Array=arm_bound(view,order[later],not Rules.adapter_points(source,order[later]).is_empty());remaining_turns+=int(lower[0]);remaining_length+=float(lower[1])
									var budget:int=plan_turns-spent_turns-remaining_turns
									if budget<0:complete=false;break
									var bound:Array=[0,3,INF] if budget>2 else [0,budget,plan_length-spent_length-remaining_length]
									Chains._restore(view,moved,chain)
									var token:String=JSON.stringify([view.rings,view.traces,view.trace_ends,chain.nodes,bound]);var next:Dictionary
									if cache.has(token):next=cache[token].duplicate(true)
									else:
										next=Tensor.best_choice(view,chain,bound,true,abort)
										if next.is_empty() and Rules.Router.System.better(Rules.local_score(view,chain),bound) and Tensor.Cells.intermediate_valid(view,chain):next=view.duplicate(true)
										cache[token]=next.duplicate(true)
									if next.is_empty():complete=false;break
									view=next;var cost:Array=Rules.local_score(view,chain);spent_turns+=int(cost[1]);spent_length+=float(cost[2])
								if complete and Policy.valid(source,view,zones) and Tensor.Runtime.valid(view) and Tensor.Runtime.no_shoulders(view):
									view.erase("_offline_native_degrees")
									var cost:Array=Rules.score(view)
									if Rules.Router.System.better(cost,best):selected=view;best=cost
									if int(cost[3])<int(before[3]):return extend_translation(source,view,zones)
	return extend_translation(source,selected,zones) if not selected.is_empty() else {}

# A successful small translation often lies on a long straight interval
# of the same layout. Compile that entire finite interval now, instead of
# rebuilding every arm again after each four-pixel step. Only corresponding
# existing vertices translate; no vertex, circle or native edge is created.
# Every tested integer factor still passes the complete policy and raster
# gates. Different vertex counts are left to the ordinary amendment search.
static func extend_translation(source:Dictionary,choice:Dictionary,zones:Dictionary)->Dictionary:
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
		if Tensor.Runtime.valid(candidate) and Tensor.Runtime.no_shoulders(candidate):selected=candidate;best=cost
	return selected

# Optimistic endpoint bound for a still hidden arm. No foreign body,
# trace or marker-placement condition is assumed here. The budget can
# only eliminate a partial group which cannot improve the whole score.
static func arm_bound(view:Dictionary,chain:Dictionary,adapter:bool=false)->Array:
	if adapter:return [0,0.0]
	var first:Array=Tensor.faces(view,chain.nodes[0],chain.edges);var last:Array=Tensor.faces(view,chain.nodes[-1],chain.edges)
	if first.is_empty() or last.is_empty():return [1000000,INF]
	var turns:int=2
	for a:Dictionary in first:
		for b:Dictionary in last:
			if int(a.axis)==int(b.axis):
				if int(a.sign)!=int(b.sign) and (int(b.fixed)-int(a.fixed))*int(a.sign)>0 and a.pins.any(func(pin):return b.pins.has(pin)):turns=0
			else:
				var along_a:int=int(b.pins.max()) if int(a.sign)>0 else int(b.pins.min());var along_b:int=int(a.pins.max()) if int(b.sign)>0 else int(a.pins.min())
				if (along_a-int(a.fixed))*int(a.sign)>0 and (along_b-int(b.fixed))*int(b.sign)>0:turns=mini(turns,1)
	# Retained native strokes may terminate anywhere inside their circle,
	# rather than at its centre. That hidden radial stub is not part of the
	# measured length. Use the whole admissible contact extent in the bound.
	var length:float=Tensor.distance_bound(first,last)
	for node:String in [chain.nodes[0],chain.nodes[-1]]:
		if view.rings.has(node):length-=Chains.Metrics.RADIUS
	return [turns,maxf(0.0,length)]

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
	var new_box:Rect2=group_box(moved,cities)
	if new_box.get_center()!=old_box.get_center():return false
	var bounds:=Rect2(zone[0],zone[1],zone[2],zone[3]);var frame:Array=source.frame_bounds
	for node:String in cities:
		var before:Array=source.sites[node].rect;var after:Array=moved.sites[node].rect
		if not bounds.encloses(Rect2(after[0],after[1],after[2],after[3])):return false
		for axis:int in 2:
			if before[axis]==frame[axis] and after[axis]!=before[axis]:return false
			if before[axis]+before[axis+2]==frame[axis]+frame[axis+2] and after[axis]!=before[axis]:return false
	return Rules.Router.Quality.city_spacing_issues(moved,4.0).is_empty()
