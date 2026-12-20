extends RefCounted

## The bank uses the final native graph, not the unpruned printed stubs.
## Terminals below are offline sentinels only, never gameplay nodes.
const DIRS=["N","NE","SE","S","SW","NW"]

static func collapsed(graph:MapGraph,slot:String)->String:
	var site:String=graph.site_of_slot(slot)
	return site if not site.is_empty() else slot

static func snapshot(graph:MapGraph,prefix:String)->Dictionary:
	var cities:Array=[];var rings:Array=[];var edges:Dictionary={};var outside:Dictionary={}
	for site:String in graph.sites:
		if site.begins_with(prefix):cities.append(site.trim_prefix(prefix))
	for slot:String in graph.slots:
		if not slot.begins_with(prefix):continue
		if graph.is_route_slot(slot):rings.append(slot.trim_prefix(prefix))
		for other:String in graph.adjacent_slots(slot):
			var a:String=collapsed(graph,slot);var b:String=collapsed(graph,other)
			if a==b:continue
			if b.begins_with(prefix):
				var pair:Array=[a.trim_prefix(prefix),b.trim_prefix(prefix)];pair.sort();edges[JSON.stringify(pair)]=pair
			else:
				# Several troop slots of one city still form one graph contact.
				var node:String=a.trim_prefix(prefix)
				if not outside.has(node):outside[node]={}
				outside[node][b]=true
	for site:String in graph.sites:
		if not site.begins_with(prefix):continue
		for other:String in graph.adjacent_sites(site):
			if not other.begins_with(prefix):continue
			var pair:Array=[site.trim_prefix(prefix),other.trim_prefix(prefix)];pair.sort();edges[JSON.stringify(pair)]=pair
	cities.sort();rings.sort();var edge_keys:Array=edges.keys();edge_keys.sort();var ordered_edges:Array=[];var degrees:Dictionary={}
	for node:String in cities+rings:degrees[node]=outside.get(node,{}).size()
	for key:String in edge_keys:
		var pair:Array=edges[key];ordered_edges.append(pair)
		for node:String in pair:degrees[node]+=1
	return {"cities":cities,"rings":rings,"edges":ordered_edges,"degrees":degrees}

static func clone_graph(source:MapGraph)->MapGraph:
	var graph:=MapGraph.new()
	for id:String in source.sites:
		var site:Dictionary=source.sites[id];graph.add_site(id,site.name,int(site.vp),site.hex)
	for id:String in source.slots:
		var slot:Dictionary=source.slots[id];graph.add_slot(id,slot.hex,slot.pos,slot.site)
	for id:String in source.slots:
		for other:String in source.adjacent_slots(id):graph.connect_slots(id,other)
	for id:String in source.sites:
		for other:String in source.adjacent_sites(id):graph.connect_sites(id,other)
	return graph

static func profile(builder:BoardBuilder,base:MapGraph,tile:String,angle:int,mask:int,ports:Dictionary)->Dictionary:
	var graph:MapGraph=clone_graph(base);var active:Dictionary={};var slot_ports:Dictionary={}
	for i:int in DIRS.size():
		if not (mask&(1<<i)):continue
		var direction:String=DIRS[i]
		if not ports.has(direction):return {}
		var native:String="a:"+builder.port_name(tile,BoardBuilder.raw_edge_facing_world(direction,float(angle)))
		assert(collapsed(graph,native)=="a:"+ports[direction])
		var sentinel:String="outside:"+direction
		graph.add_site(sentinel,sentinel,0,"outside");graph.add_slot(sentinel+"_slot","outside",Vector2.ZERO,sentinel);graph.connect_slots(native,sentinel+"_slot")
		active[direction]=ports[direction];slot_ports[direction]=native
	graph.prune_dead_ends();graph.finalize()
	# A declared final seam must survive the very same pruning as in game.
	for direction:String in slot_ports:
		if not graph.slots.has(slot_ports[direction]):return {}
	var fragment:Dictionary=snapshot(graph,"a:")
	return {"mask":mask,"ports":active,"fragment":fragment}

static func effective_mask(state:GameState,slot:String,layout:Dictionary,builder:BoardBuilder)->int:
	var mask:int=0;var graph:MapGraph=state.graph
	for link:Dictionary in layout.adjacency:
		var direction:String="";var other:String=""
		if link.a==slot:direction=link.dir;other=link.b
		elif link.b==slot:direction=BoardBuilder.OPPOSITE_DIR[link.dir];other=link.a
		else:continue
		var tile:String=state.layout.hex_by_slot[slot];var angle:float=state.layout.rotations[slot]
		if not builder.hex_has_connection_facing(tile,direction,angle):continue
		var native:String=slot+":"+builder.port_name(tile,BoardBuilder.raw_edge_facing_world(direction,angle))
		if not graph.slots.has(native):continue
		for neighbour:String in graph.adjacent_slots(native):
			if neighbour.begins_with(other+":"):mask|=1<<DIRS.find(direction);break
	return mask

static func drawing_fragment(source:Dictionary,prefix:String)->Dictionary:
	var cities:Array=[];var rings:Array=[];var edges:Array=[];var degrees:Dictionary={}
	for id:String in source.sites:
		if id.begins_with(prefix):cities.append(id.trim_prefix(prefix));degrees[id.trim_prefix(prefix)]=0
	for id:String in source.rings:
		if id.begins_with(prefix):rings.append(id.trim_prefix(prefix));degrees[id.trim_prefix(prefix)]=0
	for pair:Array in source.trace_ends:
		for id:String in pair:
			if id.begins_with(prefix):degrees[id.trim_prefix(prefix)]+=1
		if pair.size()==2 and pair[0].begins_with(prefix) and pair[1].begins_with(prefix):
			var local:Array=[pair[0].trim_prefix(prefix),pair[1].trim_prefix(prefix)];local.sort();edges.append(local)
	cities.sort();rings.sort();edges.sort_custom(func(a,b):return JSON.stringify(a)<JSON.stringify(b))
	return {"cities":cities,"rings":rings,"edges":edges,"degrees":degrees}

static func matches_drawing(source:Dictionary,fragments:Array)->bool:
	for record:Dictionary in fragments:
		if record.profile==null:return false
		var measured:Dictionary=drawing_fragment(source,record.prefix+":");var expected:Dictionary=record.profile.fragment
		for key:String in ["cities","rings","edges"]:
			if measured[key]!=expected[key]:return false
		if measured.degrees.size()!=expected.degrees.size():return false
		for node:String in measured.degrees:
			if not expected.degrees.has(node) or float(measured.degrees[node])!=float(expected.degrees[node]):return false
	return true
