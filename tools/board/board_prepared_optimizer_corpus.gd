extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const Optimizer=Constructor.Optimizer
const ROOT="res://../../tools/board/work/"

func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var native:Dictionary=Constructor.Packets.native()
	var inputs:Dictionary=Constructor.Packets.inputs()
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
		assert(Optimizer.Tensor.Runtime.Pixels.entry_issues(source)==Optimizer.Rules.Rendering.entry_issues(source),"Cached painted entries differ from the original full verifier")
		var body_map:Dictionary=Optimizer.Rules.Rendering.body_pixels(source)
		for edge:int in source.traces.size():assert(Optimizer.Tensor.Runtime.Pixels.painted_segments(source,edge)==Optimizer.Rules.Rendering.segments(source,edge,[],body_map),"Analytic chamfer differs from raster body scan")
		var roads:Array=Optimizer.Tensor.Chains.chains(source)
		for chain:Dictionary in roads:
			var score:Array=Optimizer.Rules.local_score(source,chain)
			var bound:Array=Optimizer.Alignment.arm_bound(source,chain,not Optimizer.Rules.adapter_points(source,chain).is_empty())
			assert(int(bound[0])<=int(score[1]) and (int(bound[0])<int(score[1]) or float(bound[1])<=float(score[2])+0.000001),"The pruning bound excluded an existing valid road")
		var fans:Dictionary={}
		for chain:Dictionary in roads:
			for node:String in [chain.nodes[0],chain.nodes[-1]]:
				if not source.rings.has(node):continue
				if not fans.has(node):fans[node]=[]
				fans[node].append(chain)
		for node:String in fans:
			var fan:Array=fans[node]
			if fan.size()<3 or fan.size()>4 or fan.any(func(chain):return not Optimizer.Rules.adapter_points(source,chain).is_empty()):continue
			var turns:int=0
			for chain:Dictionary in fan:turns+=int(Optimizer.Rules.local_score(source,chain)[1])
			var centre:=Vector2i(source.rings[node][0],source.rings[node][1])
			assert(int(Optimizer.Fan.lower_bound(source,node,fan,centre)[0])<=turns,"Packed fan bound excluded an existing valid fan")
		for chain:Dictionary in roads.slice(0,2):
			var partial:Dictionary=source.duplicate(true);Optimizer.Tensor.Chains._hide(partial,chain)
			assert(Optimizer.Tensor.Runtime.Pixels.entry_issues(partial)==Optimizer.Rules.Rendering.entry_issues(partial))
			Optimizer.Tensor.Runtime.Pixels.cache.clear();Optimizer.Tensor.Runtime.Pixels.cached_issues=0
			assert(Optimizer.Tensor.Runtime.Pixels.inspect_addition(source,partial).is_empty()==Optimizer.Rules.Rendering.inspect(source).is_empty())
			assert(Optimizer.Tensor.Runtime.Pixels.entry_addition(source,partial)==Optimizer.Rules.Rendering.entry_issues(source))
			assert(Optimizer.Tensor.Runtime.raw_valid(partial))
			var nodes:Dictionary={};var edges:Dictionary={}
			for node:String in chain.nodes.slice(1,-1):nodes[node]=true
			for edge:int in chain.edges:edges[edge]=true
			var raw:Dictionary=Optimizer.Rules.Router.Quality.inspect(source,Optimizer.Tensor.Chains.Metrics.RADIUS,nodes,edges)
			assert(Optimizer.Tensor.Chains._quality_valid(raw) and raw.city_entries.is_empty() and raw.ring_entries.is_empty())
			var changed:Dictionary=source.duplicate(true);var edge:int=int(chain.edges[0]);changed.traces[edge]=[-10,-10,-10,0]
			var incremental:Dictionary=Optimizer.Rules.Router.Quality.inspect(changed,Optimizer.Tensor.Chains.Metrics.RADIUS,nodes,edges)
			assert(not Optimizer.Tensor.Chains._quality_valid(incremental) and not Optimizer.Tensor.Runtime.raw_valid(changed),"A bad added edge escaped the incremental raw gate")
		var guard:Callable=func(candidate):return builder.valid(candidate,source,state)
		var began:int=Time.get_ticks_msec();var trial:Dictionary
		if job.mode=="pair_corpus":
			var candidate:Dictionary=Optimizer.Pair.improve(source,func():return Time.get_ticks_msec()-began>=int(job.get("budget_ms",1000)))
			if candidate.is_empty():candidate=source
			trial={"drawing":candidate,"before":Optimizer.Rules.score(source),"after":Optimizer.Rules.score(candidate),"ms":Time.get_ticks_msec()-began,"settled":candidate==source and not Optimizer.Pair.stats.truncated}
		else:
			var optimizer:=Optimizer.new();trial=optimizer.optimise(source,guard,int(job.get("budget_ms",1000)))
		assert(guard.call(trial.drawing) and not Constructor.Search.System.better(trial.before,trial.after))
		assert(Optimizer.Rules.Rendering.inspect(trial.drawing).is_empty() and Optimizer.Rules.Rendering.entry_issues(trial.drawing).is_empty(),"Independent final raster gate failed")
		if Constructor.Search.System.better(trial.after,trial.before):improved+=1
		reports.append({"seed":fixture.seed,"path":fixture.path,"before":trial.before,"after":trial.after,"ms":trial.ms,"settled":trial.settled})
		if reports.size()%20==0:print("OPT CORPUS ",reports.size()," improved=",improved," invalid_sources=",failures.size())
	var report:Dictionary={"complete":failures.is_empty(),"boards":reports.size(),"improved":improved,"failures":failures,"trials":reports,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("OPT CORPUS REPORT boards=",reports.size()," improved=",improved," failures=",failures);quit(0 if failures.is_empty() else 1)
