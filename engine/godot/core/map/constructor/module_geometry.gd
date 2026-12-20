extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const WIDTH:=125
const HEIGHT:=102

static func role_issues(s:Dictionary,role:String)->Array:
	var issues:Array=[];var envelope:=Rect2();var first:=true
	for id:String in s.sites:
		var r:Array=s.sites[id].rect;var rect:=Rect2(r[0],r[1],r[2],r[3]);envelope=rect if first else envelope.merge(rect);first=false
		for axis:int in 2:
			var low:String="left" if axis==0 else "top";var high:String="right" if axis==0 else "bottom";var extent:int=WIDTH if axis==0 else HEIGHT
			var gap:float=r[axis] if role.contains(low) else (extent-r[axis]-r[axis+2] if role.contains(high) else 999)
			if gap>0 and gap<=8:issues.append("near_board_edge:"+id+":"+str(axis))
	if first:return issues
	for axis:int in 2:
		var low:String="left" if axis==0 else "top";var high:String="right" if axis==0 else "bottom";var extent:int=WIDTH if axis==0 else HEIGHT
		if role.contains(low):
			if envelope.position[axis]!=0:issues.append("boundary_pin:"+low)
		elif role.contains(high):
			if envelope.end[axis]!=extent:issues.append("boundary_pin:"+high)
		elif absf(envelope.get_center()[axis]-extent*0.5)>0.50001:issues.append("free_axis_centre:"+str(axis))
	return issues

static func footprint(s:Dictionary)->Rect2:
	var box:=Rect2();var first:=true
	for id:String in s.sites:
		var r:Array=s.sites[id].rect;var current:=Rect2(r[0],r[1],r[2],r[3]);box=current if first else box.merge(current);first=false
	for id:String in s.rings:
		var p:Array=s.rings[id];var current:=Rect2(p[0]-6,p[1]-6,13,13);box=current if first else box.merge(current);first=false
	for path:Array in s.traces:
		for k:int in range(0,path.size(),2):
			var current:=Rect2(path[k],path[k+1],1,1);box=current if first else box.merge(current);first=false
	return box

