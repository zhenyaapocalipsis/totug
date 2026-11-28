extends SceneTree
const Boundary=preload("res://core/map/board_boundary_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")
var passed:=0
var failed:=0
func _initialize():
	for top in [true,false]:
		for side in [-1,1]:
			for gap in [3,6,10]:
				var y:=4 if top else 120
				var s:={"size":[400,164],"frame_bounds":[4,4,392,156],"column_axes":[40,120,200,280,360],"column_by_hex":{"hub":2},"edge_sites":{"hub:primary":[false,true]},"sites":{"hub:primary":{"rect":[167,y,66,40],"slots":{"unit":[180,y+20]}},"hub:secondary":{"rect":[177,70,33,26],"slots":{}}},"rings":{},"ports":{},"slots":{"unit":{"x":180,"y":y+20}},"trace_ends":[["hub:primary","hub:secondary"]],"traces":[[200,y+20,193,83]],"grid":true}
				var result:=Boundary.pack(s.duplicate(true),side,gap)
				var primary: Array=result.sites["hub:primary"].rect
				var satellite: Array=result.sites["hub:secondary"].rect
				check(primary[0]+primary[2]*0.5==200,"primary city stays on the common grid axis")
				check((satellite[1]==4) if top else (satellite[1]+satellite[3]==160),"satellite shares the frame boundary")
				check((primary[0]-satellite[0]-satellite[2]==gap) if side<0 else (satellite[0]-primary[0]-primary[2]==gap),"side and native-pixel gap are explicit parameters")
				check(result.trace_ends==s.trace_ends and result.slots.keys()==s.slots.keys(),"packing preserves the exact graph and troop-space identities")
				check(Quality.layout_issues(result).is_empty(),"anchored multi-city hub obeys the grid contract")
				check(Boundary.frames_fit(result),"fixed city frames fit before routing begins")
				var again:=Boundary.pack(result.duplicate(true),side,gap)
				check(again.sites==result.sites,"boundary packing is idempotent")
	for top in [true,false]:
		var y:=4 if top else 120
		var s:={"size":[400,164],"frame_bounds":[4,4,392,156],"column_axes":[40,120,200,280,360],"column_by_hex":{"hub":2},"edge_sites":{"hub:primary":[false,true]},"sites":{"hub:primary":{"rect":[137,y,66,40],"slots":{}},"hub:secondary":{"rect":[230,70,33,26],"slots":{}}},"rings":{},"ports":{},"slots":{},"trace_ends":[["hub:primary","hub:secondary"]],"traces":[[180,y+20,246,83]],"grid":true}
		var aligned:=Boundary.pack(s.duplicate(true),0,0)
		var secondary: Array=aligned.sites["hub:secondary"].rect
		check(aligned.sites["hub:primary"].rect[0]==137 and secondary[0]==230,"row-only alignment keeps both x coordinates")
		check((secondary[1]==4) if top else (secondary[1]+secondary[3]==160),"row-only satellite reaches the board boundary")
		check(Quality.layout_issues(aligned).is_empty(),"row-only alignment preserves the existing group grid axis")
		check(Boundary.frames_fit(aligned),"row-only city frames fit")
		check(Boundary.pack(aligned.duplicate(true),0,0).sites==aligned.sites,"row-only alignment is idempotent")
	var collision:={"frame_bounds":[0,0,100,100],"sites":{"a":{"rect":[10,10,30,20]},"b":{"rect":[20,20,30,20]}}}
	check(not Boundary.frames_fit(collision),"wire routing cannot repair overlapping fixed city frames")
	collision.sites.b.rect=[90,20,30,20]
	check(not Boundary.frames_fit(collision),"wire routing cannot repair an outside fixed city frame")
	var blocked:={"size":[220,120],"frame_bounds":[4,4,212,112],"edge_sites":{"h:a":[false,true],"h:b":[false,true],"t":[false,true]},"sites":{"h:a":{"rect":[20,90,40,26],"slots":{}},"h:b":{"rect":[65,90,40,26],"slots":{}},"t":{"rect":[140,90,40,26],"slots":{}},"u":{"rect":[65,4,40,26],"slots":{}}},"rings":{"r0":[72,80],"r1":[130,80]},"ports":{},"slots":{"r0":{"x":72,"y":80},"r1":{"x":130,"y":80}},"trace_ends":[["h:a","r0"],["r0","r1"],["r1","t"],["h:b","u"]],"traces":[[40,103,40,80,72,80],[72,80,72,126,130,126,130,80],[130,80,160,80,160,103],[85,90,85,29]]}
	var main:={"nodes":["h:a","r0","r1","t"],"edges":[0,1,2]}
	var opened:=Boundary.open_chain_corridor(blocked,main,{"left":100000})
	check(not opened.is_empty(),"a co-pinned city can move jointly with the marker chain blocking its new position")
	if not opened.is_empty():
		check(opened.trace_ends==blocked.trace_ends and opened.slots.keys()==blocked.slots.keys(),"joint boundary repair preserves all links and troop spaces")
		check(Boundary.Chains._valid(opened) and opened.sites["h:a"].rect==blocked.sites["h:a"].rect,"joint boundary repair keeps the remaining anchor and validates every road")
	print("boundary layout: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)
func check(ok:bool,message:String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
