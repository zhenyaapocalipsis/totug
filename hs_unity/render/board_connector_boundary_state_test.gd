extends SceneTree
const Native=preload("res://../../hs_unity/render/board_connector_sector_joint_boundary.gd")
const Symmetry=preload("res://../../hs_unity/render/board_connector_sector_joint_routes_test.gd")
const ROOT="res://../../Codex outputs/board_constructor/connector_bank/"

static func less(a,b)->bool:
	if a is Array:
		for i:int in mini(a.size(),b.size()):
			if a[i]!=b[i]:return less(a[i],b[i])
		return a.size()<b.size()
	return a<b

static func ordered(values:Array)->Array:
	values.sort_custom(less);return values

static func equal(a,b)->bool:
	if (a is int or a is float) and (b is int or b is float):return a==b
	if typeof(a)!=typeof(b):return false
	if a is Array:
		if a.size()!=b.size():return false
		for i:int in a.size():
			if not equal(a[i],b[i]):return false
		return true
	if a is Dictionary:
		if a.size()!=b.size():return false
		for key in a:
			if not b.has(key) or not equal(a[key],b[key]):return false
		return true
	return a==b

static func integers(value):
	if value is float:
		assert(value==int(value));return int(value)
	if value is Array:return value.map(integers)
	if value is Dictionary:
		var result:Dictionary={}
		for key in value:result[key]=integers(value[key])
		return result
	return value

# Native obligations, transforms and rendering are authoritative here.
# No Python descriptor/key code runs in this checker.
static func payload(source:Dictionary,chain:Dictionary,kind:String,flip:bool,backwards:bool)->Dictionary:
	var view:Dictionary=Symmetry.half_turn(source) if flip else source
	var contract:Dictionary=Native.obligations(view,chain)
	var moving:Array=chain.nodes.slice(1,-1);var pending:Array=[]
	if kind=="unresolved_exterior":
		pending=contract.pending_edges
		for node:String in contract.movable_rings:
			if not moving.has(node):moving.append(node)
	moving.sort()
	var cities:Array=[];var rings:Array=[];var graph:Array=[];var fixed:Array=[];var degrees:Dictionary={};var cuts:Array=[]
	for node:String in view.sites:cities.append([node,view.sites[node].rect])
	for node:String in view.rings:
		if not moving.has(node):rings.append([node,view.rings[node]])
	for i:int in view.trace_ends.size():
		var ends:Array=view.trace_ends[i].duplicate();ends.sort();graph.append(ends)
		for node:String in ends:degrees[node]=int(degrees.get(node,0))+1
		if chain.edges.has(i) or pending.has(i):continue
		fixed.append([ends,view.traces[i] if view.trace_ends[i]==ends else Native.Identity.Key.reverse(view.traces[i])])
	for node:String in view.ports:
		var edges:Array=[]
		for i:int in view.trace_ends.size():
			if view.trace_ends[i].has(node):edges.append(i)
		assert(edges.size()==1)
		var edge:int=int(edges[0]);var path:Array=view.traces[edge]
		if view.trace_ends[edge][0]==node:path=Native.Identity.Key.reverse(path)
		var gate:Array=view.ports[node];assert(path.slice(-2)==gate and path.size()>=4)
		var delta:=Vector2(gate[0]-path[-4],gate[1]-path[-3]);assert((delta.x==0)!=(delta.y==0))
		cuts.append([node,gate,[signi(int(delta.x)),signi(int(delta.y))],ordered(view.trace_ends[edge].duplicate())])
	var metrics:Dictionary={}
	for name:String in ["city_gap","ring_gap","ring_city_gap","city_trace_gap","parallel_trace_gap","ring_trace_gap","city_corner_gap"]:metrics[name]=int(view[name])
	var degree_rows:Array=[]
	for node:String in degrees:degree_rows.append([node,degrees[node]])
	var diagonal:Array=view.get("short_diagonal_ring_nodes",[]).duplicate();diagonal.sort()
	for node:String in diagonal:
		var local:String=node.get_slice(":",node.get_slice_count(":")-1)
		assert(local.begins_with("C8_route") and local.trim_prefix("C8_route").is_valid_int() and degrees[node]==5)
	var nodes:Array=chain.nodes.duplicate()
	if backwards:nodes.reverse()
	var result:Dictionary={"schema":1,"kind":kind,"size":view.size,"frame":view.frame_bounds,"metrics":metrics,
		"normal_city_entries":view.get("normal_city_entries",false),"cities":ordered(cities),"known_rings":ordered(rings),
		"native_graph":ordered(graph),"retained_degrees":ordered(degree_rows),"c8_fifth_entry_nodes":diagonal,
		"chain_nodes":nodes,"variable_ring_nodes":moving,"fixed_roads":ordered(fixed),"cuts":ordered(cuts)}
	if kind=="unresolved_exterior":
		var chains:Array=[]
		for item:Dictionary in contract.chains:chains.append([item.socket,item.anchor,item.nodes,item.movable_rings])
		result.unresolved_chains=ordered(chains)
	return result

static func footprint(source:Dictionary,chain:Dictionary,kind:String,flip:bool)->String:
	var view:Dictionary=Symmetry.half_turn(source) if flip else source.duplicate(true)
	var contract:Dictionary=Native.obligations(view,chain)
	var partial:Dictionary=Native.projection(view,contract) if kind=="unresolved_exterior" else view.duplicate(true)
	for edge:int in chain.edges:partial.traces[edge]=[];partial.trace_ends[edge]=[]
	for node:String in chain.nodes.slice(1,-1):partial.rings.erase(node);partial.slots.erase(node)
	partial=Native.Boundary.project(partial)
	partial._offline_native_degrees=contract.retained_degrees
	var rendering=Native.Boundary.Rules.Rendering
	var bodies:Dictionary=rendering.body_pixels(partial);var ink:Array=[];var roads:Array=[]
	for p:Vector2i in bodies:ink.append([p.x,p.y,bodies[p]])
	for i:int in partial.traces.size():
		if partial.traces[i].size()<4:continue
		var raster:Array=rendering.Geometry.raster_path(rendering.segments(partial,i,[],bodies));var pixels:Dictionary={}
		for k:int in range(0,raster.size(),2):pixels[Vector2i(raster[k],raster[k+1])]=true
		var dots:Array=[]
		for p:Vector2i in pixels:dots.append([p.x,p.y])
		roads.append([ordered(partial.trace_ends[i].duplicate()),ordered(dots)])
	return JSON.stringify([ordered(ink),ordered(roads)]).sha256_text()

func _initialize():
	var args:=OS.get_cmdline_user_args();assert(args.size()==2)
	var packet:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var seen:Dictionary={};var checked:int=0;var repeated:int=0
	for test:Dictionary in packet.cases:
		var source:Dictionary=test.source.drawing;var chain:Dictionary=test.source.chain
		chain.edges=chain.edges.map(func(edge):return int(edge))
		for expected:Dictionary in test.expected:
			var actual:Dictionary=payload(source,chain,expected.payload.kind,expected.half_turn,expected.reversed_chain)
			if not equal(actual,expected.payload):
				for field:String in actual:
					if not equal(actual[field],expected.payload.get(field)):print("BOUNDARY FIELD ",field," native=",JSON.stringify(actual[field]).left(1600)," python=",JSON.stringify(expected.payload.get(field)).left(1600))
			assert(equal(actual,expected.payload),"Native boundary descriptor differs from the Python key")
			assert(JSON.stringify(integers(actual),"",true).sha256_text()==expected.key,"Native key digest differs")
			var ink:String=footprint(source,chain,expected.payload.kind,expected.half_turn)
			if seen.has(expected.key):assert(seen[expected.key]==ink,"Equal keys changed native fixed pixels");repeated+=1
			else:seen[expected.key]=ink
			checked+=1
	var report:Dictionary={"complete":true,"checked_descriptors":checked,"repeated_keys_checked":repeated,
		"distinct_keys":seen.size(),"packet_sha256":FileAccess.get_sha256(ROOT+args[0]),
		"checker_sha256":FileAccess.get_sha256("res://../../hs_unity/render/board_connector_boundary_state_test.gd"),
		"native_sources":Native.Identity.ContextWorker.sources(),
		"whole_bank_complete":false,"conditional_fragment_scope_only":true}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);assert(file!=null);file.store_string(JSON.stringify(report));file.close()
	print("NATIVE BOUNDARY KEYS ",checked," descriptors; ",repeated," repeated keys; fixed pixels matched")
	quit()
