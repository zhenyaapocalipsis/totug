extends RefCounted
const Components=preload("res://core/map/prepared/prepared_components.gd")
const Quality=preload("res://core/map/board_quality.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")

static func same_value(a,b)->bool:
	if (a is int or a is float) and (b is int or b is float):return a==b
	if typeof(a)!=typeof(b):return false
	if a is Array:
		if a.size()!=b.size():return false
		for i:int in a.size():
			if not same_value(a[i],b[i]):return false
		return true
	if a is Dictionary:
		if a.size()!=b.size():return false
		for key in a:
			if not b.has(key) or not same_value(a[key],b[key]):return false
		return true
	return a==b

static func zones(view:Dictionary)->Dictionary:
	var result:Dictionary={};var frame:Array=view.frame_bounds
	for slot:String in view.tile_cells:
		var cell:Array=view.tile_cells[slot]
		result[slot]=[frame[0]+cell[0]*float(frame[2])/5,frame[1]+cell[1]*float(frame[3])/3,float(frame[2])/5,float(frame[3])/3]
	return result

static func group_box(view:Dictionary,cities:Array)->Rect2:
	var result:Rect2;var first:bool=true
	for node:String in cities:
		var r:Array=view.sites[node].rect;var box:=Rect2(r[0],r[1],r[2],r[3]);result=box if first else result.merge(box);first=false
	return result

static func move(source:Dictionary,movements:Dictionary)->Dictionary:
	var result:Dictionary=source.duplicate(true)
	for node:String in movements:
		var delta:Vector2i=movements[node];var city:Dictionary=result.sites[node]
		city.rect[0]+=delta.x;city.rect[1]+=delta.y
		if city.has("icons_at"):city.icons_at[0]+=delta.x;city.icons_at[1]+=delta.y
		for slot:String in city.slots:
			city.slots[slot][0]+=delta.x;city.slots[slot][1]+=delta.y;result.slots[slot].x+=delta.x;result.slots[slot].y+=delta.y
	return result

static func placement_valid(source:Dictionary,moved:Dictionary,cities:Array,old_box:Rect2,zone:Array)->bool:
	var centre:Vector2=group_box(moved,cities).get_center();var centred:Array=[true,true];var frame:Array=source.frame_bounds
	for node:String in cities:
		var r:Array=source.sites[node].rect
		for axis:int in 2:
			if r[axis]==frame[axis] or r[axis]+r[axis+2]==frame[axis]+frame[axis+2]:centred[axis]=false
	if centred[0] and Zones.vrith_beside_lolth(moved,String(cities[0]).get_slice(":",0)):centred[0]=false
	# A boundary pin takes priority only on its own axis. On the other
	# axes use the SAME native-pixel tolerance as BoardTileZones. Keeping
	# the original envelope centre on a pinned axis was an extra restriction.
	for axis:int in 2:
		if centred[axis] and absf(centre[axis]-float(zone[axis])-float(zone[axis+2])*0.5)>0.5001:return false
	var bounds:=Rect2(zone[0],zone[1],zone[2],zone[3])
	for node:String in cities:
		var before:Array=source.sites[node].rect;var after:Array=moved.sites[node].rect
		if not bounds.encloses(Rect2(after[0],after[1],after[2],after[3])):return false
		for axis:int in 2:
			if before[axis]==frame[axis] and after[axis]!=before[axis]:return false
			if before[axis]+before[axis+2]==frame[axis]+frame[axis+2] and after[axis]!=before[axis]:return false
	return Quality.city_spacing_issues(moved,4.0).is_empty()

static func valid(source:Dictionary,result:Dictionary,zones:Dictionary)->bool:
	if not Components.same_keys(source.sites,result.sites) or not Components.same_keys(source.rings,result.rings) or not Components.same_keys(source.slots,result.slots) or source.trace_ends!=result.trace_ends:return false
	var movements:Dictionary={};var groups:Dictionary={};var changed:Dictionary={}
	for node:String in source.sites:
		var group:String=node.get_slice(":",0)
		if not groups.has(group):groups[group]=[]
		groups[group].append(node)
		var a:Array=source.sites[node].rect;var b:Array=result.sites[node].rect
		if a[2]!=b[2] or a[3]!=b[3]:return false
		var delta:=Vector2(b[0]-a[0],b[1]-a[1])
		if delta!=delta.round():return false
		if delta!=Vector2.ZERO:movements[node]=Vector2i(delta);changed[group]=true
	var expected:Dictionary=move(source,movements)
	# Preserve names, troop spaces, VP, starting/marker flags and all other
	# city metadata. Only the frame and its own UI anchors translate.
	if not same_value(expected.sites,result.sites):return false
	for node:String in source.sites:
		for slot:String in source.sites[node].slots:
			if not same_value(expected.slots[slot],result.slots[slot]):return false
	for group:String in changed:
		if group=="a" or not zones.has(group) or not placement_valid(source,result,groups[group],group_box(source,groups[group]),zones[group]):return false
	return true
