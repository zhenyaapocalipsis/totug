extends SceneTree

const Zones=preload("res://core/map/board_tile_zones.gd")
const Cities=preload("res://core/map/board_city_spacing.gd")
const Topology=preload("res://core/map/board_boundary_topology.gd")
const Quality=preload("res://core/map/board_quality.gd")
var passed:=0
var failed:=0

func _initialize():
	var cases: Array=[[2,11],[3,9],[4,1795524668],[4,1795524757],[4,1795524744],[4,23],[4,34],[4,61],[4,69],[4,83],[4,94],[4,130],[4,139],[4,156],[4,158],[4,226],[4,286],[4,1],[4,9],[4,108],[4,203],[4,205],[4,257],[4,96],[4,147],[4,300],[4,220],[2,30],[2,9],[2,13],[2,25],[3,25],[2,42],[4,3221895556],[4,3968790003],[2,1821098108],[4,1257878398],[4,3],[4,11]]
	var samples:=[]
	for pair: Array in cases:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(pair[0]),pair[1]);var started:=Time.get_ticks_msec()
		var raw:=BoardSchematic.frame_seed(state);var placed:=Cities.separate(Zones.attach(raw));var selected:=Topology.arrange(placed);var elapsed:=Time.get_ticks_msec()-started
		check(raw.get("frame_seed_only",false) and not raw.get("grid_routed",true),"%s: the seed skips the old wire constructor and carries no routed-board certificate"%str(pair))
		check(selected.complete,"%s: boundary selection succeeds"%str(pair))
		if not selected.complete:print("FRAME SEED FAILURE ",pair," ",selected.reason);continue
		var result: Dictionary=selected.drawing
		check(Zones.issues(result).is_empty() and Quality.city_spacing_issues(result).is_empty(),"%s: complete city cells, exact free centres, pinned border sides and 8px spacing"%str(pair))
		check(Quality.topology_issues(result,state.graph).is_empty(),"%s: every original connection, owner and hit target remains represented"%str(pair))
		check(elapsed<1000,"%s: complete frame preflight is below one second (%s ms)"%[str(pair),elapsed])
		samples.append({"players":pair[0],"seed":pair[1],"ms":elapsed,"selection_checks":result.get("boundary_selection_checks",0),"released":result.get("released_edge_pins",{})})
		print("FRAME SEED ",pair," ms=",elapsed)
	var output:=FileAccess.open(ProjectSettings.globalize_path("res://../../tools/board/work/legacy/frame_seed_samples.json"),FileAccess.WRITE);output.store_string(JSON.stringify(samples,"\t"))
	print("frame seed: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)

func check(ok: bool,message: String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
