extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const ROOT="res://../../tools/board/work/"

static func game_metadata(source:Dictionary)->Dictionary:
	var view:Dictionary=source.duplicate(true);var frame:Array=view.frame_bounds
	view.column_by_hex={};view.row_by_hex={};view.edge_sites={}
	for slot:String in view.tile_cells:
		view.column_by_hex[slot]=int(view.tile_cells[slot][0]);view.row_by_hex[slot]=int(view.tile_cells[slot][1])
	for node:String in view.sites:
		var r:Array=view.sites[node].rect;var pins:Array=[]
		for axis:int in 2:pins.append(r[axis]==frame[axis] or r[axis]+r[axis+2]==frame[axis]+frame[axis+2])
		view.edge_sites[node]=pins
	view=Zones.attach(view,false);view.grid=true;view.trace_rendering_revision=1
	return view

func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var failures:Array=[];var checked:int=0
	for fixture:Dictionary in job.fixtures:
		var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+fixture.path));var view:Dictionary=game_metadata(source)
		var issues:Array=Zones.issues(view)
		if not issues.is_empty():failures.append({"path":fixture.path,"issues":issues})
		checked+=1
	var report:Dictionary={"complete":failures.is_empty(),"boards":checked,"failures":failures,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
	print("ZONE PROBE ",JSON.stringify(report));quit()
