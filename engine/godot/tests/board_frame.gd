extends SceneTree

## The viewport is fixed by the surrounding UI, not by a generated board's extent.
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		push_error(message)

func _edge_key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

func _logical_edges(state: GameState) -> Dictionary:
	var result := {}
	for slot: String in state.graph.slots:
		var a := BoardSchematic._node_of(state.graph,slot)
		for neighbour: String in state.graph.adjacent_slots(slot):
			var b := BoardSchematic._node_of(state.graph,neighbour)
			if a!=b: result[_edge_key(a,b)]=true
	for site: String in state.graph.sites:
		for neighbour: String in state.graph.adjacent_sites(site):
			result[_edge_key(site,neighbour)]=true
	return result

func _drawn_edges(drawing: Dictionary) -> Dictionary:
	var adjacency := {}
	for edge: Array in drawing.trace_ends:
		for end in 2:
			if not adjacency.has(edge[end]): adjacency[edge[end]]={}
			adjacency[edge[end]][edge[1-end]]=true
	for port: String in drawing.ports:
		if not adjacency.has(port): continue
		var neighbours: Array=adjacency[port].keys()
		for a: String in neighbours:
			adjacency[a].erase(port)
			for b: String in neighbours:
				if a!=b: adjacency[a][b]=true
		adjacency.erase(port)
	var result := {}
	for a: String in adjacency:
		for b: String in adjacency[a]: result[_edge_key(a,b)]=true
	return result

func _run() -> void:
	for pair in [[2,7],[2,42],[3,9],[4,7],[4,3812116763],[4,1795524757],[4,1795711946],[4,1795524744]]:
		var screen := GameScreen.new(pair[1],[],GameScreen.player_ids_for(pair[0]),GameSetup.MODE_STANDARD)
		root.add_child(screen)
		for _i in 8: await process_frame
		var cid: String = screen.server.state.players[screen.server.state.current_player()].deck.hand[0]
		var view: Dictionary = screen._view.duplicate(true)
		view["pending_decision"] = {"player_id":screen.viewer_id,"source_card":cid,"choice_type":"target_site","prompt":"Choose a site","legal_options":["a:A2_site0"]}
		screen._decision_dialog.update_from_view(view,screen.viewer_id)
		for _i in 8: await process_frame
		var panel := screen._board_panel
		panel._ensure_view()
		var area := panel.get_global_rect()
		check(area == Rect2(168,25,633,306),"Fixed board viewport: %s" % [pair])
		check(area.position.x-screen._deck_tracker.get_global_rect().end.x == 8,"Deck gap is eight pixels")
		check(screen._market_panel.get_global_rect().position.x-area.end.x == 8,"Market gap is eight pixels")
		check(area.position.y-screen._end_turn_area.get_global_rect().end.y == 8,"End Turn gap is eight pixels")
		check(screen._decision_dialog.get_global_rect().position.y-area.end.y == 8,"Ordinary dialog gap is eight pixels")
		check(panel._zoom == 1.0,"Native card labels and troop spaces are not scaled")
		var drawing: Dictionary = panel._board["schematic"]
		check(not drawing.has("quality_issues"),"Geometry remains valid: %s" % [pair])
		check(_drawn_edges(drawing) == _logical_edges(screen.server.state),"Every drawn connection matches the unchanged game graph: %s" % [pair])
		var local_area := Rect2(Vector2.ZERO,panel.size)
		for id: String in drawing.sites:
			var r: Array = drawing.sites[id].rect
			var box := Rect2(panel._to_screen(Vector2(r[0],r[1])),Vector2(r[2],r[3]))
			check(local_area.encloses(box),"Whole city stays inside: %s %s" % [pair,id])
			var dx := minf(absf(box.position.x),absf(panel.size.x-box.end.x))
			var dy := minf(absf(box.position.y),absf(panel.size.y-box.end.y))
			check(is_zero_approx(dx) or dx > 8,"Every city near a side edge touches it: "+id)
			check(is_zero_approx(dy) or dy > 8,"Every city near a top/bottom edge touches it: "+id)
			var pinned: Array = drawing.get("edge_sites",{}).get(id,[false,false])
			if pinned[0]: check(is_zero_approx(minf(absf(box.position.x),absf(panel.size.x-box.end.x))),"Outer city frame meets a side edge exactly: "+id)
			if pinned[1]: check(is_zero_approx(minf(absf(box.position.y),absf(panel.size.y-box.end.y))),"Outer city frame meets a top/bottom edge exactly: "+id)
		for id: String in drawing.rings:
			var at: Array = drawing.rings[id]
			var centre := panel._to_screen(Vector2(at[0],at[1]))
			check(local_area.encloses(Rect2(centre-Vector2(6,6),Vector2(13,13))),"Whole tunnel troop space stays inside: "+id)
		for path: Array in drawing.traces:
			var inside := true
			var orthogonal := true
			for k in range(0,path.size(),2):
				if not local_area.has_point(panel._to_screen(Vector2(path[k],path[k+1]))): inside=false
				if k > 0 and path[k] != path[k-2] and path[k+1] != path[k-1]: orthogonal=false
			check(inside and orthogonal,"Road remains orthogonal and within the viewport")
		screen.queue_free()
		await process_frame
	print("board frame: passed %d, failed %d" % [passed,failed])
	quit(1 if failed else 0)
