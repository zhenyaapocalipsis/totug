extends SceneTree
const Quality = preload("res://core/map/board_quality.gd")
const Repair = preload("res://core/map/board_route_repair.gd")
const Cleanup = preload("res://core/map/board_route_cleanup.gd")
var passed := 0
var failed := 0
func _initialize():
	var tangent := {"sites":{},"rings":{"r":[20,20]},"ports":{},"traces":[[5,14,35,14]],"trace_ends":[["a","b"]]}
	check(Quality.inspect(tangent)["foreign_hits"] == 1,"A road touching a foreign marker is rejected")
	tangent.traces=[[5,12,35,12]]
	check(Quality.inspect(tangent)["foreign_hits"] == 0,"One empty pixel separates the road and marker")
	var branch := {"size":[80,80],"sites":{},"rings":{"r":[40,40]},"ports":{},"slots":{"r":{"x":40,"y":40}},"traces":[[40,40,70,40],[40,40,40,70],[40,40,42,40,42,70]],"trace_ends":[["r","a"],["r","b"],["r","c"]]}
	check(Quality.inspect(branch)["ring_entries"].size() == 1,"Two roads leaving the bottom face are rejected")
	check(Quality.ring_exit_side(branch,2,"r") == -1,"An off-centre visible exit is rejected even after a hidden bend")
	for offset in [-2,-1,1,2]:
		var off_axis := branch.duplicate(true)
		off_axis.traces[2]=[40,40,40+offset,40,40+offset,70]
		check(Quality.ring_exit_side(off_axis,2,"r") == -1,"Vertical entry must lie on the central diameter: "+str(offset))
		off_axis.traces[2]=[40,40,40,40+offset,10,40+offset]
		check(Quality.ring_exit_side(off_axis,2,"r") == -1,"Horizontal entry must lie on the central diameter: "+str(offset))
	var boundary_bend := branch.duplicate(true)
	boundary_bend.traces[2]=[40,40,40,46,30,46]
	check(Quality.ring_exit_side(boundary_bend,2,"r") == 1,"A tangent bend at the bottom cannot count as a left entry")
	var repaired := branch.duplicate(true)
	var path := Repair._route(repaired,2,[],2,1,50000,0,true)
	check(not path.is_empty(),"Router finds an unused marker face")
	if not path.is_empty(): repaired.traces[2]=path
	check(Quality.inspect(repaired)["ring_entries"].is_empty(),"Rerouted roads use distinct marker faces")
	check(repaired.trace_ends == branch.trace_ends and repaired.slots == branch.slots,"Marker repair preserves links and troop spaces")
	var state := GameSetup.new_game(GameScreen.player_ids_for(4),1257878398)
	var drawing := BoardSchematic.build(state)
	check(not drawing.has("quality_issues"),"Reported seed satisfies every geometry rule")
	check(Quality.topology_issues(drawing,state.graph).is_empty(),"Reported seed preserves the exact graph and every troop space")
	var flat := Repair._flatten_ports(drawing)
	var straightened := false
	for edge in flat.trace_ends.size():
		if flat.trace_ends[edge].has("c_n3:C1_site2") and flat.trace_ends[edge].has("c_s3:C3_site2"):
			straightened=Cleanup._visible_route(flat,edge).size() <= 8
	check(straightened,"Magma--Iron Wastes has one horizontal lane without a staircase")
	var horizontal:=false
	for chain: Dictionary in Cleanup.Chains.chains(drawing):
		if not chain.nodes.has("c_n3:C1_site1") or not chain.nodes.has("corner0:B2_site0"):continue
		horizontal=true
		var common: float=drawing.rings[chain.nodes[1]][1]
		for edge: int in chain.edges:
			var ring_trace: Array=drawing.traces[edge]
			for k in range(1,ring_trace.size(),2):
				if ring_trace[k]!=common:horizontal=false
	check(horizontal,"reported Spiral--Lolth chain and both markers share one horizontal axis")
	var vrith: Array=drawing.sites["corner0:B2_site1"].rect
	check(vrith[1]+vrith[3]==drawing.frame_bounds[1]+drawing.frame_bounds[3],"reported Vrith shares the bottom board boundary")
	var broken := drawing.duplicate(true)
	broken.traces.remove_at(0);broken.trace_ends.remove_at(0)
	check(not Quality.topology_issues(broken,state.graph).is_empty(),"The final audit rejects a missing game connection")
	broken=drawing.duplicate(true)
	var city: String = drawing.sites.keys()[0]
	broken.trace_ends.append([city,city]);broken.traces.append([1,1,2,1])
	check(not Quality.topology_issues(broken,state.graph).is_empty(),"The final audit rejects an extra game connection")
	broken=drawing.duplicate(true)
	broken.slots.erase(broken.slots.keys()[0])
	check(not Quality.topology_issues(broken,state.graph).is_empty(),"The final audit rejects a lost troop space")
	broken=drawing.duplicate(true)
	var ring: String = broken.rings.keys()[0]
	broken.slots[ring].x+=1
	check(not Quality.topology_issues(broken,state.graph).is_empty(),"The final audit rejects a displaced click target")
	print("ring entries: passed ",passed,", failed ",failed)
	quit(1 if failed else 0)
func check(ok: bool,message: String):
	if ok: passed+=1
	else: failed+=1;push_error(message)
