extends RefCounted
const Compiler=preload("res://core/map/constructor/joint_boundary.gd")
const Router=preload("res://core/map/board_frame_router.gd")
const Prepared=preload("res://core/map/prepared/constructor.gd")
static var prepared_mutex:Mutex=Mutex.new()

## The owner temporarily removed time limits to establish correct geometry.
## The budget argument is retained for BoardSchematic call compatibility.
## Optimisation is deliberately deferred until construction is accepted.
func build(state:GameState,_polish:bool=true,_budget_ms:int=0)->Dictionary:
	if state.layout.get("hex_by_slot",{}).is_empty():return {}
	# Keep the integration explicit until full quality/performance release
	# checks finish. One lock owns the prepared selector's bounded caches;
	# a server worker and a foreground game cannot mutate them concurrently.
	if int(state.layout.get("player_count",0))==4 and bool(ProjectSettings.get_setting("board/prepared_four_player",false)):
		return _prepared(state)
	var started:int=Time.get_ticks_msec();var result:Dictionary=Compiler.new().build(state)
	if not result.complete:
		# Old replays/journals may have no drawing. Decode them against the
		# audited current catalogue instead of trusting an obsolete bank hash.
		if result.get("reason","")=="stale_source_data" and int(state.layout.get("player_count",0)) in [2,4]:return _prepared(state)
		push_error("Board constructor failed: "+str(result.get("reason","unknown")));return {}
	var drawing:Dictionary=result.drawing
	var score:Array=Router.System.score(drawing)
	if not Router.new()._valid(drawing) or not Router.Quality.rendered_entry_issues(drawing,false).is_empty() or not Router.Quality.topology_issues(drawing,state.graph).is_empty() or score.slice(0,3)!=[0,0,0]:
		push_error("Board constructor final audit failed");return {}
	drawing.geometry_rules_version=12
	drawing.constructor_generation={"complete":true,"time_limit_ms":null,"ms":Time.get_ticks_msec()-started,"module_assignments":result.get("module_assignments",0),"optimisation_enabled":false}
	return drawing

func _prepared(state:GameState)->Dictionary:
	prepared_mutex.lock()
	var prepared:=Prepared.new();var result:Dictionary=prepared.build(state,10000)
	var drawing:Dictionary=prepared.for_game(result,state)
	prepared_mutex.unlock()
	if drawing.is_empty():push_error("Prepared board failed: "+str(result.get("reason","unknown")))
	return drawing
