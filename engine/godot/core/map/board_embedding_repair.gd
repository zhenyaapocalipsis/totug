extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")
const Metrics=preload("res://core/map/board_metrics.gd")


## A pinned frame cannot keep an outward-facing old exit. Replace that
## complete connection, while keeping every unrelated source embedding.
## Per-edge reference boxes let the lane compiler read old and rebuilt
## connections correctly even though their city placements differ.
static func boundary(source: Dictionary,placement: Dictionary,force_hexes: Array = []) -> Dictionary:
	var result:=source.duplicate(true);var changed:=0
	if not result.has("embedding_frames"):result["embedding_frames"]={}
	var frame: Array=placement.frame_bounds
	for chain: Dictionary in Chains.chains(source):
		var broken:=false;var sides:={}
		for end in 2:
			var id: String=chain.nodes[0] if end==0 else chain.nodes[-1]
			var edge: int=chain.edges[0] if end==0 else chain.edges[-1]
			if source.rings.has(id):sides[id]=Quality.ring_exit_side(source,edge,id);continue
			if not source.sites.has(id):continue
			if force_hexes.has(id.get_slice(":",0)):broken=true
			var side:=Quality.city_exit_side(source,edge,id)
			var r: Array=placement.sites[id].rect
			if side==0 and r[0]+r[2]+6>=frame[0]+frame[2]:broken=true
			elif side==2 and r[0]-6<frame[0]:broken=true
			elif side==1 and r[1]+r[3]+6>=frame[1]+frame[3]:broken=true
			elif side==3 and r[1]-6<frame[1]:broken=true
		if not broken:continue
		var view:=source.duplicate(true)
		for id: String in view.sites.keys():
			view.sites[id]=placement.sites[id].duplicate(true)
			for slot: String in view.sites[id].slots:view.slots[slot]=placement.slots[slot].duplicate(true)
		for id: String in view.rings.keys():
			if not chain.nodes.has(id):view.rings.erase(id)
		for edge in view.traces.size():
			if not chain.edges.has(edge):view.traces[edge]=[];view.trace_ends[edge]=[]
		for key: String in ["column_axes","column_by_hex","column_anchors","row_axes","row_by_hex","tile_zones","tile_cells","zone_grid","fixed_sites","edge_sites","boundary_rows"]:view.erase(key)
		view.grid=false;view.ring_gap=Metrics.RING_GAP;view.ring_city_gap=Metrics.RING_CITY_GAP
		view.city_trace_gap=Metrics.CITY_TRACE_GAP;view.parallel_trace_gap=Metrics.PARALLEL_TRACE_GAP
		var placed:=Chains.straight(view,chain)
		if not placed.is_empty() and not _gates_match(placed,chain,sides):placed={}
		if placed.is_empty():placed=Chains.reroute(view,chain,{"left":0},true,Callable(),sides,Callable(),2)
		if placed.is_empty():
			var answer: Array=[{}]
			for wide in [false,true]:
				preload("res://core/map/board_visibility_routes.gd").route(view,chain,sides,{},func(path):
					var candidate:=Chains._place_path(view,chain,path,true,{},true,true)
					if candidate.is_empty():return false
					answer[0]=candidate;return true,Callable(),wide)
				if not answer[0].is_empty():break
			placed=answer[0]
		if placed.is_empty():continue
		for id: String in chain.nodes:
			if not result.rings.has(id):continue
			result.rings[id]=placed.rings[id];result.slots[id]=placed.slots[id]
		for edge: int in chain.edges:
			result.traces[edge]=placed.traces[edge]
			var references:=[]
			for id: String in result.trace_ends[edge]:
				var r:=Chains.Repair._node_rect(placed,id)
				references.append([r.position.x,r.position.y,r.size.x,r.size.y])
			result.embedding_frames[str(edge)]=references
		changed+=1
	result["boundary_connections_rebuilt"]=changed
	return result


static func _gates_match(s: Dictionary,chain: Dictionary,sides: Dictionary) -> bool:
	for id: String in sides:
		var edge: int=chain.edges[0] if chain.nodes[0]==id else chain.edges[-1]
		if sides[id]<0 or Quality.ring_exit_side(s,edge,id)!=sides[id]:return false
	return true
