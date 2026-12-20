extends RefCounted

const Metrics=preload("res://core/map/board_metrics.gd")
## Restore the original small diagonal corner cut. Marker radius stays six.
const CORNER_RADIUS:=3.0
## Three visible axial pixels separate a bend from a node boundary.
const ENTRY_LEAD:=3
const CITY_BEND_LEAD:=int(CORNER_RADIUS)+ENTRY_LEAD
const CITY_PIN_BEND_LEAD:=Metrics.CITY_PIN_INSET+CITY_BEND_LEAD
const RING_BEND_LEAD:=Metrics.RADIUS+CITY_BEND_LEAD


static func entry_guards(s: Dictionary) -> Array:
	var guards:=[]
	for city: Dictionary in s.get("sites",{}).values():
		var r: Array=city["rect"]
		var pixels:=Rect2(r[0]-0.5,r[1]-0.5,r[2],r[3])
		guards.append(pixels.grow(ENTRY_LEAD-1))
	for p: Array in s.get("rings",{}).values():
		var pixels:=Rect2(p[0]-Metrics.RADIUS-0.5,p[1]-Metrics.RADIUS-0.5,Metrics.DIAMETER,Metrics.DIAMETER)
		guards.append(pixels.grow(ENTRY_LEAD-1))
	return guards


## Original three-pixel diagonal corner cut. Never change a node's entry gate.
## Protect every physical node, including across technical trace splits.
static func rounded(points: PackedVector2Array,guards: Array = [],radius_log: Array = []) -> Array:
	var out:=[]
	if points.size()<2:return out
	var at:=points[0]
	for i in range(1,points.size()):
		var corner:=points[i]
		if i==points.size()-1:out.append([at,corner]);break
		var into:=corner-at;var onward:=points[i+1]-corner
		if into.length_squared()==0 or onward.length_squared()==0 or not is_zero_approx(into.dot(onward)):
			radius_log.append(0);out.append([at,corner]);at=corner;continue
		# Allocate at most half of EACH original segment to its corner.
		# Using the already shortened incoming segment gave the two ends of
		# an odd-length run different radii when a native edge was reversed.
		var original_into:=corner-points[i-1]
		var radius:=mini(int(CORNER_RADIUS),mini(floori(original_into.length()*0.5),floori(onward.length()*0.5)))
		var before:=corner;var after:=corner
		while radius>=1:
			before=corner-into.normalized()*radius;after=corner+onward.normalized()*radius
			var pixels:=Rect2(before,Vector2.ZERO).expand(after).grow(0.5)
			var safe:=true
			for guard: Rect2 in guards:
				if guard.intersects(pixels):safe=false;break
			if safe:break
			radius-=1
		if radius<1:
			radius_log.append(0);out.append([at,corner]);at=corner;continue
		radius_log.append(radius)
		out.append([at,before])
		out.append([before,after])
		at=after
	return out


## The exact pixels visible after city/marker bodies cover their own leads.
## Axis bits describe native horizontal/vertical runs of the rounded line.
## This catches collisions introduced by rounding a legal raw L-shaped wire.
static func visible_strokes(s: Dictionary) -> Dictionary:
	var extent: Array=s.get("size",[1,1]);var f: Array=s.get("frame_bounds",[])
	if f.size()==4:extent=[maxi(int(extent[0]),int(f[0]+f[2])),maxi(int(extent[1]),int(f[1]+f[3]))]
	var width:=maxi(1,int(extent[0]));var height:=maxi(1,int(extent[1]))
	var hidden:=Image.create(width,height,false,Image.FORMAT_L8);hidden.fill(Color.BLACK)
	for city: Dictionary in s.get("sites",{}).values():
		var r: Array=city.rect;hidden.fill_rect(Rect2i(r[0],r[1],r[2],r[3]),Color.WHITE)
	for at: Array in s.get("rings",{}).values():
		for dx in range(-Metrics.RADIUS,Metrics.RADIUS+1):
			for dy in range(-Metrics.RADIUS,Metrics.RADIUS+1):
				var p:=Vector2i(at[0]+dx,at[1]+dy)
				if dx*dx+dy*dy<=Metrics.RADIUS*Metrics.RADIUS+Metrics.RADIUS and p.x>=0 and p.x<width and p.y>=0 and p.y<height:hidden.set_pixel(p.x,p.y,Color.WHITE)
	var mask:=hidden.get_data();var guards:=entry_guards(s);var pixels:={};var owners:={}
	for edge in s.traces.size():
		var points:=PackedVector2Array();var flat: Array=s.traces[edge]
		for k in range(0,flat.size(),2):points.append(Vector2(flat[k],flat[k+1]))
		var raster:=raster_path(rounded(points,guards));var part:={}
		for k in range(0,raster.size(),2):
			var p:=Vector2i(raster[k],raster[k+1])
			if p.x<0 or p.x>=width or p.y<0 or p.y>=height:return {"pixels":{},"issues":[["outside",edge,p]]}
			if mask[p.y*width+p.x]!=0:continue
			if part.has(p):return {"pixels":{},"issues":[["self_crossing",edge,p]]}
			part[p]=0
		for k in range(0,raster.size()-2,2):
			var a:=Vector2i(raster[k],raster[k+1]);var b:=Vector2i(raster[k+2],raster[k+3])
			var axis:=1 if a.y==b.y else (2 if a.x==b.x else 0)
			if part.has(a):part[a]|=axis
			if part.has(b):part[b]|=axis
		for p: Vector2i in part:
			if pixels.has(p):return {"pixels":{},"issues":[["crossing",owners[p],edge,p]]}
			for dx in range(-Metrics.PARALLEL_TRACE_GAP,Metrics.PARALLEL_TRACE_GAP+1):
				for dy in range(-Metrics.PARALLEL_TRACE_GAP,Metrics.PARALLEL_TRACE_GAP+1):
					var other:=p+Vector2i(dx,dy)
					if pixels.has(other) and owners[other]!=edge and int(pixels[other])&int(part[p]):return {"pixels":{},"issues":[["parallel_gap",owners[other],edge,other,p]]}
			pixels[p]=part[p];owners[p]=edge
	return {"pixels":pixels,"issues":[]}


## Package footprints already hide every immutable city. A raw full-pair
## audit separately certifies foreign circles and all entry-side rules.
static func pixel_conflict(a: Dictionary,b: Dictionary) -> bool:
	var first:=a if a.size()<=b.size() else b;var last:=b if a.size()<=b.size() else a
	for p: Vector2i in first:
		if last.has(p):return true
		if int(first[p])==0:continue
		for dx in range(-Metrics.PARALLEL_TRACE_GAP,Metrics.PARALLEL_TRACE_GAP+1):
			for dy in range(-Metrics.PARALLEL_TRACE_GAP,Metrics.PARALLEL_TRACE_GAP+1):
				var other:=p+Vector2i(dx,dy)
				if last.has(other) and int(first[p])&int(last[other]):return true
	return false


## Follow the integer pixels of the painter's one-pixel DDA strokes. The
## entry auditor must inspect these, not the original orthogonal polyline.
static func raster_path(segments: Array) -> Array:
	var flat:=[]
	for segment: Array in segments:
		var a:=Vector2i((segment[0] as Vector2).round())
		var b:=Vector2i((segment[1] as Vector2).round())
		var count:=maxi(absi(b.x-a.x),absi(b.y-a.y))
		for k in count+1:
			var t:=0.0 if count==0 else float(k)/count
			var p:=Vector2i((Vector2(a)+Vector2(b-a)*t).round())
			if flat.size()>=2 and flat[-2]==p.x and flat[-1]==p.y:continue
			flat.append_array([p.x,p.y])
	return flat
