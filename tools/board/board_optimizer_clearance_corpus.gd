extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const Tensor=Constructor.Optimizer.Tensor
const ROOT="res://../../tools/board/work/"

func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var native:Dictionary=Constructor.Packets.native()
	var inputs:Dictionary=Constructor.Packets.inputs()
	var map_builder:=BoardData.make_builder();var trials:Array=[];var failures:Array=[];var repaired:int=0;var pending:int=0
	for fixture:Dictionary in job.fixtures:
		assert(FileAccess.get_sha256(ROOT+fixture.path)==fixture.sha256)
		var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+fixture.path))
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(fixture.seed));var builder:=Constructor.new()
		for slot:String in state.layout.hex_by_slot:
			var tile:String=state.layout.hex_by_slot[slot];var angle:int=int(state.layout.rotations[slot])
			var mask:int=Constructor.Native.effective_mask(state,slot,inputs.layouts["4"],map_builder)
			builder.profiles.append({"prefix":slot,"profile":native.profiles[tile+"/"+str(angle)][str(mask)]})
		if not builder.valid(source,source,state):failures.append([fixture.seed,"initial_geometry"]);continue
		var before:int=Tensor.Runtime.EntryPolicy.straight_lead_issues(source).size();var began:int=Time.get_ticks_msec()
		var abort:Callable=func():return Time.get_ticks_msec()-began>=int(job.get("budget_ms",1500))
		var result:Dictionary=Tensor.select(Tensor.repair_leads(source,abort),abort)
		if not abort.call():
			var cleared:Dictionary=Constructor.Optimizer.Alignment.clearance_improve(result,Constructor.CityPolicy.zones(source),abort)
			if not cleared.is_empty():result=cleared
		if not abort.call():
			var cleared:Dictionary=Constructor.Optimizer.Alignment.junction_clearance(result,Constructor.CityPolicy.zones(source),abort)
			if not cleared.is_empty():result=cleared
		if not builder.valid(result,source,state):failures.append([fixture.seed,"final_geometry"])
		var after:int=Tensor.Runtime.EntryPolicy.straight_lead_issues(result).size()
		if after>before:failures.append([fixture.seed,"more_bad_leads",before,after])
		if after<before:repaired+=1
		if after>0:
			pending+=1
			var published:Dictionary=builder.for_game({"complete":true,"drawing":result,"optimized_body":true,"ms":Time.get_ticks_msec()-began},state)
			if not published.is_empty():failures.append([fixture.seed,"bad_lead_published"])
		trials.append({"seed":fixture.seed,"before_bad_leads":before,"after_bad_leads":after,"ms":Time.get_ticks_msec()-began})
		if trials.size()%20==0:print("CLEARANCE CORPUS ",trials.size()," repaired=",repaired," pending=",pending)
	var report:Dictionary={"complete":failures.is_empty(),"boards":trials.size(),"repaired":repaired,"pending":pending,"failures":failures,"trials":trials,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("CLEARANCE REPORT boards=",trials.size()," repaired=",repaired," pending=",pending," failures=",failures);quit(0 if failures.is_empty() else 1)
