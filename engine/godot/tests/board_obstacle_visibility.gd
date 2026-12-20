extends SceneTree
const Visibility=preload("res://../../tools/board/board_visibility_obstacle_experiment.gd")
const Chains=preload("res://core/map/board_chain_layout.gd")
var passed:=0
var failed:=0
func _initialize():
	check_obstacle_turn_bound()
	check_unobstructed_turn_order()
	print("experimental obstacle visibility: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)
func check(ok:bool,message:String):
	if ok:passed+=1
	else:failed+=1;push_error(message)

func check_obstacle_turn_bound():
	var fixture:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/board_seed34_corridor.json"));var s:Dictionary=fixture.drawing;var chain:Dictionary=fixture.chain
	chain.edges=chain.edges.map(func(value):return int(value));var before:=var_to_bytes(s);var answer:=[{}]
	var accept:Callable=func(path):
		var candidate:=Chains._place_path(s,chain,path,true,{},true,true)
		if candidate.is_empty() or not Chains._valid(candidate) or not Chains.Quality.rendered_entry_issues(candidate,false).is_empty() or not Chains.Quality.TraceGeometry.visible_strokes(candidate).issues.is_empty():return false
		answer[0]=candidate;return true
	var direct_work:={"resume":true,"obstacle_turn_bound":true};var begin:=Time.get_ticks_msec()
	var direct:=Visibility.route(s,chain,{}, {},accept,Callable(),false,true,direct_work)
	print("OBSTACLE TURN CORRIDOR ms=",Time.get_ticks_msec()-begin," steps=",direct_work.get("steps",0))
	check(not direct.is_empty() and not answer[0].is_empty() and direct_work.get("turn_bound_used",false) and var_to_bytes(s)==before and answer[0].trace_ends==s.trace_ends,"a real forced detour activates the stronger bound and retains complete geometry, fixed cities, owners and exact graph links")
	var work:={"resume":true,"obstacle_turn_bound":true};var resumed:=[];var slices:=0
	for attempt in 100:
		var limit:=int(work.get("steps",0))+97;slices+=1
		resumed=Visibility.route(s,chain,{}, {},accept,func():return int(work.get("steps",0))>=limit,false,true,work)
		if not resumed.is_empty() or work.get("done",false):break
	check(slices>1 and resumed==direct,"the obstacle component bound survives search slicing and preserves the exact uninterrupted accepted path")
	var old_key:String=work.key;work.obstacle_turn_bound=false
	Visibility.route(s,chain,{}, {},func(_path):return true,Callable(),false,true,work)
	check(work.key!=old_key and not work.get("obstacle_turn_bound",false),"changing the lower-bound policy invalidates saved frontier labels instead of mixing heuristics from different searches")

func check_unobstructed_turn_order():
	var s:={"size":[100,60],"frame_bounds":[0,0,100,60],"sites":{"a":{"rect":[0,10,20,20]},"b":{"rect":[80,10,20,20]}},"rings":{},"slots":{},"ports":{},"traces":[[10,20,90,20]],"trace_ends":[["a","b"]]}
	var chain:={"nodes":["a","b"],"edges":[0]};var before:=var_to_bytes(s)
	var ordinary:=Visibility.route(s,chain,{}, {},Callable())
	var work:={"resume":true,"obstacle_turn_bound":true}
	var selected:=Visibility.route(s,chain,{}, {},Callable(),Callable(),false,false,work)
	check(not selected.is_empty() and selected==ordinary and work.has("turn_bound_used") and not work.turn_bound_used and var_to_bytes(s)==before,"a passable cheapest turn layer retains the exact established path order and immutable input instead of enabling a needless stronger heuristic")
