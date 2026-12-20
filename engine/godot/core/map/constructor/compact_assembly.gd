extends RefCounted
const Core=preload("res://core/map/constructor/module_geometry.gd")
const Router=Core.Router
const Interfaces=preload("res://core/map/constructor/interfaces.gd")
const RotationWindows=preload("res://core/map/constructor/rotation_windows.gd")
const Catalog=preload("res://core/map/constructor/catalog.gd")
var catalog:=Catalog.new()
var library:Dictionary=catalog.library
var interfaces:Dictionary=catalog.interfaces
var native_inputs:Dictionary=catalog.inputs
var loaded:Dictionary={}
var source:Dictionary
var original_ends:Array=[]
var domains:Dictionary={}
var pair_cache:Dictionary={}
var deadline:int=0
var checks:int=0
var rejected:Array=[]
var needed_external:Dictionary={}
var boundary_mode:bool=false
var boundary_chains:Array=[]
var boundary_edges:Dictionary={}
var movable_nodes:Dictionary={}
var insets_enabled:bool=false

static func edge_key(pair:Array)->String:
	var ids:Array=pair.duplicate();ids.sort();return JSON.stringify(ids)

static func role_for(cell:Array)->String:
	var horizontal:String="left" if int(cell[0])==0 else ("right" if int(cell[0])==4 else "")
	var vertical:String="top" if int(cell[1])==0 else ("bottom" if int(cell[1])==2 else "")
	return vertical+"_"+horizontal if not vertical.is_empty() and not horizontal.is_empty() else (vertical if not vertical.is_empty() else (horizontal if not horizontal.is_empty() else "interior"))

func prepare(state:GameState,until:int,open_connections:bool=false,include_insets:bool=false)->Dictionary:
	deadline=until;checks=0;pair_cache={};domains={};rejected=[]
	insets_enabled=include_insets
	boundary_mode=open_connections;boundary_chains=[];boundary_edges={};movable_nodes={}
	if library.get("tiles",{}).is_empty() or interfaces.get("variants",{}).is_empty():return {"complete":false,"reason":"missing_module_catalog"}
	for path:String in library.production_source_sha256:
		# Script provenance is checked by the packaging tool. Exported GDC
		# resources do not expose the original GD source bytes to FileAccess.
		if path.ends_with(".gd"):continue
		if FileAccess.get_sha256("res://"+path.trim_prefix("engine/godot/"))!=library.production_source_sha256[path]:return {"complete":false,"reason":"stale_source_data","path":path}
	source=Core.Zones.attach(BoardSchematic.frame_seed(state),false)
	# frame_seed is an unconfigured geometric seed, unlike each compiled
	# module. Carry the SAME hard pixel contract into the assembled board;
	# legacy audit defaults are intentionally less strict and cannot certify it.
	source.city_gap=Router.Chains.Metrics.CITY_GAP;source.city_trace_gap=Router.Chains.Metrics.CITY_TRACE_GAP;source.parallel_trace_gap=Router.Chains.Metrics.PARALLEL_TRACE_GAP
	source.ring_gap=Router.Chains.Metrics.RING_GAP;source.ring_city_gap=Router.Chains.Metrics.RING_CITY_GAP;source.ring_trace_gap=Router.Chains.Metrics.RING_TRACE_GAP
	source.city_corner_gap=Router.Chains.Metrics.CITY_CORNER_GAP;source.normal_city_entries=true
	var flat:Dictionary=Router.Chains.Repair._flatten_ports(source);original_ends=flat.trace_ends.duplicate(true);source.rings=flat.rings;source.slots=flat.slots;source.ports={};source.traces=[];source.trace_ends=[];source.edge_sites={};source.erase("boundary_rows");source.erase("fixed_sites");source.erase("column_anchors")
	source.board_node_rotation=RotationWindows.board_native_orders(state,native_inputs,original_ends)
	for pair:Array in original_ends:source.traces.append([]);source.trace_ends.append([])
	if boundary_mode:
		var graph:Dictionary=source.duplicate(false);graph.trace_ends=original_ends
		for chain:Dictionary in Router.Chains.chains(graph):
			if not chain.edges.any(func(edge):return original_ends[edge][0].get_slice(":",0)!=original_ends[edge][1].get_slice(":",0)):continue
			boundary_chains.append(chain)
			for edge:int in chain.edges:boundary_edges[edge]=true
			for id:String in chain.nodes.slice(1,-1):
				if source.rings.has(id):movable_nodes[id]=true
	var by_edge:Dictionary={};var needed:Dictionary={}
	for edge:int in original_ends.size():
		var pair:Array=original_ends[edge];by_edge[edge_key(pair)]=edge
		if pair[0].get_slice(":",0)!=pair[1].get_slice(":",0):
			for id:String in pair:needed[id]=int(needed.get(id,0))+1
	if boundary_mode:
		needed={}
		for chain:Dictionary in boundary_chains:
			for id:String in [chain.nodes[0],chain.nodes[-1]]:needed[id]=int(needed.get(id,0))+1
	needed_external=needed
	for hex:String in state.layout.hex_by_slot:
		if Time.get_ticks_msec()>=deadline:return {"complete":false,"reason":"module_deadline"}
		var tile:String=state.layout.hex_by_slot[hex];var angle:String=str(roundi(state.layout.rotations[hex]));var cell:Array=source.tile_cells[hex];var role:String=role_for(cell);domains[hex]=[]
		for choice:Dictionary in library.tiles[tile][angle][role].choices:
			if choice.get("fallback_only",false) and not include_insets:continue
			if not loaded.has(choice.sha256):
				var module_data:Dictionary=catalog.module_data(choice.sha256)
				if module_data.is_empty():return {"complete":false,"reason":"stale_module","path":choice.path}
				loaded[choice.sha256]=module_data
			var module:Dictionary=loaded[choice.sha256];var contract:Dictionary=interfaces.variants[choice.sha256]
			var part:Dictionary=instantiate(module,contract,hex,role,choice.sha256,by_edge,needed)
			if part.is_empty():rejected.append({"hex":hex,"variant":choice.sha256,"reason":"sealed_active_port_or_box"});continue
			if boundary_mode:
				part.seed_rings=part.rings.duplicate(true)
				for id:String in part.rings.keys():
					if movable_nodes.has(id):part.rings.erase(id)
				for edge:int in part.traces.keys():
					if boundary_edges.has(edge):part.traces.erase(edge);part.ends.erase(edge)
				var signature:String=JSON.stringify([part.sites,part.rings,part.traces,part.node_rotation]).sha256_text()
				if domains[hex].any(func(existing):return existing.core_signature==signature):continue
				part.core_signature=signature
			part.bounds=Core.footprint({"sites":part.sites,"rings":part.rings,"traces":part.traces.values()})
			domains[hex].append(part)
		if domains[hex].is_empty():return {"complete":false,"reason":"no_active_interface","hex":hex,"tile":tile,"rotation":int(angle),"role":role,"rejected":rejected}
		domains[hex].sort_custom(func(a,b):return a.turn_capacity>b.turn_capacity if a.turn_capacity!=b.turn_capacity else a.internal_bends<b.internal_bends)
	return {"complete":true,"source":source,"domains":domains,"original_ends":original_ends,"rejected":rejected}

func instantiate(module:Dictionary,contract:Dictionary,hex:String,role:String,sha:String,by_edge:Dictionary,needed:Dictionary)->Dictionary:
	var envelope:Rect2=Rect2();var first:=true
	for city:Dictionary in module.sites.values():
		var r:Array=city.rect;var box:=Rect2(r[0],r[1],r[2],r[3]);envelope=box if first else envelope.merge(box);first=false
	var zone:Array=source.tile_zones[hex];var frame:Array=source.frame_bounds;var shift:=Vector2i.ZERO
	for axis:int in 2:
		var low:String="left" if axis==0 else "top";var high:String="right" if axis==0 else "bottom"
		shift[axis]=roundi(frame[axis]-envelope.position[axis]) if role.contains(low) else (roundi(frame[axis]+frame[axis+2]-envelope.end[axis]) if role.contains(high) else roundi(zone[axis]+zone[axis+2]*0.5-envelope.get_center()[axis]))
	var part:Dictionary={"sites":{},"rings":{},"slots":{},"traces":{},"ends":{},"edge_sites":{},"contract":{"nodes":{}},"sliders":{},"attachments":{},"hex":hex,"role":role,"variant":sha,"offset":[shift.x,shift.y],"internal_bends":Router.System.score(module)[3],"turn_capacity":0}
	var renamed:Callable=func(id):return hex+":"+String(id).get_slice(":",1)
	for old:String in module.sites:
		var id:String=renamed.call(old)
		if not source.sites.has(id):return {}
		var desired:Array=module.sites[old].rect;var current:Array=source.sites[id].rect
		if desired.slice(2)!=current.slice(2):return {}
		var view:Dictionary={"sites":{id:source.sites[id].duplicate(true)},"slots":{}}
		for slot:String in view.sites[id].slots:view.slots[slot]=source.slots[slot].duplicate(true)
		Core.Zones.translate_frame(view,id,Vector2(desired[0]+shift.x-current[0],desired[1]+shift.y-current[1]));part.sites[id]=view.sites[id];part.slots.merge(view.slots,true)
		var r:Array=part.sites[id].rect;var pin:Array=[(role.contains("left") and r[0]==frame[0]) or (role.contains("right") and r[0]+r[2]==frame[0]+frame[2]),(role.contains("top") and r[1]==frame[1]) or (role.contains("bottom") and r[1]+r[3]==frame[1]+frame[3])]
		if pin.has(true):part.edge_sites[id]=pin
	for old:String in module.rings:
		var id:String=renamed.call(old)
		if not source.rings.has(id):continue
		var p:Array=module.rings[old];part.rings[id]=[roundi(p[0])+shift.x,roundi(p[1])+shift.y];part.slots[id]=source.slots[id].duplicate(true);part.slots[id].x=part.rings[id][0];part.slots[id].y=part.rings[id][1]
	for edge:int in module.trace_ends.size():
		var pair:Array=module.trace_ends[edge].map(renamed);var key:String=edge_key(pair)
		if not by_edge.has(key):continue
		var index:int=by_edge[key];var path:Array=module.traces[edge].duplicate()
		if pair[0]!=original_ends[index][0]:path=Router.Entries.reverse(path)
		for k:int in range(0,path.size(),2):path[k]=roundi(path[k])+shift.x;path[k+1]=roundi(path[k+1])+shift.y
		part.traces[index]=path;part.ends[index]=original_ends[index].duplicate()
	for old:String in contract.get("sliders",{}):
		var id:String=renamed.call(old)
		if not part.rings.has(id) or int(needed.get(id,0))!=1:continue
		var rule:Dictionary=contract.sliders[old].duplicate(true);var pair:Array=module.trace_ends[int(rule.edge)].map(renamed);var key:String=edge_key(pair)
		if not by_edge.has(key):continue
		rule.edge=by_edge[key];rule.origin=[int(rule.origin[0])+shift.x,int(rule.origin[1])+shift.y];part.sliders[id]=rule
	for old:String in contract.get("attachments",{}):
		var id:String=renamed.call(old)
		if not part.rings.has(id) or int(needed.get(id,0))!=1:continue
		var rule:Dictionary=contract.attachments[old].duplicate(true);var pair:Array=module.trace_ends[int(rule.edge)].map(renamed);var key:String=edge_key(pair)
		if not by_edge.has(key):continue
		rule.edge=by_edge[key];rule.city=renamed.call(rule.city);part.attachments[id]=rule
	for old:String in contract.nodes:
		var id:String=renamed.call(old);var windows:Array=[];var faces:Dictionary={};var capacity:=0
		for original:Dictionary in contract.nodes[old].windows:
			var window:Dictionary=original.duplicate(true);var across:int=int(window.across);var axis:int=int(window.side)%2
			window.first+=shift[across];window.last+=shift[across];window.pin_along+=shift[axis];window.lead_along+=shift[axis];windows.append(window);faces[int(window.side)]=true;capacity+=1+floori((window.last-window.first)/3.0)
		if not boundary_mode and (faces.size() if module.rings.has(old) else capacity)<int(needed.get(id,0)):return {}
		if module.rings.has(old) and int(needed.get(id,0))>0:
			var inward:int=int(contract.nodes[old].internal_sides)
			for side:int in faces:
				if (side%2==0 and inward&10) or (side%2==1 and inward&5):part.turn_capacity+=1
		part.contract.nodes[id]={"windows":windows,"internal_sides":contract.nodes[old].internal_sides}
	# Preserve the clockwise order of the original compiled city spokes.
	# Cutting an open chain does not erase which wedge it must occupy.
	# Use the printed native rotation, not the optimised dangling spokes:
	# an intrinsic-only compiler can legally put a leaf inside its own
	# cycle, where it cannot reach its eventual neighbouring tile.
	part.node_rotation=RotationWindows.native_orders(native_inputs.tiles[module.module_tile][str(int(module.module_rotation))],renamed,by_edge)
	return part

func blank()->Dictionary:
	var s:Dictionary=source.duplicate(true);s.sites={};s.rings={};s.slots=source.slots.duplicate(true) if boundary_mode else {};s.edge_sites={};return s

static func apply(s:Dictionary,part:Dictionary)->void:
	s.sites.merge(part.sites,true);s.rings.merge(part.rings,true);s.slots.merge(part.slots,true);s.edge_sites.merge(part.edge_sites,true)
	for edge:int in part.traces:s.traces[edge]=part.traces[edge];s.trace_ends[edge]=part.ends[edge]

func compatible(a:String,x:int,b:String,y:int)->bool:
	var key:Array=[a,x,b,y] if a<b else [b,y,a,x]
	if pair_cache.has(key):return pair_cache[key]
	if Time.get_ticks_msec()>=deadline:return false
	# Independent modules are already certified. No pixel constraint can
	# couple them when even their complete footprints have an 8px gap.
	if not (domains[a][x].bounds as Rect2).grow(8).intersects(domains[b][y].bounds):pair_cache[key]=true;return true
	var s:Dictionary=blank();apply(s,domains[a][x]);apply(s,domains[b][y]);checks+=1
	var valid:bool=Router.new()._valid(s) and Router.Quality.rendered_entry_issues(s,false).is_empty()
	# A short direct node-to-node connection can legally end before the
	# full bend lead. Neighbour-clipped long leads alone cannot reject it.
	pair_cache[key]=valid;return valid

func assignments(limit:int=8)->Array:
	var answers:Array=[];var active:Dictionary={}
	for hex:String in domains:active[hex]=range(domains[hex].size())
	_search(active,{},answers,limit);return answers

func _search(active:Dictionary,assigned:Dictionary,answers:Array,limit:int)->void:
	if Time.get_ticks_msec()>=deadline or answers.size()>=limit:return
	if active.is_empty():answers.append(assigned.duplicate());return
	var names:Array=active.keys();names.sort_custom(func(a,b):return active[a].size()<active[b].size() if active[a].size()!=active[b].size() else a<b);var hex:String=names[0]
	for option:int in active[hex]:
		if Time.get_ticks_msec()>=deadline or answers.size()>=limit:return
		var next:Dictionary=active.duplicate(true);next.erase(hex);var valid:=true
		for other:String in next:
			next[other]=next[other].filter(func(value):return compatible(hex,option,other,value))
			if next[other].is_empty():valid=false;break
		if not valid:continue
		assigned[hex]=option;_search(next,assigned,answers,limit);assigned.erase(hex)

func drawing_for(assignment:Dictionary)->Dictionary:
	var s:Dictionary=blank();s.module_choices={};s.external_contract={"nodes":{}};s.port_sliders={};s.port_attachments={};s.marker_seeds=source.rings.duplicate(true) if boundary_mode else {};s.node_rotation={}
	if insets_enabled:s.core_insets_used=true
	for hex:String in assignment:
		var part:Dictionary=domains[hex][assignment[hex]];apply(s,part);s.module_choices[hex]={"variant":part.variant,"offset":part.offset,"role":part.role};s.external_contract.nodes.merge(part.contract.nodes,true);s.port_sliders.merge(part.sliders,true);s.port_attachments.merge(part.attachments,true)
		if boundary_mode:s.marker_seeds.merge(part.seed_rings,true)
		s.node_rotation.merge(part.node_rotation,true)
	return s

func entry_capacity(s:Dictionary,nodes:Dictionary)->bool:
	for id:String in nodes:
		var required:int=int(needed_external.get(id,0))
		if required==0:continue
		var sides:Dictionary={};var capacity:=0
		for window:Dictionary in nodes[id].windows:sides[int(window.side)]=true;capacity+=1+floori((window.last-window.first)/3.0)
		if (sides.size() if s.rings.has(id) else capacity)<required:return false
	return true

func unsupported_pairs()->Array:
	var found:Array=[];var names:Array=domains.keys()
	for a:int in names.size():
		for b:int in range(a+1,names.size()):
			var support:=false
			for x:int in domains[names[a]].size():
				for y:int in domains[names[b]].size():
					if compatible(names[a],x,names[b],y):support=true;break
				if support:break
			if support:continue
			var view:Dictionary=blank();apply(view,domains[names[a]][0]);apply(view,domains[names[b]][0]);var q:Dictionary=Router.Quality.inspect(view)
			found.append({"a":names[a],"b":names[b],"city_gaps":Router.Quality.city_spacing_issues(view),"close_nodes":q.close_nodes,"foreign_hits":q.ring_hits,"layout":q.layout_issues,"raw_crossings":q.crossings})
	return found
