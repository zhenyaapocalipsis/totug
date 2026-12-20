extends RefCounted

## Left-right planarity test, including a combinatorial rotation system.
## Adapted from NetworkX's LRPlanarity implementation (BSD-3-Clause).
## Copyright (c) 2004-2026 NetworkX Developers: Aric Hagberg, Dan Schult,
## Pieter Swart. Full notice and terms: res://licenses/networkx.txt.

var adj:=[]
var directed:=[]
var ordered:=[]
var height:=PackedInt32Array()
var parent:=[]
var roots:=[]
var lowpt:={}
var lowpt2:={}
var depth:={}
var refs:={}
var sides:={}
var stack:=[]
var bottom:={}
var lowpt_edge:={}
var left_ref:={}
var right_ref:={}
var rotation:=[]
var leftmost:={}


static func check(count: int,edges: Array) -> Dictionary:
	return new()._run(count,edges)


func _run(count: int,edges: Array) -> Dictionary:
	height.resize(count);height.fill(-1);parent.resize(count);parent.fill(null)
	for i in count:adj.append([]);directed.append([]);ordered.append([]);rotation.append([])
	var unique:={}
	for pair in edges:
		var a:=int(pair[0]);var b:=int(pair[1])
		if a<0 or b<0 or a>=count or b>=count:return {"planar":false,"rotation":[]}
		if a==b:continue
		var key:=Vector2i(mini(a,b),maxi(a,b))
		if unique.has(key):continue
		unique[key]=true;adj[a].append(b);adj[b].append(a)
	if count>2 and unique.size()>3*count-6:return {"planar":false,"rotation":[]}
	for v in count:
		if height[v]<0:height[v]=0;roots.append(v);_orient(v)
	for v in count:
		ordered[v]=directed[v].duplicate();ordered[v].sort_custom(func(a,b):return depth[Vector2i(v,a)]<depth[Vector2i(v,b)] if depth[Vector2i(v,a)]!=depth[Vector2i(v,b)] else a<b)
	for v: int in roots:
		if not _test(v):return {"planar":false,"rotation":[]}
	for edge: Vector2i in depth:depth[edge]=_sign(edge)*int(depth[edge])
	for v in count:
		ordered[v]=directed[v].duplicate();ordered[v].sort_custom(func(a,b):return depth[Vector2i(v,a)]<depth[Vector2i(v,b)] if depth[Vector2i(v,a)]!=depth[Vector2i(v,b)] else a<b)
		var previous=null
		for w: int in ordered[v]:_half_edge(v,w,previous,false);previous=w
	for v: int in roots:_embed(v)
	return {"planar":true,"rotation":rotation}


func _orient(v: int) -> void:
	var e=parent[v]
	for w: int in adj[v]:
		var edge:=Vector2i(v,w)
		if depth.has(edge) or depth.has(Vector2i(w,v)):continue
		# Register orientation before recursion; depth is computed afterwards.
		depth[edge]=0;directed[v].append(w);lowpt[edge]=height[v];lowpt2[edge]=height[v]
		if height[w]<0:parent[w]=edge;height[w]=height[v]+1;_orient(w)
		else:lowpt[edge]=height[w]
		depth[edge]=2*int(lowpt[edge])+(1 if lowpt2[edge]<height[v] else 0)
		if e==null:continue
		if lowpt[edge]<lowpt[e]:lowpt2[e]=mini(lowpt[e],lowpt2[edge]);lowpt[e]=lowpt[edge]
		elif lowpt[edge]>lowpt[e]:lowpt2[e]=mini(lowpt2[e],lowpt[edge])
		else:lowpt2[e]=mini(lowpt2[e],lowpt2[edge])


func _test(v: int) -> bool:
	var e=parent[v]
	for w: int in ordered[v]:
		var edge:=Vector2i(v,w);bottom[edge]=stack.size()
		if parent[w]==edge:
			if not _test(w):return false
		else:
			lowpt_edge[edge]=edge;stack.append({"left":_interval(),"right":_interval(edge,edge)})
		if lowpt[edge]<height[v]:
			if w==ordered[v][0]:lowpt_edge[e]=lowpt_edge[edge]
			elif not _constraints(edge,e):return false
	if e!=null:_remove_back_edges(e)
	return true


func _constraints(edge: Vector2i,e: Vector2i) -> bool:
	var p:={"left":_interval(),"right":_interval()}
	while true:
		if stack.is_empty():return false
		var q: Dictionary=stack.pop_back()
		if not _empty(q.left):_swap(q)
		if not _empty(q.left):return false
		if lowpt[q.right.low]>lowpt[e]:
			if _empty(p.right):p.right=q.right.duplicate()
			else:refs[p.right.low]=q.right.high
			p.right.low=q.right.low
		else:refs[q.right.low]=lowpt_edge[e]
		if stack.size()==bottom[edge]:break
	while not stack.is_empty() and (_conflicting(stack[-1].left,edge) or _conflicting(stack[-1].right,edge)):
		var q: Dictionary=stack.pop_back()
		if _conflicting(q.right,edge):_swap(q)
		if _conflicting(q.right,edge):return false
		refs[p.right.low]=q.right.high
		if q.right.low!=null:p.right.low=q.right.low
		if _empty(p.left):p.left=q.left.duplicate()
		else:refs[p.left.low]=q.left.high
		p.left.low=q.left.low
	if not (_empty(p.left) and _empty(p.right)):stack.append(p)
	return true


func _remove_back_edges(e: Vector2i) -> void:
	var u:=e.x
	while not stack.is_empty() and _lowest(stack[-1])==height[u]:
		var p: Dictionary=stack.pop_back()
		if p.left.low!=null:sides[p.left.low]=-1
	if not stack.is_empty():
		var p: Dictionary=stack.pop_back()
		while p.left.high!=null and p.left.high.y==u:p.left.high=refs.get(p.left.high)
		if p.left.high==null and p.left.low!=null:refs[p.left.low]=p.right.low;sides[p.left.low]=-1;p.left.low=null
		while p.right.high!=null and p.right.high.y==u:p.right.high=refs.get(p.right.high)
		if p.right.high==null and p.right.low!=null:refs[p.right.low]=p.left.low;sides[p.right.low]=-1;p.right.low=null
		stack.append(p)
	if lowpt[e]<height[u]:
		var hl=stack[-1].left.high;var hr=stack[-1].right.high
		refs[e]=hl if hl!=null and (hr==null or lowpt[hl]>lowpt[hr]) else hr


func _embed(v: int) -> void:
	for w: int in ordered[v]:
		var edge:=Vector2i(v,w)
		if parent[w]==edge:
			_half_edge(w,v,leftmost.get(w),true);left_ref[v]=w;right_ref[v]=w;_embed(w)
		elif sides.get(edge,1)==1:_half_edge(w,v,right_ref[w],false)
		else:_half_edge(w,v,left_ref[w],true);left_ref[w]=v


func _sign(edge: Vector2i) -> int:
	if refs.get(edge)!=null:sides[edge]=int(sides.get(edge,1))*_sign(refs[edge]);refs[edge]=null
	return int(sides.get(edge,1))


func _half_edge(v: int,w: int,reference,before: bool) -> void:
	if rotation[v].is_empty():rotation[v].append(w);leftmost[v]=w;return
	var index: int=rotation[v].find(reference)
	assert(index>=0)
	rotation[v].insert(index if before else index+1,w)
	if before and reference==leftmost[v]:leftmost[v]=w


static func _interval(lo=null,hi=null) -> Dictionary:
	return {"low":lo,"high":hi}


static func _empty(interval: Dictionary) -> bool:
	return interval.low==null and interval.high==null


static func _swap(pair: Dictionary) -> void:
	var left: Dictionary=pair.left;pair.left=pair.right;pair.right=left


func _conflicting(interval: Dictionary,edge: Vector2i) -> bool:
	return not _empty(interval) and lowpt[interval.high]>lowpt[edge]


func _lowest(pair: Dictionary) -> int:
	if _empty(pair.left):return int(lowpt[pair.right.low])
	if _empty(pair.right):return int(lowpt[pair.left.low])
	return mini(lowpt[pair.left.low],lowpt[pair.right.low])
