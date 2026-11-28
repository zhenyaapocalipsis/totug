extends SceneTree
const Chains=preload("res://core/map/board_chain_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")
const Spacing=preload("res://core/map/board_spacing.gd")
var passed:=0
var failed:=0
func _initialize():
	# Two markers and a drawing join form one road, not three independent jobs.
	var s:={"size":[120,160],"sites":{"top":{"rect":[30,5,50,24],"slots":{}},"bottom":{"rect":[30,125,50,24],"slots":{}}},"rings":{"a":[45,50],"b":[60,100]},"ports":{"p":[52,75]},"slots":{"a":{"x":45,"y":50,"owner":"red"},"b":{"x":60,"y":100}},"trace_ends":[["top","a"],["a","p"],["p","b"],["b","bottom"]],"traces":[[45,20,45,50],[45,50,45,75,52,75],[52,75,60,75,60,100],[60,100,60,130]]}
	var chains:=Chains.chains(s)
	check(chains.size()==1,"degree-two markers and ports are contracted into one complete connection")
	var partial:={"sites":{},"rings":{},"ports":{},"trace_ends":[["unknown_a","unknown_b"]],"traces":[[5,5,20,5,20,20]]}
	check(Chains.chains(partial).is_empty(),"symbolic endpoints without node geometry are left to ordinary wire cleanup")
	partial.ports={"unknown_a":[5,5],"unknown_b":[20,20]}
	check(Chains.chains(partial).is_empty(),"terminal technical ports remain ordinary wires without city or marker footprints")
	var result:=Chains.straight(s,chains[0])
	check(not result.is_empty(),"straight corridor is found for the complete chain")
	if not result.is_empty():
		check(result.rings.a[0]==result.rings.b[0] and result.rings.a[0]==result.ports.p[0],"both markers and the join share one vertical axis")
		check(result.rings.a[1]<result.ports.p[1] and result.ports.p[1]<result.rings.b[1],"marker order is preserved")
		check(result.trace_ends==s.trace_ends and result.slots.keys()==s.slots.keys(),"every original game link and troop space survives")
		check(result.slots.a.owner=="red","moving a marker preserves its metadata")
		check(Quality.inspect(result).crossings==0 and Quality.inspect(result).foreign_hits==0,"straight chain has no collisions")
	var blocked:=s.duplicate(true)
	blocked.sites.obstacle={"rect":[25,65,60,20],"slots":{}}
	check(Chains.straight(blocked,chains[0]).is_empty(),"a blocked common corridor is rejected instead of drawing through a city")
	var fan:=s.duplicate(true)
	fan.ports.extra=[90,50];fan.trace_ends.append(["a","extra"]);fan.traces.append([45,50,90,50])
	var branching_kept:=true
	for chain: Dictionary in Chains.chains(fan):
		if (chain.nodes as Array).slice(1,-1).has("a"):branching_kept=false
	check(branching_kept,"a degree-three marker is a true junction and cannot be contracted")
	var narrow:={"size":[170,110],"sites":{"a":{"rect":[30,10,50,24],"slots":{}},"b":{"rect":[90,10,50,24],"slots":{}}},"rings":{"marker":[85,65]},"ports":{},"slots":{"marker":{"x":85,"y":65}},"trace_ends":[["a","marker"],["marker","b"]],"traces":[[55,22,55,65,85,65],[85,65,115,65,115,22]]}
	var around:=Chains.reroute(narrow,Chains.chains(narrow)[0],{"left":20000})
	check(not around.is_empty(),"a narrow city gap triggers a two-bend corridor with room for the complete marker")
	if not around.is_empty():
		check(around.rings.marker[1]>43,"marker lies below the city frames with its full radius and clearance")
		check(Quality.inspect(around).ring_entries.is_empty(),"a marker at a turn uses exact central diameters")
	var reserved:={"size":[120,160],"sites":{"top":{"rect":[30,5,50,24],"slots":{}},"bottom":{"rect":[30,125,50,24],"slots":{}}},"rings":{"a":[45,50],"b":[45,100]},"ports":{},"slots":{"a":{"x":45,"y":50},"b":{"x":45,"y":100}},"trace_ends":[["top","a"],["a","b"],["b","bottom"]],"traces":[[45,20,45,50],[45,50,45,100],[45,100,45,130]]}
	var bent:=reserved.duplicate(true)
	bent.rings.b=[55,100];bent.slots.b.x=55
	bent.traces[1]=[45,50,45,75,55,75,55,100];bent.traces[2]=[55,100,55,130]
	check(Quality.inspect(bent).crossings==0 and Quality.inspect(bent).foreign_hits==0,"a staircase can be collision-free but still violate a reserved straight corridor")
	check(not Spacing._keeps_straight_links(reserved,bent),"later spacing moves cannot break a complete straight chain without a hex port")
	print("board chains: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)
func check(ok:bool,message:String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
