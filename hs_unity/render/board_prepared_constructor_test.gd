extends SceneTree
const Constructor=preload("res://core/map/board_prepared_constructor.gd")
const ROOT=Constructor.Packets.ROOT
func _initialize():
	var args:=OS.get_cmdline_user_args();assert(args.size()==2)
	var packet:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(packet.seed))
	var builder:=Constructor.new();var cold:Dictionary=builder.build(state,int(packet.budget_ms))
	var report:Dictionary=cold.duplicate();report.erase("drawing");report.seed=packet.seed;report.players=4
	if cold.complete:
		var warm:=Constructor.new();var repeat:Dictionary=warm.build(state,int(packet.budget_ms))
		assert(repeat.complete and repeat.cache_hit and repeat.drawing==cold.drawing)
		report.warm_ms=repeat.ms;report.warm_cache_hit=repeat.cache_hit
		var source:Dictionary=warm.seed_drawing(state,cold.optimized_body);var damaged:Dictionary=cold.drawing.duplicate(true)
		damaged.traces[0]=[];assert(not warm.valid(damaged,source,state))
		damaged=cold.drawing.duplicate(true);var id:String=damaged.sites.keys()[0];damaged.sites[id].rect[0]+=1
		assert(not warm.valid(damaged,source,state));report.rejected_damaged_results=2
		report.score=Constructor.Strict.Rules.score(cold.drawing)
	report.packet_sha256=FileAccess.get_sha256(ROOT+args[0])
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);assert(file!=null);file.store_string(JSON.stringify(report));file.close()
	print("PREPARED CONSTRUCTOR ",JSON.stringify(report));quit(0 if cold.complete else 1)
