extends "board_editor.gd"

var failures:=0


func _run()->void:
	super._run()
	if rows.is_empty():return
	await process_frame
	for index:int in rows.size():
		_set_board(index)
		_check(audit.valid and audit.exportable,"bank drawing passes editor audit: %s %s" % [rows[index].file,audit.issues])
		_check(model.view.tile_zones.size()==model.state.layout.hex_by_slot.size(),"tile zones cover native tiles")
		_check(Model.Prepared.same_value(model.candidate_from(_json(model.draft_data())),model.view),"draft round trip")
		_check(Model.Prepared.same_value(model.candidate_from(_json(model.checked_data())),model.view),"checked export round trip")

	_set_board(0)
	var id:String=model.view.rings.keys()[0]
	var old:Array=model.view.rings[id].duplicate()
	var frame_id:String=model.view.sites.keys()[0]
	var original_frame:Array=model.view.sites[frame_id].rect.duplicate()
	var delta:=Vector2i(1,0)
	var candidate:Dictionary=model.move_nodes([id],delta)
	_check(model.commit(candidate) and model.view.rings[id][0]==old[0]+1,"move ring on the native pixel grid")
	for i:int in model.view.traces.size():
		var end:int=model.view.trace_ends[i].find(id)
		if end<0:continue
		var trace:Array=model.view.traces[i]
		_check(Model.Prepared.same_value(trace.slice(0,2) if end==0 else trace.slice(-2),model.view.rings[id]),
			"incident trace remains attached to ring")
	_undo()
	_check(model.view.rings[id]==old and not redo_button.disabled,"undo restores ring")
	_redo()
	_check(model.view.rings[id][0]==old[0]+1 and not undo_button.disabled,"redo restores edit")
	_undo()

	var moved_city:Dictionary=model.move_nodes([frame_id],Vector2i(1000,-1000))
	var box:=Model.box(moved_city.sites[frame_id].rect)
	var zone:=Model.box(model.view.tile_zones[frame_id.get_slice(":",0)])
	_check(zone.encloses(box),"city is clamped to its own tile")
	for axis:int in 2:
		if model.view.edge_sites.get(frame_id,[false,false])[axis]:
			_check(moved_city.sites[frame_id].rect[axis]==original_frame[axis],"pinned city axis is locked")

	canvas.road_mode=true
	canvas.select_edge(0)
	var original:PackedVector2Array=Model.path_points(model.view.traces[0])
	var invalid:=original.duplicate()
	invalid[0]=Vector2(0,0)
	path_edit.text="0, 0\n"
	for corner:Vector2 in invalid.slice(1):path_edit.text+="%d, %d\n" % [corner.x,corner.y]
	_apply_points()
	_check(not audit.valid and export_button.disabled,"bad route is shown as a draft and export is disabled")
	_check(model.view.trace_ends==model.source.trace_ends,"waypoint editing leaves original game links")
	var bad_draft:Dictionary=_json(model.draft_data())
	_check(not model.candidate_from(bad_draft).is_empty(),"invalid draft is still reloadable")
	bad_draft.traces[0]=[0,0,1000000000,1]
	_check(model.candidate_from(bad_draft).is_empty(),"malformed draft is rejected")
	_undo()
	_check(audit.valid and not export_button.disabled,"undo re-enables valid export")
	_check(_edited_export(),"a checked edit exports with the obsolete optimisation proof cleared")
	_undo()

	canvas.size=Vector2(830,510)
	canvas.fit()
	var at:=Vector2(24,30)
	_check(canvas.board(canvas.screen(at)).is_equal_approx(at),"viewport coordinate transform is reversible")
	canvas.begin_route()
	canvas.cursor=original[0]
	canvas._click_route(false)
	_check(canvas.routing and canvas.route_buffer.size()==1,"route starts with a snapped pin")
	canvas.cancel_route()
	_check(not canvas.routing and canvas.route_buffer.is_empty(),"cancel drops route sketch")
	var output:="user://board_editor_contract.json"
	_check(_write_json(output,model.draft_data())==OK,"draft writes to disk")
	_read(output)
	_check(audit.valid and Model.Prepared.same_value(model.draft_data(),saved),"reopen saved draft")
	DirAccess.remove_absolute(output)
	print("BOARD EDITOR CONTRACT boards=",rows.size()," failures=",failures)
	quit(1 if failures>0 else 0)


func _json(value:Dictionary)->Dictionary:
	return JSON.parse_string(JSON.stringify(value,"",true,true))


func _edited_export()->bool:
	for edge:int in model.view.traces.size():
		var ends:Array=model.view.trace_ends[edge]
		var points:=Model.path_points(model.view.traces[edge])
		for end:int in 2:
			if not model.view.sites.has(ends[end]):continue
			var index:=0 if end==0 else points.size()-1
			var neighbour:=1 if end==0 else points.size()-2
			var normal:Vector2=(points[neighbour]-points[index]).sign()
			if normal.x==0 and normal.y==0:continue
			for sign_value:int in [1,-1]:
				var path:=points.duplicate()
				var p:=points[index]+normal*sign_value
				if not Model.box(model.view.sites[ends[end]].rect).has_point(p):continue
				path[index]=p
				if not model.commit(model.replace_route(edge,path)):continue
				var exported:=model.checked_data()
				if not exported.is_empty():
					return not exported.schematic.prepared_optimization.settled and not Model.Builder.qualified(exported.schematic)
				model.undo()
	return false


func _check(condition:bool,what:String)->void:
	if not condition:
		failures+=1
		push_error(what)
