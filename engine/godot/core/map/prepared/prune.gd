extends RefCounted
static func prune_body(source:Dictionary,kept:Array)->Dictionary:
	var result:Dictionary=source.duplicate(true);var ends:Array=[];var paths:Array=[]
	for id:String in result.rings.keys():
		if not kept.has(id.get_slice(":",1)):result.rings.erase(id);result.slots.erase(id)
	for i:int in result.trace_ends.size():
		var pair:Array=result.trace_ends[i];var present:bool=true
		for node:String in pair:present=present and (result.sites.has(node) or result.rings.has(node))
		if present:ends.append(pair);paths.append(result.traces[i])
	result.traces=paths;result.trace_ends=ends
	return result

