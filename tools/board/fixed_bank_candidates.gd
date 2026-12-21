extends RefCounted
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=Builder.Prepared
const ROOT="res://../../tools/board/fixtures/"

# Only reorder/reverse existing native edges. No coordinates or connections
# are added, removed or changed by this compatibility conversion.
static func canonical(source:Dictionary,state:GameState)->Dictionary:
	var reference:Dictionary=Prepared.new().seed_drawing(state,true)
	var indices:Dictionary={}
	for edge:int in source.trace_ends.size():
		var pair:Array=source.trace_ends[edge].duplicate();pair.sort();var key:String=JSON.stringify(pair)
		if not indices.has(key):indices[key]=[]
		indices[key].append(edge)
	var paths:Array=[]
	for ends:Array in reference.trace_ends:
		var pair:Array=ends.duplicate();pair.sort();var key:String=JSON.stringify(pair)
		if not indices.has(key) or indices[key].is_empty():return {}
		var edge:int=int(indices[key].pop_front());var path:Array=source.traces[edge].duplicate()
		if source.trace_ends[edge][0]!=ends[0]:path=Prepared.Search.Chains.Repair._reverse_path(path)
		paths.append(path)
	if indices.values().any(func(edges):return not edges.is_empty()):return {}
	var result:Dictionary=source.duplicate(true);result.trace_ends=reference.trace_ends.duplicate(true);result.traces=paths
	return result

static func controls(epoch:String,cancelled:Callable,center_filter:String="")->Dictionary:
	var result:Dictionary={}
	for folder:String in ["tensor_runtime","independent_tensor_holdout"]:
		for name:String in DirAccess.get_files_at(ProjectSettings.globalize_path(ROOT+folder)):
			if cancelled.call():return result
			if not name.begins_with("4_") or not name.ends_with(".json"):continue
			var seed_value:int=int(name.trim_prefix("4_").trim_suffix(".json"))
			var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
			if center_filter!="" and state.layout.hex_by_slot.get("a","")!=center_filter:continue
			var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+folder+"/"+name))
			var drawing:Dictionary=canonical(source,state)
			if drawing.is_empty() or not Builder.validate(state,drawing):continue
			result[seed_value]=Builder.entry_for(state,drawing,epoch)
	return result
