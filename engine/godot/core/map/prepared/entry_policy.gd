extends RefCounted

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
