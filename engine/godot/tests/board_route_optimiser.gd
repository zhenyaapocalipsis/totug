extends SceneTree
const Optimiser=preload("res://core/map/board_route_optimiser.gd")
const Quality=preload("res://core/map/board_quality.gd")
var passed:=0
var failed:=0
func _initialize():
	var s:={"size":[180,150],"sites":{"a":{"rect":[10,10,40,24],"slots":{}},"b":{"rect":[120,100,40,24],"slots":{}}},"rings":{"r":[30,65]},"ports":{},"slots":{"r":{"x":30,"y":65,"owner":"red"}},"trace_ends":[["a","r"],["r","b"]],"traces":[[30,22,30,65],[30,65,30,112,140,112]]}
	var result:=Optimiser.optimise(s)
	check(Optimiser.inspect(result).unoccupied_turns==0,"a movable marker occupies the bend instead of remaining on a straight segment")
	check(result.rings.r==[30,112],"the marker moves to the exact corner")
	check(result.slots.r.owner=="red" and result.trace_ends==s.trace_ends,"marker identity, owner and graph links survive")
	check(Quality.inspect(result).city_entries.is_empty() and Quality.inspect(result).ring_entries.is_empty(),"both city and marker entries are normal")
	var tangent:=s.duplicate(true);tangent.normal_city_entries=true;tangent.traces[0]=[30,10,60,10,60,65,30,65]
	check(Quality.inspect(tangent).city_entries.size()==1,"a tangent running along a city frame is rejected")
	var corner:=s.duplicate(true);corner.normal_city_entries=true;corner.traces[0]=[10,22,10,65,30,65]
	check(Quality.inspect(corner).city_entries.size()==1,"a city corner cannot be used as an entry pin")
	print("route optimiser: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)
func check(ok: bool,message: String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
