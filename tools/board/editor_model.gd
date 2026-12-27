extends RefCounted

const Bank=preload("res://net/board_fixed_bank.gd")
const Builder=Bank.Builder
const Prepared=Builder.Prepared
const Quality=Builder.Quality
const Pixels=Builder.Rendering
const Repair=preload("res://core/map/board_route_repair.gd")
const HISTORY_LIMIT=80
const FORMAT=1

var descriptor:Dictionary
var state:GameState
var source:Dictionary
var view:Dictionary
var before:Array
var past:Array[Dictionary]=[]
var future:Array[Dictionary]=[]


func load_board(bank:RefCounted,row:Dictionary)->bool:
	var next:=GameSetup.new_game(GameScreen.player_ids_for(int(row.players)),int(row.seed))
	bank.result={}
	bank.load_entry(row,next)
	if bank.result.is_empty():return false
	descriptor=row
	state=next
	source=bank.result.schematic
	view=source
	before=Prepared.Strict.score(source)
	past.clear()
	future.clear()
	return true


func commit(candidate:Dictionary)->bool:
	if candidate.is_empty() or Prepared.same_value(candidate,view):return false
	past.append(view)
	if past.size()>HISTORY_LIMIT:past.pop_front()
	view=candidate
	future.clear()
	return true


func undo()->void:
	if past.is_empty():return
	future.append(view)
	view=past.pop_back()


func redo()->void:
	if future.is_empty():return
	past.append(view)
	view=future.pop_back()


static func box(rect:Array)->Rect2:
	return Rect2(rect[0],rect[1],rect[2],rect[3])


static func path_points(flat:Array)->PackedVector2Array:
	var points:=PackedVector2Array()
	for i:int in range(0,flat.size(),2):
		points.append(Vector2(flat[i],flat[i+1]))
	return points


func move_nodes(ids:Array,delta:Vector2i)->Dictionary:
	var draft:=view.duplicate(true)
	var moved:Dictionary={}
	var frame:=box(view.frame_bounds)
	for id:String in ids:
		var shift:=delta
		if draft.sites.has(id):
			var rect:=box(view.sites[id].rect)
			var bounds:=box(Prepared.Zones.city_bounds(view,id))
			var flags:Array=view.edge_sites.get(id,[false,false])
			for axis:int in 2:
				if flags[axis]:shift[axis]=0
				else:shift[axis]=clampi(shift[axis],ceili(bounds.position[axis]-rect.position[axis]),floori(bounds.end[axis]-rect.end[axis]))
			Prepared.Zones.translate_frame(draft,id,Vector2(shift))
		elif draft.rings.has(id):
			var p:=Vector2i(draft.rings[id][0],draft.rings[id][1])
			var radius:=Builder.Metrics.TROOP_RADIUS
			var target:Vector2i=(p+shift).clamp(Vector2i(frame.position)+Vector2i.ONE*radius,Vector2i(frame.end)-Vector2i.ONE*(radius+1))
			draft.rings[id]=[target.x,target.y]
			draft.slots[id].x=target.x
			draft.slots[id].y=target.y
			shift=target-p
		if shift!=Vector2i.ZERO:moved[id]=shift
	for edge:int in draft.traces.size():
		var flat:Array=draft.traces[edge]
		var ends:Array=draft.trace_ends[edge]
		if moved.has(ends[0]) and moved.get(ends[1])==moved[ends[0]]:
			var shift:Vector2i=moved[ends[0]]
			for i:int in range(0,flat.size(),2):
				flat[i]+=shift.x
				flat[i+1]+=shift.y
			continue
		for end:int in 2:
			var id:String=ends[end]
			if not moved.has(id):continue
			var at:int=0 if end==0 else flat.size()-2
			var target:=Vector2(flat[at],flat[at+1])
			if draft.rings.has(id):
				target=Vector2(draft.rings[id][0],draft.rings[id][1])
			else:
				var rect:=box(draft.sites[id].rect)
				var face:=Quality.city_exit_side(view,edge,id)
				var margin:=Builder.Metrics.CITY_PIN_INSET
				target=target.clamp(rect.position,rect.end-Vector2.ONE)
				if face>=0:
					var axis:=1-face%2
					target[axis]=clampf(target[axis],rect.position[axis]+margin,rect.end[axis]-margin-1)
			if target!=Vector2(flat[at],flat[at+1]):
				var adjusted:=Repair._move_endpoint(flat,end==0,target)
				if adjusted.size()>=4:flat=adjusted
		draft.traces[edge]=flat
	return draft


func replace_route(edge:int,points:PackedVector2Array)->Dictionary:
	if edge<0 or edge>=view.traces.size() or points.size()<2:return {}
	var flat:Array=[]
	for p:Vector2 in points:
		var point:=Vector2i(p.round())
		if flat.size()>=2 and point==Vector2i(flat[-2],flat[-1]):continue
		flat.append_array([point.x,point.y])
	if not _valid_path(flat):return {}
	var draft:=view.duplicate(true)
	draft.traces[edge]=flat
	return draft


func route_point(edge:int,index:int,p:Vector2)->Vector2:
	var points:=path_points(view.traces[edge])
	var target:=p.round().clamp(Vector2.ZERO,Vector2(view.size[0]-1,view.size[1]-1))
	if index!=0 and index!=points.size()-1:return target
	var id:String=view.trace_ends[edge][0 if index==0 else 1]
	if view.rings.has(id):return Vector2(view.rings[id][0],view.rings[id][1])
	var rect:=box(view.sites[id].rect)
	return target.clamp(rect.position,rect.end-Vector2.ONE)


func _valid_path(flat)->bool:
	if not flat is Array or flat.size()<4 or flat.size()%2!=0 or flat.size()>256:return false
	for i:int in flat.size():
		if not _coordinate(flat[i],int(view.size[i%2])):return false
	# The game tolerates repeated points in otherwise drawable bank paths.
	for i:int in range(2,flat.size(),2):
		if flat[i]!=flat[0] or flat[i+1]!=flat[1]:return true
	return false


static func _coordinate(value,span:int)->bool:
	return (value is int or value is float) and value>=0 and value<span and value==int(value)


func draft_data()->Dictionary:
	var cities:Dictionary={}
	for id:String in view.sites:cities[id]=view.sites[id].rect.slice(0,2)
	return {"editor_format":FORMAT,"players":descriptor.players,"seed":descriptor.seed,"source_sha256":descriptor.sha256,
		"cities":cities,"rings":view.rings,"traces":view.traces}


func candidate_from(data:Dictionary)->Dictionary:
	if data.get("seed")!=descriptor.seed or data.get("players")!=descriptor.players:return {}
	var cities=data.get("cities")
	var rings=data.get("rings")
	var traces=data.get("traces")
	if data.get("editor_format")==FORMAT:
		if data.get("source_sha256")!=descriptor.sha256:return {}
	else:
		if data.get("layout")!=Builder.layout_key(state.layout):return {}
		var drawing=data.get("schematic")
		if not drawing is Dictionary or not drawing.get("sites") is Dictionary:return {}
		if not Prepared.same_value(drawing.get("trace_ends"),source.trace_ends):return {}
		cities={}
		for id:String in drawing.sites:
			var site=drawing.sites[id]
			if not site is Dictionary or not site.get("rect") is Array:return {}
			cities[id]=site.rect.slice(0,2)
		rings=drawing.get("rings")
		traces=drawing.get("traces")
	if not cities is Dictionary or not rings is Dictionary or not traces is Array:return {}
	if cities.size()!=source.sites.size() or rings.size()!=source.rings.size() or traces.size()!=source.traces.size():return {}
	var result:=source.duplicate(true)
	for id:String in source.sites:
		var point=cities.get(id)
		if not _valid_point(point):return {}
		var r:Array=source.sites[id].rect
		Prepared.Zones.translate_frame(result,id,Vector2(point[0]-r[0],point[1]-r[1]))
	for id:String in source.rings:
		var point=rings.get(id)
		if not _valid_point(point):return {}
		result.rings[id]=point.duplicate()
		result.slots[id].x=point[0]
		result.slots[id].y=point[1]
	for flat in traces:
		if not _valid_path(flat):return {}
	result.traces=traces.duplicate(true)
	return result


func _valid_point(p)->bool:
	return p is Array and p.size()==2 and _coordinate(p[0],int(source.size[0])) and _coordinate(p[1],int(source.size[1]))


func audit()->Dictionary:
	var issues:Array[String]=[]
	var affected:Dictionary={}
	for issue:String in Quality.layout_issues(view):
		issues.append("Границы, ось тайла или зазор города · "+issue)
		for id:String in view.sites:
			if issue.contains(id):affected[id]=true
	for i:int in view.traces.size():
		if not _valid_path(view.traces[i]):
			issues.append("Трасса %d содержит совпавшие вершины или выходит за холст." % (i+1))
			affected[i]=true
	if issues.any(func(s):return s.begins_with("Трасса ")):
		return {"valid":false,"exportable":false,"issues":issues,"affected":affected,"score":[]}
	var raw:=Quality.inspect(view)
	for issue:Array in raw.overlap_nodes+raw.close_nodes:
		issues.append("Зазор между объектами · %s и %s" % issue)
		for id:String in issue:affected[id]=true
	for i:int in raw.bad_traces:
		issues.append("Пересечение, проход через объект, диагональ или вход · трасса %d" % (i+1))
		affected[i]=true
	for issue:Array in Prepared.Strict.EntryPolicy.straight_lead_issues(view):
		issues.append("Меньше 3 прямых пикселей у входа · %s, трасса %d" % [issue[1],int(issue[2])+1])
		affected[issue[1]]=true
		affected[issue[2]]=true
	for issue:Array in Prepared.Identity.identity_entry_issues(view):
		var id:String=issue[1]
		issues.append("Диагональ разрешена только для одного радиального входа C8 со степенью 5 · "+id)
		affected[id]=true
	for issue:Array in Pixels.inspect(view).slice(0,12):
		issues.append("Пиксельный аудит · "+str(issue))
		if issue.size()>1 and issue[1] is int:affected[issue[1]]=true
	for id:String in source.sites:
		var flags:Array=source.edge_sites.get(id,[false,false])
		for axis:int in 2:
			if flags[axis] and view.sites[id].rect[axis]!=source.sites[id].rect[axis]:
				issues.append("Закреплённая грань сдвинута · "+id)
				affected[id]=true
	var frame:=box(view.frame_bounds)
	var radius:=Builder.Metrics.TROOP_RADIUS
	for id:String in view.rings:
		var p:=Vector2(view.rings[id][0],view.rings[id][1])
		if not frame.encloses(Rect2(p-Vector2.ONE*radius,Vector2.ONE*(radius*2+1))):
			issues.append("Кружок выходит за рамку доски · "+id)
			affected[id]=true
	for edge:int in view.traces.size():
		var path:Array=view.traces[edge]
		for end:int in 2:
			var i:int=0 if end==0 else path.size()-2
			var id:String=view.trace_ends[edge][end]
			var p:=Vector2(path[i],path[i+1])
			if p!=route_point(edge,i/2,p):
				issues.append("Конец трассы %d не закреплён в своём узле · %s" % [edge+1,id])
				affected[edge]=true
	if not _a3_formation():issues.append("Центральный A3 должен сохранять три города сверху, Great Web по центру тайла и три снизу.")
	var score:=Prepared.Strict.score(view)
	if score[2]>0:issues.append("Трасса с кружком проходит поворот мимо кружка.")
	if issues.is_empty() and not Builder.validate(state,view):
		if not Pixels.trace_clearance_valid(view):issues.append("Расстояние между видимыми трассами или до чужого объекта меньше 2 px.")
		else:issues.append("Проверка игровых связей, входов или формы трасс не пройдена.")
	var valid:=issues.is_empty()
	var worse:=Prepared.Search.System.better(before,score)
	if valid and worse:issues.append("Геометрия допустима, но число поворотов или длина хуже исходной доски. Доступно сохранение черновика.")
	return {"valid":valid,"exportable":valid and not worse,"issues":issues,"affected":affected,"score":score}


func _a3_formation()->bool:
	if descriptor.center!="A3":return true
	var rows:Dictionary={}
	var web:=Vector2.ZERO
	for id:String in view.sites:
		if not id.begins_with("a:A3_"):continue
		var center:=box(view.sites[id].rect).get_center()
		rows[center.y]=int(rows.get(center.y,0))+1
		if id=="a:A3_site6":web=center
	var y_values:=rows.keys()
	y_values.sort()
	var center:=box(view.tile_zones.a).get_center()
	return (absf(center.x-web.x)<=0.5001 and absf(center.y-web.y)<=0.5001
		and y_values.size()==3 and y_values[1]==web.y and [rows[y_values[0]],rows[web.y],rows[y_values[2]]]==[3,1,3])


func checked_data()->Dictionary:
	var report:=audit()
	if not report.exportable:return {}
	var drawing:=view.duplicate(true)
	if not Prepared.same_value(view,source):
		for field:String in ["prepared_tensor_selection","constructor_generation","joint_compaction"]:drawing.erase(field)
		drawing.prepared_optimization={"settled":false,"before":before,"after":report.score}
		drawing.system_routing={"complete":true,"after":report.score}
	var entry:=Builder.entry_for(state,drawing,Builder.fingerprint())
	entry.erase("fingerprint")
	return entry
