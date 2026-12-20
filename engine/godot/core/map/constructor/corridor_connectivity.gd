extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")

## Necessary global routability test. Decompose free space into rectangular
## cells, flood the compressed grid, then check every remaining endpoint
## pair. Passing ignores turn cost and parallel clearance, hence this can
## only prune a disconnected route, never claim that a route is solved.
static func compatible(s:Dictionary,remaining:Array,ends:Array,available:Dictionary,until:int,diagnostics:Dictionary={},short_direct:Callable=Callable())->bool:
	var frame:Array=s.frame_bounds;var bounds:=Rect2i(frame[0],frame[1],frame[2],frame[3]);var xs:Dictionary={bounds.position.x:true,bounds.end.x:true};var ys:Dictionary={bounds.position.y:true,bounds.end.y:true};var obstacles:Array=[]
	for id:String in s.sites.keys()+s.rings.keys():
		var r:Rect2=Router.Chains.Repair._node_rect(s,id);obstacles.append(Rect2i(r.position,r.size).grow(2).intersection(bounds))
	for path:Array in s.traces:
		for k:int in range(0,path.size()-2,2):
			var a:=Vector2i(path[k],path[k+1]);var b:=Vector2i(path[k+2],path[k+3]);obstacles.append(Rect2i(a.min(b),a.max(b)-a.min(b)+Vector2i.ONE).intersection(bounds))
	for r:Rect2i in obstacles:
		if not r.has_area():continue
		xs[r.position.x]=true;xs[r.end.x]=true;ys[r.position.y]=true;ys[r.end.y]=true
	var xx:Array=xs.keys();var yy:Array=ys.keys();xx.sort();yy.sort();var width:int=xx.size()-1;var height:int=yy.size()-1;var mask:=Image.create(width,height,false,Image.FORMAT_L8);mask.fill(Color.BLACK)
	for r:Rect2i in obstacles:
		if not r.has_area():continue
		var x0:int=xx.bsearch(r.position.x);var y0:int=yy.bsearch(r.position.y);mask.fill_rect(Rect2i(x0,y0,xx.bsearch(r.end.x)-x0,yy.bsearch(r.end.y)-y0),Color.WHITE)
	var data:PackedByteArray=mask.get_data();var labels:Array=[];labels.resize(width*height);labels.fill(-1);var component:=0
	for cell:int in labels.size():
		if data[cell]!=0 or labels[cell]>=0:continue
		var queue:Array=[cell];var head:=0;labels[cell]=component
		while head<queue.size():
			if head%512==0 and Time.get_ticks_msec()>=until:return true
			var at:int=queue[head];head+=1;var x:int=at%width;var y:int=at/width
			for next:int in [at-1 if x>0 else -1,at+1 if x+1<width else -1,at-width if y>0 else -1,at+width if y+1<height else -1]:
				if next<0 or data[next]!=0 or labels[next]>=0:continue
				labels[next]=component;queue.append(next)
		component+=1
	if component<=1:return true
	var regions:Dictionary={}
	for id:String in available:
		var values:Dictionary={}
		for window:Dictionary in available[id].windows:
			var axis:int=int(window.side)%2;var across:int=1-axis
			for pin:int in range(int(window.first),int(window.last)+1):
				var p:=Vector2i.ZERO;p[axis]=int(window.lead_along);p[across]=pin
				if not bounds.has_point(p):continue
				var x:int=xx.bsearch(p.x+1)-1;var y:int=yy.bsearch(p.y+1)-1
				if x>=0 and x<width and y>=0 and y<height and labels[y*width+x]>=0:values[labels[y*width+x]]=true
		regions[id]=values
	for edge:int in remaining:
		var pair:Array=ends[edge]
		if not regions.has(pair[0]) or not regions.has(pair[1]):continue
		# Empty gate sets are handled by the short-direct-edge exception in
		# the caller; this test deliberately does not overrule that proof.
		if regions[pair[0]].is_empty() or regions[pair[1]].is_empty():continue
		if not regions[pair[0]].keys().any(func(region):return regions[pair[1]].has(region)):
			# The direct-road proof is an exception to DISCONNECTION, not a
			# prerequisite for already connected terminals. Calling its full
			# marker-placement/geometry solver for every remaining road made
			# one cheap connectivity check rebuild almost the whole board.
			if short_direct.is_valid() and short_direct.call(s,pair,edge):continue
			if not diagnostics.has("conflicts"):diagnostics.conflicts=[]
			diagnostics.conflicts.append({"edge":edge,"nodes":pair,"regions":[regions[pair[0]].keys(),regions[pair[1]].keys()]})
			if not diagnostics.has("edge"):diagnostics.edge=edge;diagnostics.nodes=pair;diagnostics.regions=[regions[pair[0]].keys(),regions[pair[1]].keys()]
	return not diagnostics.has("conflicts")
