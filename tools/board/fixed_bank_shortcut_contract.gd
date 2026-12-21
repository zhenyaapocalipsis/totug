extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=preload("res://core/map/prepared/constructor.gd")
var failures:int=0

func _initialize():
	for seed_value:int in [2026122101,2026122130]:
		var entry:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../tools/board/fixtures/shortcuts/4_"+str(seed_value)+".json"))
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
		var began:int=Time.get_ticks_msec()
		var result:Dictionary=Prepared.Optimizer.Shortcuts.improve(entry.schematic,func():return Time.get_ticks_msec()-began>60000)
		var valid:bool=Builder.validate(state,result)
		var improved:bool=Prepared.Search.System.better(Prepared.Strict.Rules.score(result),Prepared.Strict.Rules.score(entry.schematic))
		print("SHORTCUT seed=",seed_value," valid=",valid," improved=",improved," before=",Prepared.Strict.Rules.score(entry.schematic)," after=",Prepared.Strict.Rules.score(result)," ms=",Time.get_ticks_msec()-began)
		if not valid or not improved:failures+=1
		# Also exercise the real optimisation pipeline, not only its helper.
		var run:Dictionary=Prepared.Optimizer.new().optimise(entry.schematic,func(drawing):return Builder.validate(state,drawing),10000)
		var wired:bool=run.operations.any(func(operation):return operation.stage=="shortcuts") and Builder.validate(state,run.drawing) and Prepared.Search.System.better(run.after,run.before)
		print("SHORTCUT PIPELINE seed=",seed_value," wired=",wired," after=",run.after)
		if not wired:failures+=1
	print("SHORTCUT CONTRACT failures=",failures);quit(1 if failures else 0)
