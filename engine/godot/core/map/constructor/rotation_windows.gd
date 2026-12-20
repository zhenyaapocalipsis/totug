extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")

## The external half-edge has a position in the SAME printed rotation as
## the intrinsic spokes. Ignoring it leaves a three-spoke city constrained
## only after all three external routes are already present.
static func board_native_orders(state:GameState,inputs:Dictionary,ends:Array)->Dictionary:
	var positions:Dictionary={};var directions:Dictionary={};var incident:Dictionary={}
	for hex:String in state.layout.hex_by_slot:
		var entry:Dictionary=inputs.tiles[state.layout.hex_by_slot[hex]][str(roundi(state.layout.rotations[hex]))]
		for local:String in entry.cities:positions[hex+":"+local]=entry.cities[local].native_center
		for local:String in entry.native_rings:positions[hex+":"+local]=entry.native_rings[local]
	for adjacent:Dictionary in inputs.layouts[str(state.players.size())].adjacency:
		var direction:Vector2=BoardBuilder.DIR_VECTORS[adjacent.dir];var at:Vector2=BoardSchematic.to_schematic(Vector2(direction.x,-direction.y)*BoardBuilder.EDGE_MID_DISTANCE)
		directions[[adjacent.a,adjacent.b]]=at;directions[[adjacent.b,adjacent.a]]=-at
	for edge:int in ends.size():
		for end:int in 2:
			var id:String=ends[edge][end];var other:String=ends[edge][1-end];var hex:String=id.get_slice(":",0);var target_hex:String=other.get_slice(":",0)
			if not positions.has(id):continue
			var at:Array=positions[id];var target:Vector2
			if hex==target_hex:
				if not positions.has(other):continue
				var p:Array=positions[other];target=Vector2(p[0],p[1])
			else:
				if not directions.has([hex,target_hex]):continue
				target=directions[[hex,target_hex]]
			if not incident.has(id):incident[id]=[]
			incident[id].append([edge,(target-Vector2(at[0],at[1])).angle()])
	var result:Dictionary={}
	for id:String in incident:
		if incident[id].size()<3:continue
		incident[id].sort_custom(func(a,b):return a[1]<b[1]);result[id]=incident[id].map(func(item):return item[0])
	return result

static func native_orders(entry:Dictionary,renamed:Callable,by_edge:Dictionary)->Dictionary:
	var incident:Dictionary={};var positions:Dictionary={}
	for local:String in entry.cities:positions[local]=entry.cities[local].native_center
	positions.merge(entry.native_rings)
	for pair:Array in entry.edges:
		var global_pair:Array=pair.map(func(id):return renamed.call("a:"+id));var sorted_pair:Array=global_pair.duplicate();sorted_pair.sort();var key:String=JSON.stringify(sorted_pair)
		if not by_edge.has(key):continue
		for end:int in 2:
			var id:String=pair[end];var other:String=pair[1-end]
			if not positions.has(id) or not positions.has(other):continue
			if not incident.has(id):incident[id]=[]
			var a:Array=positions[id];var b:Array=positions[other];incident[id].append([int(by_edge[key]),atan2(b[1]-a[1],b[0]-a[0])])
	var result:Dictionary={}
	for local:String in incident:
		if incident[local].size()<3:continue
		incident[local].sort_custom(func(a,b):return a[1]<b[1]);result[renamed.call("a:"+local)]=incident[local].map(func(item):return item[0])
	return result

## Clockwise terminal order belongs to a compiled tile's embedding. City
## pins may move along its rim, but may not jump across another spoke and
## put the rest of the game graph on the wrong side of a closed contour.
static func orders(s:Dictionary)->Dictionary:
	var result:Dictionary={}
	for id:String in s.sites.keys()+s.rings.keys():
		var incident:Array=[]
		for edge:int in s.trace_ends.size():
			if s.trace_ends[edge].has(id) and s.traces[edge].size()>=4:incident.append(edge)
		if incident.size()<3:continue
		incident.sort_custom(func(a,b):return rim_parameter(s,id,a)<rim_parameter(s,id,b))
		result[id]=incident
	return result

static func rim_parameter(s:Dictionary,id:String,edge:int)->float:
	if s.rings.has(id):return Router.Quality.ring_exit_side(s,edge,id)
	var r:Array=s.sites[id].rect;var box:=Rect2(r[0],r[1],r[2],r[3]);var path:Array=s.traces[edge]
	if s.trace_ends[edge][0]!=id:path=Router.Entries.reverse(path)
	for k:int in range(0,path.size()-2,2):
		var a:=Vector2(path[k],path[k+1]);var b:=Vector2(path[k+2],path[k+3])
		if box.has_point(b):continue
		if a.x!=b.x:
			return r[2]+a.y-r[1] if b.x>a.x else 2*r[2]+r[3]+r[1]+r[3]-1-a.y
		return r[2]+r[3]+r[0]+r[2]-1-a.x if b.y>a.y else a.x-r[0]
	return -1

static func node_ok(s:Dictionary,id:String)->bool:
	var wanted:Array=s.get("node_rotation",{}).get(id,[])
	if wanted.size()<3:return true
	var live:Array=[]
	for edge:Variant in wanted:
		var index:int=int(edge)
		if s.trace_ends[index].has(id) and s.traces[index].size()>=4:live.append(index)
	if live.size()<3:return true
	var sorted:Array=live.duplicate();sorted.sort_custom(func(a,b):return rim_parameter(s,id,a)<rim_parameter(s,id,b))
	var at:int=sorted.find(live[0])
	for k:int in live.size():
		if live[k]!=sorted[(at+k)%sorted.size()]:return false
	return true

static func chain_ok(s:Dictionary,chain:Dictionary)->bool:
	return node_ok(s,chain.nodes[0]) and node_ok(s,chain.nodes[-1])

## Reject the wrong cyclic wedge before the expensive ordered-marker DP.
## Only the path's terminal rays matter; no provisional marker is moved.
static func path_ok(s:Dictionary,chain:Dictionary,path:Array)->bool:
	var view:Dictionary=s.duplicate(false);view.trace_ends=s.trace_ends.duplicate();view.traces=s.traces.duplicate()
	for end:int in 2:
		var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var edge:int=chain.edges[0] if end==0 else chain.edges[-1]
		view.trace_ends[edge]=[chain.nodes[0],chain.nodes[-1]];view.traces[edge]=path
		if not node_ok(view,id):return false
	return true

## Restrict each candidate normal entry to its surviving cyclic wedge.
## Return separate face intervals: a corner is never used as an entry.
static func windows(s:Dictionary,chain:Dictionary,available:Dictionary,original_ends:Array)->Dictionary:
	var result:Dictionary={}
	for end:int in 2:
		var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var edge:int=chain.edges[0] if end==0 else chain.edges[-1];var kept:Array=[]
		var view:Dictionary=s.duplicate(false);view.trace_ends=s.trace_ends.duplicate();view.traces=s.traces.duplicate();view.trace_ends[edge]=original_ends[edge]
		for window:Dictionary in available[id].windows:
			var axis:int=int(window.side)%2;var across:int=int(window.across)
			for pin:int in range(int(window.first),int(window.last)+1):
				var a:=Vector2i.ZERO;var b:=Vector2i.ZERO;a[axis]=int(window.pin_along);b[axis]=int(window.lead_along);a[across]=pin;b[across]=pin
				view.traces[edge]=[a.x,a.y,b.x,b.y] if original_ends[edge][0]==id else [b.x,b.y,a.x,a.y]
				if not node_ok(view,id):continue
				if not kept.is_empty() and kept[-1].side==window.side and kept[-1].last+1==pin:kept[-1].last=pin
				else:var item:Dictionary=window.duplicate();item.first=pin;item.last=pin;kept.append(item)
		result[id]={"windows":kept,"internal_sides":available[id].internal_sides}
	return result
