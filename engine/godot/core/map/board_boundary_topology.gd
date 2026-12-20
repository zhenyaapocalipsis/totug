extends RefCounted

const Planarity=preload("res://core/map/board_planarity.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const Repair=preload("res://core/map/board_route_repair.gd")


## The wheel puts the complete original connected graph on one side of
## its rim. Distinct rim vertices prescribe a fixed boundary order. A
## shared rim vertex lets that tile's free boundary cities choose their
## order; splitting its interior fan then yields distinct boundary slots.
static func arrange(s: Dictionary) -> Dictionary:
	if s.get("frame_bounds",[]).size()!=4:return {"complete":false,"reason":"missing_frame","drawing":s}
	var original:=s
	var alternatives:=Zones.boundary_reflections(s);var free:={}
	for pair: Array in alternatives:free[pair[0]]=pair[1]
	var flexible:=_wheel(s,free)
	if not flexible.get("planar",false):
		var selected:=_snap_selection(s)
		if not selected.get("complete",false):return {"complete":false,"reason":selected.get("reason","boundary_topology"),"drawing":original}
		s=selected.drawing;alternatives=Zones.boundary_reflections(s);free={}
		for pair: Array in alternatives:free[pair[0]]=pair[1]
		flexible=_wheel(s,free)
		if not flexible.get("planar",false):return {"complete":false,"reason":"boundary_topology","drawing":original}
	var result:=s;var changes:=[]
	var order:=boundary_order(s)
	for pair: Array in alternatives:
		var current:=[]
		for id: String in order:
			if id.get_slice(":",0)==pair[0]:current.append(id)
		var wanted: Array=flexible.groups.get(pair[0],[])
		if current==wanted:continue
		var reversed:=current.duplicate();reversed.reverse()
		if reversed!=wanted:return {"complete":false,"reason":"boundary_permutation","drawing":s}
		result=Zones.reflect(result,pair[0],pair[1]);changes.append(pair)
	result=result.duplicate(true);result["preserve_boundary_order"]=true
	result=preload("res://core/map/board_tile_packing.gd").arrange(result)
	if not Zones.issues(result).is_empty() or not preload("res://core/map/board_quality.gd").city_spacing_issues(result).is_empty():return {"complete":false,"reason":"boundary_city_spacing","drawing":original}
	var fixed:=_wheel(result,{})
	if not fixed.get("planar",false):return {"complete":false,"reason":"boundary_order","drawing":s}
	result=result.duplicate(true);result["planar_rotation"]=fixed.rotation
	result["boundary_topology"]={"complete":true,"reflections":changes,"order":boundary_order(result),"released_snap_pins":result.get("released_edge_pins",{})}
	return {"complete":true,"drawing":result,"reflections":changes}


static func inspect(s: Dictionary) -> Dictionary:
	return _wheel(s,{})


static func boundary_order(s: Dictionary) -> Array:
	var frame: Array=s.get("frame_bounds",[]);var found:=[]
	if frame.size()!=4:return []
	for id: String in s.sites:
		if not s.get("edge_sites",{}).get(id,[false,false]).has(true):continue
		var r: Array=s.sites[id].rect
		var left:=is_equal_approx(float(r[0]),float(frame[0]));var right:=is_equal_approx(float(r[0]+r[2]),float(frame[0]+frame[2]))
		var top:=is_equal_approx(float(r[1]),float(frame[1]));var bottom:=is_equal_approx(float(r[1]+r[3]),float(frame[1]+frame[3]))
		if not (left or right or top or bottom):continue
		var t:=0.0
		if (left or right) and (top or bottom):t=(0.0 if left else float(frame[2])) if top else (2.0*frame[2]+frame[3] if left else float(frame[2]+frame[3]))
		elif top:t=r[0]+r[2]*0.5-frame[0]
		elif right:t=frame[2]+r[1]+r[3]*0.5-frame[1]
		elif bottom:t=frame[2]+frame[3]+frame[0]+frame[2]-r[0]-r[2]*0.5
		else:t=2*frame[2]+frame[3]+frame[1]+frame[3]-r[1]-r[3]*0.5
		found.append([id,t])
	found.sort_custom(func(a,b):return a[1]<b[1] if a[1]!=b[1] else a[0]<b[0])
	return found.map(func(item):return item[0])


## Native frame extrema and the old <=8px proximity snap are candidate
## boundary cities. Neither geometric heuristic proves that these vertices
## share an outer face. Select a compatible subset while retaining at least
## one city on every outer side of every boundary tile. A chosen city stays
## exactly pinned; rejected candidates stay inside that same tile's cell.
static func _snap_selection(s: Dictionary) -> Dictionary:
	if not s.has("native_edge_sites"):return {"complete":false,"reason":"boundary_topology"}
	var result:=s.duplicate(true);result.edge_sites=s.native_edge_sites.duplicate(true);var extra:=[]
	var work:={"left":256,"checks":0,"cache":{}}
	var selected:=_select_native(result,result.edge_sites,{},work)
	if selected.is_empty():return {"complete":false,"reason":"boundary_selection","checks":work.checks}
	result.edge_sites=selected
	_align_selected(result)
	for id: String in s.sites:
		var native: Array=result.edge_sites.get(id,[false,false]);var locks: Array=s.edge_sites.get(id,[false,false])
		for axis in 2:
			if locks[axis] and not native[axis]:extra.append([id,axis])
	for item: Array in extra:
		# A rejected native city cannot be reintroduced a side at a time:
		# outer-face compatibility belongs to the city vertex as a whole.
		if s.native_edge_sites.get(item[0],[false,false]).has(true) and not selected.get(item[0],[false,false]).has(true):continue
		var id: String=item[0];var axis: int=item[1];var before: Array=result.edge_sites.get(id,[false,false]).duplicate();var after:=before.duplicate();after[axis]=true;result.edge_sites[id]=after
		if not _flexible(result):result.edge_sites[id]=before
	var released:={};var frame: Array=s.frame_bounds
	for item: Array in extra:
		var id: String=item[0];var axis: int=item[1]
		if result.edge_sites.get(id,[false,false])[axis]:continue
		var flags: Array=released.get(id,[false,false]);flags[axis]=true;released[id]=flags
		var r: Array=result.sites[id].rect;var shift:=Vector2.ZERO;var distance:=int(s.get("edge_snap",8))+1
		shift[axis]=distance if r[axis]+r[axis+2]*0.5<frame[axis]+frame[axis+2]*0.5 else -distance
		Zones.translate_frame(result,id,shift)
	result["released_edge_pins"]=released
	result=preload("res://core/map/board_city_spacing.gd").separate(result)
	if not result.get("city_spacing",{}).get("complete",false):return {"complete":false,"reason":"snap_city_placement"}
	result["boundary_selection_checks"]=work.checks
	return {"complete":true,"drawing":result}


## Conflict-directed search: a minimal non-planar rim subset proves that
## at least one of its cities must leave the boundary. Branch only there,
## and never remove the last city covering a tile's original outer side.
static func _select_native(s: Dictionary,pins: Dictionary,visited: Dictionary,work: Dictionary) -> Dictionary:
	var signature:=_signature(pins)
	if visited.has(signature) or int(work.left)<=0:return {}
	visited[signature]=true
	if _pins_feasible(s,pins,work):return pins
	var conflict:=pins.duplicate(true)
	for id: String in pins:
		if not conflict.get(id,[false,false]).has(true):continue
		var reduced:=conflict.duplicate(true);reduced[id]=[false,false]
		if not _pins_feasible(s,reduced,work):conflict=reduced
	var choices:=[]
	for id: String in conflict:
		if not conflict[id].has(true) or s.get("fixed_sites",[]).has(id) or not _covered(pins,id):continue
		choices.append(id)
	choices.sort_custom(func(a,b):
		var x: Array=s.sites[a].rect;var y: Array=s.sites[b].rect
		return x[2]*x[3]<y[2]*y[3] if x[2]*x[3]!=y[2]*y[3] else a<b)
	for id: String in choices:
		var next:=pins.duplicate(true);next[id]=[false,false]
		var found:=_select_native(s,next,visited,work)
		if not found.is_empty():return found
	# A tile's old geometric extremum may be the wrong city altogether.
	# When it is the last candidate on that outer side, replace it with a
	# different city of the same tile instead of abandoning side coverage.
	for removed: String in conflict:
		if not conflict[removed].has(true) or s.get("fixed_sites",[]).has(removed) or _covered(pins,removed):continue
		for replacement: String in s.sites:
			if replacement==removed or replacement.get_slice(":",0)!=removed.get_slice(":",0) or s.get("fixed_sites",[]).has(replacement):continue
			var next:=pins.duplicate(true);var flags: Array=next.get(replacement,[false,false]).duplicate()
			for axis in 2:flags[axis]=flags[axis] or pins[removed][axis]
			next[replacement]=flags;next[removed]=[false,false]
			var found:=_select_native(s,next,visited,work)
			if not found.is_empty():return found
	return {}


static func _covered(pins: Dictionary,removed: String) -> bool:
	for axis in 2:
		if not pins[removed][axis]:continue
		var found:=false
		for other: String in pins:
			if other!=removed and other.get_slice(":",0)==removed.get_slice(":",0) and pins[other][axis]:found=true;break
		if not found:return false
	return true


static func _signature(pins: Dictionary) -> String:
	var ids:=[]
	for id: String in pins:
		if pins[id].has(true):ids.append(id+":"+str(pins[id]))
	ids.sort();return str(ids)


static func _pins_feasible(s: Dictionary,pins: Dictionary,work: Dictionary) -> bool:
	var signature:=_signature(pins)
	if work.cache.has(signature):return work.cache[signature]
	if int(work.left)<=0:return false
	work.left-=1;work.checks+=1
	var view:=s.duplicate();view.sites=s.sites.duplicate(true);view.edge_sites=pins
	_align_selected(view,false)
	var valid:=false
	if boundary_order(view).size()>=4:valid=_flexible(view)
	else:
		# With at most three boundary vertices cyclic order adds no condition.
		var drawing:=Repair._flatten_ports(view);var ids: Array=drawing.sites.keys()+drawing.rings.keys()+drawing.ports.keys();var indices:={};var edges:=[]
		for i in ids.size():indices[ids[i]]=i
		for pair: Array in drawing.trace_ends:edges.append([indices[pair[0]],indices[pair[1]]])
		for id: String in boundary_order(view):edges.append([indices[id],ids.size()])
		valid=Planarity.check(ids.size()+1,edges).planar
	work.cache[signature]=valid;return valid


static func _align_selected(s: Dictionary,move_contents:=true) -> void:
	var frame: Array=s.frame_bounds
	for id: String in s.sites:
		var flags: Array=s.edge_sites.get(id,[false,false]);var cell: Array=s.tile_cells.get(id.get_slice(":",0),[])
		if cell.size()!=2:continue
		var r: Array=s.sites[id].rect;var shift:=Vector2.ZERO
		for axis in 2:
			if not flags[axis]:continue
			if cell[axis]==0:shift[axis]=frame[axis]-r[axis]
			elif cell[axis]==(Zones.COLUMNS-1 if axis==0 else Zones.ROWS-1):shift[axis]=frame[axis]+frame[axis+2]-r[axis+2]-r[axis]
		if shift==Vector2.ZERO:continue
		if move_contents:Zones.translate_frame(s,id,shift)
		else:r[0]+=shift.x;r[1]+=shift.y


static func _flexible(s: Dictionary) -> bool:
	var free:={}
	for pair: Array in Zones.boundary_reflections(s):free[pair[0]]=pair[1]
	return _wheel(s,free).get("planar",false)


static func _wheel(s: Dictionary,free: Dictionary) -> Dictionary:
	var drawing:=Repair._flatten_ports(s);var ids: Array=drawing.sites.keys()+drawing.rings.keys()+drawing.ports.keys();var indices:={}
	for i in ids.size():indices[ids[i]]=i
	var edges:=[]
	for pair: Array in drawing.trace_ends:
		if pair.size()==2:edges.append([indices[pair[0]],indices[pair[1]]])
	var order:=boundary_order(drawing);var slots:=[];var grouped:={}
	for id: String in order:
		var hex:=id.get_slice(":",0)
		if free.has(hex):
			if not grouped.has(hex):grouped[hex]=slots.size();slots.append([])
			slots[grouped[hex]].append(id)
		else:slots.append([id])
	if slots.size()<4:return {"planar":false,"reason":"boundary_slot_count"}
	var count:=ids.size();var apex:=count+slots.size()
	for i in slots.size():
		for id: String in slots[i]:edges.append([indices[id],count+i])
		edges.append([count+i,count+(i+1)%slots.size()]);edges.append([apex,count+i])
	var checked:=Planarity.check(apex+1,edges)
	if not checked.planar:return {"planar":false,"rotation":{},"groups":{}}
	var rotations: Array=checked.rotation
	# Physical clockwise order at a top rim vertex is: next rim vertex,
	# all inward city spokes, previous rim vertex, outward wheel apex.
	var rim: Array=rotations[count];var at:=rim.find(count+1);var inward:=[]
	for k in range(1,rim.size()):
		var neighbour: int=rim[(at+k)%rim.size()]
		if neighbour==count+slots.size()-1:break
		inward.append(neighbour)
	if inward.has(apex):
		for neighbours: Array in rotations:neighbours.reverse()
	var groups:={};var rotation:={}
	for i in ids.size():
		var neighbours:=[];var sequence: Array=rotations[i];var start:=0
		for k in sequence.size():
			if sequence[k]>=count:start=(k+1)%sequence.size();break
		for k in sequence.size():
			var j: int=sequence[(start+k)%sequence.size()]
			if j<count:neighbours.append(ids[j])
		rotation[ids[i]]=neighbours
	for hex: String in grouped:
		var index: int=grouped[hex];rim=rotations[count+index];at=rim.find(count+(index+1)%slots.size());var cities:=[]
		for k in range(1,rim.size()):
			var neighbour: int=rim[(at+k)%rim.size()]
			if neighbour==count+posmod(index-1,slots.size()):break
			if neighbour<count:cities.append(ids[neighbour])
		cities.reverse();groups[hex]=cities
	return {"planar":true,"rotation":rotation,"groups":groups}
