extends RefCounted

# In a plane tree, branches reaching the room boundary have the same
# cyclic order at a junction and on that boundary. Injective cardinal
# faces alone do not preserve this order. Internal branches without a
# boundary terminal can occupy any remaining face.
static func cyclic_equal(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	if a.is_empty():return true
	for offset:int in b.size():
		var equal:bool=true
		for i:int in a.size():
			if a[i]!=b[(i+offset)%b.size()]:equal=false;break
		if equal:return true
	return false

static func tables(source:Dictionary)->Dictionary:
	var ranks:Dictionary=source.get("prefab_boundary_order",{}).duplicate();var adjacency:Dictionary={};var incident:Dictionary={}
	if ranks.is_empty():return {}
	for edge:int in source.trace_ends.size():
		var ends:Array=source.trace_ends[edge]
		if ends.size()!=2:continue
		var a:String=ends[0];var b:String=ends[1]
		if not a.begins_with("a:") and not b.begins_with("a:"):continue
		if not a.begins_with("a:"):a="@"+str(edge)
		if not b.begins_with("a:"):b="@"+str(edge)
		for pair:Array in [[a,b],[b,a]]:
			if not adjacency.has(pair[0]):adjacency[pair[0]]=[];incident[pair[0]]=[]
			adjacency[pair[0]].append(pair[1]);incident[pair[0]].append(edge)
	# A frame pinned to the outside edge is a boundary anchor too. A road
	# cannot pass behind it. Treating this city as a floating internal leaf
	# admitted reversed junction rotations which could never be routed.
	var bounds:Array=source.get("prefab_owned_region",[])
	if bounds.size()==4:
		var left:float=bounds[0];var top:float=bounds[1];var right:float=left+bounds[2];var bottom:float=top+bounds[3]
		for node:String in source.sites:
			if not node.begins_with("a:") or not adjacency.has(node):continue
			var r:Array=source.sites[node].rect;var rank:float=-1
			if is_equal_approx(r[1],top):rank=r[0]+r[2]*0.5-left
			elif is_equal_approx(r[0]+r[2],right):rank=bounds[2]+r[1]+r[3]*0.5-top
			elif is_equal_approx(r[1]+r[3],bottom):rank=bounds[2]+bounds[3]+right-r[0]-r[2]*0.5
			elif is_equal_approx(r[0],left):rank=2*bounds[2]+bounds[3]+bottom-r[1]-r[3]*0.5
			if rank<0:continue
			var pin:String="@pin:"+node;adjacency[node].append(pin);adjacency[pin]=[node];ranks[pin.trim_prefix("@")]=rank
	var result:Dictionary={}
	for node:String in source.rings:
		var edges:Array=incident.get(node,[])
		if edges.size()<3 or edges.size()>4:continue
		var owner:Dictionary={};var boundary:Array=[];var cyclic_graph:bool=false
		for index:int in edges.size():
			var pending:Array=[adjacency[node][index]];var visited:Dictionary={node:true}
			while not pending.is_empty():
				var current:String=pending.pop_back()
				if visited.has(current):continue
				visited[current]=true
				if owner.has(current) and owner[current]!=index:cyclic_graph=true
				owner[current]=index
				if current.begins_with("@") and ranks.has(current.trim_prefix("@")):boundary.append([float(ranks[current.trim_prefix("@")]),edges[index]])
				for next:String in adjacency.get(current,[]):
					if not visited.has(next):pending.append(next)
		if cyclic_graph:continue # Not a separating tree junction.
		boundary.sort_custom(func(a,b):return a[0]<b[0]);var expected:Array=[]
		for item:Array in boundary:
			if expected.is_empty() or expected[-1]!=item[1]:expected.append(item[1])
		if expected.size()>1 and expected[0]==expected[-1]:expected.pop_back()
		var seen:Dictionary={};var interleaved:bool=false
		for edge:int in expected:
			if seen.has(edge):interleaved=true
			seen[edge]=true
		if interleaved or expected.size()<3:continue
		var allowed:Array=[]
		permutations(edges,0,{},[],expected,allowed)
		result[node]={"edges":edges,"expected":expected,"allowed":allowed}
	return result

static func permutations(edges:Array,index:int,mapping:Dictionary,used:Array,expected:Array,allowed:Array)->void:
	if index==edges.size():
		var actual:Array=expected.duplicate();actual.sort_custom(func(a,b):return mapping[a]<mapping[b])
		if cyclic_equal(actual,expected):allowed.append(mapping.duplicate())
		return
	for face:int in 4:
		if used.has(face):continue
		mapping[edges[index]]=face;used.append(face);permutations(edges,index+1,mapping,used,expected,allowed);used.pop_back()
	mapping.erase(edges[index])

static func matches(pattern:Dictionary,allowed:Dictionary)->bool:
	for edge:int in pattern:
		if int(allowed.get(edge,-1))!=int(pattern[edge]):return false
	return true

static func reduce(domains:Array,tables_by_node:Dictionary,groups:Dictionary,pattern:Callable)->Dictionary:
	var active:Array=domains.duplicate(true);var changed:bool=true;var removed:int=0
	while changed:
		changed=false
		for node:String in tables_by_node:
			var involved:Array=groups.get(node,[]);var possible:Array=[]
			for allowed:Dictionary in tables_by_node[node].allowed:
				var supported:bool=true
				for group:int in involved:
					if not active[group].any(func(value):return matches(pattern.call(group,value,node),allowed)):supported=false;break
				if supported:possible.append(allowed)
			if possible.is_empty():return {"empty":true,"domains":active,"node":node,"removed":removed}
			for group:int in involved:
				var kept:Array=active[group].filter(func(value):return possible.any(func(allowed):return matches(pattern.call(group,value,node),allowed)))
				if kept.size()!=active[group].size():removed+=active[group].size()-kept.size();active[group]=kept;changed=true
	return {"empty":false,"domains":active,"removed":removed}
