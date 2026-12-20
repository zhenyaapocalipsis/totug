extends SceneTree

const Shape=preload("res://core/map/board_orthogonal_shape.gd")
const Topology=preload("res://core/map/board_boundary_topology.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const Cities=preload("res://core/map/board_city_spacing.gd")
var passed:=0
var failed:=0

func _initialize():
	var triangle:={"rotation":[[1,2],[2,0],[0,1]],"fixed":{0:[1,3],1:[1,3],2:[1,3]},"outer":Vector2i(1,0),"anchor":Vector2i(0,1)}
	var solved:=Shape.solve(triangle)
	check(solved.complete and solved.cost==2,"three prescribed 90-degree corners require exactly one extra bend (cost two)")
	check(_certificate(solved),"triangle angles and signed edge bends certify every face rotation")
	var troop_triangle:=triangle.duplicate(true);troop_triangle.nodes=[{"ring":"r"},{},{}]
	var troop_solved:=Shape.solve(troop_triangle)
	check(troop_solved.complete and troop_solved.marker_turns==1 and troop_solved.cost==3,"a prescribed troop turn is counted and charged alongside the free bend")
	var changed:=Shape.with_ring_turns(troop_solved,{0:3})
	check(changed.complete and changed.marker_turns==1 and _certificate(changed),"changing a troop angle re-solves and certifies the complete face system")
	var impossible:=triangle.duplicate(true);impossible.straight={Vector2i(0,1):true,Vector2i(0,2):true,Vector2i(1,2):true}
	check(not Shape.solve(impossible).complete,"three 90-degree corners cannot make a straight-sided triangle")
	var cases: Array=[[2,11],[3,9],[4,1795524668]]
	if OS.get_environment("BOARD_SHAPE_ALL")=="1":cases.append_array([[4,1795524757],[4,1795524744],[4,23],[4,34],[4,61],[4,69],[4,83],[4,94],[4,130],[4,139],[4,156],[4,158],[4,226],[4,286],[4,1],[4,9],[4,108],[4,203],[4,205],[4,257],[4,96],[4,147],[4,300],[4,220],[2,30],[2,9],[2,13],[2,25],[3,25],[2,42],[4,3221895556],[4,3968790003],[2,1821098108],[4,1257878398]])
	var samples:=[]
	for pair: Array in cases:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(pair[0]),pair[1])
		var source:=Cities.separate(Zones.attach(BoardSchematic.frame_seed(state)))
		var ordered:=Topology.arrange(source)
		if not ordered.complete:check(false,"topology preparation "+str(pair));continue
		source=ordered.drawing
		var original:=var_to_bytes(source);var started:=Time.get_ticks_msec()
		solved=Shape.build(source)
		var elapsed:=Time.get_ticks_msec()-started
		print("ORTHOGONAL SHAPE ",pair," complete=",solved.complete," reason=",solved.get("reason","")," ms=",elapsed," weighted_cost=",solved.get("cost",-1))
		samples.append({"players":pair[0],"seed":pair[1],"complete":solved.complete,"ms":elapsed,"free_bends":solved.get("free_bends",-1),"marker_turns":solved.get("marker_turns",-1)})
		check(solved.complete,"%s: whole plane graph admits a consistent orthogonal representation"%str(pair))
		if not solved.complete:continue
		check(_certificate(solved),"%s: all vertex angles, face rotations and reversed directions certify the shape"%str(pair))
		var pinned:=true
		for v: int in solved.physical:
			var node: Dictionary=solved.nodes[v]
			if not node.has("frame") and not (node.has("city") and source.edge_sites.get(node.city,[false,false]).has(true)):continue
			for w: int in solved.physical[v]:
				if solved.directions[Vector2i(v,w)]!=solved.physical[v][w]:pinned=false
		check(pinned and var_to_bytes(source)==original,"%s: pinned city orientation and original input remain intact"%str(pair))
	print("orthogonal shape: passed=",passed,", failed=",failed)
	var output:=FileAccess.open(ProjectSettings.globalize_path("res://../../tools/board/work/legacy/orthogonal_shape_samples.json"),FileAccess.WRITE);output.store_string(JSON.stringify(samples,"\t"))
	quit(1 if failed else 0)

func _certificate(s: Dictionary) -> bool:
	if not s.get("complete",false):return false
	for v in s.rotation.size():
		var total:=0
		for w: int in s.rotation[v]:
			var pair:=Vector2i(v,w);var angle: int=s.angles[pair]
			if angle<1 or angle>4:return false
			total+=angle
			if s.bends[pair]!=-s.bends[Vector2i(w,v)]:return false
			if posmod(s.directions[pair]+s.bends[pair]+2,4)!=s.directions[Vector2i(w,v)]:return false
		if total!=4:return false
	for f in s.faces.size():
		var total:=0
		for pair: Vector2i in s.faces[f]:total+=2-s.angles[pair]+s.bends[pair]
		if total!=(-4 if f==s.outer_face else 4):return false
	for edge: Vector2i in s.get("straight",{}):
		if s.bends[edge]!=0:return false
	return true

func check(ok: bool,message: String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
