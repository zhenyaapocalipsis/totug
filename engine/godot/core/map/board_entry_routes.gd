extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")
const Geometry=preload("res://core/map/board_trace_geometry.gd")


## Move complete lanes, including their technical joins and ordered troop
## circles. A perpendicular gate needs room for a straight lead AND the
## ordinary corner radius; replacing its corner with a sharp elbow is not
## a routing repair.
static func repair(s: Dictionary) -> Dictionary:
	var result:=s
	for iteration in 8:
		var before:=style_key(result)
		if before==[0,0]:break
		var candidate:=_repair_pass(result)
		var next:=style_key(candidate)
		if next[0]<before[0] or (next[0]==before[0] and next[1]<before[1]):result=candidate
		else:break
	return result


static func style_key(s: Dictionary) -> Array:
	var issues:=0
	for chain: Dictionary in Chains.chains(s):issues+=style_issues(s,chain)
	return [Quality.rendered_entry_issues(s,false).size(),issues]


static func _repair_pass(s: Dictionary) -> Dictionary:
	var result:=s
	for chain: Dictionary in Chains.chains(s):
		var defects:=style_issues(result,chain)
		if defects==0:continue
		var candidate:=Chains.straight(result,chain)
		if not candidate.is_empty() and style_issues(candidate,chain)==0:result=candidate;continue
		for iteration in 2:
			var path:=joined(result,chain);var changed:=false
			for corner in range(2,path.size()-2,2):
				for axis in 2:
					for distance in range(1,13):
						for direction in [-1,1]:
							var moved:=shift_lane(result,chain,path,corner,axis,distance*direction)
							if moved.is_empty():continue
							# Reject endpoint failures before allocating placement masks.
							if endpoint_issues(result,chain,moved)>0:continue
							candidate=Chains._place_path(result,chain,moved,true)
							if candidate.is_empty():candidate=Chains._place_path(result,chain,moved)
							if candidate.is_empty():continue
							var next:=style_issues(candidate,chain)
							if next<defects:result=candidate;defects=next;changed=true;break
						if changed:break
					if changed:break
				if changed:break
			if defects==0 or not changed:break
		if defects>0:
			candidate=Chains.straighten_cluster(result,chain,Chains.chains(result),false)
			if not candidate.is_empty() and style_issues(candidate,chain)==0:result=candidate;continue
			candidate=Chains.reroute(result,chain,{"left":0},true,func(view):return style_issues(view,chain)==0)
			if not candidate.is_empty():result=candidate
			else:
				for id: String in [chain.nodes[0],chain.nodes[-1]]:
					if not result.rings.has(id):continue
					candidate=preload("res://core/map/board_junction_layout.gd").relocate(result,chain,id,func(view):return style_issues(view,chain)==0)
					if not candidate.is_empty():result=candidate;break
	return result


static func joined(s: Dictionary,chain: Dictionary, raster := false) -> Array:
	var flat:=[]
	var guards:Array=Geometry.entry_guards(s) if raster else []
	for k in chain.edges.size():
		var edge: int=chain.edges[k];var part: Array=s.traces[edge].duplicate()
		if raster:
			var points:=PackedVector2Array()
			for j in range(0,part.size(),2):points.append(Vector2(part[j],part[j+1]))
			part=Geometry.raster_path(Geometry.rounded(points,guards))
		if s.trace_ends[edge][0]!=chain.nodes[k]:part=reverse(part)
		flat.append_array(part if flat.is_empty() else part.slice(2))
	return flat if raster else Chains.Repair._simplify_path(flat)


static func style_issues(s: Dictionary,chain: Dictionary) -> int:
	var path:=joined(s,chain,true);var issues:=0
	for k in chain.nodes.size():
		var id: String=chain.nodes[k]
		if k==0:
			if not normal_lead(s,id,path):issues+=1
		elif k==chain.nodes.size()-1:
			if not normal_lead(s,id,reverse(path)):issues+=1
		elif s.rings.has(id):
			var p: Array=s.rings[id];var at:=-1
			for j in range(0,path.size(),2):
				if path[j]==p[0] and path[j+1]==p[1]:at=j;break
			if at<0:issues+=2;continue
			if not normal_lead(s,id,path.slice(at)):issues+=1
			if not normal_lead(s,id,reverse(path.slice(0,at+2))):issues+=1
	return issues


static func endpoint_issues(s: Dictionary,chain: Dictionary,flat: Array) -> int:
	var points:=PackedVector2Array()
	for k in range(0,flat.size(),2):points.append(Vector2(flat[k],flat[k+1]))
	var pixels:=Geometry.raster_path(Geometry.rounded(points,Geometry.entry_guards(s)))
	return (0 if normal_lead(s,chain.nodes[0],pixels) else 1)+(0 if normal_lead(s,chain.nodes[-1],reverse(pixels)) else 1)


static func normal_lead(s: Dictionary,id: String,flat: Array) -> bool:
	var rect:=Chains.Repair._node_rect(s,id);var centre:=rect.get_center().floor()
	if s.rings.has(id):centre=Vector2(s.rings[id][0],s.rings[id][1])
	for k in range(2,flat.size(),2):
		var p:=Vector2(flat[k],flat[k+1]);var previous:=Vector2(flat[k-2],flat[k-1])
		var inside:=p.distance_squared_to(centre)<=Geometry.Metrics.RADIUS*Geometry.Metrics.RADIUS+Geometry.Metrics.RADIUS if s.rings.has(id) else rect.has_point(p)
		if inside:continue
		var direction:=p-previous
		var diagonal:bool=false
		if not [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN].has(direction):
			if not s.rings.has(id):return false
			var probe:Dictionary=s.duplicate(false);probe.traces=[flat];probe.trace_ends=[[id,"@end"]]
			diagonal=not Quality.short_diagonal_entry(probe,0,id).is_empty()
			if not diagonal:return false
		if s.rings.has(id):
			if not diagonal and ((direction.x!=0 and p.y!=centre.y) or (direction.y!=0 and p.x!=centre.x)):return false
		else:
			if direction.x!=0 and (p.y<rect.position.y+Chains.PIN or p.y>rect.end.y-Chains.PIN-1):return false
			if direction.y!=0 and (p.x<rect.position.x+Chains.PIN or p.x>rect.end.x-Chains.PIN-1):return false
		for step in Geometry.ENTRY_LEAD:
			var index:=k+step*2
			if index>=flat.size() or Vector2(flat[index],flat[index+1])!=p+direction*step:return false
		return true
	return false


## Translate a collinear lane to its nearest usable coordinate. End-city
## pins may slide within their face; a physical terminal circle stays fixed.
static func shift_lane(s: Dictionary,chain: Dictionary,path: Array,corner: int,axis: int,delta: int) -> Array:
	var moved:=path.duplicate();var old: float=path[corner+axis]
	var first:=corner;var last:=corner
	while first>=2 and path[first-2+axis]==old:first-=2
	while last+2<path.size() and path[last+2+axis]==old:last+=2
	for k in range(first,last+1,2):moved[k+axis]+=delta
	for end in 2:
		var at:=0 if end==0 else path.size()-2
		if moved[at]==path[at] and moved[at+1]==path[at+1]:continue
		var id: String=chain.nodes[0] if end==0 else chain.nodes[-1]
		if not s.sites.has(id):return []
		var rect:=Chains.Repair._node_rect(s,id)
		if not rect.has_point(Vector2(moved[at],moved[at+1])):return []
		var probe:={"sites":s.sites,"rings":s.rings,"ports":{},"traces":[moved],"trace_ends":[[chain.nodes[0],chain.nodes[-1]]]}
		if Quality.city_exit_side(probe,0,id)<0:return []
	return Chains.Repair._simplify_path(moved)


static func reverse(flat: Array) -> Array:
	var result:=[]
	for k in range(flat.size()-2,-1,-2):result.append_array([flat[k],flat[k+1]])
	return result
