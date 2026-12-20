extends RefCounted

const Difference=preload("res://core/map/board_difference_constraints.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const Metrics=preload("res://core/map/board_metrics.gd")
static var _orders:={}


## Sequence pairs enumerate the relative horizontal/vertical separations
## of the small movable city groups. Each pair is compacted by longest
## paths, then bounded difference constraints retain exact border pins.
## Free envelopes centre on both cell axes. This is a placement prepass;
## it does not certify roads or forbid later expansion by the joint solver.
static func arrange(s: Dictionary) -> Dictionary:
	if not s.has("tile_zones"):return s
	var result:=s.duplicate(true);var groups:={};var alternatives:={}
	for id: String in s.sites:
		var hex:=id.get_slice(":",0)
		if not groups.has(hex):groups[hex]=[]
		groups[hex].append(id)
	for pass_index in 3:
		var changed:=false
		for hex: String in groups:
			var ids: Array=groups[hex];var best:=_score(result,ids,{});var chosen:={}
			if best[0]==0 or ids.size()>4:continue
			var locked:=false
			for id: String in ids:
				if s.get("fixed_sites",[]).has(id):locked=true;break
			if locked:continue
			if not alternatives.has(hex):alternatives[hex]=_layouts(result,hex,ids)
			for positions: Dictionary in alternatives[hex]:
				var score:=_score(result,ids,positions)
				if _less(score,best):best=score;chosen=positions
			if chosen.is_empty():continue
			for id: String in chosen:Zones.translate_frame(result,id,chosen[id]-Vector2(result.sites[id].rect[0],result.sites[id].rect[1]))
			changed=true
		if not changed:break
	result["tile_packing"]={"groups":alternatives.size(),"candidates":0}
	for options: Array in alternatives.values():result.tile_packing.candidates+=options.size()
	return result


static func _layouts(s: Dictionary,hex: String,ids: Array) -> Array:
	var sizes:=[];var references:=[];var bounds:=[];var centred:=Zones.centred_axes(s,hex);var zone: Array=s.tile_zones[hex]
	for id: String in ids:
		var r: Array=s.sites[id].rect;sizes.append(Vector2i(r[2],r[3]));references.append(Vector2i(r[0],r[1]));bounds.append(Zones.city_bounds(s,id))
	if not _orders.has(ids.size()):_orders[ids.size()]=_permutations(range(ids.size()))
	var orders: Array=_orders[ids.size()];var result:=[];var seen:={}
	for first: Array in orders:
		for second: Array in orders:
			var rank:={}
			for k in second.size():rank[second[k]]=k
			var rules: Array=[[],[]];var compact: Array=[[],[]]
			for axis in 2:compact[axis].resize(ids.size());compact[axis].fill(0)
			for a in first.size():
				for b in range(a+1,first.size()):
					var i: int=first[a];var j: int=first[b];var axis:=0 if rank[i]<rank[j] else 1
					var distance: int=sizes[i][axis]+Metrics.CITY_GAP;rules[axis].append([i,j,distance]);compact[axis][j]=maxi(compact[axis][j],compact[axis][i]+distance)
			var xy:=[];var fit:=true
			for axis in 2:
				var extent:=0
				for i in ids.size():extent=maxi(extent,compact[axis][i]+sizes[i][axis])
				if extent>zone[axis+2]:fit=false;break
				var coordinates:=_axis_layouts(s,ids,sizes,references,bounds,zone,axis,centred[axis],rules[axis],compact[axis],extent)
				if coordinates.is_empty():fit=false;break
				xy.append(coordinates)
			if not fit:continue
			for x: Array in xy[0]:
				for y: Array in xy[1]:
					var positions:={};var key:=[]
					for i in ids.size():positions[ids[i]]=Vector2(x[i],y[i]);key.append(positions[ids[i]])
					if s.get("preserve_boundary_order",false) and not _boundary_order_fit(s,ids,positions):continue
					if seen.has(str(key)):continue
					seen[str(key)]=true;result.append(positions)
	return result


static func _boundary_order_fit(s: Dictionary,ids: Array,positions: Dictionary) -> bool:
	for i in ids.size():
		for j in range(i+1,ids.size()):
			var a: String=ids[i];var b: String=ids[j];var locks_a: Array=s.edge_sites.get(a,[false,false]);var locks_b: Array=s.edge_sites.get(b,[false,false])
			for axis in 2:
				if locks_a[axis] or locks_b[axis] or not locks_a[1-axis] or not locks_b[1-axis]:continue
				if (s.sites[a].rect[axis]<s.sites[b].rect[axis])!=(positions[a][axis]<positions[b][axis]):return false
	return true


## Only obstacle-induced critical extents are needed to open a corridor
## beside a neighbouring cell. Growing a centred envelope moves its two
## extremal frames symmetrically; explicit extrema keep that centre exact.
static func _axis_layouts(s: Dictionary,ids: Array,sizes: Array,references: Array,bounds: Array,zone: Array,axis: int,centred: bool,rules: Array,compact: Array,minimum: int) -> Array:
	var maximum:=floori(zone[axis+2]);var extents:={minimum:true,maximum:true};var centre: float=zone[axis]+zone[axis+2]*0.5
	var tile:=Rect2(zone[0],zone[1],zone[2],zone[3]);var frame: Array=s.frame_bounds
	if centred:
		for other: String in s.sites:
			if ids.has(other):continue
			var r: Array=s.sites[other].rect
			if not tile.grow(Metrics.CITY_GAP).intersects(Rect2(r[0],r[1],r[2],r[3])):continue
			for size: Vector2i in sizes:
				for value in [2*(centre+size[axis]-r[axis]+Metrics.CITY_GAP),2*(r[axis]+r[axis+2]+Metrics.CITY_GAP+size[axis]-centre)]:
					var extent:=ceili(value)
					if extent>=minimum and extent<=maximum:extents[extent]=true
	var result:=[];var seen:={}
	for extent: int in extents:
		var origin:=roundi(centre-extent*0.5)
		if not centred:
			for i in ids.size():
				if not s.edge_sites.get(ids[i],[false,false])[axis]:continue
				origin=references[i][axis] if references[i][axis]+sizes[i][axis]*0.5<centre else references[i][axis]+sizes[i][axis]-extent;break
		for first in ids.size():
			if compact[first]!=0:continue
			for last in ids.size():
				if compact[last]+sizes[last][axis]!=minimum:continue
				var lower:=[];var upper:=[];var ref:=[]
				for i in ids.size():
					var lo:=maxi(origin,ceili(bounds[i][axis]));var hi:=mini(origin+extent-sizes[i][axis],floori(bounds[i][axis]+bounds[i][axis+2]-sizes[i][axis]))
					if s.edge_sites.get(ids[i],[false,false])[axis]:lo=maxi(lo,references[i][axis]);hi=mini(hi,references[i][axis])
					elif s.has("edge_snap"):
						lo=maxi(lo,frame[axis]+int(s.edge_snap)+1);hi=mini(hi,frame[axis]+frame[axis+2]-sizes[i][axis]-int(s.edge_snap)-1)
					if i==first:lo=maxi(lo,origin);hi=mini(hi,origin)
					if i==last:lo=maxi(lo,origin+extent-sizes[i][axis]);hi=mini(hi,origin+extent-sizes[i][axis])
					lower.append(lo);upper.append(hi);ref.append(references[i][axis])
				var graph:=Difference.create(lower,upper)
				if graph.is_empty():continue
				var fit:=true
				for rule: Array in rules:
					if not Difference.add(graph,rule[0],rule[1],rule[2]):fit=false;break
				if not fit:continue
				var coordinates:=Difference.closest(graph,ref,range(ids.size()))
				if coordinates.is_empty() or seen.has(str(coordinates)):continue
				seen[str(coordinates)]=true;result.append(coordinates)
	return result


static func _score(s: Dictionary,ids: Array,positions: Dictionary) -> Array:
	var collisions:=0;var displacement:=0;var boxes:={};var envelope:=Rect2();var have:=false
	for id: String in ids:
		var r: Array=s.sites[id].rect;var at: Vector2=positions.get(id,Vector2(r[0],r[1]));var box:=Rect2(at,Vector2(r[2],r[3]));boxes[id]=box
		envelope=envelope.merge(box) if have else box;have=true;displacement+=int(at.distance_squared_to(Vector2(r[0],r[1])))
		var bounds:=Zones.city_bounds(s,id)
		if not Rect2(bounds[0],bounds[1],bounds[2],bounds[3]).encloses(box):collisions+=1000
	for a in ids.size():
		for b in range(a+1,ids.size()):
			if (boxes[ids[a]] as Rect2).grow(Metrics.CITY_GAP-0.01).intersects(boxes[ids[b]]):collisions+=1000
	for id: String in ids:
		for other: String in s.sites:
			if ids.has(other):continue
			var r: Array=s.sites[other].rect
			if (boxes[id] as Rect2).grow(Metrics.CITY_GAP-0.01).intersects(Rect2(r[0],r[1],r[2],r[3])):collisions+=100
	var hex: String=ids[0].get_slice(":",0);var centred:=Zones.centred_axes(s,hex);var zone: Array=s.tile_zones[hex]
	for axis in 2:
		if centred[axis] and absf(envelope.get_center()[axis]-zone[axis]-zone[axis+2]*0.5)>0.5001:collisions+=1000
	return [collisions,displacement]


static func _less(a: Array,b: Array) -> bool:
	return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1]


static func _permutations(items: Array) -> Array:
	if items.is_empty():return [[]]
	var result:=[]
	for i in items.size():
		var rest:=items.duplicate();var first: int=rest.pop_at(i)
		for tail: Array in _permutations(rest):var order: Array=[first];order.append_array(tail);result.append(order)
	return result
