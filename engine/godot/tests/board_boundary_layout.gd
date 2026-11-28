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
	var collision:={"frame_bounds":[0,0,100,100],"sites":{"a":{"rect":[10,10,30,20]},"b":{"rect":[20,20,30,20]}}}
	check(not Boundary.frames_fit(collision),"wire routing cannot repair overlapping fixed city frames")
	collision.sites.b.rect=[90,20,30,20]
	check(not Boundary.frames_fit(collision),"wire routing cannot repair an outside fixed city frame")
	print("boundary layout: passed=",passed,", failed=",failed)
	quit(1 if failed else 0)
func check(ok:bool,message:String):
	if ok:passed+=1
	else:failed+=1;push_error(message)
