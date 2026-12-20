extends SceneTree
const Constructor=preload("res://core/map/board_prepared_constructor.gd")
const Optimizer=Constructor.Optimizer
const ROOT=Constructor.Packets.ROOT

func _initialize():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var native:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"native_fragments.json"))
	var inputs:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"../inputs.json"))
	var map_builder:=BoardData.make_builder();var reports:Array=[];var failures:Array=[];var improved:int=0
	for fixture:Dictionary in job.fixtures:
		assert(FileAccess.get_sha256(ROOT+fixture.path)==fixture.sha256)
		var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+fixture.path))
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(fixture.seed))
		var builder:=Constructor.new()
		for slot:String in state.layout.hex_by_slot:
			var tile:String=state.layout.hex_by_slot[slot];var angle:int=int(state.layout.rotations[slot])
			var mask:int=Constructor.Native.effective_mask(state,slot,inputs.layouts["4"],map_builder)
			builder.profiles.append({"prefix":slot,"profile":native.profiles[tile+"/"+str(angle)][str(mask)]})
		if not builder.valid(source,source,state):failures.append({"path":fixture.path,"reason":"invalid_initial_drawing"});continue
		var guard:Callable=func(candidate):return builder.valid(candidate,source,state)
		var optimizer:=Optimizer.new();var trial:Dictionary=optimizer.optimise(source,guard,int(job.get("budget_ms",1000)))
		assert(guard.call(trial.drawing) and not Constructor.Search.System.better(trial.before,trial.after))
		if Constructor.Search.System.better(trial.after,trial.before):improved+=1
		reports.append({"seed":fixture.seed,"path":fixture.path,"before":trial.before,"after":trial.after,"ms":trial.ms,"settled":trial.settled})
		if reports.size()%20==0:print("OPT CORPUS ",reports.size()," improved=",improved," invalid_sources=",failures.size())
	var report:Dictionary={"complete":failures.is_empty(),"boards":reports.size(),"improved":improved,"failures":failures,"trials":reports,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("OPT CORPUS REPORT boards=",reports.size()," improved=",improved," failures=",failures);quit(0 if failures.is_empty() else 1)
