extends RefCounted
const Core=preload("res://core/map/constructor/module_geometry.gd")
const Router=Core.Router
const HALO:=16

## Normal entry windows are certified against actual internal bodies and
## strokes. A cell border is not a physical wall: leads may enter its halo.
## Only the role's real board sides clip that halo. No window is a claim
## that the complete external connection or a bundle of exits is routable.
static func prepare(module:Dictionary)->Dictionary:
	var halo:int=int(module.get("marker_halo",HALO));var s:Dictionary=halo_view(module);var delta:=Vector2i(halo,halo);var f:Array=s.frame_bounds;var bounds:=Rect2i(f[0],f[1],f[2],f[3])
	var xs:Dictionary={};var ys:Dictionary={};var obstacles:Array=[]
	for x:int in range(bounds.position.x,bounds.end.x):xs[x]=true
	for y:int in range(bounds.position.y,bounds.end.y):ys[y]=true
	for id:String in s.sites.keys()+s.rings.keys():
		var r:Rect2i=Router.Visibility._box(s,id);var gap:int=2
		obstacles.append([id,r.position-Vector2i.ONE*gap,r.end-Vector2i.ONE+Vector2i.ONE*gap])
	for edge:int in s.traces.size():
		var path:Array=s.traces[edge]
		for k:int in range(0,path.size()-2,2):
			var a:=Vector2i(path[k],path[k+1]);var b:=Vector2i(path[k+2],path[k+3]);var lo:=a.min(b);var hi:=a.max(b)
			obstacles.append(["@edge"+str(edge),lo-Vector2i(2,2),hi+Vector2i(2,2),s.trace_ends[edge],lo,hi,a.x==b.x])
	var by_node:Dictionary={}
	for id:String in module.external_port_nodes.values():
		if by_node.has(id):continue
		if not s.sites.has(id) and not s.rings.has(id):continue
		var used:=0
		if s.rings.has(id):
			for edge:int in s.trace_ends.size():
				if s.trace_ends[edge].has(id):
					var side:int=Router.Quality.ring_exit_side(s,edge,id)
					if side>=0:used|=1<<side
		var gates:Array=Router.Visibility._gates(s,id,xs,ys,bounds,obstacles,{}, {id:used},false)
		var windows:Array=[]
		for side:int in 4:
			var on_side:Array=gates.filter(func(gate):return gate[2]==side);var across:int=1-side%2
			on_side.sort_custom(func(a,b):return a[0][across]<b[0][across])
			for gate:Array in on_side:
				var pin:Vector2i=gate[0]-delta;var lead:Vector2i=gate[1]-delta
				if not windows.is_empty() and windows[-1].side==side and windows[-1].last+1==pin[across]:windows[-1].last=pin[across]
				else:windows.append({"side":side,"across":across,"first":pin[across],"last":pin[across],"pin_along":pin[side%2],"lead_along":lead[side%2]})
		by_node[id]={"windows":windows,"internal_sides":used,"normal_lead_certified":not windows.is_empty()}
	var sliders:Dictionary={};var attachments:Dictionary={}
	for id:String in by_node:
		if not module.rings.has(id):continue
		var incident:Array=[]
		for edge:int in module.trace_ends.size():
			if module.trace_ends[edge].has(id):incident.append(edge)
		if incident.size()!=1:continue
		var pair:Array=module.trace_ends[incident[0]];var neighbour:String=pair[1] if pair[0]==id else pair[0]
		if module.sites.has(neighbour):attachments[id]={"edge":incident[0],"city":neighbour,"normal_faces":[0,1,2,3],"requires_instance_audit":true,"marker_may_leave_cell":true}
		var inward:int=Router.Quality.ring_exit_side(module,incident[0],id)
		if inward<0:continue
		var direction:Vector2i=Router.Visibility.DIRECTIONS[(inward+2)%4];var axis:int=inward%2;var at:Array=module.rings[id];var extent:int=Core.WIDTH if axis==0 else Core.HEIGHT
		var maximum:int=extent-7-int(at[axis]) if direction[axis]>0 else int(at[axis])-6
		sliders[id]={"edge":incident[0],"origin":at.duplicate(),"direction":[direction.x,direction.y],"max_extension":maximum,"requires_instance_audit":true}
	return {"schema":1,"role":module.module_role,"nodes":by_node,"sliders":sliders,"attachments":attachments,"ports":module.external_port_nodes.duplicate(true),"normal_leads_prepared":true,"complete_exit_bundle_certified":false,"external_connections_certified":false,"pixel_metrics":{"city_corner_gap":2,"passing_gap":2,"city_lead":Router.Quality.TraceGeometry.CITY_BEND_LEAD,"ring_lead":Router.Quality.TraceGeometry.RING_BEND_LEAD}}

static func halo_view(module:Dictionary)->Dictionary:
	var halo:int=int(module.get("marker_halo",HALO));var s:Dictionary=module.duplicate(true);var delta:=Vector2i(halo,halo)
	for id:String in s.sites:Core.Zones.translate_frame(s,id,delta)
	for id:String in s.rings:
		s.rings[id]=[s.rings[id][0]+halo,s.rings[id][1]+halo];s.slots[id].x=s.rings[id][0];s.slots[id].y=s.rings[id][1]
	for path:Array in s.traces:
		for k:int in range(0,path.size(),2):path[k]+=halo;path[k+1]+=halo
	var role:String=module.module_role;var bounds:=Rect2i(0,0,Core.WIDTH+2*halo,Core.HEIGHT+2*halo)
	if role.contains("left"):bounds.position.x+=halo;bounds.size.x-=halo
	if role.contains("right"):bounds.size.x-=halo
	if role.contains("top"):bounds.position.y+=halo;bounds.size.y-=halo
	if role.contains("bottom"):bounds.size.y-=halo
	s.size=[Core.WIDTH+2*halo,Core.HEIGHT+2*halo];s.frame_bounds=[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y];s.edge_snap=0
	return s

static func contains_pin(contract:Dictionary,id:String,side:int,pin:Vector2i)->bool:
	for window:Dictionary in contract.nodes.get(id,{}).get("windows",[]):
		if window.side==side and pin[window.across]>=window.first and pin[window.across]<=window.last:return true
	return false

## Intersect prepared pin windows with all actual neighbouring obstacles.
## Unlike local certification, this is a necessary assembly condition.
static func available(s:Dictionary,nodes:Dictionary)->Dictionary:
	var f:Array=s.frame_bounds;var frame:=Rect2i(f[0],f[1],f[2],f[3]);var obstacles:Array=[]
	for id:String in s.sites.keys()+s.rings.keys():
		var r:Rect2i=Router.Visibility._box(s,id);obstacles.append([id,r.position-Vector2i(2,2),r.end+Vector2i(1,1)])
	for edge:int in s.traces.size():
		var path:Array=s.traces[edge]
		for k:int in range(0,path.size()-2,2):
			var a:=Vector2i(path[k],path[k+1]);var b:=Vector2i(path[k+2],path[k+3]);var lo:=a.min(b);var hi:=a.max(b)
			obstacles.append(["@edge"+str(edge),lo-Vector2i(2,2),hi+Vector2i(2,2),s.trace_ends[edge],lo,hi,a.x==b.x])
	var result:Dictionary={}
	for id:String in nodes:
		if not s.sites.has(id) and not s.rings.has(id):continue
		var xs:Dictionary={};var ys:Dictionary={};var used:=0
		for window:Dictionary in nodes[id].windows:
			for pin:int in range(int(window.first),int(window.last)+1):
				if int(window.across)==0:xs[pin]=true
				else:ys[pin]=true
		if s.rings.has(id):
			for edge:int in s.trace_ends.size():
				if s.trace_ends[edge].has(id):
					var side:int=Router.Quality.ring_exit_side(s,edge,id)
					if side>=0:used|=1<<side
		var gates:Array=Router.Visibility._gates(s,id,xs,ys,frame,obstacles,{}, {id:used},false);var windows:Array=[]
		for side:int in 4:
			var across:int=1-side%2;var values:Array=gates.filter(func(gate):return gate[2]==side and contains_pin({"nodes":nodes},id,side,gate[0]));values.sort_custom(func(a,b):return a[0][across]<b[0][across])
			for gate:Array in values:
				var pin:Vector2i=gate[0];var lead:Vector2i=gate[1]
				if not windows.is_empty() and windows[-1].side==side and windows[-1].last+1==pin[across]:windows[-1].last=pin[across]
				else:windows.append({"side":side,"across":across,"first":pin[across],"last":pin[across],"pin_along":pin[side%2],"lead_along":lead[side%2]})
		result[id]={"windows":windows,"internal_sides":used}
	return result
