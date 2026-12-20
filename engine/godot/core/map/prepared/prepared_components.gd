extends RefCounted

# Split one stored two-tile drawing into independent atomic amendments.
# No coordinates are calculated and no road is generated here. A moved
# native junction couples EVERY incident edge, including outside roads.
# If the stored option cannot supply those ends, that component is unusable.
static func partition(source:Dictionary,prepared:Dictionary)->Array:
	if prepared.is_empty() or source.sites!=prepared.sites or source.trace_ends!=prepared.trace_ends or not same_keys(source.rings,prepared.rings):return []
	var moving:Dictionary={};var pending:Dictionary={};var incident:Dictionary={}
	for node:String in source.rings:
		if not same_points(source.rings[node],prepared.rings[node]):moving[node]=true
	for edge:int in source.trace_ends.size():
		if not same_points(source.traces[edge],prepared.traces[edge]):pending[edge]=true
		for node:String in source.trace_ends[edge]:
			if not moving.has(node):continue
			if not incident.has(node):incident[node]=[]
			incident[node].append(edge);pending[edge]=true
	var result:Array=[]
	while not pending.is_empty():
		var queue:Array=[pending.keys()[0]];var edges:Array=[];var rings:Dictionary={};var seen:Dictionary={}
		while not queue.is_empty():
			var edge:int=int(queue.pop_back())
			if seen.has(edge):continue
			seen[edge]=true;pending.erase(edge);edges.append(edge)
			for node:String in source.trace_ends[edge]:
				if not moving.has(node):continue
				rings[node]=prepared.rings[node]
				queue.append_array(incident[node])
		var complete:bool=true
		for node:String in rings:
			for edge:int in incident[node]:
				var path:Array=prepared.traces[edge]
				if path.size()<4:complete=false;break
				var index:int=0 if source.trace_ends[edge][0]==node else path.size()-2
				if not same_points([path[index],path[index+1]],rings[node]):complete=false;break
			if not complete:break
		if complete:
			var paths:Dictionary={}
			for edge:int in edges:paths[edge]=prepared.traces[edge]
			result.append({"rings":rings,"traces":paths})
	return result

static func same_points(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	for i:int in a.size():
		if float(a[i])!=float(b[i]):return false
	return true

static func same_keys(a:Dictionary,b:Dictionary)->bool:
	var aa:Array=a.keys();var bb:Array=b.keys();aa.sort();bb.sort();return aa==bb

static func apply(source:Dictionary,component:Dictionary)->Dictionary:
	var result:Dictionary=source.duplicate(true)
	for node:String in component.rings:
		var point:Array=component.rings[node];result.rings[node]=point.duplicate();result.slots[node].x=point[0];result.slots[node].y=point[1]
	for edge:int in component.traces:result.traces[edge]=component.traces[edge].duplicate()
	return result
