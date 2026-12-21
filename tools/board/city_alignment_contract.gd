extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=Builder.Prepared
const Alignment=Prepared.Optimizer.Alignment
const Candidates=preload("res://../../tools/board/fixed_bank_candidates.gd")
var failures:int=0

func check(condition:bool,message:String):
	if not condition:failures+=1;push_error(message)

func _initialize():
	var entries:Dictionary=Candidates.controls(Builder.fingerprint(),func():return false)
	var directory:String=ProjectSettings.globalize_path("res://data/board/fixed_bank")
	if DirAccess.dir_exists_absolute(directory):
		for name:String in DirAccess.get_files_at(directory):
			if not name.ends_with(".json") or name=="manifest.json":continue
			entries[name]=JSON.parse_string(FileAccess.get_file_as_string(directory+"/"+name))
	for key in entries:
		var source:Dictionary=entries[key].schematic;var turns:int=0;var length:float=0.0
		for chain:Dictionary in Alignment.Chains.chains(source):
			var cost:Array=Alignment.Rules.local_score(source,chain);turns+=int(cost[1]);length+=float(cost[2])
		var total:Array=Alignment.Rules.score(source)
		check(turns==int(total[3]) and absf(length-float(total[4]))<0.000001,"Non-additive objective: "+str(key))
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),34)
	var source:Dictionary=Candidates.canonical(JSON.parse_string(FileAccess.get_file_as_string("res://../../tools/board/fixtures/tensor_runtime/4_34.json")),state)
	for group:String in ["c7","c8"]:
		var began:int=Time.get_ticks_msec()
		var result:Dictionary=Alignment.improve(source,Alignment.Policy.zones(source),group,func():return Time.get_ticks_msec()-began>60000)
		check(Time.get_ticks_msec()-began<60000,"City regression was truncated")
		check(not result.is_empty() and Builder.validate(state,result),"City regression produced invalid geometry: "+group)
		if not result.is_empty():
			check(Alignment.Rules.Router.System.better(Alignment.Rules.score(result),Alignment.Rules.score(source)),"No improvement: "+group)
			check(Prepared.Strict.EntryPolicy.straight_lead_issues(result).is_empty(),"New short entry lead: "+group)
		print("CITY REGRESSION ",group," ms=",Time.get_ticks_msec()-began," stats=",Alignment.stats)
	print("CITY CONTRACT drawings=",entries.size()," failures=",failures);quit(1 if failures else 0)
