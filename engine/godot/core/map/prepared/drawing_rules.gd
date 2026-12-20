extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")
const Rendering=preload("res://core/map/board_trace_rendering.gd")

# The explicitly permitted fifth radial entry is an endpoint adapter, not
# a demand to invent an extra orthogonal detour just to carry a marker.
# Only its radial attachment and a <=3 px axial shoulder are exempt from
# marker-on-turn placement. All ordinary road bends keep that rule.
static func adapter_points(view:Dictionary,chain:Dictionary)->Dictionary:
	var result:Dictionary={}
	for end:int in [0,chain.nodes.size()-1]:
		var node:String=chain.nodes[end];var edge:int=chain.edges[0] if end==0 else chain.edges[-1]
		var entry:Dictionary=Router.Quality.short_diagonal_entry(view,edge,node)
		if entry.is_empty():continue
		var path:Array=view.traces[edge].duplicate()
		if view.trace_ends[edge][0]!=node:path=Router.Chains.Repair._reverse_path(path)
		var k:int=0
		while k+3<path.size() and path[k]!=path[k+2] and path[k+1]!=path[k+3]:k+=2
		result[Vector2(path[k],path[k+1])]=true
		if k+3<path.size() and Vector2(path[k],path[k+1]).distance_to(Vector2(path[k+2],path[k+3]))<=3:
			result[Vector2(path[k+2],path[k+3])]=true
	return result

static func local_score(view:Dictionary,chain:Dictionary)->Array:
	var path:Array=Router.System.Cleanup._chain_visible_path(view,chain);var exceptions:Dictionary=adapter_points(view,chain)
	var normal_turns:int=0;var rings:int=0;var covered:int=0
	for k:int in range(2,path.size()-2,2):
		if not exceptions.has(Vector2(path[k],path[k+1])):normal_turns+=1
	for node:String in chain.nodes.slice(1,-1):
		if not view.rings.has(node):continue
		rings+=1
		for k:int in range(2,path.size()-2,2):
			var p:=Vector2(path[k],path[k+1])
			if not exceptions.has(p) and p==Vector2(view.rings[node][0],view.rings[node][1]):covered+=1
	return [mini(rings,normal_turns)-covered,maxi(0,path.size()/2-2),Router.Chains._length(path)]

static func score(view:Dictionary)->Array:
	var old:Array=Router.System.score(view);old[2]=0
	for chain:Dictionary in Router.Chains.chains(view):old[2]+=local_score(view,chain)[0]
	return old

static func valid(view:Dictionary)->bool:
	return Router.new()._raw_valid(view) and Rendering.entry_issues(view).is_empty() and score(view).slice(0,3)==[0,0,0] and Rendering.inspect(view).is_empty()

static func sources()->Dictionary:
	var result:Dictionary={}
	for path:String in ["res://core/map/board_trace_rendering.gd","res://scenes/ui/schematic_painter.gd","res://core/map/prepared/drawing_rules.gd","res://core/map/prepared/packets.gd","res://data/board/style_templates.json"]:result[path]=FileAccess.get_sha256(path)
	return result
