extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const Optimizer=preload("res://core/map/prepared/optimizer.gd")
const ROOT="res://../../tools/board/work/"

static func axis_contract()->int:
	var source:Dictionary={"sites":{"test:p":{"rect":[4,30,20,20],"slots":{}},"test:q":{"rect":[40,60,20,20],"slots":{}}},"rings":{},"slots":{},"trace_ends":[],"frame_bounds":[4,4,630,306],"tile_cells":{"test":[0,0]}}
	var policy=Constructor.CityPolicy;var zones:Dictionary=policy.zones(source)
	var moved:Dictionary=policy.move(source,{"test:q":Vector2i(8,0)})
	assert(policy.valid(source,moved,zones),"A border pin must release group centring on its own axis")
	assert(not policy.valid(source,policy.move(source,{"test:p":Vector2i(1,0)}),zones),"The actual border city remains pinned")
	assert(not policy.valid(source,policy.move(source,{"test:q":Vector2i(0,2)}),zones),"The unpinned axis must remain centred")
	assert(not policy.valid(source,policy.move(source,{"test:q":Vector2i(100,0)}),zones),"A movable city must remain inside its tile zone")
	return 4

func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	var tested:int=0;var rejected:int=0;var shifted:int=0;var five_way:int=0;var axis_tests:int=axis_contract()
	for seed in job.seeds:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(seed))
		var builder:=Constructor.new();var references:Array=[builder.seed_drawing(state,true),builder.seed_drawing(state,false)]
		var source:Dictionary={};var reference:Dictionary={};var best:Array=[]
		for old in cache.values():
			if not old is Dictionary or not old.has("sites"):continue
			for original:Dictionary in references:
				if old.trace_ends!=original.trace_ends or not Constructor.CityPolicy.valid(original,old,Constructor.CityPolicy.zones(original)):continue
				var score:Array=Constructor.Strict.Rules.score(old)
				if (source.is_empty() or Constructor.Search.System.better(score,best)) and builder.valid(old,original,state):source=old;reference=original;best=score
		assert(not source.is_empty(),"Missing valid cached fixture")
		var guard:Callable=func(candidate):return builder.valid(candidate,reference,state)
		for field:String in ["city_gap","ring_gap","ring_city_gap","city_trace_gap","parallel_trace_gap","ring_trace_gap","city_corner_gap"]:
			var damaged:Dictionary=source.duplicate(true);damaged[field]=0
			assert(not guard.call(damaged),"Gap policy was weakened: "+field);rejected+=1
		var damaged:Dictionary=source.duplicate(true);damaged.traces[0]=[]
		assert(not guard.call(damaged));rejected+=1
		damaged=source.duplicate(true);var id:String=source.sites.keys()[0];damaged.sites[id].rect[0]+=1
		assert(not guard.call(damaged),"Moving a frame without its anchors was accepted");rejected+=1
		damaged=source.duplicate(true);damaged.short_diagonal_ring_nodes=source.rings.keys()
		assert(not guard.call(damaged),"Diagonal permission escaped the native C8 whitelist");rejected+=1
		for node:String in source.sites:
			if not Constructor.same_value(source.sites[node].rect,reference.sites[node].rect):shifted+=1
		var degrees:Dictionary=Optimizer.Fan.native_degrees(source)
		for node:String in source.rings:
			if int(degrees.get(node,0))==5:five_way+=1
		var optimizer:=Optimizer.new();var interrupted:Dictionary=optimizer.optimise(source,guard,0)
		assert(interrupted.drawing==source and not interrupted.settled and interrupted.operations.is_empty(),"A zero budget changed the source or claimed convergence")
		optimizer.operations.append({"obsolete":true});optimizer.rejected_amendments=17
		interrupted=optimizer.optimise(source,guard,0)
		assert(interrupted.operations.is_empty() and interrupted.rejected_amendments==0,"An optimiser instance leaked a previous run's verdict")
		tested+=1
	assert(tested==job.seeds.size() and shifted>0 and five_way>0)
	var report:Dictionary={"complete":true,"boards":tested,"rejected_mutations":rejected,"axis_contracts":axis_tests,"moved_cities":shifted,"native_five_way_junctions":five_way,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("OPT CONTRACT ",JSON.stringify(report));quit()
