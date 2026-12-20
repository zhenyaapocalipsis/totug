extends RefCounted

const Metrics=preload("res://core/map/board_metrics.gd")
const DIRECTIONS: Array[Vector2]=[Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]


## Assign the planar rotation's contiguous edge blocks to normal city
## faces. At boundary cities the wheel spoke fixes the outside gap; at
## interior cities the cyclic cut is free. Pins on one face retain order
## and at least three pixels between their 1px parallel leads.
static func assign(s: Dictionary,targets: Dictionary,penalties: Dictionary = {}) -> Dictionary:
	var result:={};var f: Array=s.frame_bounds
	for id: String in s.sites:
		var rotation: Array=s.get("planar_rotation",{}).get(id,[])
		if rotation.is_empty():continue
		var edges:={}
		for edge in s.trace_ends.size():
			if not s.trace_ends[edge].has(id):continue
			var other: String=s.trace_ends[edge][0] if s.trace_ends[edge][1]==id else s.trace_ends[edge][1]
			edges[other]=edge
		if edges.size()!=rotation.size():continue
		var r: Array=s.sites[id].rect;var centre:=Vector2(r[0]+r[2]*0.5,r[1]+r[3]*0.5)
		var blocked: Array=[r[0]+r[2]+6>=f[0]+f[2],r[1]+r[3]+6>=f[1]+f[3],r[0]-6<f[0],r[1]-6<f[1]]
		var boundary:=blocked.has(true);var first:=0
		if boundary:
			for side in 4:
				if not blocked[side] and blocked[posmod(side-1,4)]:first=side;break
		var faces:=[];var capacities:=[]
		for k in 4:
			var side: int=(first+k)%4
			if blocked[side]:continue
			faces.append(side);var span: int=int(r[3] if side in [0,2] else r[2])-Metrics.CITY_PIN_INSET*2-1
			capacities.append(span/3+1)
		var best:={"cost":INF,"ports":[]}
		for cut in (1 if boundary else rotation.size()):
			var ordered:=[]
			for k in rotation.size():
				var neighbour: String=rotation[(cut+k)%rotation.size()];var edge: int=edges[neighbour]
				var target: String=targets.get([id,edge],neighbour)
				var at:=Vector2.ZERO
				if s.sites.has(target):
					var box: Array=s.sites[target].rect;at=Vector2(box[0]+box[2]*0.5,box[1]+box[3]*0.5)
				else:at=Vector2(s.rings[target][0],s.rings[target][1])
				ordered.append([edge,(at-centre).normalized(),at])
			_partition(ordered,faces,capacities,0,0,[],0,best,id,penalties)
		for side in faces:
			var ports:=[]
			for port: Array in best.ports:
				if port[1]==side:ports.append(port)
			var across:=1 if side in [0,2] else 0;var lo: int=int(r[across])+Metrics.CITY_PIN_INSET;var hi: int=int(r[across]+r[across+2])-Metrics.CITY_PIN_INSET-1
			for k in ports.size():
				var pin:=roundi(lerpf(lo,hi,float(k)/maxi(1,ports.size()-1))) if ports.size()>1 else clampi(roundi(ports[k][2][across]),lo,hi)
				if ports.size()>1 and side in [1,2]:pin=lo+hi-pin
				var point:=Vector2(r[0]+r[2]*0.5,r[1]+r[3]*0.5);point[across]=pin
				var axis:=1-across;point[axis]=r[axis]+r[axis+2]-4 if side in [0,1] else r[axis]+3
				result[[id,ports[k][0]]]={"side":side,"pin":point}
	return result


static func _partition(ports: Array,faces: Array,capacities: Array,face: int,at: int,chosen: Array,cost: float,best: Dictionary,city: String,penalties: Dictionary) -> void:
	if cost>=best.cost:return
	if face==faces.size():
		if at==ports.size():best.cost=cost;best.ports=chosen.duplicate(true)
		return
	var next_cost:=cost;var next:=chosen.duplicate()
	for number in range(mini(capacities[face],ports.size()-at)+1):
		if number>0:
			var port: Array=ports[at+number-1]
			next.append([port[0],faces[face],port[2]])
			next_cost+=1.0-(port[1] as Vector2).dot(DIRECTIONS[faces[face]])+float(penalties.get([city,port[0],faces[face]],0))
		_partition(ports,faces,capacities,face+1,at+number,next,next_cost,best,city,penalties)
