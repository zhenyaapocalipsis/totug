extends SceneTree
const Original=preload("res://core/map/board_prepared_constructor.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const ROOT=Original.Packets.ROOT

func _initialize():
	var args:=OS.get_cmdline_user_args()
	var cache:Dictionary=FileAccess.open(Original.CACHE,FileAccess.READ).get_var(false)
	var entries:Array=[]
	for players:int in [2,4]:
		var seed_value:int=2026122014 if players==2 else 2026122007
		var state:=GameSetup.new_game(GameScreen.player_ids_for(players),seed_value)
		var builder:=Original.new();var source:Dictionary=builder.seed_drawing(state,true)
		var selected:Dictionary={};var score:Array=[]
		for drawing in cache.values():
			if not drawing is Dictionary or drawing.get("trace_ends",[])!=source.trace_ends or not Builder.qualified(drawing):continue
			var candidate:Array=Original.Strict.Rules.score(drawing)
			if (selected.is_empty() or Original.Search.System.better(candidate,score)) and builder.valid(drawing,source,state):selected=drawing;score=candidate
		assert(not selected.is_empty() and Builder.validate(state,selected),"A genuinely ready native board is required")
		var entry:Dictionary=Builder.entry_for(state,selected,"");entry.erase("fingerprint")
		var decoded:Dictionary=JSON.parse_string(JSON.stringify(entry,"",true,true))
		print("BOOTSTRAP ROUNDTRIP players=",players," qualified=",Builder.qualified(decoded.schematic)," validate=",Builder.validate(state,decoded.schematic)," after=",decoded.schematic.prepared_optimization.after," score=",Original.Strict.Rules.score(decoded.schematic)," zones=",Original.Zones.issues(decoded.schematic))
		assert(Builder.qualified(decoded.schematic) and Builder.validate(state,decoded.schematic),"Bootstrap JSON lost valid geometry or its completed optimisation proof")
		entries.append(entry)
	var bundle:Dictionary={"format":1,"geometry_signature":Builder.bootstrap_signature(),"entries":entries}
	var destination:=FileAccess.open("res://data/board/prepared_stock_bootstrap.json",FileAccess.WRITE)
	assert(destination!=null);destination.store_string(JSON.stringify(bundle,"",true,true));destination.close()
	var report:Dictionary={"complete":true,"boards":entries.size(),"geometry_signature":bundle.geometry_signature,"scores":entries.map(func(entry):return Original.Strict.Rules.score(entry.schematic)),"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("PERSISTENT BOOTSTRAP ",report);quit()
