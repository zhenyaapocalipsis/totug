extends RefCounted

# Exact range-union index over integer obstacle rows. OR/union is
# idempotent, so two overlapping power-of-two bands answer any band.
# This changes neither obstacle pixels nor admissible coordinate rows.
static func build(rects:Array,axis:int)->Dictionary:
	if rects.is_empty():return {"minimum":0,"maximum":-1,"levels":[],"logs":PackedInt32Array([0])}
	var minimum:int=2147483647;var maximum:int=-2147483648
	for rect:PackedInt32Array in rects:minimum=mini(minimum,rect[1-axis]);maximum=maxi(maximum,rect[3-axis])
	var count:int=maximum-minimum+1;var rows:Array=[]
	for i:int in count:rows.append([])
	for rect:PackedInt32Array in rects:
		for y:int in range(rect[1-axis]-minimum,rect[3-axis]-minimum+1):rows[y].append(Vector2i(rect[axis],rect[axis+2]))
	for i:int in count:
		rows[i].sort_custom(func(a,b):return a.x<b.x or a.x==b.x and a.y<b.y)
		var merged:Array=[]
		for interval:Vector2i in rows[i]:
			if merged.is_empty() or interval.x>merged[-1].y+1:merged.append(interval)
			else:merged[-1].y=maxi(merged[-1].y,interval.y)
		rows[i]=merged
	var levels:Array=[rows];var span:int=2
	while span<=count:
		var previous:Array=levels[-1];var level:Array=[]
		for start:int in count-span+1:level.append(union_rows(previous[start],previous[start+(span>>1)]))
		levels.append(level);span*=2
	var logs:=PackedInt32Array();logs.resize(count+1)
	for i:int in range(2,count+1):logs[i]=logs[i>>1]+1
	return {"minimum":minimum,"maximum":maximum,"levels":levels,"logs":logs}

static func query(index:Dictionary,lo:int,hi:int)->Array:
	lo=maxi(lo,int(index.minimum));hi=mini(hi,int(index.maximum))
	if lo>hi:return []
	var length:int=hi-lo+1;var level:int=index.logs[length];var span:int=1<<level
	var first:int=lo-int(index.minimum);var last:int=hi-span+1-int(index.minimum)
	return index.levels[level][first] if first==last else union_rows(index.levels[level][first],index.levels[level][last])

static func union_rows(a:Array,b:Array)->Array:
	if a.is_empty():return b
	if b.is_empty():return a
	var result:Array=[];var i:int=0;var j:int=0
	while i<a.size() or j<b.size():
		var interval:Vector2i
		if j>=b.size() or i<a.size() and (a[i].x<b[j].x or a[i].x==b[j].x and a[i].y<=b[j].y):interval=a[i];i+=1
		else:interval=b[j];j+=1
		if result.is_empty() or interval.x>result[-1].y+1:result.append(interval)
		else:result[-1].y=maxi(result[-1].y,interval.y)
	return result
