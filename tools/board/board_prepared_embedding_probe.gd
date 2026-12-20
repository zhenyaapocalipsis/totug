extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const Rotation=preload("res://core/map/constructor/rotation_windows.gd")
const Cyclic=preload("res://../../tools/board/board_connector_rotation_constraints.gd")
const ROOT="res://../../tools/board/work/"

# A diagnostic, not a new acceptance rule. A planar graph may have more
# than one embedding; native angular order is not automatically mandatory.
static func measured_order(view:Dictionary,node:String,incident:Array)->Array:
	var measured:Array=[]
	for edge:int in incident:
		var parameter:float=Rotation.rim_parameter(view,node,edge)
		if view.rings.has(node):
			# Quality face codes 4..7 are diagonal permissions, not cyclic ranks.
			if parameter>=4:parameter=[3.5,0.5,1.5,2.5][int(parameter)-4]
		measured.append([parameter,edge])
	measured.sort_custom(func(a,b):return a[0]<b[0])
	return measured.map(func(item):return item[1])

static func anchored_branches(view:Dictionary,node:String,incident:Array)->Dictionary:
	var adjacency:Dictionary={};var prefix:String=node.get_slice(":",0)
	for pair:Array in view.trace_ends:
		for end:int in 2:
			if not adjacency.has(pair[end]):adjacency[pair[end]]=[]
			adjacency[pair[end]].append(pair[1-end])
	var anchored:Array=[];var owners:Dictionary={};var separating:bool=true
	for edge:int in incident:
		var pair:Array=view.trace_ends[edge];var other:String=pair[1] if pair[0]==node else pair[0]
		var pending:Array=[other];var visited:Dictionary={node:true};var boundary:bool=false
		while not pending.is_empty():
			var current:String=pending.pop_back()
			if visited.has(current):continue
			visited[current]=true
			if current.get_slice(":",0)!=prefix:boundary=true;continue
			if owners.has(current) and owners[current]!=edge:separating=false
			owners[current]=edge
			if view.sites.has(current):
				var r:Array=view.sites[current].rect;var f:Array=view.frame_bounds
				if r[0]==f[0] or r[1]==f[1] or r[0]+r[2]==f[0]+f[2] or r[1]+r[3]==f[1]+f[3]:boundary=true
			for next:String in adjacency.get(current,[]):
				if not visited.has(next):pending.append(next)
		if boundary:anchored.append(edge)
	return {"edges":anchored,"separating":separating}

static func inspect(view:Dictionary,state:GameState,inputs:Dictionary)->Dictionary:
	var expected:Dictionary=Rotation.board_native_orders(state,inputs,view.trace_ends)
	var changes:Array=[];var checked:int=0;var reflected:int=0
	for node:String in expected:
		var wanted:Array=expected[node];var actual:Array=measured_order(view,node,wanted)
		checked+=1
		if Cyclic.cyclic_equal(actual,wanted):continue
		var reversed:Array=wanted.duplicate();reversed.reverse()
		if Cyclic.cyclic_equal(actual,reversed):reflected+=1
		var boundary:Dictionary=anchored_branches(view,node,wanted)
		var native_anchors:Array=wanted.filter(func(edge):return edge in boundary.edges)
		var actual_anchors:Array=actual.filter(func(edge):return edge in boundary.edges)
		changes.append({"node":node,"native":wanted,"actual":actual,"degree":wanted.size(),"reflected":Cyclic.cyclic_equal(actual,reversed),"anchored_edges":boundary.edges,"separating":boundary.separating,"anchored_order_preserved":Cyclic.cyclic_equal(native_anchors,actual_anchors)})
	return {"checked":checked,"different":changes.size(),"reflected":reflected,"changes":changes,"rotation_metadata":view.get("node_rotation",{}).size(),"score":Constructor.Strict.Rules.score(view)}

func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var inputs:Dictionary=Constructor.Packets.inputs()
	var trials:Array=[];var boards_with_changes:int=0;var different:int=0;var checked:int=0
	for fixture:Dictionary in job.fixtures:
		assert(FileAccess.get_sha256(ROOT+fixture.path)==fixture.sha256)
		var view:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+fixture.path))
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(fixture.seed))
		var result:Dictionary=inspect(view,state,inputs)
		result.seed=fixture.seed;trials.append(result);checked+=int(result.checked);different+=int(result.different)
		if result.different>0:boards_with_changes+=1
	var retained:Array=[]
	if FileAccess.file_exists(Constructor.CACHE):
		var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(job.seed))
		var builder:=Constructor.new();var source:Dictionary=builder.seed_drawing(state,true)
		var seen:Dictionary={}
		for value in cache.values():
			if not value is Dictionary or value.get("trace_ends",[])!=source.trace_ends:continue
			var score:Array=Constructor.Strict.Rules.score(value);var key:String=JSON.stringify(score)
			if seen.has(key) or not builder.valid(value,source,state):continue
			seen[key]=true;retained.append(inspect(value,state,inputs))
	var report:Dictionary={"complete":true,"boards":trials.size(),"boards_with_native_order_changes":boards_with_changes,"junctions_checked":checked,"junctions_with_native_order_changes":different,"trials":trials,"retained_seed":job.seed,"retained":retained,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("EMBEDDING PROBE boards=",trials.size()," changed_boards=",boards_with_changes," junctions=",checked," changed_junctions=",different," retained=",JSON.stringify(retained));quit()
