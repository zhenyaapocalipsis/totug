extends SceneTree
## Read-only comparison with the retained control corpus; no board publication.
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=preload("res://core/map/prepared/constructor.gd")
const ROOT="res://../../tools/board/"

func canonical_order(source:Dictionary,state:GameState)->Dictionary:
	var reference:Dictionary=Prepared.new().seed_drawing(state,true)
	var indices:Dictionary={}
	for edge:int in source.trace_ends.size():
		var pair:Array=source.trace_ends[edge].duplicate();pair.sort()
		var key:String=JSON.stringify(pair)
		if not indices.has(key):indices[key]=[]
		indices[key].append(edge)
	var paths:Array=[]
	for ends:Array in reference.trace_ends:
		var pair:Array=ends.duplicate();pair.sort();var key:String=JSON.stringify(pair)
		if not indices.has(key) or indices[key].is_empty():return {}
		var edge:int=int(indices[key].pop_front())
		var path:Array=source.traces[edge].duplicate()
		if source.trace_ends[edge][0]!=ends[0]:path=Prepared.Search.Chains.Repair._reverse_path(path)
		paths.append(path)
	if indices.values().any(func(edges):return not edges.is_empty()):return {}
	var result:Dictionary=source.duplicate(true);result.trace_ends=reference.trace_ends.duplicate(true);result.traces=paths
	return result

func move_ring(drawing:Dictionary,node:String,point:Array):
	drawing.rings[node]=point;drawing.slots[node].x=point[0];drawing.slots[node].y=point[1]
	for edge:int in drawing.trace_ends.size():
		var ends:Array=drawing.trace_ends[edge]
		if ends[0]==node:drawing.traces[edge][0]=point[0];drawing.traces[edge][1]=point[1]
		if ends[-1]==node:drawing.traces[edge][-2]=point[0];drawing.traces[edge][-1]=point[1]

func counterexample(seed_value:int)->Dictionary:
	var entry:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"fixtures/shortcuts/4_"+str(seed_value)+".json"))
	var source:Dictionary=entry.schematic;var trial:Dictionary=source.duplicate(true)
	if seed_value==2026122130:
		move_ring(trial,"corner240:B6_route0",[36,108])
		trial.traces[78]=[36,108,84,108,84,156,60,156]
	else:
		move_ring(trial,"corner60:B6_route3",[519,204])
		trial.traces[79]=[441,204,519,204]
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
	var valid:bool=Builder.validate(state,trial)
	var report:Dictionary={"seed":seed_value,"before":Prepared.Strict.Rules.score(source),"after":Prepared.Strict.Rules.score(trial),"valid":valid,"improvement":Prepared.Search.System.better(Prepared.Strict.Rules.score(trial),Prepared.Strict.Rules.score(source))}
	if not valid:report.issues={"raster":Prepared.Strict.Rules.Rendering.inspect(trial),"entries":Prepared.Strict.Rules.Rendering.entry_issues(trial),"leads":Prepared.Strict.EntryPolicy.straight_lead_issues(trial)}
	print("COUNTEREXAMPLE ",report);return report

func _initialize():
	Prepared.CACHE=ROOT+"work/control_audit_unused_cache.bin"
	if "--compare" in OS.get_cmdline_user_args():
		var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"fixtures/tensor_runtime/4_34.json"))
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),34)
		var builder:=Prepared.new();var actual:Dictionary=builder.seed_drawing(state,true)
		var differences:Array=[]
		for field:String in ["size","frame_bounds","tile_cells","city_gap","ring_gap","ring_city_gap","city_trace_gap","parallel_trace_gap","ring_trace_gap","city_corner_gap","normal_city_entries","short_diagonal_ring_nodes","trace_ends"]:
			if not Prepared.same_value(source.get(field),actual.get(field)):differences.append(field)
		print("CONTROL DIFFERENCES ",differences," native=",Prepared.Native.matches_drawing(source,builder.profiles)," topology=",Prepared.Search.Quality.topology_issues(source,state.graph).slice(0,3))
		var canonical:Dictionary=canonical_order(source,state)
		print("CONTROL REORDERED valid=",not canonical.is_empty() and Builder.validate(state,canonical))
		for field:String in differences:
			if field=="trace_ends":continue
			print("FIELD ",field," saved=",source.get(field)," current=",actual.get(field))
		quit();return
	var report:Dictionary={"counterexamples":[counterexample(2026122130),counterexample(2026122101)],"controls":[],"cold":[]}
	if "--saved-only" in OS.get_cmdline_user_args() and FileAccess.file_exists(ROOT+"work/control_audit.json"):
		var previous=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"work/control_audit.json"))
		if previous is Dictionary:report.cold=previous.get("cold",[])
	var cache:Dictionary=FileAccess.open(ROOT+"fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	for directory:String in ["tensor_runtime","independent_tensor_holdout"]:
		for name:String in DirAccess.get_files_at(ProjectSettings.globalize_path(ROOT+"fixtures/"+directory)):
			if not name.begins_with("4_") or not name.ends_with(".json"):continue
			var seed_value:int=int(name.trim_prefix("4_").trim_suffix(".json"))
			var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
			var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"fixtures/"+directory+"/"+name))
			var reordered:Dictionary=canonical_order(source,state)
			var encoding_matches:bool=not reordered.is_empty() and source.trace_ends==reordered.trace_ends
			var same_pixels:bool=not reordered.is_empty() and SchematicPainter.paint(source).get_data()==SchematicPainter.paint(reordered).get_data()
			if not reordered.is_empty():source=reordered
			var builder:=Prepared.new();var reference:Dictionary=Builder.reference_for(builder,state,source)
			var source_valid:bool=Builder.validate(state,source)
			var geometry_ready:bool=source_valid;var optimized:bool=source_valid and Builder.qualified(source)
			var annotated:Dictionary={}
			if not reference.is_empty():
				annotated=builder.for_game({"complete":true,"drawing":source,"optimized_body":reference.optimized,"ms":0,"optimization_settled":false},state)
				geometry_ready=geometry_ready or not annotated.is_empty()
			for drawing in cache.values():
				if not drawing is Dictionary or drawing.get("trace_ends",[])!=source.trace_ends:continue
				if Builder.validate(state,drawing):geometry_ready=true;optimized=optimized or Builder.qualified(drawing)
			report.controls.append({"seed":seed_value,"center":state.layout.hex_by_slot.get("a",""),"encoding_matches":encoding_matches,"same_pixels_after_reorder":same_pixels,"native_reference":not reference.is_empty(),"saved_geometry_valid":source_valid,"geometry_ready_after_metadata_or_cache":geometry_ready,"qualified":optimized})
			if report.controls.size()%20==0:print("CONTROL AUDIT ",report.controls.size())
	var cold_seeds:Array=[] if "--saved-only" in OS.get_cmdline_user_args() else [34,5,203]
	for seed_value:int in cold_seeds:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
		var builder:=Prepared.new();var built:Dictionary=builder.build(state,10000,false,false)
		var drawing:Dictionary=builder.for_game(built,state) if built.get("complete",false) else {}
		var row:Dictionary={"seed":seed_value,"complete":built.get("complete",false),"ms":built.get("ms",0),"publishable_geometry":not drawing.is_empty(),"qualified":not drawing.is_empty() and Builder.qualified(drawing),"reason":built.get("reason","")}
		report.cold.append(row);print("CONTROL COLD ",row)
	report.total=report.controls.size()
	report.native_references=report.controls.filter(func(row):return row.native_reference).size()
	report.saved_geometry_valid=report.controls.filter(func(row):return row.saved_geometry_valid).size()
	report.geometry_ready=report.controls.filter(func(row):return row.geometry_ready_after_metadata_or_cache).size()
	report.qualified=report.controls.filter(func(row):return row.qualified).size()
	report.pixel_identical=report.controls.filter(func(row):return row.same_pixels_after_reorder).size()
	var file:=FileAccess.open(ROOT+"work/control_audit.json",FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("CONTROL SUMMARY ",report.total," saved=",report.saved_geometry_valid," geometry_ready=",report.geometry_ready," qualified=",report.qualified);quit()
