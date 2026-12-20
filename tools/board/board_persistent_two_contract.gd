extends SceneTree
const Runtime=preload("res://core/map/prepared/constructor.gd")
const Original=preload("res://core/map/prepared/constructor.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const ROOT="res://../../tools/board/work/"

func _initialize():
	Original.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var state:=GameSetup.new_game(GameScreen.player_ids_for(2),2026122014)
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	var builder:=Runtime.new();var source:Dictionary=builder.seed_drawing(state,true)
	var drawing:Dictionary={};var score:Array=[]
	for saved in cache.values():
		if not saved is Dictionary or saved.get("trace_ends",[])!=source.trace_ends:continue
		var candidate:Array=Runtime.Strict.Rules.score(saved)
		if (drawing.is_empty() or Runtime.Search.System.better(candidate,score)) and builder.valid(saved,source,state):drawing=saved;score=candidate
	if drawing.is_empty():
		var cold:Dictionary=builder.build(state,10000,false,false)
		assert(cold.get("complete",false));drawing=cold.drawing
	var epoch:String=Builder.fingerprint();var entry:Dictionary=Builder.entry_for(state,drawing,epoch)
	var built:Dictionary=Builder.build(state,entry,int(job.get("budget_ms",180000)),func():return false,epoch)
	if not built.get("entry",{}).is_empty():Original.store(cache,"persistent-qualified/2/2026122014",built.entry.schematic)
	assert(built.get("ready",false),"Two-player optimisation slice saved but has not settled")
	assert(Builder.validate(state,built.entry.schematic) and Builder.qualified(built.entry.schematic))
	var report:Dictionary={"complete":true,"players":2,"seed":2026122014,"ms":built.ms,"score":Runtime.Strict.Rules.score(built.entry.schematic),"settled":true,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("PERSISTENT TWO ",report);quit()
