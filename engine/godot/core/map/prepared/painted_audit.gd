extends RefCounted
const Rendering=preload("res://core/map/board_trace_rendering.gd")
const Components=preload("res://core/map/prepared/prepared_components.gd")
static var cache:Dictionary={}
static var boxes:Dictionary={}
static var cached_issues:int=0
static var body_cache:Dictionary={}
static var entry_cache:Dictionary={}
static var city_body_cache:Dictionary={}
static var side_cache:Dictionary={}
static var entry_verdicts:Dictionary={}
static var shape_key:String=""
static var shapes:Array=[]

static func prepare_shapes(view:Dictionary):
	var key:String=JSON.stringify([view.sites,view.rings]).sha256_text()
	if key==shape_key:return
	shape_key=key;shapes=[]
	for node:String in view.sites:
		var r:Array=view.sites[node].rect;shapes.append([node,true,int(r[0]),int(r[1]),int(r[0]+r[2]-1),int(r[1]+r[3]-1)])
	for node:String in view.rings:
		var p:Array=view.rings[node];shapes.append([node,false,int(p[0]),int(p[1])])

# Exact integer equivalent of the renderer's 5x5 neighbourhood scan.
# For a disc, the nearest pixel inside that square minimises dx²+dy².
# No raster body dictionary is needed merely to choose a chamfer radius.
static func chamfer_clear(view:Dictionary,edge:int,a:Vector2,b:Vector2)->bool:
	var raster:Array=Rendering.Geometry.raster_path([[a,b]])
	var radius:=Rendering.Metrics.drawing_radius(view)
	for shape:Array in shapes:
		if view.trace_ends[edge].has(shape[0]):continue
		for k:int in range(0,raster.size(),2):
			var x:int=int(raster[k]);var y:int=int(raster[k+1])
			if shape[1]:
				if x+2>=shape[2] and x-2<=shape[4] and y+2>=shape[3] and y-2<=shape[5]:return false
			else:
				var dx:int=maxi(0,absi(x-int(shape[2]))-2);var dy:int=maxi(0,absi(y-int(shape[3]))-2)
				if dx*dx+dy*dy<=radius*(radius+1):return false
	return true

static func painted_segments(view:Dictionary,edge:int,prepared:bool=false)->Array:
	if not prepared:prepare_shapes(view)
	var flat:Array=view.traces[edge];var result:Array=[]
	if flat.size()<4:return result
	var at:=Vector2(flat[0],flat[1])
	for k:int in range(2,flat.size(),2):
		var corner:=Vector2(flat[k],flat[k+1])
		if k+2==flat.size():result.append([at,corner]);break
		var into:Vector2=corner-Vector2(flat[k-2],flat[k-1]);var onward:Vector2=Vector2(flat[k+2],flat[k+3])-corner
		if into.length_squared()==0 or onward.length_squared()==0 or not is_zero_approx(into.dot(onward)):
			result.append([at,corner]);at=corner;continue
		var radius:int=mini(3,mini(floori(into.length()*0.5),floori(onward.length()*0.5)))
		var before:Vector2=corner;var after:Vector2=corner
		while radius>0:
			before=corner-into.normalized()*radius;after=corner+onward.normalized()*radius
			if radius==1 or chamfer_clear(view,edge,before,after):break
			radius-=1
		result.append([at,before]);result.append([before,after]);at=after
	return result

static func bodies(view:Dictionary)->Dictionary:
	var radius:=Rendering.Metrics.drawing_radius(view)
	var key:String=JSON.stringify([view.sites,view.rings,radius]).sha256_text()
	if not body_cache.has(key):
		if body_cache.size()>=4:body_cache.clear()
		var cities:String=JSON.stringify(view.sites).sha256_text()
		if not city_body_cache.has(cities):
			if city_body_cache.size()>=4:city_body_cache.clear()
			var fixed:Dictionary=view.duplicate(false);fixed.rings={};city_body_cache[cities]=Rendering.body_pixels(fixed)
		var result:Dictionary=city_body_cache[cities].duplicate()
		for node:String in view.rings:
			var p:Array=view.rings[node]
			for x:int in range(-radius,radius+1):
				for y:int in range(-radius,radius+1):
					if x*x+y*y<=radius*(radius+1):result[Vector2i(p[0]+x,p[1]+y)]=node
		body_cache[key]=result
	return body_cache[key]

# Literal equivalent of Rendering.entry_issues followed by
# Quality.rendered_entry_issues: cache the painted and twice-normalised
# stroke, then retain the same per-node face occupancy test.
static func entry_issues(view:Dictionary)->Array:
	var geometry:String=geometry_key(view)
	if entry_verdicts.has(geometry):return entry_verdicts[geometry]
	prepare_shapes(view)
	var radius:=Rendering.Metrics.drawing_radius(view)
	var painted:Dictionary=view.duplicate(false);painted.traces=[];var keys:Array=[]
	for edge:int in view.traces.size():
		if view.traces[edge].is_empty():painted.traces.append([]);keys.append("");continue
		var nearby:Array=[];var region:Rect2=bounds(view.traces[edge]).grow(5)
		for node:String in view.sites.keys()+view.rings.keys():
			var box:Rect2
			if view.sites.has(node):
				var r:Array=view.sites[node].rect;box=Rect2(r[0],r[1],r[2],r[3])
			else:
				var p:Array=view.rings[node];box=Rect2(p[0]-radius,p[1]-radius,radius*2+1,radius*2+1)
			if region.intersects(box):nearby.append([node,box])
		var key:String=JSON.stringify([view.traces[edge],view.trace_ends[edge],nearby,view.get("short_diagonal_ring_nodes",[]),radius]).sha256_text()
		keys.append(key)
		if not entry_cache.has(key):
			if entry_cache.size()>=4096:entry_cache.clear()
			# Entry predicates only need the consecutive painted segments:
			# splitting an axial lead into individual pixels cannot change its
			# normal direction or the first crossed node boundary.
			var points:Array=[]
			for segment:Array in painted_segments(view,edge,true):
				if points.is_empty():points.append_array([segment[0].x,segment[0].y])
				points.append_array([segment[1].x,segment[1].y])
			entry_cache[key]=points
		painted.traces.append(entry_cache[key])
	var issues:Array=[];var faces:Dictionary={}
	for edge:int in view.trace_ends.size():
		for node:String in view.trace_ends[edge]:
			var key:String=keys[edge]+node
			var cacheable:bool=view.ports.is_empty()
			if side_cache.size()>=4096:side_cache.clear()
			if cacheable and not side_cache.has(key):side_cache[key]=Rendering.Quality.city_exit_side(painted,edge,node) if view.sites.has(node) else Rendering.Quality.ring_exit_side(painted,edge,node)
			if view.sites.has(node) and (side_cache[key] if cacheable else Rendering.Quality.city_exit_side(painted,edge,node))<0:issues.append(["city",node,edge])
			if view.rings.has(node):
				var side:int=side_cache[key] if cacheable else Rendering.Quality.ring_exit_side(painted,edge,node)
				if not faces.has(node):faces[node]={}
				if side<0 or faces[node].has(side):issues.append(["ring",node,edge])
				else:faces[node][side]=edge
	for node:String in faces:
		var diagonal:int=0
		for face:int in faces[node]:
			if face>=4:diagonal+=1
		if diagonal>1:issues.append(["multiple_diagonal_ring_entries",node])
	if entry_verdicts.size()>=256:entry_verdicts.clear()
	entry_verdicts[geometry]=issues
	return issues

static func compatible_addition(view:Dictionary,source:Dictionary)->bool:
	if source.is_empty() or view.sites!=source.sites or view.traces.size()!=source.traces.size() or view.get("short_diagonal_ring_nodes",[])!=source.get("short_diagonal_ring_nodes",[]):return false
	for node:String in source.rings:
		if not view.rings.has(node) or not Components.same_points(view.rings[node],source.rings[node]):return false
	for edge:int in source.traces.size():
		if source.traces[edge].is_empty() and source.trace_ends[edge].is_empty():continue
		if source.trace_ends[edge]!=view.trace_ends[edge] or not Components.same_points(source.traces[edge],view.traces[edge]):return false
	return true

static func addition_edges(view:Dictionary,source:Dictionary)->Dictionary:
	var selected:Dictionary={};var moved:Array=[]
	for node:String in view.rings:
		if source.rings.has(node):continue
		var p:Array=view.rings[node];var radius:=Rendering.Metrics.drawing_radius(view)
		moved.append(Rect2(p[0]-radius,p[1]-radius,2*radius+1,2*radius+1).grow(5))
	for edge:int in view.traces.size():
		if view.traces[edge].is_empty():continue
		if not Components.same_points(view.traces[edge],source.traces[edge]) or moved.any(func(box):return box.intersects(bounds(view.traces[edge]))):selected[edge]=true
	var nodes:Dictionary={}
	for edge:int in selected:
		for node:String in view.trace_ends[edge]:nodes[node]=true
	for edge:int in view.trace_ends.size():
		if view.trace_ends[edge].any(func(node):return nodes.has(node)):selected[edge]=true
	return selected

static func entry_addition(view:Dictionary,source:Dictionary)->Array:
	if not compatible_addition(view,source) or not entry_issues(source).is_empty():return entry_issues(view)
	var geometry:String=geometry_key(view)
	if entry_verdicts.has(geometry):return entry_verdicts[geometry]
	var selected:Dictionary=addition_edges(view,source);var local:Dictionary=view.duplicate(false);local.traces=[];local.trace_ends=[]
	for edge:int in view.traces.size():
		local.traces.append(view.traces[edge] if selected.has(edge) else [])
		local.trace_ends.append(view.trace_ends[edge] if selected.has(edge) else [])
	var issues:Array=entry_issues(local)
	if entry_verdicts.size()>=256:entry_verdicts.clear()
	entry_verdicts[geometry]=issues;return issues

# Exact original issue lists. From a pixel-valid reference, unchanged
# distant strokes cannot acquire a new conflict. Keep every body; inspect
# changed strokes, strokes near moved bodies and all their neighbours.
static func inspect(view:Dictionary,source:Dictionary={})->Array:
	var key:String=geometry_key(view)
	if cache.has(key):return cache[key]
	var result:Array
	if source.is_empty() or view.get("troop_diameter")!=source.get("troop_diameter") or view.sites!=source.sites or view.sites.keys()!=source.sites.keys() or view.rings.keys()!=source.rings.keys() or view.trace_ends!=source.trace_ends or view.get("short_diagonal_ring_nodes",[])!=source.get("short_diagonal_ring_nodes",[]):result=Rendering.inspect(view)
	else:
		var old_key:String=geometry_key(source)
		if not cache.has(old_key):remember(old_key,Rendering.inspect(source))
		if not cache.has(old_key) or not cache[old_key].is_empty():result=Rendering.inspect(view)
		else:result=changed_issues(view,source)
	remember(key,result);return result

static func inspect_context(view:Dictionary,source:Dictionary)->Array:
	if view.get("troop_diameter")!=source.get("troop_diameter") or view.sites.keys()!=source.sites.keys() or view.traces.size()!=source.traces.size() or not inspect(source).is_empty():return inspect(view)
	var key:String=geometry_key(view)
	if cache.has(key):return cache[key]
	var result:Array=changed_issues(view,source)
	remember(key,result);return result

static func geometry_key(view:Dictionary)->String:
	return JSON.stringify([view.sites.keys(),view.rings.keys(),view.sites,view.rings,view.traces,view.trace_ends,view.get("short_diagonal_ring_nodes",[]),view.get("troop_diameter")],"",true,true).sha256_text()

# Add one complete road to a certified partial drawing. Only newly added
# bodies/strokes and strokes whose rounding guards changed can introduce
# a new painted conflict. All unchanged bodies remain in the local audit.
# An incompatible or invalid reference always falls back to the full gate.
static func inspect_addition(view:Dictionary,source:Dictionary)->Array:
	if not compatible_addition(view,source):return inspect(view)
	if not inspect(source).is_empty():return inspect(view)
	var key:String=geometry_key(view)
	if cache.has(key):return cache[key]
	var result:Array=changed_issues(view,source)
	remember(key,result);return result

static func remember(key:String,issues:Array):
	# Selector callers treat these internal issue arrays as read-only.
	if issues.size()>16384:return
	if cache.size()>=256 or cached_issues+issues.size()>16384:cache.clear();cached_issues=0
	if cache.has(key):cached_issues-=cache[key].size()
	cache[key]=issues;cached_issues+=issues.size()

static func bounds(flat:Array)->Rect2:
	var key:String=JSON.stringify(flat,"",true,true)
	if not boxes.has(key):
		if boxes.size()>=8192:boxes.clear()
		var box:Rect2
		if flat.size()>=2:
			box=Rect2(Vector2(flat[0],flat[1]),Vector2.ZERO)
			for k:int in range(2,flat.size(),2):box=box.expand(Vector2(flat[k],flat[k+1]))
		boxes[key]=box.grow(0.01)
	return boxes[key]

static func changed_issues(view:Dictionary,source:Dictionary)->Array:
	var moved:Array=[];var affected:Dictionary={};var candidates:Array=[]
	for node:String in view.sites:
		if view.sites[node].rect==source.sites[node].rect:continue
		for r:Array in [view.sites[node].rect,source.sites[node].rect]:moved.append(Rect2(r[0],r[1],r[2],r[3]).grow(5))
	for node:String in source.rings:
		if view.rings.has(node):continue
		var p:Array=source.rings[node];var radius:=Rendering.Metrics.drawing_radius(source)
		moved.append(Rect2(p[0]-radius,p[1]-radius,2*radius+1,2*radius+1).grow(5))
	for node:String in view.rings:
		if source.rings.has(node) and Components.same_points(view.rings[node],source.rings[node]):continue
		var positions:Array=[view.rings[node]]
		if source.rings.has(node):positions.append(source.rings[node])
		for position:Array in positions:
			# Includes the painted body's 2px neighbourhood and rounding.
			var radius:=Rendering.Metrics.drawing_radius(view)
			moved.append(Rect2(position[0]-radius,position[1]-radius,2*radius+1,2*radius+1).grow(3))
	for edge:int in view.traces.size():
		var box:Rect2=bounds(view.traces[edge]);candidates.append(box)
		if not Components.same_points(view.traces[edge],source.traces[edge]) or moved.any(func(body):return body.intersects(box)):affected[edge]=true
	if affected.is_empty():return []
	var selected:Dictionary=affected.duplicate()
	for edge:int in view.traces.size():
		if selected.has(edge):continue
		for changed:int in affected:
			if (candidates[changed] as Rect2).grow(2).intersects(candidates[edge]) or bounds(source.traces[changed]).grow(2).intersects(candidates[edge]):selected[edge]=true;break
	# Preserve the original global corner-exemption set, even when a short
	# diagonal adapter lies outside the changed stroke neighbourhood.
	for edge:int in view.traces.size():
		if view.trace_ends[edge].any(func(node):return not Rendering.Quality.short_diagonal_entry(view,edge,node).is_empty()):selected[edge]=true
	var local:Dictionary=view.duplicate(false);local.traces=[];local.trace_ends=[]
	for edge:int in view.traces.size():
		local.traces.append(view.traces[edge] if selected.has(edge) else [])
		local.trace_ends.append(view.trace_ends[edge] if selected.has(edge) else [])
	return inspect_local(local)

# Same painted-pixel predicate as the independent renderer, with its body
# map shared by this candidate's entry and collision checks.
static func inspect_local(view:Dictionary)->Array:
	var body_map:Dictionary=bodies(view);var pixels:Dictionary={};var owners:Dictionary={};var issues:Array=Rendering.corner_issues(view,body_map)
	for edge:int in view.traces.size():
		var raster:Array=Rendering.Geometry.raster_path(Rendering.segments(view,edge,[],body_map));var part:Dictionary={}
		for k:int in range(0,raster.size(),2):
			var p:=Vector2i(raster[k],raster[k+1])
			if body_map.has(p):
				if not view.trace_ends[edge].has(body_map[p]):issues.append(["foreign_body",edge,body_map[p],p])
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
					if body_map.has(near) and not view.trace_ends[edge].has(body_map[near]):issues.append(["body_gap",edge,body_map[near],p,near])
					if pixels.has(near) and owners[near]!=edge and int(pixels[near])&int(part[p]):issues.append(["parallel_gap",owners[near],edge,near,p])
			pixels[p]=part[p];owners[p]=edge
	return issues
