extends SceneTree
const Original=preload("res://core/map/prepared/constructor.gd")
const Tensor=Original.Optimizer.Tensor
const Store=preload("res://net/board_stock_store.gd")
const ROOT="res://../../tools/board/work/"

func _initialize():
	Original.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var seed_value:int=int(job.get("seed",2595513743));var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
	if job.get("group","")=="proof":
		var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
		var view:Dictionary=cache["persistent-qualified/4/2026122007"]
		print("LATEST PROOF ",view.get("prepared_optimization",{})," lead_issues=",Tensor.Runtime.EntryPolicy.straight_lead_issues(view))
		var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify({"complete":true,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}));file.close();quit();return
	if job.get("group","")=="entries":
		var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
		var view:Dictionary=cache["corner-fixed/4/"+str(seed_value)];var inputs:Array=[]
		for node:String in view.get("short_diagonal_ring_nodes",[]):
			for edge:int in view.trace_ends.size():
				if view.trace_ends[edge].has(node):inputs.append({"node":node,"edge":edge,"ends":view.trace_ends[edge],"points":view.traces[edge],"face":Tensor.Rules.Router.Quality.ring_exit_side(view,edge,node),"painted":Tensor.Rules.Rendering.segments(view,edge)})
		print("ENTRY DETAIL ",inputs)
		var report:Dictionary={"complete":true,"entries":inputs.map(func(item):item.erase("painted");return item),"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
		var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();quit();return
	var store:=Store.new("user://local_board_stock/");var drawing:Dictionary={}
	for item:Dictionary in store.entries:
		if int(item.seed)==seed_value:drawing=store.load_entry(item).schematic
	assert(not drawing.is_empty(),"Missing retained user drawing")
	var builder:=Original.new();var source:Dictionary=builder.seed_drawing(state,true)
	assert(builder.valid(drawing,source,state))
	var before:Array=Tensor.Rules.score(drawing)
	for chain:Dictionary in Tensor.Cells.topology(drawing):
		if chain.nodes.any(func(node):return node.begins_with("corner300:") or node.begins_with("b1:") or node.begins_with("corner60:")):
			print("CORNER CHAIN ",chain.nodes," score=",Tensor.Rules.local_score(drawing,chain)," path=",Tensor.Chains.Repair._simplify_path(Tensor.Rules.Router.System.Entries.joined(drawing,chain)))
	var result:Dictionary=Tensor.select(Tensor.repair_leads(drawing))
	var began:int=Time.get_ticks_msec()
	var cleared:Dictionary=Original.Optimizer.Alignment.clearance_improve(result,Original.CityPolicy.zones(source),func():return Time.get_ticks_msec()-began>120000)
	if not cleared.is_empty():result=cleared
	began=Time.get_ticks_msec()
	var junction:Dictionary=Original.Optimizer.Alignment.junction_clearance(result,Original.CityPolicy.zones(source),func():return Time.get_ticks_msec()-began>120000)
	if not junction.is_empty():result=junction
	for chain:Dictionary in Tensor.Cells.topology(result):
		if chain.nodes.any(func(node):return node.begins_with("corner300:") or node.begins_with("b1:") or node.begins_with("corner60:")):
			print("AFTER CHAIN ",chain.nodes," score=",Tensor.Rules.local_score(result,chain)," path=",Tensor.Chains.Repair._simplify_path(Tensor.Rules.Router.System.Entries.joined(result,chain)))
	assert(builder.valid(result,source,state),"Full native geometry audit failed")
	assert(Tensor.Runtime.EntryPolicy.straight_lead_issues(result).is_empty(),"A three-pixel painted normal lead is missing")
	for node:String in result.get("short_diagonal_ring_nodes",[]):
		var diagonal:int=0;var degree:int=0
		for edge:int in result.trace_ends.size():
			if result.trace_ends[edge].has(node):
				degree+=1
				if not Tensor.Rules.Router.Quality.short_diagonal_entry(result,edge,node).is_empty():diagonal+=1
		assert(diagonal<=1 and (diagonal==0 or degree==5 and node.get_slice(":",1).begins_with("C8_")),"The fifth-entry exception spread to another arm or tile")
	var measured:Array=[]
	for chain:Dictionary in Tensor.Cells.topology(result):
		if chain.nodes.has("b1:B1_route2") or chain.nodes.has("corner300:B5_route4") or chain.nodes.has("corner60:B2_route0"):measured.append({"nodes":chain.nodes,"score":Tensor.Rules.local_score(result,chain)})
	assert(Tensor.Rules.score(result)[3]<=20,"A marked detour returned")
	assert(measured.size()==3 and measured.all(func(item):return item.score[1]<=1),"Marked routes were not simplified")
	result.erase("prepared_optimization")
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	Original.store(cache,"corner-baseline/4/"+str(seed_value),drawing)
	Original.store(cache,"corner-fixed/4/"+str(seed_value),result)
	var stem:String="previews/constructor_4_"+str(seed_value)
	if job.get("pictures",false):
		drawing.trace_rendering_revision=1;result.trace_rendering_revision=1
		assert(SchematicPainter.paint(drawing).save_png(ProjectSettings.globalize_path("res://../../Codex outputs/boards/"+stem.trim_prefix("previews/")+"_before.png"))==OK)
		assert(SchematicPainter.paint(result).save_png(ProjectSettings.globalize_path("res://../../Codex outputs/boards/"+stem.trim_prefix("previews/")+"_after.png"))==OK)
	var report:Dictionary={"complete":true,"seed":seed_value,"before":before,"after":Tensor.Rules.score(result),"marked_routes":measured,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("CORNER REPORT ",report);quit()
