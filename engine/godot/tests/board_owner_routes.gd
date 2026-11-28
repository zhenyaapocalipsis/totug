extends SceneTree

const Quality=preload("res://core/map/board_quality.gd")
const Cleanup=preload("res://core/map/board_route_cleanup.gd")
const Repair=preload("res://core/map/board_route_repair.gd")
var passed:=0
var failed:=0

func _initialize():
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),1257878398)
	var drawing:=BoardSchematic.build(state)
	check(not drawing.has("quality_issues"),"owner route drawing satisfies the geometry contract")
	check(Quality.topology_issues(drawing,state.graph).is_empty(),"owner route changes preserve the exact game graph and hit targets")
	var vrith: Array=drawing.sites["corner0:B2_site1"].rect
	check(vrith[1]+vrith[3]==drawing.frame_bounds[1]+drawing.frame_bounds[3],"Vrith reaches the bottom boundary")
	var marker:="c7:C7_route3"
	var spider_path:=Repair._simplify_path(Cleanup._joined(drawing,marker,Cleanup._incident(drawing,marker)))
	check(spider_path.size()<=6,"Spiderhome--Red Gate uses at most one visible bend through its marker")
	marker="corner0:B2_route1"
	var lower_path:=Repair._simplify_path(Cleanup._joined(drawing,marker,Cleanup._incident(drawing,marker)))
	check(lower_path.size()<=6,"Lolth--Iron Wastes passes above Vrith with at most one visible bend")
	var shape:=Cleanup.inspect(drawing)
	print("OWNER SHAPE ",shape)
	check(shape.bends<=25 and shape.detour<=12 and shape.bad_entries<=1,"owner approved layout is not degraded by later global clearance placement")
	var flat:=Repair._flatten_ports(drawing)
	var simple_magma:=false
	for edge in flat.trace_ends.size():
		if flat.trace_ends[edge].has("c_n3:C1_site2") and flat.trace_ends[edge].has("c_s3:C3_site2"):
			simple_magma=Cleanup._visible_route(flat,edge).size()<=8
	check(simple_magma,"Magma--Iron Wastes has no intermediate rise")
	print("owner routes: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)

func check(ok:bool,message:String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
