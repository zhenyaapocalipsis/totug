extends RefCounted

const INF:=100000000


## Signed difference graph for integer constraints ±x_i ±x_j <= c.
## Each coordinate has vertices +x and -x. Incremental shortest-path
## closure propagates a new inequality through the complete graph; even
## unary bounds enforce native integer coordinates instead of half pixels.
static func create(lower: Array,upper: Array,centres: Array,axis := 0) -> Dictionary:
	var n:=lower.size()*2;var d:=PackedInt32Array();d.resize(n*n);d.fill(INF)
	for i in n:d[i*n+i]=0
	var state:={"n":n,"d":d}
	for i in lower.size():
		if not _arc(state,i*2,i*2+1,-2*int(lower[i][axis])) or not _arc(state,i*2+1,i*2,2*int(upper[i][axis])):return {}
	for group: Array in centres:
		var a: int=group[0]*2;var b: int=group[1]*2;var total: int=group[2]
		if not _arc(state,b+1,a,total) or not _arc(state,a+1,b,total) or not _arc(state,b,a+1,-total) or not _arc(state,a,b+1,-total):return {}
	return state if _integers(state) else {}


static func impose(state: Dictionary,from: int,to: int,distance: int) -> bool:
	# x_to >= x_from+distance and its coherent signed counterpart.
	var n: int=state.n;var d: PackedInt32Array=state.d
	if d[to*2*n+from*2]<=-distance and d[(from*2+1)*n+to*2+1]<=-distance:return true
	return _arc(state,to*2,from*2,-distance) and _arc(state,from*2+1,to*2+1,-distance) and _integers(state)


static func fix(state: Dictionary,id: int,value: int) -> bool:
	if bounds(state,id)==Vector2i(value,value):return true
	return _arc(state,id*2,id*2+1,-2*value) and _arc(state,id*2+1,id*2,2*value) and _integers(state)


static func sum_equals(state: Dictionary,left: int,right: int,total: int) -> bool:
	var a:=left*2;var b:=right*2
	var n: int=state.n;var d: PackedInt32Array=state.d
	if d[(b+1)*n+a]<=total and d[(a+1)*n+b]<=total and d[b*n+a+1]<=-total and d[a*n+b+1]<=-total:return true
	return _arc(state,b+1,a,total) and _arc(state,a+1,b,total) and _arc(state,b,a+1,-total) and _arc(state,a,b+1,-total) and _integers(state)


static func fork(state: Dictionary) -> Dictionary:
	return {"n":state.n,"d":state.d.duplicate()}


static func bounds(state: Dictionary,id: int) -> Vector2i:
	var n: int=state.n;var d: PackedInt32Array=state.d;var at:=id*2
	return Vector2i(ceili(-float(d[at*n+at+1])/2),floori(float(d[(at+1)*n+at])/2))


## A sound redundancy certificate, not a heuristic placement estimate.
static func implies(state: Dictionary,from: int,to: int,distance: int) -> bool:
	return state.d[to*2*state.n+from*2]<=-distance or bounds(state,to).x-bounds(state,from).y>=distance


static func _arc(state: Dictionary,u: int,v: int,cost: int) -> bool:
	var n: int=state.n;var d: PackedInt32Array=state.d
	if cost>=d[u*n+v]:return true
	if d[v*n+u]<INF and d[v*n+u]+cost<0:return false
	var incoming:=PackedInt32Array();var outgoing:=PackedInt32Array();incoming.resize(n);outgoing.resize(n)
	for i in n:incoming[i]=d[i*n+u];outgoing[i]=d[v*n+i]
	for i in n:
		if incoming[i]>=INF:continue
		var base: int=incoming[i]+cost;var row:=i*n
		for j in n:
			if outgoing[j]<INF and base+outgoing[j]<d[row+j]:d[row+j]=base+outgoing[j]
	state.d=d
	return true


static func _integers(state: Dictionary) -> bool:
	while true:
		var changed:=false;var n: int=state.n;var d: PackedInt32Array=state.d
		for i in range(0,n,2):
			for side in 2:
				var a:=i+side;var b:=i+1-side;var value: int=d[a*n+b]
				if value>=INF or value%2==0:continue
				if not _arc(state,a,b,floori(float(value)/2)*2):return false
				d=state.d;changed=true
		if not changed:return true
	return false
