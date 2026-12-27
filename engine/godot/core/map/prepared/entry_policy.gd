extends RefCounted
const Rendering=preload("res://core/map/board_trace_rendering.gd")
const Geometry=Rendering.Geometry
const Metrics=Rendering.Metrics
const Quality=Rendering.Quality

# Count actual retained half-edges, never the printed unpruned tile stubs
# or its diagonal whitelist. Apply this gate to complete native drawings.
static func issues(view:Dictionary)->Array:
	var degree:Dictionary={};var result:Array=[]
	for ends:Array in view.trace_ends:
		for node:String in ends:degree[node]=int(degree.get(node,0))+1
	for edge:int in view.trace_ends.size():
		var path:Array=view.traces[edge]
		if path.size()<4:continue
		for end:int in 2:
			var node:String=view.trace_ends[edge][end]
			if not view.rings.has(node):continue
			var point:Array=view.rings[node]
			for step:int in range(0,path.size()-2,2):
				var at:int=step if end==0 else path.size()-2-step
				var next:int=at+2 if end==0 else at-2
				if path[next]==point[0] and path[next+1]==point[1]:continue
				if path[at]!=path[next] and path[at+1]!=path[next+1] and int(degree[node])!=5:
					result.append(["diagonal_requires_five_retained_edges",node,edge,int(degree[node])])
				break
	return result

# Audit the actual chamfered pixels, not Geometry.rounded with different
# guard/radius decisions. The first three pixels outside a body must lie
# on its normal ray. The sole native C8 fifth radial entry is exempt.
static func straight_lead_issues(view:Dictionary,edges:Array=[])->Array:
	var issues:Array=[];var bodies:Dictionary=Rendering.body_pixels(view)
	var radius:=Metrics.drawing_radius(view)
	var selected:Array=range(view.traces.size()) if edges.is_empty() else edges
	for edge:int in selected:
		var pixels:Array=Geometry.raster_path(Rendering.segments(view,edge,[],bodies))
		for endpoint:int in view.trace_ends[edge].size():
			var node:String=view.trace_ends[edge][endpoint]
			if not view.sites.has(node) and not view.rings.has(node):continue
			if not Quality.short_diagonal_entry(view,edge,node).is_empty():continue
			var path:Array=pixels if endpoint==0 else Rendering.reverse(pixels)
			for k:int in range(2,path.size(),2):
				var p:=Vector2i(path[k],path[k+1]);var inside:bool
				if view.rings.has(node):
					var c:Array=view.rings[node];inside=(p-Vector2i(c[0],c[1])).length_squared()<=radius*(radius+1)
				else:
					var r:Array=view.sites[node].rect;inside=Rect2i(r[0],r[1],r[2],r[3]).has_point(p)
				if inside:continue
				var direction:=p-Vector2i(path[k-2],path[k-1]);var good:bool=absi(direction.x)+absi(direction.y)==1
				for step:int in Geometry.ENTRY_LEAD:
					var at:int=k+step*2
					if at>=path.size() or Vector2i(path[at],path[at+1])!=p+direction*step:good=false;break
				if not good:issues.append(["short_painted_normal_lead",node,edge])
				break
	return issues
