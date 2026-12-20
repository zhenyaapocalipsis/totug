extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const Tensor=preload("res://core/map/prepared/prepared_tensor.gd")
const Fan=preload("res://core/map/prepared/joint_fan_optimizer.gd")
const Pair=preload("res://core/map/prepared/joint_pair_optimizer.gd")
const Alignment=preload("res://core/map/prepared/city_alignment.gd")
const Optimizer=preload("res://core/map/prepared/optimizer.gd")
const Rules=Constructor.Strict.Rules
const ROOT="res://../../tools/board/work/"

static func save_preview(drawing:Dictionary,path:String):
	var painted:Dictionary=drawing.duplicate(false);painted.trace_rendering_revision=1
	assert(SchematicPainter.paint(painted).save_png(ProjectSettings.globalize_path("res://../../Codex outputs/boards/"+path.trim_prefix("previews/")))==OK)

func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(job.seed))
	var builder:=Constructor.new();var references:Array=[]
	for optimized:bool in [true,false]:references.append(builder.seed_drawing(state,optimized))
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	var source:Dictionary={};var reference:Dictionary={};var best:Array=[]
	for saved in cache.values():
		if not saved is Dictionary or not saved.has("sites"):continue
		for candidate:Dictionary in references:
			if saved.trace_ends!=candidate.trace_ends or not Constructor.CityPolicy.valid(candidate,saved,Constructor.CityPolicy.zones(candidate)):continue
			var score:Array=Rules.score(saved)
			if (source.is_empty() or Constructor.Search.System.better(score,best)) and builder.valid(saved,candidate,state):source=saved;reference=candidate;best=score
	assert(not source.is_empty(),"A validated initial drawing is required")
	var baseline_key:String="baseline/4/"+str(int(job.seed))
	if not cache.has(baseline_key):cache[baseline_key]=source.duplicate(true)
	var baseline:Dictionary=cache[baseline_key]
	assert(builder.valid(baseline,reference,state))
	var retained:Dictionary=source
	if job.get("baseline",false):source=baseline
	var stem:String="previews/constructor_4_"+str(int(job.seed))
	if job.get("pictures",false):save_preview(baseline,stem+"_before.png")
	print("OPT SOURCE ",job.seed," ",Rules.score(source))
	if job.mode=="inspect":
		for node:String in source.sites:print("CITY ",node," ",source.sites[node].rect)
	var chains:Array=Constructor.Search.Chains.chains(source)
	for chain:Dictionary in chains:
		var score:Array=Rules.local_score(source,chain)
		if int(score[1])>0:print("ROAD ",chain.nodes," ",score," ",Constructor.Search.System.Entries.joined(source,chain))
	var began:int=Time.get_ticks_msec();var result:Dictionary=source;var detail:Dictionary={}
	if job.mode=="tensor":result=Tensor.select(source)
	elif job.mode=="pairs":
		var amended:Dictionary=Pair.improve(source,func():return Time.get_ticks_msec()-began>=int(job.get("budget_ms",10000)))
		if not amended.is_empty():result=amended
		detail=Pair.stats.duplicate(true)
	elif job.mode=="fan":
		var amended:Dictionary=Fan.improve(source,func():return Time.get_ticks_msec()-began>=int(job.get("budget_ms",600000)))
		if not amended.is_empty():result=amended
	elif job.mode=="cities":
		var zones:Dictionary=Constructor.CityPolicy.zones(source)
		var amended:Dictionary=Alignment.improve(source,zones,job.get("group",""),func():return Time.get_ticks_msec()-began>=int(job.get("budget_ms",10000)))
		if not amended.is_empty():result=amended
		detail=Alignment.stats.duplicate(true)
		detail.tensor=Tensor.profile.duplicate(true)
		detail.validation=Tensor.Cells.validation_profile.duplicate(true)
	elif job.mode=="quick":
		var abort:Callable=func():return Time.get_ticks_msec()-began>=int(job.get("budget_ms",10000))
		while not abort.call():
			var amended:Dictionary=Alignment.quick_improve(result,Constructor.CityPolicy.zones(source),abort)
			if amended.is_empty():break
			assert(builder.valid(amended,reference,state));result=amended
	elif job.mode=="full":
		var optimizer:=Optimizer.new()
		detail=optimizer.optimise(source,func(candidate):return builder.valid(candidate,reference,state),int(job.get("budget_ms",600000)))
		result=detail.drawing;detail.erase("drawing")
	assert(builder.valid(result,reference,state),"Whole-board strict audit failed")
	assert(not Constructor.Search.System.better(Rules.score(source),Rules.score(result)),"Optimizer worsened the board")
	var saved_result:Dictionary=result if not Constructor.Search.System.better(Rules.score(retained),Rules.score(result)) else retained
	Constructor.store(cache,"optimized/4/"+str(int(job.seed)),saved_result)
	if job.get("pictures",false):save_preview(result,stem+"_after.png")
	var report:Dictionary={"complete":true,"seed":job.seed,"before":Rules.score(baseline),"input":Rules.score(source),"after":Rules.score(result),"optimizer_ms":Time.get_ticks_msec()-began,"mode":job.mode,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	report.detail=detail
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("OPT REPORT ",JSON.stringify(report));quit()
