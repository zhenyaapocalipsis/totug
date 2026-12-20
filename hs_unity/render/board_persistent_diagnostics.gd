extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const Store=preload("res://net/board_stock_store.gd")
const ROOT="res://../../Codex outputs/board_constructor/connector_bank/"

func _initialize():
	var args:=OS.get_cmdline_user_args();var boards:Array=[]
	for players:int in [2,4]:
		var path:String="user://local_board_stock/"+("two/" if players==2 else "")
		var store:=Store.new(path,players)
		var items:Array=store.entries.duplicate()
		if not store.draft.is_empty():items.append(store.draft)
		for item:Dictionary in items:
			var entry:Dictionary=store.load_entry(item,item==store.draft)
			if entry.is_empty():continue
			var drawing:Dictionary=entry.schematic;var roads:Array=[]
			if int(entry.seed)==2595513743:
				for i:int in drawing.traces.size():
					var path_points:Array=drawing.traces[i]
					var right:bool=false
					for k:int in range(0,path_points.size(),2):
						if float(path_points[k])>490:right=true
					if right:roads.append({"ends":drawing.trace_ends[i],"points":path_points})
			if int(entry.seed)==2595513743:
				var chains:Array=[]
				var tensor=Builder.Prepared.Optimizer.Tensor
				for chain:Dictionary in tensor.Cells.topology(drawing):
					if chain.nodes.has("b1:B1_site0") or chain.nodes.has("corner60:B2_site0"):
						chains.append({"nodes":chain.nodes,"score":tensor.Rules.local_score(drawing,chain),"skipped_by_road_optimizer":not tensor.Rules.adapter_points(drawing,chain).is_empty()})
				boards.append({"players":players,"seed":entry.seed,"draft":item==store.draft,"qualified":Builder.qualified(drawing),"valid":Builder.validate(GameSetup.new_game(GameScreen.player_ids_for(players),int(entry.seed)),drawing),"score":Builder.Prepared.Strict.Rules.score(drawing),"settled":drawing.get("prepared_optimization",{}).get("settled",false),"optimization_ms":drawing.get("prepared_optimization",{}).get("ms",0),"corner_chains":chains,"right_roads":roads})
	var report:Dictionary={"complete":true,"boards":boards,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("LOCAL DIAGNOSTICS ",JSON.stringify(boards));quit()
