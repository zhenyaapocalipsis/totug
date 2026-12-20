extends RefCounted
const Rules=preload("res://../../hs_unity/render/board_connector_drawing_rules.gd")
const Policy=preload("res://../../hs_unity/render/board_connector_entry_policy.gd")
const Router=Rules.Router
const Chains=Router.Chains
const Tensor=preload("res://../../hs_unity/render/board_connector_prepared_tensor.gd")
static var city_key:String=""
static var city_margins:Dictionary={}
static var lead_cache:Dictionary={}
static var face_assignments:Array=[]

# Offline only: the previous node move preserved every old entry face and
# translated one axis at a time. A complete fan may need new faces and a
# two-axis displacement before ANY one of its roads can become simpler.
static func improve(source:Dictionary,abort:Callable=Callable())->Dictionary:
	if Tensor.bank.is_empty():Tensor.bank=JSON.parse_string(FileAccess.get_file_as_string(Tensor.Runtime.Prepared.ROOT+"prepared_road_tensor.json"))
	var incident:Dictionary={};var roads:Array=Chains.chains(source);var before:Array=Rules.score(source)
	for chain:Dictionary in roads:
		for node:String in [chain.nodes[0],chain.nodes[-1]]:
			if not source.rings.has(node):continue
			if not incident.has(node):incident[node]=[]
			incident[node].append(chain)
	for node:String in incident:
		if abort.is_valid() and abort.call():return {}
		var fan:Array=incident[node]
		if fan.size()<3 or fan.size()>4:continue
		if fan.any(func(chain):return not Rules.adapter_points(source,chain).is_empty()):continue
		var old_turns:int=0;var old_length:float=0.0
		for chain:Dictionary in fan:
			var cost:Array=Rules.local_score(source,chain);old_turns+=int(cost[1]);old_length+=float(cost[2])
		for centre:Vector2i in centres(source,node,fan):
			if abort.is_valid() and abort.call():return {}
			var lower:Array=lower_bound(source,node,fan,centre)
			lower[1]=maxf(float(lower[1]),generated_length_bound(source,node,fan,centre))
			if int(lower[0])>old_turns or int(lower[0])==old_turns and float(lower[1])>=old_length:continue
			var opened:Dictionary=source.duplicate(true)
			for chain:Dictionary in fan:Chains._hide(opened,chain)
			opened._offline_native_degrees=native_degrees(source)
			opened.rings[node]=[centre.x,centre.y];opened.slots[node].x=centre.x;opened.slots[node].y=centre.y
			if not Router.System.Junctions._junction_fits(opened,node):continue
			if not Tensor.Runtime.raw_valid(opened) or not Tensor.Runtime.Pixels.inspect_context(opened,source).is_empty():continue
			var ordered:Array=fan.duplicate()
			ordered.sort_custom(func(a,b):return rank(source,a,node,centre)<rank(source,b,node,centre))
			var prefixes:Dictionary={}
			for order:Array in permutations(ordered):
				if abort.is_valid() and abort.call():return {}
				var view:Dictionary=opened.duplicate(true);var complete:bool=true;var spent_turns:int=0;var spent_length:float=0.0
				for arm:int in order.size():
					var chain:Dictionary=order[arm];var remaining:Array=lower_bound(view,node,order.slice(arm+1),centre)
					var budget:int=old_turns-spent_turns-int(remaining[0])
					if budget<0:complete=false;break
					var remaining_length:float=generated_length_bound(view,node,order.slice(arm+1),centre)
					var bound:Array=[0,3,INF] if budget>2 else [0,budget,old_length-spent_length-remaining_length]
					var physical_base:Dictionary=view.duplicate(false);physical_base.rings=view.rings.duplicate();physical_base.traces=view.traces.duplicate();physical_base.trace_ends=view.trace_ends.duplicate()
					Chains._restore(view,source,chain)
					var token:String=JSON.stringify([view.rings,view.traces,view.trace_ends,chain.nodes,bound])
					var candidate:Dictionary
					if prefixes.has(token):candidate=prefixes[token].duplicate(true)
					else:
						candidate=Tensor.best_choice(view,chain,bound,true,abort,physical_base)
						prefixes[token]=candidate.duplicate(true)
					if candidate.is_empty():complete=false;break
					view=candidate;var cost:Array=Rules.local_score(view,chain);spent_turns+=int(cost[1]);spent_length+=float(cost[2])
				if complete and view.sites==source.sites and view.trace_ends==source.trace_ends and Policy.issues(view).is_empty() and Rules.valid(view) and Router.System.better(Rules.score(view),before):view.erase("_offline_native_degrees");return view
	return {}

static func native_degrees(view:Dictionary)->Dictionary:
	var result:Dictionary={}
	for ends:Array in view.trace_ends:
		for node:String in ends:result[node]=int(result.get(node,0))+1
	return result

# The tensor decoder explicitly starts/ends every generated ring arm at
# its centre (Cells.place also verifies the joined path byte for byte).
# Existing hand-authored strokes may stop inside a disc, so keep this
# stronger bound separate from lower_bound's arbitrary-retained-road
# contract. City contacts use the actual inset face-pin spans, never a
# frame corner. This prunes exploration, not an accepted source drawing.
static func generated_length_bound(view:Dictionary,node:String,fan:Array,centre:Vector2i)->float:
	var result:float=0.0
	for chain:Dictionary in fan:
		var other:String=chain.nodes[-1] if chain.nodes[0]==node else chain.nodes[0]
		var length:float
		if view.sites.has(other):
			var point:Array=[{"axis":0,"fixed":centre.x,"pins":[centre.y]}]
			length=Tensor.distance_bound(point,Tensor.faces(view,other,chain.edges))
		else:
			var p:Array=view.rings[other];length=absi(centre.x-int(p[0]))+absi(centre.y-int(p[1]))
		var count:int=chain.nodes.size()-2
		if count>0:
			var first:int=2*Chains.Metrics.RADIUS+int(view.ring_gap)+1
			var last:int=Chains.Metrics.RADIUS+int(view.ring_city_gap)+1 if view.sites.has(other) else first
			length=maxf(length,first+last+(count-1)*first)
		result+=length
	return result

static func centres(source:Dictionary,node:String,fan:Array)->Array:
	var boxes:Array=[];var old:=Vector2i(source.rings[node][0],source.rings[node][1]);var points:Dictionary={}
	points[old]=true
	var axes:Array=[{old.x:true},{old.y:true}];var region:=Rect2(Vector2(old),Vector2.ZERO)
	for chain:Dictionary in fan:
		var other:String=chain.nodes[-1] if chain.nodes[0]==node else chain.nodes[0]
		var box:Rect2=Chains.Repair._node_rect(source,other);region=region.merge(box)
		if source.sites.has(other):
			boxes.append(box)
			for axis:int in 2:
				for value:int in [int(box.position[axis])+3,int(box.end[axis])-4,int(box.get_center()[axis])]:axes[axis][value]=true
		else:
			for axis:int in 2:axes[axis][int(source.rings[other][axis])]=true
	# A junction need not lie BETWEEN opposite city faces. For example,
	# an intervening city can force both arms around its same outer side.
	# Include visibility-critical coordinates around nearby immutable bodies
	# and retained roads, crossed with the terminal pin coordinates above.
	# Every resulting complete fan still passes the independent pixel audit.
	region=region.grow(20)
	var obstacles:Array=[{},{}]
	for other:String in source.sites.keys()+source.rings.keys():
		if other==node or fan.any(func(chain):return chain.nodes.slice(1,-1).has(other)):continue
		var box:Rect2=Chains.Repair._node_rect(source,other)
		if not region.intersects(box):continue
		var gap:int=Chains.Metrics.RADIUS+int(source.ring_city_gap if source.sites.has(other) else source.ring_gap)
		for axis:int in 2:
			obstacles[axis][int(box.position[axis])-gap-1]=true
			obstacles[axis][int(box.end[axis])+gap]=true
	var frame:Array=source.frame_bounds
	for axis:int in 2:
		for value:int in obstacles[axis]:
			for pin:int in axes[1-axis]:
				var p:Vector2i;p[axis]=value;p[1-axis]=pin
				if p.x>=frame[0]+Chains.Metrics.RADIUS and p.y>=frame[1]+Chains.Metrics.RADIUS and p.x<frame[0]+frame[2]-Chains.Metrics.RADIUS and p.y<frame[1]+frame[3]-Chains.Metrics.RADIUS:points[p]=true
	for x:int in axes[0]:
		for y:int in axes[1]:points[Vector2i(x,y)]=true
	var reach:int=Chains.Metrics.RADIUS+int(source.ring_city_gap)
	# Opposite straight arms require intersection of their city pin spans.
	# Border clearance gives the exact closed interval of junction centres.
	# Clamp the old pose into this feasible rectangle, then include its
	# boundary/midpoint representatives. This is independent of tile names.
	for i:int in boxes.size():
		for j:int in range(i+1,boxes.size()):
			for axis:int in 2:
				var a:Rect2=boxes[i];var b:Rect2=boxes[j]
				if a.position[axis]>b.position[axis]:var swap:Rect2=a;a=b;b=swap
				var lo:int=int(a.end[axis])+reach;var hi:int=int(b.position[axis])-reach-1
				var pin_lo:int=maxi(int(a.position[1-axis])+3,int(b.position[1-axis])+3)
				var pin_hi:int=mini(int(a.end[1-axis])-4,int(b.end[1-axis])-4)
				if lo>hi or pin_lo>pin_hi:continue
				for along:int in [clampi(old[axis],lo,hi),lo,hi,(lo+hi)/2]:
					for pin:int in [clampi(old[1-axis],pin_lo,pin_hi),pin_lo,pin_hi,(pin_lo+pin_hi)/2]:
						var p:Vector2i;p[axis]=along;p[1-axis]=pin
						if p!=old:points[p]=true
	var ranked:Array=[]
	for point:Vector2i in points:ranked.append([point,lower_bound(source,node,fan,point),absi(point.x-old.x)+absi(point.y-old.y)])
	ranked.sort_custom(func(a,b):return a[1][0]<b[1][0] or a[1][0]==b[1][0] and (a[1][1]<b[1][1] or a[1][1]==b[1][1] and a[2]<b[2]))
	return ranked.map(func(row):return row[0])

# Optimistic cardinal-face assignment. Every fan uses distinct faces.
# An arm needs zero, one or at least two ordinary turns depending on the
# relative terminal pin spans. Ignore foreign obstacles and occupied far
# faces, so this is a lower bound, never a feasibility certificate.
static func lower_bound(source:Dictionary,node:String,fan:Array,centre:Vector2i)->Array:
	prepare_city_margins(source)
	if face_assignments.is_empty():face_assignments=permutations([0,1,2,3])
	var costs:Array=[];var length:float=0.0
	for chain:Dictionary in fan:
		var other:String=chain.nodes[-1] if chain.nodes[0]==node else chain.nodes[0];var box:Rect2=Chains.Repair._node_rect(source,other);var city:bool=source.sites.has(other);var lo:Vector2;var hi:Vector2
		if city:lo=box.position+Vector2(3,3);hi=box.end-Vector2(4,4)
		else:lo=Vector2(source.rings[other][0],source.rings[other][1]);hi=lo
		length+=maxf(0,maxf(box.position.x-centre.x,centre.x-(box.end.x-1)))+maxf(0,maxf(box.position.y-centre.y,centre.y-(box.end.y-1)))
		var arms:Array=[]
		for face:int in 4:
			arms.append(lead_bound(source,other,box,lo,hi,centre,face,chain.nodes.size()-2))
		costs.append(arms)
	var turns:int=1000000
	for faces:Array in face_assignments:
		var total:int=0
		for i:int in fan.size():total+=int(costs[i][faces[i]])
		turns=mini(turns,total)
	return [turns,length]

static func lead_bound(source:Dictionary,other:String,box:Rect2,lo:Vector2,hi:Vector2,centre:Vector2i,face:int,markers:int=0)->int:
	# A fixed city cannot be vacated by a different fan arm. Testing only
	# these immutable rectangles strengthens the bound without assuming that
	# another circle or prepared arm must stay in its old position.
	var token:String=JSON.stringify([other,box,centre,face,markers,source.get("ring_gap",4),source.get("ring_city_gap",4)])
	if lead_cache.has(token):return int(lead_cache[token])
	var axis:int=face%2;var sign:int=1 if face<2 else -1;var pin:int=centre[1-axis];var answer:int=2
	var first_lead:int=2*Chains.Metrics.RADIUS+int(source.ring_gap)+1
	var last_lead:int=Chains.Metrics.RADIUS+int(source.ring_city_gap)+1 if source.sites.has(other) else first_lead
	var pitch:int=2*Chains.Metrics.RADIUS+int(source.ring_gap)+1
	var straight:bool=pin>=lo[1-axis] and pin<=hi[1-axis] and ((box.position[axis]>centre[axis]) if sign>0 else (box.end[axis]-1<centre[axis]))
	if straight:
		var end:=Vector2(centre);end[axis]=box.position[axis] if sign>0 else box.end[axis]-1
		if not source.sites.has(other):end=Vector2(source.rings[other][0],source.rings[other][1])
		var packed:bool=markers==0 or Vector2(centre).distance_to(end)>=first_lead+last_lead+(markers-1)*pitch
		if packed and city_clear(other,[Vector2(centre),end]):answer=0
	if answer!=0:
		var outside:bool=centre[1-axis]<box.position[1-axis] or centre[1-axis]>=box.end[1-axis]
		if outside:
			for lane:int in range(int(lo[axis]),int(hi[axis])+1):
				if (lane-centre[axis])*sign<=0:continue
				var corner:=Vector2(centre);corner[axis]=lane;var end:Vector2=corner
				end[1-axis]=box.position[1-axis] if centre[1-axis]<box.position[1-axis] else box.end[1-axis]-1
				if not source.sites.has(other):end=Vector2(source.rings[other][0],source.rings[other][1])
				if markers>0 and (Vector2(centre).distance_to(corner)<first_lead or corner.distance_to(end)<last_lead or Vector2(centre).distance_to(corner)+corner.distance_to(end)<first_lead+last_lead+(markers-1)*pitch):continue
				if city_clear(other,[Vector2(centre),corner,end]):answer=1;break
	if lead_cache.size()>=32768:lead_cache.clear()
	lead_cache[token]=answer;return answer

static func prepare_city_margins(source:Dictionary):
	var key:String=JSON.stringify([source.sites,source.get("city_trace_gap",2)])
	if key==city_key:return
	city_key=key;city_margins={};lead_cache={}
	for node:String in source.sites:
		var r:Array=source.sites[node].rect;var margin:=Rect2(r[0],r[1],r[2],r[3]).grow(float(source.get("city_trace_gap",2)));margin.position-=Vector2(0.5,0.5);city_margins[node]=margin

static func city_clear(own:String,path:Array)->bool:
	for i:int in path.size()-1:
		var segment:=Rect2(path[i],Vector2.ZERO).expand(path[i+1]).grow(0.01)
		for node:String in city_margins:
			if node!=own and segment.intersects(city_margins[node]):return false
	return true

static func rank(source:Dictionary,chain:Dictionary,node:String,centre:Vector2i)->float:
	var other:String=chain.nodes[-1] if chain.nodes[0]==node else chain.nodes[0];var box:Rect2=Chains.Repair._node_rect(source,other)
	var straight:bool=source.sites.has(other) and (centre.x>=box.position.x+3 and centre.x<=box.end.x-4 or centre.y>=box.position.y+3 and centre.y<=box.end.y-4)
	return (0.0 if straight else 10000.0)+Vector2(centre).distance_to(box.get_center())

static func permutations(values:Array)->Array:
	if values.size()<2:return [values]
	var result:Array=[]
	for i:int in values.size():
		var rest:Array=values.duplicate();var first=rest.pop_at(i)
		for suffix:Array in permutations(rest):result.append([first]+suffix)
	return result
