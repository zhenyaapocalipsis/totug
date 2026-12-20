extends SceneTree
const Runtime=preload("res://core/map/prepared/constructor.gd")
const Original=preload("res://core/map/board_prepared_constructor.gd")
const ROOT=Original.Packets.ROOT

func _initialize():
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	Runtime.CACHE=ROOT+String(args[1]).get_base_dir()+"/runtime_cache4.bin"
	var trials:Array=[];var checked:int=0
	for seed in job.seeds:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(seed))
		var runtime:=Runtime.new();var original:=Original.new()
		for optimized:bool in [true,false]:
			var expected:Dictionary=original.seed_drawing(state,optimized);var actual:Dictionary=runtime.seed_drawing(state,optimized)
			assert(Original.same_value(expected,actual),"Exportable catalogue changed a prepared board: "+str(seed))
			checked+=1
		var built:Dictionary=runtime.build(state,10000,false)
		assert(built.complete and built.ms<10000,"Runtime cold construction failed: "+str(seed))
		var drawing:Dictionary=runtime.for_game(built,state)
		var reference:Dictionary=original.seed_drawing(state,bool(built.optimized_body))
		assert(original.valid(drawing,reference,state),"Runtime drawing failed the independent workbench contract")
		var snapshot:Dictionary=StateView.board_snapshot(state,drawing);assert(snapshot.schematic==drawing)
		var warm:Dictionary=runtime.build(state,10000,true);assert(warm.complete and warm.cache_hit)
		ProjectSettings.set_setting("board/prepared_four_player",true)
		var integrated:Dictionary=BoardSchematic.build(state)
		assert(not integrated.is_empty() and integrated.grid and integrated.trace_rendering_revision==1 and integrated.constructor_generation.prepared)
		assert(original.valid(integrated,reference,state),"Game dispatcher failed the independent whole-board contract")
		ProjectSettings.set_setting("board/prepared_four_player",false)
		trials.append({"seed":seed,"cold_ms":built.ms,"warm_ms":warm.ms,"score":Original.Strict.Rules.score(drawing),"settled":built.get("optimization_settled",false)})
		print("RUNTIME PREPARED ",trials[-1])
	var report:Dictionary={"complete":true,"boards":trials.size(),"identical_seed_drawings":checked,"trials":trials,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();quit()
