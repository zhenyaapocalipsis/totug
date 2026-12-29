extends RefCounted
const Runtime=preload("res://core/map/prepared/scored_choice.gd")
const Cells=preload("res://core/map/prepared/prepared_marker_cells.gd")
const Rules=Runtime.Rules
const Chains=Rules.Router.Chains
const ProjectionIndex=preload("res://core/map/prepared/projection_index.gd")
const LaneRows=preload("res://core/map/prepared/lane_rows.gd")
static var bank:Dictionary={}
static var profile:Dictionary={}

static func record(key:String,value:int):profile[key]=int(profile.get(key,0))+value

# The finite matrices are stored column-wise: face-pin columns and native
# integer lane columns are shared instead of repeating their Cartesian
# product. Selection decodes existing rows; no pathfinder/rerouter is used.
static func select(source:Dictionary,abort:Callable=Callable(),accepts:Callable=Callable())->Dictionary:
	if bank.is_empty():bank=JSON.parse_string(FileAccess.get_file_as_string(Runtime.Prepared.ROOT+"prepared_road_tensor.json"))
	if not bank.get("complete",false):return source
	var native_geometry:bool=source.get("troop_diameter")==Chains.Metrics.TROOP_DIAMETER
	if not native_geometry and (int(bank.size[0])!=int(source.size[0]) or int(bank.size[1])!=int(source.size[1])):return source
	if bank.rules_sha256!=Runtime.Prepared.source_digest("res://core/map/prepared/drawing_rules.gd") or bank.renderer_sha256!=Runtime.Prepared.source_digest("res://core/map/board_trace_rendering.gd"):return source
	var result:Dictionary=source.duplicate(true);var before:Array=Rules.score(source);var changed:bool=true;var accepted:int=0;var started:int=Time.get_ticks_msec()
	while changed:
		changed=false;var chains:Array=Cells.topology(result).duplicate()
		chains.sort_custom(func(a,b):return Rules.local_score(result,a)[1]>Rules.local_score(result,b)[1])
		for chain:Dictionary in chains:
			if abort.is_valid() and abort.call():return result
			var road_started:int=Time.get_ticks_msec()
			if OS.get_environment("TENSOR_PROFILE")=="1" and int(Rules.local_score(result,chain)[1])>=2:print("TENSOR BEGIN ",chain.nodes," score=",Rules.local_score(result,chain))
			# Native boards derive their own face and marker cells. Freeze
			# foreign roads since the stored rebinding pool is for 13px boards.
			var choice:Dictionary=best_choice(result,chain,[],native_geometry,abort,{}, {},native_geometry)
			if OS.get_environment("TENSOR_PROFILE")=="1" and Time.get_ticks_msec()-road_started>100:print("TENSOR ROAD ms=",Time.get_ticks_msec()-road_started," nodes=",chain.nodes," score=",Rules.local_score(result,chain)," bound=",distance_bound(faces(result,chain.nodes[0]),faces(result,chain.nodes[-1]))," stats=",Cells.last_stats)
			if choice.is_empty():continue
			if native_geometry and not Runtime.admissible(choice,result):continue
			if accepts.is_valid() and not accepts.call(choice):continue
			result=choice;changed=true;accepted+=1
	result.prepared_tensor_selection={"accepted":accepted,"before":before,"after":Rules.score(result),"elapsed_ms":Time.get_ticks_msec()-started,"routing_called":false,"storage":"factorised finite native coordinate matrices"}
	return result

static func repair_leads(source:Dictionary,abort:Callable=Callable())->Dictionary:
	if bank.is_empty():bank=JSON.parse_string(FileAccess.get_file_as_string(Runtime.Prepared.ROOT+"prepared_road_tensor.json"))
	var result:Dictionary=source
	for chain:Dictionary in Cells.topology(source).duplicate():
		if abort.is_valid() and abort.call():break
		if Runtime.EntryPolicy.straight_lead_issues(result,chain.edges).is_empty():continue
		var candidate:Dictionary=best_choice(result,chain,[0,3,INF],true,abort,result)
		if not candidate.is_empty() and Runtime.valid(candidate):result=candidate
	return result

static func best_choice(view:Dictionary,chain:Dictionary,bound:Array=[],intermediate:bool=false,abort:Callable=Callable(),painted_reference:Dictionary={},face_domains:Dictionary={},native_geometry:bool=false)->Dictionary:
	var began:int=Time.get_ticks_usec()
	Cells.last_stats={}
	var result:Dictionary=choose(view,chain,bound,intermediate,abort,painted_reference,face_domains,false,native_geometry)
	record("calls",1);record("total_us",Time.get_ticks_usec()-began)
	for key:String in ["placement_ms","raw_ms","validation_ms","raw_rejected","empty"]:record("cells_"+key,int(Cells.last_stats.get(key,0)))
	return result

# The geometric projection is a necessary condition, not a placed road.
# It uses the same finite 0/1/2-turn family, capacity and obstacle columns
# as choose(), but does not run marker DP or claim painted validity.
static func corridor(view:Dictionary,chain:Dictionary,abort:Callable=Callable(),face_domains:Dictionary={})->Dictionary:
	return choose(view,chain,[0,3,INF],true,abort,{},face_domains,true)

static func choose(view:Dictionary,chain:Dictionary,bound:Array=[],intermediate:bool=false,abort:Callable=Callable(),painted_reference:Dictionary={},face_domains:Dictionary={},geometry_only:bool=false,native_geometry:bool=false)->Dictionary:
	if abort.is_valid() and abort.call():return {}
	var old:Array=Rules.local_score(view,chain) if bound.is_empty() else bound
	var marker_count:int=chain.nodes.slice(1,-1).filter(func(node):return view.rings.has(node)).size()
	var first:Array=faces(view,chain.nodes[0],chain.edges,native_geometry);var last:Array=faces(view,chain.nodes[-1],chain.edges,native_geometry)
	var adapters:Dictionary=endpoint_adapters(view,chain)
	if adapters.has(0):first=adapter_faces(adapters[0])
	if adapters.has(chain.nodes.size()-1):last=adapter_faces(adapters[chain.nodes.size()-1])
	if face_domains.has(chain.nodes[0]):first=first.filter(func(face):return int(face.axis)+(0 if int(face.sign)>0 else 2) in face_domains[chain.nodes[0]])
	if face_domains.has(chain.nodes[-1]):last=last.filter(func(face):return int(face.axis)+(0 if int(face.sign)>0 else 2) in face_domains[chain.nodes[-1]])
	if first.is_empty() or last.is_empty():return {}
	var lower:float=distance_bound(first,last)
	if int(old[1])==0 and float(old[2])<=lower:return {}
	var clock:int=Time.get_ticks_usec()
	var radius:int=Chains.Metrics.drawing_radius(view) if native_geometry else Chains.Metrics.RADIUS
	var work:Dictionary=Cells.workspace(view,chain,intermediate,radius);work.intermediate=intermediate;work.line_rects=line_rects(view,chain,work.movable,work.forced_turns);work.marker_rects=marker_rects(view,chain,work.movable,work.forced_turns);work.line_cache={};work.bridge_cache={};work.marker_cache={}
	work.painted_reference=painted_reference
	work.adapters=adapters
	work.ring_radius=radius
	record("workspace_us",Time.get_ticks_usec()-clock)
	var best:Array=[old];var drawing:Array=[{}]
	var accept:Callable=func(path):
		if abort.is_valid() and abort.call():return
		if not marker_capacity(path,marker_count,int(first[0].marker_lead),int(last[0].marker_lead),2*Chains.Metrics.RADIUS+int(view.ring_gap)+1):return
		var cost:Array=Rules.Router.System.path_score(view,chain,path)
		if not Rules.Router.System.better(cost,best[0]):return
		if adapters.is_empty() and reenters(view,chain,path):return
		if geometry_only:best[0]=cost;drawing[0]={"path":path,"cost":cost};return
		var placed_at:int=Time.get_ticks_usec();var candidate:Dictionary=Cells.place(view,chain,path,work)
		record("place_us",Time.get_ticks_usec()-placed_at);record("placements",1)
		if not candidate.is_empty():best[0]=Rules.local_score(candidate,chain);drawing[0]=candidate
	# Straight rows: intersect the two literal pin columns.
	for a:Dictionary in first:
		if abort.is_valid() and abort.call():return drawing[0]
		for b:Dictionary in last:
			if a.axis!=b.axis or a.sign==b.sign:continue
			if (int(b.fixed)-int(a.fixed))*int(a.sign)<=0:continue
			for pin:int in a.pins:
				if not b.pins.has(pin):continue
				var span:Vector2i=free_span(work,int(a.axis),pin,int(a.fixed),view)
				if int(b.fixed)<span.x or int(b.fixed)>span.y:continue
				accept.call(flat(int(a.axis),[[a.fixed,pin],[b.fixed,pin]]))
	if int(best[0][1])==0:return drawing[0]
	if int(best[0][1])==1 and float(best[0][2])<=lower:return drawing[0]
	# One-turn rows: the corner is the intersection of two pin columns.
	if int(best[0][1])>=1:
		var corners:Array=[]
		for a:Dictionary in first:
			if abort.is_valid() and abort.call():return drawing[0]
			for b:Dictionary in last:
				if a.axis==b.axis:continue
				for ap:int in a.pins:
					var aspan:Vector2i=free_span(work,int(a.axis),ap,int(a.fixed),view)
					for bp:int in b.pins:
						var a_lead:int=int(a.marker_lead) if marker_count>0 else int(a.lead);var b_lead:int=int(b.marker_lead) if marker_count>0 else int(b.lead)
						if (bp-int(a.fixed))*int(a.sign)<a_lead or (ap-int(b.fixed))*int(b.sign)<b_lead:continue
						if bp<aspan.x or bp>aspan.y:continue
						var bspan:Vector2i=free_span(work,int(b.axis),bp,int(b.fixed),view)
						if ap<bspan.x or ap>bspan.y:continue
						corners.append([absi(bp-int(a.fixed))+absi(ap-int(b.fixed)),int(a.axis),int(a.fixed),ap,bp,int(b.fixed)])
		corners.sort_custom(func(a,b):return a[0]<b[0])
		for row:Array in corners:
			if int(best[0][1])==1 and float(row[0])>=float(best[0][2]):break
			accept.call(flat(int(row[1]),[[row[2],row[3]],[row[4],row[3]],[row[4],row[5]]]))
			if int(best[0][1])==1 and float(best[0][2])<=lower:return drawing[0]
	if int(best[0][1])<2:return drawing[0]
	if int(best[0][1])==2 and float(best[0][2])<=lower:return drawing[0]
	# Two-turn rows. Project occupied rectangles onto the lane column;
	# interval complements skip blocked rows without changing the matrix.
	var markers:int=chain.nodes.size()-2;var rows:Array=[];var ordinal:int=0
	for a:Dictionary in first:
		if abort.is_valid() and abort.call():return drawing[0]
		for b:Dictionary in last:
			if a.axis!=b.axis:continue
			var axis:int=int(a.axis);var frame:Array=view.frame_bounds
			for ap:int in a.pins:
				if abort.is_valid() and abort.call():return drawing[0]
				var aspan:Vector2i=free_span(work,axis,ap,int(a.fixed),view)
				for bp:int in b.pins:
					var separation:int=3 if markers==0 else (Chains.Metrics.RADIUS+Rules.Router.Quality.TraceGeometry.CITY_BEND_LEAD if markers==1 else 2*Chains.Metrics.RADIUS+int(view.ring_gap)+1)
					if absi(ap-bp)<separation:continue
					if int(best[0][1])==2 and absi(int(a.fixed)-int(b.fixed))+absi(ap-bp)>=float(best[0][2]):continue
					var bspan:Vector2i=free_span(work,axis,bp,int(b.fixed),view);var lo:int=maxi(aspan.x,bspan.x);var hi:int=mini(aspan.y,bspan.y)
					var a_lead:int=int(a.marker_lead) if marker_count>=2 else int(a.lead);var b_lead:int=int(b.marker_lead) if marker_count>=2 else int(b.lead)
					if int(a.sign)>0:lo=maxi(lo,int(a.fixed)+a_lead)
					else:hi=mini(hi,int(a.fixed)-a_lead)
					if int(b.sign)>0:lo=maxi(lo,int(b.fixed)+b_lead)
					else:hi=mini(hi,int(b.fixed)-b_lead)
					lo=maxi(lo,int(frame[axis]));hi=mini(hi,int(frame[axis]+frame[axis+2]-1))
					if lo>hi:continue
					var nearest:int=clampi(int(a.fixed),lo,hi)
					if int(best[0][1])==2 and absi(int(a.fixed)-nearest)+absi(ap-bp)+absi(int(b.fixed)-nearest)>=float(best[0][2]):continue
					var blocked:Array=projection(work.line_rects[1-axis],axis,mini(ap,bp),maxi(ap,bp),work.bridge_cache)
					if markers>0:
						var am:Array=projection(work.marker_rects,axis,ap,ap,work.marker_cache);var bm:Array=projection(work.marker_rects,axis,bp,bp,work.marker_cache)
						blocked=merged(blocked+(am+bm if markers>=2 else intersection(am,bm)))
					for interval:Vector2i in complement(blocked,lo,hi):
						LaneRows.interval(rows,axis,int(a.fixed),ap,bp,int(b.fixed),interval.x,interval.y,ordinal,float(best[0][2]) if int(best[0][1])==2 else INF)
						ordinal+=interval.y-interval.x+1
	# Validate in objective order, not face-table order. Once a two-turn row
	# is accepted, every remaining row is at least as long; repeated full
	# pixel audits of successively shorter versions cannot improve it.
	while not rows.is_empty():
		if abort.is_valid() and abort.call():return drawing[0]
		var row:Array=LaneRows.take(rows)
		if int(best[0][1])==2 and float(row[0])>=float(best[0][2]):break
		accept.call(flat(int(row[1]),[[row[2],row[3]],[row[4],row[3]],[row[4],row[5]],[row[6],row[5]]]))
	return drawing[0]

# Necessary packing bound, ignoring every foreign obstacle. When all
# turns must carry markers, spare markers need complete separated cells
# on the three intervening straight runs; arc length alone is too weak.
# The short radial attachment stays fixed; its ordinary prefix remains
# eligible for the same finite lane search as every cardinal connection.
static func endpoint_adapters(view:Dictionary,chain:Dictionary)->Dictionary:
	var result:Dictionary={}
	for end:int in [0,chain.nodes.size()-1]:
		var node:String=chain.nodes[end];var edge:int=chain.edges[0] if end==0 else chain.edges[-1]
		if Rules.Router.Quality.short_diagonal_entry(view,edge,node).is_empty():continue
		var path:Array=view.traces[edge].duplicate()
		if view.trace_ends[edge][0]!=node:path=Chains.Repair._reverse_path(path)
		var k:int=0
		while k+3<path.size() and path[k]!=path[k+2] and path[k+1]!=path[k+3]:k+=2
		result[end]={"node":node,"anchor":[path[k],path[k+1]],"radial":path.slice(0,k+2)}
	return result

static func adapter_faces(adapter:Dictionary)->Array:
	var result:Array=[];var p:Array=adapter.anchor
	for axis:int in 2:
		for direction:int in [-1,1]:result.append({"axis":axis,"sign":direction,"fixed":int(p[axis]),"pins":[int(p[1-axis])],"lead":3,"marker_lead":Chains.Metrics.RADIUS+4})
	return result

static func marker_capacity(path:Array,count:int,first_lead:int,last_lead:int,gap:int)->bool:
	if count==0:return true
	var lengths:Array=[];var total:int=0
	for i:int in range(0,path.size()-2,2):
		var value:int=absi(int(path[i+2]-path[i]))+absi(int(path[i+3]-path[i+1]));lengths.append(value);total+=value
	if total<first_lead+last_lead+(count-1)*gap:return false
	var turns:int=lengths.size()-1
	if turns==0 or count<turns:return true
	if int(lengths[0])<first_lead or int(lengths[-1])<last_lead:return false
	var capacity:int=turns+(int(lengths[0])-first_lead)/gap+(int(lengths[-1])-last_lead)/gap
	for i:int in range(1,lengths.size()-1):capacity+=maxi(0,int(lengths[i])/gap-1)
	return capacity>=count

static func faces(view:Dictionary,node:String,own:Array=[],native_geometry:bool=false)->Array:
	var result:Array=[]
	if view.rings.has(node):
		var p:Array=view.rings[node];var occupied:Dictionary={}
		for edge:int in view.trace_ends.size():
			if not own.has(edge) and view.trace_ends[edge].has(node):occupied[Rules.Router.Quality.ring_exit_side(view,edge,node)]=true
		for axis:int in [0,1]:
			for direction:int in [-1,1]:
				var side:int=(axis if direction>0 else axis+2)
				if not occupied.has(side):result.append({"axis":axis,"sign":direction,"fixed":int(p[axis]),"pins":[int(p[1-axis])],"lead":Rules.Router.Quality.TraceGeometry.RING_BEND_LEAD,"marker_lead":2*Chains.Metrics.RADIUS+int(view.ring_gap)+1})
	else:
		var box:Array=view.sites[node].rect;var key:String=str(int(box[2]))+"x"+str(int(box[3]))
		var faces_for_size: Array = bank.get("city_faces", {}).get(key, [])
		if native_geometry and faces_for_size.is_empty():
			# The original tensor only lists 13px city sizes. Current city
			# frames use the same inset rule on their own integer bounds.
			var inset: int = Chains.Metrics.CITY_PIN_INSET
			for sign_value: int in [1, -1]:
				for axis_value: int in 2:
					faces_for_size.append({"axis": axis_value, "sign": sign_value,
						"fixed": int(box[axis_value + 2]) - 1 if sign_value > 0 else 0,
						"pins": range(inset, int(box[3 - axis_value]) - inset)})
		for face:Dictionary in faces_for_size:
			var axis:int=int(face.axis);var pins:Array=[]
			for offset:int in face.pins:pins.append(int(box[1-axis])+offset)
			result.append({"axis":axis,"sign":int(face.sign),"fixed":int(box[axis])+int(face.fixed),"pins":pins,"lead":Rules.Router.Quality.TraceGeometry.CITY_BEND_LEAD,"marker_lead":Chains.Metrics.RADIUS+int(view.ring_city_gap)+1})
	return result

static func flat(axis:int,points:Array)->Array:
	var result:Array=[]
	for point:Array in points:result.append_array([int(point[axis]),int(point[1-axis])])
	return result

static func distance_bound(first:Array,last:Array)->float:
	var best:float=INF
	for a:Dictionary in first:
		var alo:Array=[int(a.fixed),int(a.fixed)];var ahi:Array=alo.duplicate();alo[1-int(a.axis)]=int(a.pins.min());ahi[1-int(a.axis)]=int(a.pins.max())
		for b:Dictionary in last:
			var blo:Array=[int(b.fixed),int(b.fixed)];var bhi:Array=blo.duplicate();blo[1-int(b.axis)]=int(b.pins.min());bhi[1-int(b.axis)]=int(b.pins.max())
			var distance:int=maxi(0,maxi(int(alo[0])-int(bhi[0]),int(blo[0])-int(ahi[0])))+maxi(0,maxi(int(alo[1])-int(bhi[1]),int(blo[1])-int(ahi[1])))
			best=minf(best,distance)
	return best

static func reenters(view:Dictionary,chain:Dictionary,path:Array)->bool:
	for i:int in range(0,path.size()-2,2):
		var segment:=Rect2(Vector2(path[i],path[i+1]),Vector2.ZERO).expand(Vector2(path[i+2],path[i+3])).grow(0.01)
		for endpoint:int in [0,chain.nodes.size()-1]:
			if endpoint==0 and i==0 or endpoint!=0 and i==path.size()-4:continue
			var node:String=chain.nodes[endpoint];var gap:int=int(view.city_trace_gap) if view.sites.has(node) else int(view.ring_trace_gap);var margin:=Chains.Repair._node_rect(view,node).grow(gap);margin.position-=Vector2(0.5,0.5)
			if segment.intersects(margin):return true
	return false

static func line_rects(view:Dictionary,chain:Dictionary,movable:Dictionary,forced:Array=[])->Array:
	var result:Array=[[],[]]
	for point:Vector2 in forced:
		var box:=Rect2(point,Vector2.ZERO).grow(Chains.Metrics.RADIUS+int(view.ring_trace_gap))
		for axis:int in [0,1]:result[axis].append(integer_box(box))
	for node:String in view.sites.keys()+view.rings.keys():
		if chain.nodes.has(node) or movable.has(node):continue
		var gap:int=int(view.city_trace_gap) if view.sites.has(node) else int(view.ring_trace_gap);var box:=Chains.Repair._node_rect(view,node).grow(gap);box.size-=Vector2.ONE
		for axis:int in [0,1]:result[axis].append(integer_box(box))
	for edge:int in view.traces.size():
		if chain.edges.has(edge):continue
		var path:Array=view.traces[edge]
		for i:int in range(0,path.size()-2,2):
			var a:=Vector2(path[i],path[i+1]);var b:=Vector2(path[i+2],path[i+3])
			if a.x!=b.x and a.y!=b.y:
				var raster:Array=Rules.Router.Quality.TraceGeometry.raster_path([[a,b]])
				for k:int in range(0,raster.size(),2):
					for axis:int in [0,1]:result[axis].append(PackedInt32Array([raster[k],raster[k+1],raster[k],raster[k+1]]))
				continue
			var segment_axis:int=0 if a.y==b.y else 1
			for axis:int in [0,1]:
				var padding:int=int(view.parallel_trace_gap) if axis==segment_axis else 0
				var rects:Array=[integer_box(Rect2(a,Vector2.ZERO).expand(b).grow(padding))]
				for node:String in [chain.nodes[0],chain.nodes[-1]]:
					if not view.trace_ends[edge].has(node):continue
					var box:=Chains.Repair._node_rect(view,node);box.size-=Vector2.ONE;var parts:Array=[]
					for rect:PackedInt32Array in rects:parts.append_array(subtract(rect,integer_box(box)))
					rects=parts
				result[axis].append_array(rects)
	return result

static func marker_rects(view:Dictionary,chain:Dictionary,movable:Dictionary,forced:Array=[])->Array:
	var result:Array=[];var radius:int=Chains.Metrics.RADIUS
	for point:Vector2 in forced:result.append(integer_box(Rect2(point,Vector2.ZERO).grow(2*radius+int(view.ring_gap))))
	for node:String in view.sites.keys()+view.rings.keys():
		if chain.nodes.slice(1,-1).has(node) or not chain.nodes.has(node) and movable.has(node):continue
		var gap:int=int(view.ring_city_gap) if view.sites.has(node) else int(view.ring_gap);var box:=Chains.Repair._node_rect(view,node).grow(radius+gap);box.size-=Vector2.ONE;result.append(integer_box(box))
	for edge:int in view.traces.size():
		if chain.edges.has(edge):continue
		var path:Array=view.traces[edge]
		for i:int in range(0,path.size()-2,2):result.append(integer_box(Rect2(Vector2(path[i],path[i+1]),Vector2.ZERO).expand(Vector2(path[i+2],path[i+3])).grow(radius+int(view.ring_trace_gap))))
	return result

static func integer_box(box:Rect2)->PackedInt32Array:return PackedInt32Array([ceili(box.position.x),ceili(box.position.y),floori(box.end.x),floori(box.end.y)])
static func subtract(rect:PackedInt32Array,hole:PackedInt32Array)->Array:
	var x0:int=maxi(rect[0],hole[0]);var y0:int=maxi(rect[1],hole[1]);var x1:int=mini(rect[2],hole[2]);var y1:int=mini(rect[3],hole[3])
	if x0>x1 or y0>y1:return [rect]
	var result:Array=[]
	if rect[1]<y0:result.append(PackedInt32Array([rect[0],rect[1],rect[2],y0-1]))
	if y1<rect[3]:result.append(PackedInt32Array([rect[0],y1+1,rect[2],rect[3]]))
	if rect[0]<x0:result.append(PackedInt32Array([rect[0],y0,x0-1,y1]))
	if x1<rect[2]:result.append(PackedInt32Array([x1+1,y0,rect[2],y1]))
	return result

static func projection(rects:Array,axis:int,lo:int,hi:int,cache:Dictionary)->Array:
	var key:=Vector3i(axis,lo,hi)
	if cache.has(key):return cache[key]
	var count_key:String="__queries_"+str(axis);var index_key:String="__index_"+str(axis)
	cache[count_key]=int(cache.get(count_key,0))+1
	if int(cache[count_key])==128 and rects.size()>32:cache[index_key]=ProjectionIndex.build(rects,axis)
	if cache.has(index_key):
		var indexed:Array=ProjectionIndex.query(cache[index_key],lo,hi);cache[key]=indexed;return indexed
	var intervals:Array=[]
	for rect:PackedInt32Array in rects:
		if rect[1-axis]<=hi and rect[3-axis]>=lo:intervals.append(Vector2i(rect[axis],rect[axis+2]))
	var result:Array=merged(intervals);cache[key]=result;return result
static func merged(intervals:Array)->Array:
	intervals.sort_custom(func(a,b):return a.x<b.x or a.x==b.x and a.y<b.y);var result:Array=[]
	for item:Vector2i in intervals:
		if result.is_empty() or item.x>result[-1].y+1:result.append(item)
		else:result[-1].y=maxi(result[-1].y,item.y)
	return result
static func intersection(a:Array,b:Array)->Array:
	var result:Array=[];var i:int=0;var j:int=0
	while i<a.size() and j<b.size():
		var lo:int=maxi(a[i].x,b[j].x);var hi:int=mini(a[i].y,b[j].y)
		if lo<=hi:result.append(Vector2i(lo,hi))
		if a[i].y<b[j].y:i+=1
		else:j+=1
	return result
static func complement(blocked:Array,lo:int,hi:int)->Array:
	var result:Array=[];var next:int=lo
	for item:Vector2i in blocked:
		if item.y<next:continue
		if item.x>hi:break
		if next<item.x:result.append(Vector2i(next,mini(hi,item.x-1)))
		next=maxi(next,item.y+1)
	if next<=hi:result.append(Vector2i(next,hi))
	return result
static func free_span(work:Dictionary,axis:int,pin:int,start:int,view:Dictionary)->Vector2i:
	var blocked:Array=projection(work.line_rects[axis],axis,pin,pin,work.line_cache);var frame:Array=view.frame_bounds;var lo:int=int(frame[axis]);var hi:int=int(frame[axis]+frame[axis+2]-1)
	for item:Vector2i in blocked:
		if item.y<start:lo=maxi(lo,item.y+1)
		elif item.x>start:hi=mini(hi,item.x-1);break
		else:return Vector2i(1,0)
	return Vector2i(lo,hi)
