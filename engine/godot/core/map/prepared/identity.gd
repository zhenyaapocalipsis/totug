extends RefCounted
const Key=preload("res://core/map/prepared/compose.gd")
static func identity_entry_issues(view:Dictionary)->Array:
	var degree:Dictionary={};var diagonal_count:Dictionary={};var issues:Array=[]
	for ends:Array in view.trace_ends:
		for node:String in ends:degree[node]=int(degree.get(node,0))+1
	for edge:int in view.trace_ends.size():
		var ends:Array=view.trace_ends[edge];var path:Array=view.traces[edge]
		if ends.size()!=2 or path.size()<4:continue
		for at:int in 2:
			var node:String=ends[at]
			if not view.rings.has(node):continue
			var p:Array=view.rings[node];var oriented:Array=path if at==0 else Key.reverse(path)
			for k:int in range(2,oriented.size(),2):
				if oriented[k]==p[0] and oriented[k+1]==p[1]:continue
				if oriented[k]!=p[0] and oriented[k+1]!=p[1]:
					diagonal_count[node]=int(diagonal_count.get(node,0))+1
					var local:String=node.get_slice(":",node.get_slice_count(":")-1)
					var suffix:String=local.trim_prefix("C8_route")
					var native_c8:bool=local.begins_with("C8_route") and not suffix.is_empty() and suffix.is_valid_int() and suffix.to_int()>=0
					if not native_c8 or int(degree[node])!=5 or not node in view.get("short_diagonal_ring_nodes",[]):
						issues.append(["diagonal_requires_native_C8_degree_five",node,edge])
				break
	for node:String in diagonal_count:
		if int(diagonal_count[node])>1:issues.append(["multiple_diagonal_C8_entries",node])
	return issues
