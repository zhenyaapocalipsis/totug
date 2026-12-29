extends RefCounted

const COLUMNS := 5
const ROWS := 3
const Metrics = preload("res://core/map/board_metrics.gd")


## Equal mathematical cells cover the whole frame. City coordinates stay
## integer: their admissible bounds use ceil(left/top), floor(right/bottom).
## Rings and roads deliberately have no cell constraint.
## The group centre is the centre of its full frame envelope:
## (min(x)+max(x+w))/2 and (min(y)+max(y+h))/2. On each unpinned axis it
## matches the cell centre to the nearest native pixel (at most 0.5 px).
static func attach(source: Dictionary,place_cities := true) -> Dictionary:
	if source.get("frame_bounds",[]).size()!=4:source=_seed_frame(source)
	if source.get("frame_bounds",[]).size()!=4:return source
	var result:=source.duplicate(true);var f: Array=result.frame_bounds
	var width:=float(f[2])/COLUMNS;var height:=float(f[3])/ROWS
	var zones:={};var cells:={};var axes:=[];var row_axes:=[]
	for column in COLUMNS:axes.append(float(f[0])+(column+0.5)*width)
	for row in ROWS:row_axes.append(float(f[1])+(row+0.5)*height)
	for hex: String in result.get("column_by_hex",{}):
		var column:=int(result.column_by_hex[hex]);var row:=int(result.get("row_by_hex",{}).get(hex,-1))
		if row<0:
			var centre: Array=result.get("hex_centres",{}).get(hex,[])
			if centre.size()!=2:continue
			row=clampi(floori((float(centre[1])-float(f[1]))/height),0,ROWS-1)
		if column<0 or column>=COLUMNS or row>=ROWS:continue
		zones[hex]=[float(f[0])+column*width,float(f[1])+row*height,width,height]
		cells[hex]=[column,row]
	result["tile_zones"]=zones;result["tile_cells"]=cells;result["zone_grid"]=[COLUMNS,ROWS];result["column_axes"]=axes
	result["row_axes"]=row_axes
	if not place_cities:return result
	# Centre inner groups on their column before solving the roads. If a
	# native envelope exceeds the cell, project individual frames inside;
	# the city solver then enforces spacing and the envelope centre together.
	var shifts:={}
	for hex: String in zones:
		var box:=Rect2();var ids:=[]
		for id: String in result.sites:
			if id.get_slice(":",0)!=hex:continue
			var r: Array=result.sites[id].rect;var current:=Rect2(r[0],r[1],r[2],r[3])
			box=box.merge(current) if not ids.is_empty() else current;ids.append(id)
		if ids.is_empty():continue
		var delta:=Vector2.ZERO;var z: Array=zones[hex]
		var centred:=centred_axes(result,hex)
		for axis in 2:
			if centred[axis]:delta[axis]=roundf(z[axis]+z[axis+2]*0.5-box.get_center()[axis])
			elif int(cells[hex][axis])==0:delta[axis]=f[axis]-box.position[axis]
			elif int(cells[hex][axis])==(COLUMNS-1 if axis==0 else ROWS-1):delta[axis]=f[axis]+f[axis+2]-box.end[axis]
		for axis in 2:
			var lo:=ceili(z[axis]);var hi:=floori(z[axis]+z[axis+2]-box.size[axis])
			if lo<=hi:delta[axis]=clampf(box.position[axis]+delta[axis],lo,hi)-box.position[axis]
		for id: String in ids:
			var shift:=delta;var r: Array=result.sites[id].rect
			for axis in 2:
				var lo:=ceili(z[axis]);var hi:=floori(z[axis]+z[axis+2]-r[axis+2])
				if lo<=hi:shift[axis]=clampf(r[axis]+shift[axis],lo,hi)-r[axis]
			if shift!=Vector2.ZERO:shifts[id]=shift
	if not shifts.is_empty():
		# Preserve the original wire embedding for the joint model. Moving
		# pins independently can collapse a short road to a zero-length edge
		# before its lane variables have had a chance to move together.
		for id: String in shifts:translate_frame(result,id,shifts[id])
	return result


## The old wire-grid constructor may return its non-grid fallback. City
## cells must still be constructed from the logical tile slots, without
## inheriting that failed wire placement or its absent frame bounds.
static func _seed_frame(source: Dictionary) -> Dictionary:
	var frame: Array=source.get("target_frame_bounds",[])
	if frame.size()!=4 or source.get("column_by_hex",{}).is_empty() or source.get("row_by_hex",{}).is_empty():return source
	var result:=source.duplicate(true);var groups:={};var pins:={}
	for id: String in source.sites:
		var hex:=id.get_slice(":",0)
		if not source.column_by_hex.has(hex) or not source.row_by_hex.has(hex):return source
		var r: Array=source.sites[id].rect;var box:=Rect2(r[0],r[1],r[2],r[3])
		groups[hex]=(groups[hex] as Rect2).merge(box) if groups.has(hex) else box
	for id: String in source.sites:
		var hex:=id.get_slice(":",0);var r: Array=source.sites[id].rect;var box: Rect2=groups[hex];var flags: Array=[false,false]
		for axis in 2:
			var cell: int=source.column_by_hex[hex] if axis==0 else source.row_by_hex[hex];var last:=COLUMNS-1 if axis==0 else ROWS-1
			flags[axis]=(cell==0 and is_equal_approx(float(r[axis]),box.position[axis])) or (cell==last and is_equal_approx(float(r[axis]+r[axis+2]),box.end[axis]))
		if flags.has(true):pins[id]=flags
	result.frame_bounds=frame.duplicate();result["grid"]=true;result["grid_routed"]=false;result["native_frame_seed"]=true
	result["size"]=[frame[0]*2+frame[2],frame[1]*2+frame[3]];result.edge_sites=pins;result["native_edge_sites"]=pins.duplicate(true)
	return result


static func translate_frame(s: Dictionary,id: String,delta: Vector2) -> void:
	var site: Dictionary=s.sites[id]
	site.rect[0]+=delta.x;site.rect[1]+=delta.y
	if site.has("icons_at"):
		site.icons_at[0]+=delta.x;site.icons_at[1]+=delta.y
	for slot: String in site.get("slots",{}):
		site.slots[slot][0]+=delta.x;site.slots[slot][1]+=delta.y
		s.slots[slot].x+=delta.x;s.slots[slot].y+=delta.y


static func city_bounds(s: Dictionary,id: String) -> Array:
	var result: Array=s.get("tile_zones",{}).get(id.get_slice(":",0),[]).duplicate()
	var released: Array=s.get("released_edge_pins",{}).get(id,[false,false]);var frame: Array=s.get("frame_bounds",[])
	if result.size()!=4 or frame.size()!=4:return result
	for axis in 2:
		if not released[axis]:continue
		# A proximity snap must not turn a topologically interior city into
		# a mandatory boundary city. Keep it beyond that same snap radius.
		var lo:=maxf(result[axis],frame[axis]+int(s.get("edge_snap",8))+1)
		var hi:=minf(result[axis]+result[axis+2],frame[axis]+frame[axis+2]-int(s.get("edge_snap",8))-1)
		result[axis]=lo;result[axis+2]=hi-lo
	return result


## A border pin overrides centring on that axis only. The perpendicular
## direction still centres normally, including in outer rows/columns.
static func centred_axes(s: Dictionary,hex: String) -> Array:
	var result: Array=[true,true]
	for id: String in s.sites:
		if id.get_slice(":",0)!=hex:continue
		var pinned: Array=s.get("edge_sites",{}).get(id,[false,false])
		for axis in 2:
			if pinned[axis]:result[axis]=false
	if result[0] and vrith_beside_lolth(s,hex):result[0]=false
	return result


## B2 may use its horizontal axis for the two straight connections
## through Vrith. The native graph determines the side of the entrance.
static func vrith_connections(s: Dictionary, hex: String) -> Dictionary:
	var lolth := hex + ":B2_site0"
	var vrith := hex + ":B2_site1"
	if s.get("troop_diameter") != Metrics.TROOP_DIAMETER or not s.sites.has(lolth) or not s.sites.has(vrith):
		return {}
	var frame: Array = s.get("frame_bounds", [])
	if frame.size() != 4:
		return {}
	var shrine: Array = s.sites[lolth].rect
	if shrine[0] != frame[0] and shrine[1] != frame[1] and (
		shrine[0] + shrine[2] != frame[0] + frame[2] and shrine[1] + shrine[3] != frame[1] + frame[3]):
		return {}
	var result := {"lolth": lolth, "vrith": vrith}
	var connections: Array = s.get("trace_ends", [])
	for edge: int in connections.size():
		var ends: Array = connections[edge]
		if ends.size() != 2 or not ends.has(vrith):
			continue
		var other: String = ends[1] if ends[0] == vrith else ends[0]
		if other == lolth and not result.has("inner"):
			result.inner = edge
		elif other.get_slice(":",0) != hex and not result.has("outer") and (s.sites.has(other) or s.rings.has(other)):
			result.outer = edge
			result.neighbour = other
		else:
			return {}
	return result if result.has("inner") and result.has("outer") else {}


static func vrith_beside_lolth(s: Dictionary, hex: String) -> bool:
	var links := vrith_connections(s,hex)
	if links.is_empty():
		return false
	var shrine: Array = s.sites[links.lolth].rect
	var city: Array = s.sites[links.vrith].rect
	if absf(city[1] + city[3] * 0.5 - shrine[1] - shrine[3] * 0.5) > 0.5001:
		return false
	var traces: Array = s.get("traces", [])
	if maxi(links.inner, links.outer) >= traces.size():
		return false
	var inner: Array = traces[links.inner]
	var outer: Array = traces[links.outer]
	if inner.size() != 4 or outer.size() != 4 or inner[1] != inner[3] or inner[1] != outer[1] or outer[1] != outer[3]:
		return false
	var neighbour: String = links.neighbour
	var limits: Array
	if s.sites.has(neighbour):
		var rect: Array = s.sites[neighbour].rect
		limits = [rect[0], rect[0] + rect[2]]
	else:
		limits = [s.rings[neighbour][0], s.rings[neighbour][0]]
	return (city[0] + city[2] <= shrine[0] and limits[1] <= city[0]) or (
		city[0] >= shrine[0] + shrine[2] and limits[0] >= city[0] + city[2])


## Two cities pinned to the same board side may need the opposite order
## along that side to admit a planar routing. Reflect only the free axis;
## the envelope centre, cell containment and pinned coordinates stay exact.
static func boundary_reflections(s: Dictionary) -> Array:
	var result:=[]
	for hex: String in s.get("tile_zones",{}):
		var ids:=[]
		for id: String in s.sites:
			if id.get_slice(":",0)==hex:ids.append(id)
		for axis in 2:
			var pinned:=0;var allowed:=true
			for id: String in ids:
				var locks: Array=s.get("edge_sites",{}).get(id,[false,false])
				if locks[1-axis]:pinned+=1
				if locks[axis] or s.get("fixed_sites",[]).has(id):allowed=false
			if allowed and pinned>=2:result.append([hex,axis])
	return result


static func reflect(s: Dictionary,hex: String,axis: int) -> Dictionary:
	if not s.get("tile_zones",{}).has(hex):return {}
	for id: String in s.sites:
		if id.get_slice(":",0)==hex and (s.get("edge_sites",{}).get(id,[false,false])[axis] or s.get("fixed_sites",[]).has(id)):return {}
	var result:=s.duplicate(true);var ids:=[];var lo:=INF;var hi:=-INF
	for id: String in s.sites:
		if id.get_slice(":",0)!=hex:continue
		ids.append(id);lo=minf(lo,s.sites[id].rect[axis]);hi=maxf(hi,s.sites[id].rect[axis]+s.sites[id].rect[axis+2])
	for id: String in ids:
		var shift:=Vector2.ZERO;shift[axis]=lo+hi-2*float(s.sites[id].rect[axis])-float(s.sites[id].rect[axis+2])
		translate_frame(result,id,shift)
	return result


static func issues(s: Dictionary) -> Array:
	var result:=[];var zones: Dictionary=s.get("tile_zones",{})
	if not s.has("tile_zones"):return result
	var f: Array=s.get("frame_bounds",[])
	if f.size()!=4:return ["missing_zone_frame"]
	var axes: Array=s.get("column_axes",[])
	if axes.size()!=COLUMNS:result.append("missing_zone_axes")
	else:
		for column in COLUMNS:
			if not is_equal_approx(float(axes[column]),float(f[0])+(column+0.5)*float(f[2])/COLUMNS):result.append("zone_axis_drift:"+str(column))
	var rows: Array=s.get("row_axes",[])
	if rows.size()!=ROWS:result.append("missing_zone_row_axes")
	else:
		for row in ROWS:
			if not is_equal_approx(float(rows[row]),float(f[1])+(row+0.5)*float(f[3])/ROWS):result.append("zone_row_axis_drift:"+str(row))
	for hex: String in s.get("column_by_hex",{}):
		if not zones.has(hex) or not s.get("tile_cells",{}).has(hex):result.append("missing_tile_zone:"+hex);continue
		var z: Array=zones[hex];var cell: Array=s.tile_cells[hex]
		if z.size()!=4 or cell.size()!=2:result.append("invalid_tile_zone:"+hex);continue
		if int(cell[0])<0 or int(cell[0])>=COLUMNS or int(cell[1])<0 or int(cell[1])>=ROWS:result.append("invalid_tile_cell:"+hex);continue
		if int(cell[0])!=int(s.column_by_hex[hex]) or (s.get("row_by_hex",{}).has(hex) and int(cell[1])!=int(s.row_by_hex[hex])):result.append("wrong_tile_cell:"+hex)
		var expected:=Rect2(float(f[0])+int(cell[0])*float(f[2])/COLUMNS,float(f[1])+int(cell[1])*float(f[3])/ROWS,float(f[2])/COLUMNS,float(f[3])/ROWS)
		if not expected.is_equal_approx(Rect2(z[0],z[1],z[2],z[3])):result.append("unequal_tile_zone:"+hex)
	for id: String in s.sites:
		var z:=city_bounds(s,id)
		if z.size()!=4:result.append("missing_city_zone:"+id);continue
		var r: Array=s.sites[id].rect
		if r[0]<ceili(z[0]) or r[1]<ceili(z[1]) or r[0]+r[2]>floori(z[0]+z[2]) or r[1]+r[3]>floori(z[1]+z[3]):result.append("city_outside_tile:"+id)
		for axis in 2:
			if s.get("edge_sites",{}).get(id,[false,false])[axis] and minf(absf(r[axis]-f[axis]),absf(r[axis]+r[axis+2]-f[axis]-f[axis+2]))>0.01:result.append("unpinned_zone_city:"+id)
	var envelopes:={}
	for id: String in s.sites:
		var hex:=id.get_slice(":",0);var r: Array=s.sites[id].rect;var box:=Rect2(r[0],r[1],r[2],r[3])
		envelopes[hex]=(envelopes[hex] as Rect2).merge(box) if envelopes.has(hex) else box
	for hex: String in envelopes:
		if not zones.has(hex) or not s.get("tile_cells",{}).has(hex):continue
		var z: Array=zones[hex]
		if z.size()!=4:continue
		var centred:=centred_axes(s,hex)
		for axis in 2:
			if centred[axis] and absf((envelopes[hex] as Rect2).get_center()[axis]-float(z[axis])-float(z[axis+2])*0.5)>0.5001:result.append("zone_group_off_axis:"+hex+":"+str(axis))
	return result
