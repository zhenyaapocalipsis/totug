extends RefCounted

# Merge monotone pieces of |a-x|+|b-x| without materialising every lane.
# Integer interval membership is unchanged. Equal lengths retain their
# original face/pin/interval enumeration order through the ordinal key.
static func interval(heap:Array,axis:int,a:int,ap:int,bp:int,b:int,lo:int,hi:int,ordinal:int,upper:float=INF):
	var first:int=mini(a,b);var last:int=maxi(a,b)
	piece(heap,axis,a,ap,bp,b,mini(hi,first-1),lo,-1,ordinal+mini(hi,first-1)-lo,upper)
	piece(heap,axis,a,ap,bp,b,maxi(lo,first),mini(hi,last),1,ordinal+maxi(lo,first)-lo,upper)
	piece(heap,axis,a,ap,bp,b,maxi(lo,last+1),hi,1,ordinal+maxi(lo,last+1)-lo,upper)

static func piece(heap:Array,axis:int,a:int,ap:int,bp:int,b:int,start:int,end:int,step:int,ordinal:int,upper:float):
	if (end-start)*step<0:return
	var length:int=absi(a-start)+absi(ap-bp)+absi(b-start)
	if length>=upper:return
	push(heap,[length,axis,a,ap,start,bp,b,step,end,ordinal])

static func less(a:Array,b:Array)->bool:return a[0]<b[0] or a[0]==b[0] and a[9]<b[9]

static func push(heap:Array,row:Array):
	heap.append(row);var at:int=heap.size()-1
	while at>0:
		var parent:int=(at-1)/2
		if not less(row,heap[parent]):break
		heap[at]=heap[parent];at=parent
	heap[at]=row

static func take(heap:Array)->Array:
	var row:Array=heap[0];var tail:Array=heap.pop_back()
	if not heap.is_empty():
		var at:int=0
		while at*2+1<heap.size():
			var child:int=at*2+1
			if child+1<heap.size() and less(heap[child+1],heap[child]):child+=1
			if not less(heap[child],tail):break
			heap[at]=heap[child];at=child
		heap[at]=tail
	var lane:int=int(row[4])+int(row[7])
	if (int(row[8])-lane)*int(row[7])>=0:
		var next:Array=row.duplicate();next[4]=lane;next[0]=absi(int(next[2])-lane)+absi(int(next[3])-int(next[5]))+absi(int(next[6])-lane);next[9]+=int(next[7]);push(heap,next)
	return row
