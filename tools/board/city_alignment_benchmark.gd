extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=Builder.Prepared
const Candidates=preload("res://../../tools/board/fixed_bank_candidates.gd")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	var seed_value:int=int(args[1])
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
	var source:Dictionary=Candidates.canonical(JSON.parse_string(FileAccess.get_file_as_string("res://../../tools/board/fixtures/tensor_runtime/4_"+str(seed_value)+".json")),state)
	if source.is_empty() or not Builder.validate(state,source):push_error("Benchmark requires valid native geometry");quit(1);return
	var baseline_path:String="res://../../tools/board/work/"+"city_alignment_baseline.gd"
	if args.size()>4:baseline_path=String(args[4])
	var alignment=Prepared.Optimizer.Alignment if args[0]!="old" else load(baseline_path)
	if args[0]=="list":
		var roads:Array=alignment.Chains.chains(source);var groups:Dictionary={}
		for node:String in source.sites:
			var group:String=node.get_slice(":",0)
			if not groups.has(group):groups[group]=[]
			groups[group].append(node)
		for group:String in alignment.priority_groups(source):
			if group=="a" or groups[group].size()<2:continue
			var plan:Array=roads.filter(func(chain):return chain.nodes[0] in groups[group] or chain.nodes[-1] in groups[group])
			print("GROUP ",group," cities=",groups[group].size()," arms=",plan.size())
		quit();return
	var began:int=Time.get_ticks_msec();var limit:int=int(args[3])
	var result:Dictionary=alignment.improve(source,alignment.Policy.zones(source),String(args[2]),func():return Time.get_ticks_msec()-began>=limit)
	var elapsed:int=Time.get_ticks_msec()-began
	var valid:bool=result.is_empty() or Builder.validate(state,result)
	var row:Dictionary={"mode":args[0],"seed":seed_value,"group":args[2],"ms":elapsed,"complete":elapsed<limit,"valid":valid,"before":Prepared.Strict.Rules.score(source),"after":Prepared.Strict.Rules.score(source if result.is_empty() else result),"geometry":JSON.stringify(source if result.is_empty() else result,"",true,true).sha256_text(),"stats":alignment.stats}
	if not valid:row.issues={"leads":Prepared.Strict.EntryPolicy.straight_lead_issues(result),"zones":Prepared.Zones.issues(result),"native_reference":not Builder.reference_for(Prepared.new(),state,result).is_empty()}
	var output:String=String(args[5]) if args.size()>5 else "res://../../tools/board/work/city_benchmark_"+String(args[0])+".json"
	var file:=FileAccess.open(output,FileAccess.WRITE);file.store_string(JSON.stringify(row));file.close()
	print("CITY BENCHMARK ",row);quit(0 if valid else 1)
