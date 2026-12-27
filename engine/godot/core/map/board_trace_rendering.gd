extends RefCounted

const Geometry=preload("res://core/map/board_trace_geometry.gd")
const Metrics=preload("res://core/map/board_metrics.gd")
const Quality=preload("res://core/map/board_quality.gd")

# A square around a circle is not its painted outline. Preserve a visible
# chamfer, reducing 3 -> 2 -> 1 only when actual foreign pixels require it.
# Never silently substitute radius zero. Gate validity is audited separately
# against these exact segments, rather than repaired by the painter.
static func segments(view:Dictionary,edge:int,radii:Array=[],bodies:Dictionary={})->Array:
	if bodies.is_empty():bodies=body_pixels(view)
	var flat:Array=view.traces[edge];var result:Array=[]
	if flat.size()<4:return result
	var at:=Vector2(flat[0],flat[1])
	for k:int in range(2,flat.size(),2):
		var corner:=Vector2(flat[k],flat[k+1])
		if k+2==flat.size():result.append([at,corner]);break
		var into:Vector2=corner-Vector2(flat[k-2],flat[k-1]);var onward:Vector2=Vector2(flat[k+2],flat[k+3])-corner
		if into.length_squared()==0 or onward.length_squared()==0 or not is_zero_approx(into.dot(onward)):
			radii.append(0);result.append([at,corner]);at=corner;continue
		var radius:int=mini(3,mini(floori(into.length()*0.5),floori(onward.length()*0.5)))
		var before:Vector2=corner;var after:Vector2=corner
		while radius>0:
			before=corner-into.normalized()*radius;after=corner+onward.normalized()*radius
			if radius==1 or chamfer_clear(view,edge,before,after,bodies):break
			radius-=1
		radii.append(radius)
		result.append([at,before]);result.append([before,after]);at=after
	return result

static func chamfer_clear(view:Dictionary,edge:int,a:Vector2,b:Vector2,bodies:Dictionary)->bool:
	var raster:Array=Geometry.raster_path([[a,b]])
	for k:int in range(0,raster.size(),2):
		var p:=Vector2i(raster[k],raster[k+1])
		for dx:int in range(-2,3):
			for dy:int in range(-2,3):
				var near:Vector2i=p+Vector2i(dx,dy)
				if bodies.has(near) and not view.trace_ends[edge].has(bodies[near]):return false
	return true

static func body_pixels(view:Dictionary)->Dictionary:
	var bodies:Dictionary={}
	var radius:=Metrics.drawing_radius(view)
	for node:String in view.sites:
		var r:Array=view.sites[node].rect
		for x:int in range(int(r[0]),int(r[0]+r[2])):
			for y:int in range(int(r[1]),int(r[1]+r[3])):bodies[Vector2i(x,y)]=node
	for node:String in view.rings:
		var p:Array=view.rings[node]
		for x:int in range(-radius,radius+1):
			for y:int in range(-radius,radius+1):
				if x*x+y*y<=radius*(radius+1):bodies[Vector2i(p[0]+x,p[1]+y)]=node
	return bodies

## Clearance applies also to approaching ends and nonparallel road pixels.
static func trace_clearance_valid(view:Dictionary)->bool:
	var bodies:=body_pixels(view)
	var roads:Dictionary={}
	for edge:int in view.traces.size():
		var gap:int=int(view.parallel_trace_gap)
		var pixels:Array=Geometry.raster_path(segments(view,edge,[],bodies))
		for i:int in range(0,pixels.size(),2):
			var pixel:=Vector2i(pixels[i],pixels[i+1])
			if bodies.has(pixel):continue
			for dx:int in range(-gap,gap+1):
				for dy:int in range(-gap,gap+1):
					var neighbour:=pixel+Vector2i(dx,dy)
					if roads.has(neighbour) and roads[neighbour]!=edge:return false
					if bodies.has(neighbour) and not view.trace_ends[edge].has(bodies[neighbour]):return false
			roads[pixel]=edge
	return true

static func inspect(view:Dictionary)->Array:
	var bodies:Dictionary=body_pixels(view);var pixels:Dictionary={};var owners:Dictionary={};var issues:Array=corner_issues(view,bodies)
	for edge:int in view.traces.size():
		var raster:Array=Geometry.raster_path(segments(view,edge,[],bodies));var part:Dictionary={}
		for k:int in range(0,raster.size(),2):
			var p:=Vector2i(raster[k],raster[k+1])
			if bodies.has(p):
				if not view.trace_ends[edge].has(bodies[p]):issues.append(["foreign_body",edge,bodies[p],p])
				continue
			if part.has(p):issues.append(["self_crossing",edge,p])
			part[p]=0
		for k:int in range(0,raster.size()-2,2):
			var a:=Vector2i(raster[k],raster[k+1]);var b:=Vector2i(raster[k+2],raster[k+3]);var axis:int=1 if a.y==b.y else (2 if a.x==b.x else 0)
			if part.has(a):part[a]|=axis
			if part.has(b):part[b]|=axis
		for p:Vector2i in part:
			if pixels.has(p):issues.append(["crossing",owners[p],edge,p])
			for dx:int in range(-2,3):
				for dy:int in range(-2,3):
					var near:Vector2i=p+Vector2i(dx,dy)
					if bodies.has(near) and not view.trace_ends[edge].has(bodies[near]):issues.append(["body_gap",edge,bodies[near],p,near])
					if pixels.has(near) and owners[near]!=edge and int(pixels[near])&int(part[p]):issues.append(["parallel_gap",owners[near],edge,near,p])
			pixels[p]=part[p];owners[p]=edge
	return issues

static func corner_issues(view:Dictionary,bodies:Dictionary={})->Array:
	if bodies.is_empty():bodies=body_pixels(view)
	var exceptions:Dictionary={};var issues:Array=[]
	for node:String in view.get("short_diagonal_ring_nodes",[]):
		for edge:int in view.traces.size():
			if Quality.short_diagonal_entry(view,edge,node).is_empty():continue
			var path:Array=view.traces[edge].duplicate()
			if view.trace_ends[edge][0]!=node:path=reverse(path)
			var k:int=0
			while k+3<path.size() and path[k]!=path[k+2] and path[k+1]!=path[k+3]:k+=2
			exceptions[Vector2i(path[k],path[k+1])]=true
			if k+3<path.size() and Vector2(path[k],path[k+1]).distance_to(Vector2(path[k+2],path[k+3]))<=3:exceptions[Vector2i(path[k+2],path[k+3])]=true
	for edge:int in view.traces.size():
		var radii:Array=[];segments(view,edge,radii,bodies);var flat:Array=view.traces[edge]
		for k:int in range(2,flat.size()-2,2):
			var p:=Vector2i(flat[k],flat[k+1]);var into:Vector2=Vector2(p)-Vector2(flat[k-2],flat[k-1]);var out:Vector2=Vector2(flat[k+2],flat[k+3])-Vector2(p)
			if into.length_squared()==0 or out.length_squared()==0 or not is_zero_approx(into.dot(out)) or bodies.has(p) or exceptions.has(p):continue
			if radii[k/2-1]==0:issues.append(["sharp_corner",edge,k/2,p])
	return issues

static func reverse(flat:Array)->Array:
	var result:Array=[]
	for k:int in range(flat.size()-2,-1,-2):result.append_array([flat[k],flat[k+1]])
	return result

static func entry_issues(view:Dictionary)->Array:
	var painted:Dictionary=view.duplicate(false);painted.traces=[];var bodies:Dictionary=body_pixels(view)
	for edge:int in view.traces.size():painted.traces.append(Geometry.raster_path(segments(view,edge,[],bodies)))
	return Quality.rendered_entry_issues(painted,false)
