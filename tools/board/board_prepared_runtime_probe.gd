extends SceneTree
const Runtime=preload("res://core/map/prepared/constructor.gd")
const ROOT="res://../../tools/board/work/"

func _initialize():
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	Runtime.CACHE=ROOT+String(args[1]).get_base_dir()+"/runtime_cache4.bin"
	var trials:Array=[];var checked:int=0
	for seed in job.seeds:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(seed))
		var runtime:=Runtime.new()
		for optimized:bool in [true,false]:
			var actual:Dictionary=runtime.seed_drawing(state,optimized)
			assert(not actual.is_empty() and Runtime.Native.matches_drawing(actual,runtime.profiles) and Runtime.Search.Quality.topology_issues(actual,state.graph).is_empty(),"Prepared seed changed the native graph: "+str(seed))
			checked+=1
		var built:Dictionary=runtime.build(state,10000,false)
		assert(built.complete and built.ms<10000,"Runtime cold construction failed: "+str(seed))
		var reference:Dictionary=runtime.seed_drawing(state,bool(built.optimized_body))
		assert(runtime.valid(built.drawing,reference,state),"Constructor draft changed native topology or geometry")
		var drawing:Dictionary=runtime.for_game(built,state)
		if drawing.is_empty():
			# A timed constructor may return a useful draft. It is not a ready
			# stock board: the existing publication gate must reject short leads.
			assert(not Runtime.Strict.EntryPolicy.straight_lead_issues(built.drawing).is_empty() or not Runtime.Strict.Rules.Rendering.inspect(built.drawing).is_empty() or not Runtime.Strict.Rules.Rendering.entry_issues(built.drawing).is_empty(),"Valid publishable drawing was lost")
		else:
			assert(runtime.valid(drawing,reference,state))
			var snapshot:Dictionary=StateView.board_snapshot(state,drawing);assert(snapshot.schematic==drawing)
		var warm:Dictionary=runtime.build(state,10000,true);assert(warm.complete and warm.cache_hit)
		trials.append({"seed":seed,"cold_ms":built.ms,"warm_ms":warm.ms,"score":Runtime.Strict.Rules.score(built.drawing),"publishable":not drawing.is_empty(),"settled":built.get("optimization_settled",false)})
		print("RUNTIME PREPARED ",trials[-1])
	var report:Dictionary={"complete":true,"boards":trials.size(),"native_seed_checks":checked,"trials":trials,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();quit()
