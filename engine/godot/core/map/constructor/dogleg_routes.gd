extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")
const Rotation=preload("res://core/map/constructor/rotation_windows.gd")

## Finite three-bend normal-entry family. Enumerate critical obstacle
## offsets on the two endpoint rays before spending time in an A* lattice.
## Every accepted route still reconstructs/audits the whole ordered chain.
static func route(s:Dictionary,chain:Dictionary,windows:Dictionary,accept:Callable,until:int)->void:
	var f:Array=s.frame_bounds;var coordinates:Array=[{int(f[0]):true,int(f[0]+f[2]-1):true},{int(f[1]):true,int(f[1]+f[3]-1):true}]
	for id:String in s.sites.keys()+s.rings.keys():
		if chain.nodes.slice(1,-1).has(id):continue
		var r:Rect2=Router.Chains.Repair._node_rect(s,id)
		for axis:int in 2:
			for gap:int in [3,10,11,17]:coordinates[axis][roundi(r.position[axis])-gap]=true;coordinates[axis][roundi(r.end[axis])+gap-1]=true
	for edge:int in s.traces.size():
		if chain.edges.has(edge):continue
		for k:int in range(0,s.traces[edge].size(),2):
			for axis:int in 2:
				for gap:int in [3,9]:coordinates[axis][roundi(s.traces[edge][k+axis])-gap]=true;coordinates[axis][roundi(s.traces[edge][k+axis])+gap]=true
	var ends:Array=[]
	for end:int in 2:
		var id:String=chain.nodes[0] if end==0 else chain.nodes[-1];var gates:Array=[];var other:String=chain.nodes[-1] if end==0 else chain.nodes[0];var centre:Vector2=Router.Chains.Repair._node_rect(s,other).get_center()
		for window:Dictionary in windows[id].windows:
			var across:int=int(window.across);var axis:int=int(window.side)%2;var values:Dictionary={int(window.first):true,int(window.last):true,floori((window.first+window.last)*0.5):true,clampi(roundi(centre[across]),int(window.first),int(window.last)):true}
			for value:int in values:
				var p:=Vector2i.ZERO;p[across]=value;p[axis]=int(window.pin_along);gates.append({"pin":p,"side":int(window.side),"lead":int(window.lead_along)})
		ends.append(gates)
	var obstacles:Array=Router.Chains._corridor_obstacles(s,chain,true);var options:Array=[];var seen:Dictionary={};var generation_until:int=Time.get_ticks_msec()+maxi(1,(until-Time.get_ticks_msec())/2)
	for first:Dictionary in ends[0]:
		for last:Dictionary in ends[1]:
			if Time.get_ticks_msec()>=generation_until:break
			var axis:int=int(first.side)%2
			if axis==int(last.side)%2:continue
			var across:int=1-axis;var a:Vector2i=first.pin;var b:Vector2i=last.pin;var start_span:Vector2=Router.Chains._free_span(obstacles,axis,a[across],a[axis]);var finish_span:Vector2=Router.Chains._free_span(obstacles,across,b[axis],b[across]);var xx:Array=[];var yy:Array=[]
			for lane:int in coordinates[axis]:
				if lane>=f[axis] and lane<f[axis]+f[axis+2] and lane>=start_span.x and lane<=start_span.y and (lane>=first.lead if first.side<2 else lane<=first.lead):xx.append(lane)
			for lane:int in coordinates[across]:
				if lane>=f[across] and lane<f[across]+f[across+2] and lane>=finish_span.x and lane<=finish_span.y and (lane>=last.lead if last.side<2 else lane<=last.lead):yy.append(lane)
			xx.sort_custom(func(x,y):return absi(x-b[axis])<absi(y-b[axis]));yy.sort_custom(func(x,y):return absi(x-a[across])<absi(y-a[across]))
			for x:int in xx:
				if Time.get_ticks_msec()>=generation_until:break
				for y:int in yy:
					if Time.get_ticks_msec()>=generation_until:break
					var one:=a;one[axis]=x;var two:=one;two[across]=y;var three:=b;three[across]=y;var path:Array=Router.Chains.Repair._simplify_path([a.x,a.y,one.x,one.y,two.x,two.y,three.x,three.y,b.x,b.y]);var key:String=JSON.stringify(path)
					if seen.has(key):continue
					seen[key]=true
					if not Router.Chains._has_capacity(s,chain,path,true) or not Router.Chains._polyline_clear(s,chain,path,true):continue
					options.append({"path":path,"cost":Router.Chains._length(path)})
	options.sort_custom(func(a,b):return a.cost<b.cost)
	var masks:Dictionary={}
	for option:Dictionary in options:
		if Time.get_ticks_msec()>=until:break
		var candidate:Dictionary=Router.Chains._place_path(s,chain,option.path,true,masks,true,true,func():return Time.get_ticks_msec()>=until)
		if not candidate.is_empty() and accept.call(candidate):return
