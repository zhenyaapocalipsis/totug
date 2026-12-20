extends RefCounted

## Mechanical composition only. Inputs already contain all route vertices.
## No router, proposal generator, movement or fallback is imported here.
static func join(prefix:Array,tail:Array)->Array:
	if prefix.size()<4 or tail.size()<4 or prefix[-2]!=tail[0] or prefix[-1]!=tail[1]:return []
	var a:=Vector2(prefix[-2]-prefix[-4],prefix[-1]-prefix[-3]);var b:=Vector2(tail[2]-tail[0],tail[3]-tail[1])
	if a.dot(b)<0 and a.cross(b)==0:return []
	var points:Array=[]
	for part:int in 2:
		var flat:Array=prefix if part==0 else tail
		for i:int in range(0,flat.size(),2):
			var p:=Vector2i(flat[i],flat[i+1])
			if not points.is_empty() and p==points[-1]:continue
			if not points.is_empty() and p.x!=points[-1].x and p.y!=points[-1].y:
				var delta:Vector2i=p-points[-1];var terminal:bool=points.size()==1 or (part==1 and i==flat.size()-2)
				if not terminal or absi(delta.x)!=absi(delta.y) or absi(delta.x)<9 or absi(delta.x)>12:return []
			if points.size()>1 and (p.x==points[-1].x and p.x==points[-2].x or p.y==points[-1].y and p.y==points[-2].y):points[-1]=p
			else:points.append(p)
	var result:Array=[]
	for p:Vector2i in points:result.append_array([p.x,p.y])
	return result

static func tail_at(flat:Array,gate:Array)->Array:
	for i:int in range(0,flat.size()-2,2):
		var horizontal:bool=flat[i+1]==flat[i+3]
		if not horizontal and flat[i]!=flat[i+2]:
			var a:=Vector2(flat[i],flat[i+1]);var b:=Vector2(flat[i+2],flat[i+3]);var point:=Vector2(gate[0],gate[1]);var delta:=b-a
			if not is_zero_approx((point-a).cross(delta)) or (point-a).dot(delta)<0 or (point-b).dot(-delta)<0:continue
			var result:Array=gate.duplicate();result.append_array(flat.slice(i+2));return normalise(result)
		if horizontal and gate[1]!=flat[i+1] or not horizontal and gate[0]!=flat[i]:continue
		var axis:int=0 if horizontal else 1
		if gate[axis]<minf(flat[i+axis],flat[i+2+axis]) or gate[axis]>maxf(flat[i+axis],flat[i+2+axis]):continue
		var result:Array=gate.duplicate();result.append_array(flat.slice(i+2));return normalise(result)
	return []

static func normalise(flat:Array)->Array:
	if flat.size()<4:return []
	var first:Array=flat.slice(0,4);return join(first,flat.slice(2)) if flat.size()>4 else first

## The socket is a cut on an already frozen line, not a game node.
## Keep a three-pixel rounding shoulder inside the owned stroke rectangle.
static func ownership_gate(flat:Array,bounds:Rect2i,padding:int=3)->Array:
	for i:int in range(0,flat.size()-2,2):
		var a:=Vector2i(flat[i],flat[i+1]);var b:=Vector2i(flat[i+2],flat[i+3])
		if not bounds.has_point(a):return []
		if bounds.has_point(b):continue
		var axis:int=0 if a.y==b.y else 1;var direction:int=signi(b[axis]-a[axis]);var point:Vector2i=a;point[axis]=bounds.end[axis]-1-padding if direction>0 else bounds.position[axis]+padding
		if (point[axis]-a[axis])*direction<0 or (b[axis]-point[axis])*direction<0:return []
		return [point.x,point.y]
	# An expanded routing reservation can contain the technical terminal
	# of the whole macro road. Keep a cut on its LAST straight approach;
	# reverting to an old inner cut would freeze a newly rerouted shoulder.
	if flat.size()>=4:
		var a:=Vector2i(flat[-4],flat[-3]);var b:=Vector2i(flat[-2],flat[-1]);var delta:=b-a
		if (delta.x==0 or delta.y==0) and maxi(absi(delta.x),absi(delta.y))>padding:
			var p:Vector2i=b-Vector2i(signi(delta.x),signi(delta.y))*padding
			var across:int=1 if delta.x!=0 else 0
			if bounds.has_point(p) and p[across]>=bounds.position[across]+padding and p[across]<=bounds.end[across]-1-padding:return [p.x,p.y]
	return []

static func reverse(flat:Array)->Array:
	var result:Array=[]
	for k:int in range(flat.size()-2,-1,-2):result.append_array([flat[k],flat[k+1]])
	return result
