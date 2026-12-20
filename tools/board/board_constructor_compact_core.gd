extends RefCounted
const Router=preload("res://core/map/board_frame_router.gd")
static func ring_port_capacity(s:Dictionary,id:String,needed:int)->Dictionary:
	var used:int=0
	for edge:int in s.trace_ends.size():
		if not s.trace_ends[edge].has(id):continue
		var side:int=Router.Quality.ring_exit_side(s,edge,id)
		if side>=0:used|=1<<side
	var free:Array=[]
	for side:int in 4:
		if not (used&(1<<side)):free.append(side)
	# Four quadrants are alternative positions of ONE approved fifth port.
	# They are never four extra connections.
	var diagonal_slots:int=int(id in s.get("short_diagonal_ring_nodes",[]) and not (used&240))
	return {"free_sides":free,"diagonal_slots":diagonal_slots,"outside_connections":needed,"complete":free.size()+diagonal_slots>=needed}
