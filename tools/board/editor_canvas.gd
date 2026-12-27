extends Control

signal selection_changed
signal changed
signal pointer_changed(at:Vector2)
signal action_failed(message:String)

const TILE=Color("#86aac1")
const ACTIVE=Color("#ffd77c")
const ERROR=Color("#ff726d")
const SELECT_RANGE=9.0
const Model=preload("editor_model.gd")

var model:RefCounted
var zones_visible:=true
var road_mode:=false
var picked:Array[String]=[]
var edge:=-1
var origin:=Vector2.ZERO
var zoom:=1.0
var texture:ImageTexture
var report:Dictionary={}
var preview:Dictionary={}
var cursor:=Vector2.ZERO
var route_buffer:=PackedVector2Array()
var routing:=false
var use_x_first:=true
var drag_start:=Vector2.ZERO
var vertex:=-1
var segment:=-1
var moving:=false
var panning:=false
var auto_fit:=true


func _ready()->void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents=true
	focus_mode=Control.FOCUS_ALL
	resized.connect(func():
		if auto_fit:fit()
		queue_redraw())


func load_view(next:RefCounted)->void:
	model=next
	picked.clear()
	edge=-1
	cancel_route()
	fit()
	refresh()


func refresh()->void:
	texture=ImageTexture.create_from_image(SchematicPainter.paint(model.view))
	preview={}
	queue_redraw()


func fit()->void:
	auto_fit=true
	if model==null or size.x<=50 or size.y<=50:return
	var dimensions:=Vector2(model.view.size[0],model.view.size[1])
	var available:=size-Vector2(40,52)
	zoom=clampf(minf(available.x/dimensions.x,available.y/dimensions.y),0.35,8.0)
	origin=((size-dimensions*zoom)*0.5).round()
	queue_redraw()


func screen(point:Vector2)->Vector2:
	return origin+point*zoom


func board(point:Vector2)->Vector2:
	return (point-origin)/zoom


func select_edge(index:int)->void:
	edge=index
	picked.clear()
	cancel_route()
	selection_changed.emit()
	queue_redraw()


func begin_route()->void:
	if edge<0:return
	route_buffer=PackedVector2Array()
	routing=true
	grab_focus()
	queue_redraw()


func cancel_route()->void:
	routing=false
	route_buffer.clear()
	queue_redraw()


func finish_route()->void:
	if not routing or route_buffer.is_empty():return
	if route_buffer.size()==1:
		action_failed.emit("Укажите конец трассы на доске.")
		return
	var path:=route_buffer.duplicate()
	path[-1]=model.route_point(edge,path.size()-1,path[-1])
	var candidate:Dictionary=model.replace_route(edge,path)
	if candidate.is_empty():
		action_failed.emit("Проверьте вершины трассы. Совпадающие точки нужно убрать.")
		return
	cancel_route()
	_apply(candidate)


func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#151b23"))
	if texture==null:return
	draw_rect(Rect2(origin,texture.get_size()*zoom),Color("#0c0f16"))
	draw_texture_rect(texture,Rect2(origin,texture.get_size()*zoom),false)
	var view:Dictionary=model.view if preview.is_empty() else preview
	if zones_visible:_draw_tiles(view)
	var frame:=_screen_rect(Model.box(view.frame_bounds))
	draw_rect(frame,Color("#a8becd"),false,1.0)
	for id in report.get("affected",{}):
		if id is int and id!=edge:
			_draw_path(view.traces[id],Color(ERROR,0.65),2.0)
		elif id is String and not picked.has(id):
			_draw_node(view,id,ERROR)
	if not preview.is_empty():
		for i:int in view.traces.size():
			if view.traces[i]!=model.view.traces[i]:_draw_path(view.traces[i],Color(ACTIVE,0.7),2.0)
	for id:String in picked:_draw_node(view,id,ACTIVE)
	if edge>=0:
		var path:=Model.path_points(view.traces[edge])
		_draw_points(path,ACTIVE,2.0)
		for i:int in path.size():
			var colour:=Color.WHITE if i==0 or i==path.size()-1 else ACTIVE
			draw_rect(Rect2(screen(path[i]+Vector2(0.5,0.5))-Vector2(3,3),Vector2(7,7)),colour)
	if routing and not route_buffer.is_empty():
		var draft:=route_buffer.duplicate()
		draft.append_array(_leg(draft[-1],cursor.round()))
		_draw_points(draft,Color("#77e4c4"),2.0)
		for p:Vector2 in route_buffer:draw_circle(screen(p+Vector2(0.5,0.5)),3,Color("#77e4c4"))


func _draw_tiles(view:Dictionary)->void:
	var font:=get_theme_default_font()
	for slot:String in view.tile_zones:
		var rect:=_screen_rect(Model.box(view.tile_zones[slot]))
		var hovered:=rect.has_point(screen(cursor))
		var active:=picked.any(func(id):return id.get_slice(":",0)==slot)
		if hovered or active:draw_rect(rect,Color(TILE,0.09 if not active else 0.16))
		draw_rect(rect,Color(TILE,0.85 if hovered or active else 0.54),false,1.0)
		var tile_name:String=model.state.layout.hex_by_slot[slot]
		if rect.size.x<55 or not (hovered or active):continue
		var caption:="%s · %s" % [tile_name,slot]
		var at:=rect.position+Vector2(5,15)
		var width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		draw_rect(Rect2(at-Vector2(2,12),Vector2(width+5,16)),Color("#202e3a"))
		draw_string(font,at,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#d7e5ef"))


func _draw_node(view:Dictionary,id:String,colour:Color)->void:
	if view.sites.has(id):
		draw_rect(_screen_rect(Model.box(view.sites[id].rect)).grow(2),colour,false,2)
	elif view.rings.has(id):
		var p:Array=view.rings[id]
		var r:=Model.Builder.Metrics.TROOP_RADIUS
		draw_arc(screen(Vector2(p[0]+0.5,p[1]+0.5)),(r+1)*zoom+2,0,TAU,32,colour,2,true)


func _screen_rect(rect:Rect2)->Rect2:
	return Rect2(screen(rect.position),rect.size*zoom)


func _draw_path(flat:Array,colour:Color,width:float)->void:
	_draw_points(Model.path_points(flat),colour,width)


func _draw_points(points:PackedVector2Array,colour:Color,width:float)->void:
	if points.size()<2:return
	var local:=PackedVector2Array()
	for point:Vector2 in points:local.append(screen(point+Vector2(0.5,0.5)))
	draw_polyline(local,colour,width,true)


func _gui_input(event:InputEvent)->void:
	if model==null:return
	if event is InputEventMouseMotion:
		cursor=board(event.position)
		if panning:origin+=event.relative
		elif moving:_drag()
		pointer_changed.emit(cursor)
		queue_redraw()
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		_keys(event)


func _mouse_button(event:InputEventMouseButton)->void:
	cursor=board(event.position)
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
		auto_fit=false
		zoom=clampf(zoom*(1.16 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.16),0.35,12.0)
		origin=(event.position-cursor*zoom).round()
		queue_redraw()
	elif event.button_index==MOUSE_BUTTON_MIDDLE:
		panning=event.pressed
		if panning:auto_fit=false
	elif event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		if routing:cancel_route()
		else:select_edge(-1)
	elif event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			if routing:_click_route(event.double_click)
			else:_start_drag(event.shift_pressed)
		elif moving:
			moving=false
			_apply(preview)
			preview={}
			queue_redraw()
	else:return
	accept_event()


func _start_drag(shift:bool)->void:
	drag_start=cursor
	vertex=-1
	segment=-1
	if road_mode:
		var closest:=SELECT_RANGE
		if edge>=0:
			var path:=Model.path_points(model.view.traces[edge])
			for i:int in path.size():
				var distance:=cursor.distance_to(path[i])*zoom
				if distance<=closest:
					closest=distance
					vertex=i
			if vertex>=0:
				moving=true
				return
		var found:=_edge_at(cursor)
		if found.x!=edge:select_edge(found.x)
		elif edge>=0 and found.y>=0:
			segment=found.y
			moving=true
		return
	var id:=_node_at(cursor)
	edge=-1
	if shift and picked.has(id):picked.erase(id)
	elif shift and not id.is_empty():picked.append(id)
	elif not picked.has(id):
		picked.clear()
		if not id.is_empty():picked.append(id)
	moving=not id.is_empty() and not shift
	selection_changed.emit()
	queue_redraw()


func _drag()->void:
	var delta:=Vector2i((cursor-drag_start).round())
	if delta==Vector2i.ZERO:
		preview={}
		return
	if not road_mode:
		preview=model.move_nodes(picked,delta)
		return
	var path:=Model.path_points(model.view.traces[edge])
	if vertex>=0:
		path[vertex]=model.route_point(edge,vertex,path[vertex]+Vector2(delta))
	elif segment>=0:
		var from:=path[segment]
		var to:=path[segment+1]
		if from.x!=to.x and from.y!=to.y:return
		var offset:=Vector2(0,delta.y) if from.y==to.y else Vector2(delta.x,0)
		var a:Vector2=model.route_point(edge,segment,from+offset)
		var b:Vector2=model.route_point(edge,segment+1,to+offset)
		if (from.y==to.y and a.y!=b.y) or (from.x==to.x and a.x!=b.x):return
		path[segment]=a
		path[segment+1]=b
	preview=model.replace_route(edge,path)


func _node_at(point:Vector2)->String:
	for id:String in model.view.sites:
		if Model.box(model.view.sites[id].rect).has_point(point):return id
	for id:String in model.view.rings:
		var p:Array=model.view.rings[id]
		if point.distance_to(Vector2(p[0],p[1]))<=Model.Builder.Metrics.TROOP_RADIUS+1:return id
	return ""


func _edge_at(point:Vector2)->Vector2i:
	var best:=SELECT_RANGE/zoom
	var found:=Vector2i(-1,-1)
	for i:int in model.view.traces.size():
		var path:=Model.path_points(model.view.traces[i])
		for j:int in path.size()-1:
			var distance:=point.distance_to(Geometry2D.get_closest_point_to_segment(point,path[j],path[j+1]))
			if distance<best:
				best=distance
				found=Vector2i(i,j)
	return found


func _click_route(double_click:bool)->void:
	var path:=Model.path_points(model.view.traces[edge])
	if route_buffer.is_empty():
		route_buffer.append(model.route_point(edge,0,cursor))
	elif double_click or _node_at(cursor)==model.view.trace_ends[edge][1]:
		var end:Vector2=model.route_point(edge,path.size()-1,cursor)
		route_buffer.append_array(_leg(route_buffer[-1],end))
		finish_route()
	else:
		var point:=cursor.round().clamp(Vector2.ZERO,Vector2(model.view.size[0]-1,model.view.size[1]-1))
		if Input.is_key_pressed(KEY_SHIFT):route_buffer.append(point)
		else:route_buffer.append_array(_leg(route_buffer[-1],point))
	queue_redraw()


func _leg(from:Vector2,to:Vector2)->PackedVector2Array:
	if from==to:return PackedVector2Array()
	if from.x==to.x or from.y==to.y:return PackedVector2Array([to])
	var corner:=Vector2(to.x,from.y) if use_x_first else Vector2(from.x,to.y)
	return PackedVector2Array([corner,to])


func _keys(event:InputEventKey)->void:
	if routing:
		match event.keycode:
			KEY_ESCAPE:cancel_route()
			KEY_ENTER:finish_route()
			KEY_TAB:use_x_first=not use_x_first
			KEY_BACKSPACE:
				if not route_buffer.is_empty():route_buffer.remove_at(route_buffer.size()-1)
			_:return
		queue_redraw()
	elif not road_mode and not picked.is_empty():
		var directions:Dictionary={KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN}
		if not directions.has(event.keycode):return
		var delta:Vector2i=directions[event.keycode]*(5 if event.shift_pressed else 1)
		_apply(model.move_nodes(picked,delta))
	else:return
	accept_event()


func _apply(candidate:Dictionary)->void:
	if model.commit(candidate):
		changed.emit()
