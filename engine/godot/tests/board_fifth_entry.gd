extends SceneTree
const Quality=preload("res://core/map/board_quality.gd")
const Router=preload("res://core/map/board_frame_router.gd")
const Core=preload("res://../../tools/board/board_constructor_compact_core.gd")
var failed:int=0
var passed:int=0

func _initialize():
	var fixture:Dictionary={"sites":{},"rings":{"r":[90,90]},"slots":{"r":{"x":90,"y":90}},"ports":{},"short_diagonal_ring_nodes":["r"],"size":[200,190],"frame_bounds":[0,0,200,190],"city_gap":4,"ring_gap":4,"ring_city_gap":4,"city_trace_gap":2,"ring_trace_gap":2,"parallel_trace_gap":2,"normal_city_entries":true,"traces":[[90,90,90,26],[90,90,153,90],[90,90,90,153],[90,90,40,90],[90,90,99,81,120,81,120,24,133,24]],"trace_ends":[["r","N"],["r","E"],["r","S"],["r","W"],["r","NE"]]}
	for row:Array in [["N",[70,0,40,30]],["E",[150,75,40,26]],["S",[70,150,40,40]],["W",[0,75,44,26]],["NE",[130,0,40,30]]]:fixture.sites[row[0]]={"rect":row[1],"slots":{}}
	var q:Dictionary=Quality.inspect(fixture)
	check(int(q.diagonals)==0 and q.ring_entries.is_empty(),"one short radial diagonal is a legal fifth entry")
	check(Quality.rendered_entry_issues(fixture,false).is_empty(),"the fifth entry stays legal after integer rasterisation")
	check(Router.new()._valid(fixture),"the complete five-way drawing passes raw and rendered spacing checks")
	check(Router.System.score(fixture).slice(0,3)==[0,0,0],"the fifth entry satisfies the same lead and marker-turn requirements")
	var bad:Dictionary=fixture.duplicate(true);bad.erase("short_diagonal_ring_nodes")
	check(int(Quality.inspect(bad).diagonals)>0,"ordinary circles retain their four cardinal entry rule")
	bad=fixture.duplicate(true);bad.traces[4]=[90,90,103,77,120,77,120,24,133,24]
	check(int(Quality.inspect(bad).diagonals)>0,"a long diagonal is rejected")
	bad=fixture.duplicate(true);bad.traces[4]=[90,91,99,82,120,82,120,24,133,24]
	check(int(Quality.inspect(bad).diagonals)>0,"an off-centre diagonal is rejected")
	bad=fixture.duplicate(true);bad.traces[2]=[90,90,99,99,99,153,90,153]
	check(not Quality.rendered_entry_issues(bad,false).is_empty(),"two diagonal entries at one ring are rejected")
	check(not Quality.diagonal_pixels_hit_rect(Vector2(50,50),Vector2(59,41),Rect2(49.5,39.5,5,5)),"a city beside the diagonal's empty bounding corner is not a collision")
	check(Quality.diagonal_pixels_hit_rect(Vector2(50,50),Vector2(59,41),Rect2(54.5,43.5,3,3)),"a real diagonal/node clearance hit remains a collision")
	var cut:Dictionary=fixture.duplicate(true);cut.traces=cut.traces.slice(0,3);cut.trace_ends=cut.trace_ends.slice(0,3)
	check(Core.ring_port_capacity(cut,"r",2).complete,"three intrinsic branches leave one cardinal and one approved diagonal port")
	check(not Core.ring_port_capacity(cut,"r",3).complete,"four diagonal quadrants do not become four extra ports")
	check(not Core.ring_port_capacity(fixture,"r",1).complete,"an already occupied fifth port cannot be reused")
	print("FIFTH ENTRY passed=",passed," failed=",failed);quit(0 if failed==0 else 1)

func check(valid:bool,label:String)->void:
	if valid:passed+=1
	else:failed+=1;push_error(label)
