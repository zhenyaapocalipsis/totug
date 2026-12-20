extends RefCounted


## Bounded integer difference constraints x_to >= x_from+distance.
## Forward lower bounds and reverse upper bounds propagate through a
## queue. Native finite domains guarantee termination, including cycles.
static func create(lower: Array,upper: Array) -> Dictionary:
	var forward:=[];var backward:=[]
	for i in lower.size():
		if lower[i]>upper[i]:return {}
		forward.append([]);backward.append([])
	return {"lo":PackedInt32Array(lower),"hi":PackedInt32Array(upper),"forward":forward,"backward":backward}


static func add(state: Dictionary,from: int,to: int,distance: int) -> bool:
	state.forward[from].append(Vector2i(to,distance))
	state.backward[to].append(Vector2i(from,distance))
	return _propagate(state,[from,to])


static func fix(state: Dictionary,id: int,value: int) -> bool:
	if value<state.lo[id] or value>state.hi[id]:return false
	if state.lo[id]==value and state.hi[id]==value:return true
	state.lo[id]=value;state.hi[id]=value
	return _propagate(state,[id])


static func restrict(state: Dictionary,id: int,lower: int,upper: int) -> bool:
	lower=maxi(lower,state.lo[id]);upper=mini(upper,state.hi[id])
	if lower>upper:return false
	if lower==state.lo[id] and upper==state.hi[id]:return true
	state.lo[id]=lower;state.hi[id]=upper
	return _propagate(state,[id])


static func closest(state: Dictionary,reference: Array,order: Array,abort: Callable=Callable()) -> Array:
	var view:=state.duplicate(true)
	for id: int in order:
		if abort.is_valid() and abort.call():return []
		if not fix(view,id,clampi(int(reference[id]),view.lo[id],view.hi[id])):return []
	return Array(view.lo)


## Eliminate intermediate lane variables by longest-path closure. The graph
## is already feasible, hence it has no positive-weight directed cycle.
static func distances(state: Dictionary,from: int) -> Array:
	var distance:=PackedInt32Array();distance.resize(state.lo.size());distance.fill(-100000000);distance[from]=0
	var queue: Array=[from];var queued:=PackedByteArray();queued.resize(distance.size());queued.fill(0);queued[from]=1
	var head:=0
	while head<queue.size():
		var id: int=queue[head];head+=1;queued[id]=0
		for edge: Vector2i in state.forward[id]:
			var value:=distance[id]+edge.y
			if value<=distance[edge.x]:continue
			distance[edge.x]=value
			if not queued[edge.x]:queue.append(edge.x);queued[edge.x]=1
	return Array(distance)


static func _propagate(state: Dictionary,initial: Array) -> bool:
	var lower: PackedInt32Array=state.lo;var upper: PackedInt32Array=state.hi
	var queued:=PackedByteArray();queued.resize(lower.size());queued.fill(0)
	var queue:=[]
	for id: int in initial:
		if not queued[id]:queue.append(id);queued[id]=1
	var head:=0
	while head<queue.size():
		var id: int=queue[head];head+=1;queued[id]=0
		for edge: Vector2i in state.forward[id]:
			var value:=lower[id]+edge.y
			if value<=lower[edge.x]:continue
			if value>upper[edge.x]:return false
			lower[edge.x]=value
			if not queued[edge.x]:queue.append(edge.x);queued[edge.x]=1
		for edge: Vector2i in state.backward[id]:
			var value:=upper[id]-edge.y
			if value>=upper[edge.x]:continue
			if value<lower[edge.x]:return false
			upper[edge.x]=value
			if not queued[edge.x]:queue.append(edge.x);queued[edge.x]=1
	state.lo=lower;state.hi=upper
	return true
