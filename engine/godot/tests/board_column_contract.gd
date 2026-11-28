extends SceneTree
const Quality = preload("res://core/map/board_quality.gd")
const Cleanup = preload("res://core/map/board_route_cleanup.gd")
var passed := 0
var failed := 0
func _initialize() -> void:
	for pair in [[4,1795862029],[4,3812116763],[4,122319638],[4,1795618768],[2,3812116763],[3,3812116763]]:
		print("COLUMN_CASE ",pair)
		var state := GameSetup.new_game(GameScreen.player_ids_for(pair[0]),pair[1])
		var drawing := BoardSchematic.build(state)
		verify(BoardSchematic._drawing_score(drawing,Quality.inspect(drawing)) == 0,"valid geometry: "+str(pair))
		verify(drawing.slots.size() == state.graph.slots.size(),"all troop spaces survive")
		verify(drawing.get("column_axes",[]).size() == 5,"every central tile and player count has five column axes")
		verify(Quality.layout_issues(drawing).is_empty(),"every central tile follows the same spacing contract")
		var missing := drawing.duplicate(true)
		missing.erase("column_axes")
		verify(Quality.layout_issues(missing).has("missing_column_axes"),"a grid cannot silently fall back to unconstrained columns")
		if pair==[4,1795862029]:
			var lolth: Array=drawing.sites["corner0:B2_site0"].rect
			var vrith: Array=drawing.sites["corner0:B2_site1"].rect
			verify(vrith[0]+vrith[2]<lolth[0] and vrith[1]+vrith[3]==lolth[1]+lolth[3],"reported boundary hub puts Vrith left of Lolth on the same bottom boundary")
			var vertical:=false
			for chain: Dictionary in Cleanup.Chains.chains(drawing):
				if not chain.nodes.has("c_s2:C1_site1") or not chain.nodes.has("c_s3:C6_site0"):continue
				vertical=true
				var common: float=drawing.rings[chain.nodes[1]][0]
				for edge: int in chain.edges:
					var path: Array=drawing.traces[edge]
					for k in range(0,path.size(),2):
						if path[k]!=common:vertical=false
			verify(vertical,"reported Spiral--Black Gate chain and both markers share one vertical axis")
		if pair[0] == 4 and not drawing.fixed_sites.is_empty():
			verify(drawing.column_axes.size() == 5,"five explicit column axes")
			verify(Quality.layout_issues(drawing).is_empty(),"uniform columns and centred Web")
			var web: Array = drawing.sites["a:A3_site6"].rect
			verify(absf(web[0]+web[2]*0.5-drawing.size[0]*0.5) <= 0.5,"Web is centred on the nearest native pixel")
			verify(drawing.size[0]-8 <= 647 and drawing.size[1]-8 <= 316,"native 1:1 drawing fits the fixed UI")
			var drift := drawing.duplicate(true)
			drift.column_axes[1] += 2
			verify(Quality.layout_issues(drift).has("unequal_step"),"validator rejects unequal column spacing")
			drift = drawing.duplicate(true)
			drift.sites["a:A3_site6"].rect[0] += 2
			verify(Quality.layout_issues(drift).has("web_not_centred"),"validator rejects shifted Web")
		if pair == [4,3812116763]:
			var id := "corner180:B3_route0"
			verify(Cleanup._excess(Cleanup._joined(drawing,id,Cleanup._incident(drawing,id))) == 0,"reported hook is absent")
	print("column contract: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)
func verify(ok: bool, message: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		push_error(message)
