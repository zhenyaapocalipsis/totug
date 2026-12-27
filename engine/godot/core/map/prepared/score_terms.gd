extends RefCounted
const Rules=preload("res://core/map/prepared/drawing_rules.gd")
const Router=Rules.Router
const Geometry=Router.Quality.TraceGeometry
static var edges:Dictionary={}
static var roads:Dictionary={}
static var graph_key:String=""
static var graph_roads:Array=[]

# Exact additive terms of the existing score. Store computations for an
# unchanged road, including every foreign entry guard that can touch its
# corner cuts. No candidate, ranking or validity rule is changed here.
static func score(view:Dictionary,native:bool=false)->Array:
	if not view.ports.is_empty():return Router.System.score(view) if native else Rules.score(view)
	var radius:=Geometry.Metrics.drawing_radius(view)
	var topology:String=JSON.stringify([view.sites.keys(),view.rings.keys(),view.trace_ends])
	if topology!=graph_key:graph_key=topology;graph_roads=Router.Chains.chains(view)
	var entries:int=0;var faces:Dictionary={}
	for edge:int in view.traces.size():
		var bodies:Array=[]
		for node:String in view.trace_ends[edge]:bodies.append([node,view.sites[node].rect if view.sites.has(node) else view.rings.get(node,[]),node in view.get("short_diagonal_ring_nodes",[])])
		var key:String=JSON.stringify([view.traces[edge],bodies,view.get("city_corner_gap",2),radius])
		if not edges.has(key):
			if edges.size()>8192:edges.clear()
			var points:=PackedVector2Array();var flat:Array=view.traces[edge]
			for k:int in range(0,flat.size(),2):points.append(Vector2(flat[k],flat[k+1]))
			var painted:Dictionary=view.duplicate(false);painted.traces=view.traces.duplicate();painted.traces[edge]=Geometry.raster_path(Geometry.rounded(points))
			var terms:Array=[]
			for node:String in view.trace_ends[edge]:
				if view.sites.has(node):terms.append([node,"city",Router.Quality.city_exit_side(painted,edge,node)])
				elif view.rings.has(node):terms.append([node,"ring",Router.Quality.ring_exit_side(painted,edge,node)])
			edges[key]=terms
		for term:Array in edges[key]:
			if term[1]=="city":
				if int(term[2])<0:entries+=1
			else:
				var node:String=term[0];var side:int=int(term[2])
				if not faces.has(node):faces[node]={}
				if side<0 or faces[node].has(side):entries+=1
				else:faces[node][side]=true
	for node:String in faces:
		var diagonals:int=0
		for face:int in faces[node]:
			if face>=4:diagonals+=1
		if diagonals>1:entries+=1
	var guards:Array=Geometry.entry_guards(view);var leads:int=0;var missing:int=0;var turns:int=0;var length:float=0.0
	for chain:Dictionary in graph_roads:
		var paths:Array=[];var nodes:Array=[];var bounds:Rect2;var initialized:bool=false
		for edge:int in chain.edges:
			paths.append([view.trace_ends[edge],view.traces[edge]])
			var flat:Array=view.traces[edge]
			for k:int in range(0,flat.size(),2):
				var p:=Vector2(flat[k],flat[k+1])
				if not initialized:bounds=Rect2(p,Vector2.ZERO);initialized=true
				else:bounds=bounds.expand(p)
		for node:String in chain.nodes:nodes.append([node,view.sites[node].rect if view.sites.has(node) else view.rings.get(node,[]),node in view.get("short_diagonal_ring_nodes",[])])
		var near:Array=guards.filter(func(box):return box.intersects(bounds.grow(1.0)))
		var key:String=JSON.stringify([paths,nodes,near,radius])
		if not roads.has(key):
			if roads.size()>8192:roads.clear()
			var local:Array=Rules.local_score(view,chain);var raw_missing:int=0
			var path:Array=Router.System.Cleanup._chain_visible_path(view,chain);var count:int=maxi(0,path.size()/2-2);var markers:int=0;var covered:int=0
			for node:String in chain.nodes.slice(1,-1):
				if not view.rings.has(node):continue
				markers+=1
				for k:int in range(2,path.size()-2,2):
					if Vector2(view.rings[node][0],view.rings[node][1])==Vector2(path[k],path[k+1]):covered+=1
			raw_missing=mini(count,markers)-covered
			roads[key]=[Router.System.Entries.style_issues(view,chain),local,raw_missing]
		var terms:Array=roads[key];leads+=int(terms[0]);missing+=int(terms[2]) if native else int(terms[1][0]);turns+=int(terms[1][1]);length+=float(terms[1][2])
	return [entries,leads,missing,turns,length]
