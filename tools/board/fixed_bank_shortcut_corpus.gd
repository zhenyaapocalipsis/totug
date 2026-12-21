extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=Builder.Prepared
const Candidates=preload("res://../../tools/board/fixed_bank_candidates.gd")
var failures:int=0

func _initialize():
	var entries:Dictionary=Candidates.controls(Builder.fingerprint(),func():return false)
	var controls:int=entries.size()
	var directory:String=ProjectSettings.globalize_path("res://data/board/fixed_bank")
	var names:=PackedStringArray()
	if DirAccess.dir_exists_absolute(directory):names=DirAccess.get_files_at(directory)
	for name:String in names:
		if not name.ends_with(".json") or name=="manifest.json":continue
		var entry:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/board/fixed_bank/"+name))
		entries[str(int(entry.players))+"/"+str(int(entry.seed))]=entry
	var rows:Array=[];var improved:int=0
	for key in entries:
		var entry:Dictionary=entries[key]
		var state:=GameSetup.new_game(GameScreen.player_ids_for(int(entry.players)),int(entry.seed))
		var source:Dictionary=entry.schematic
		var began:int=Time.get_ticks_msec()
		var abort:Callable=func():return Time.get_ticks_msec()-began>60000
		var result:Dictionary=Prepared.Optimizer.Shortcuts.improve(source,abort)
		var before:Array=Prepared.Strict.Rules.score(source);var after:Array=Prepared.Strict.Rules.score(result)
		var valid:bool=Builder.validate(state,result) and not Prepared.Search.System.better(before,after) and source.sites==result.sites and source.trace_ends==result.trace_ends and source.rings.keys()==result.rings.keys() and not abort.call()
		if not valid:failures+=1
		if Prepared.Search.System.better(after,before):improved+=1
		rows.append({"players":entry.players,"seed":entry.seed,"before":before,"after":after,"valid":valid,"ms":Time.get_ticks_msec()-began})
		if rows.size()%10==0:print("SHORTCUT CORPUS checked=",rows.size()," improved=",improved," failures=",failures)
	var report:Dictionary={"controls":controls,"checked":rows.size(),"improved":improved,"failures":failures,"rows":rows}
	var file:=FileAccess.open("res://../../tools/board/work/shortcut_corpus.json",FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("SHORTCUT CORPUS COMPLETE ",rows.size()," improved=",improved," failures=",failures);quit(1 if failures else 0)
