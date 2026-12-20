extends RefCounted
const Rules=preload("res://core/map/prepared/drawing_rules.gd")
const Prepared=preload("res://core/map/prepared/packets.gd")
static func no_shoulders(view:Dictionary)->bool:
	for node:String in view.get("short_diagonal_ring_nodes",[]):
		for edge:int in view.traces.size():
			if Rules.Router.Quality.short_diagonal_entry(view,edge,node).is_empty():continue
			var points:Array=view.traces[edge]
			if view.trace_ends[edge][0]!=node:points=Rules.Router.Chains.Repair._reverse_path(points)
			if points.size()<6:continue
			var delta:=Vector2(points[4]-points[2],points[5]-points[3])
			if delta.length()>0 and delta.length()<=3 and (delta.x==0 or delta.y==0):return false
	return true

