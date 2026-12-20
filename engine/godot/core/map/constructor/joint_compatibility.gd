extends "res://core/map/board_frame_router.gd"

## The reusable CSP router normally has an empty road context. Here it
## contains immutable compiled tile roads, which must not appear in every
## package's pixel footprint and falsely collide with themselves.
func _record(index:int,drawing:Dictionary)->bool:
	if not super._record(index,drawing):return false
	var package:Dictionary=bank[index][-1];var isolated:Dictionary=context.duplicate(true)
	for edge:int in isolated.traces.size():isolated.traces[edge]=[];isolated.trace_ends[edge]=[]
	_apply(isolated,index,package)
	package.pixels=Quality.TraceGeometry.visible_strokes(isolated).pixels
	return true
