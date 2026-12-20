extends RefCounted

const Metrics = preload("res://core/map/board_metrics.gd")

const Repair = preload("res://core/map/board_route_repair.gd")
const Spacing = preload("res://core/map/board_spacing.gd")
const Chains = preload("res://core/map/board_chain_layout.gd")
const SEARCH_LIMIT := 20000
const MAX_EDGES := 8
const MAX_RINGS := 8
const WORK_LIMIT := 40000


## Remove geometric backtracking without deleting troop spaces or links.
## A degree-two ring is a movable marker on its road, not a required detour.
static func simplify(s: Dictionary, work_limit := WORK_LIMIT, settled_input := false) -> Dictionary:
	var work_budget := {"left":work_limit}
	var result := s.duplicate(true)
	var before := inspect(result)
	var shape := before
	var clearance: int = _spacing(result)["score"]
	# A boundary candidate already ran straighten. If that pass changed
	# nothing, repeating it on identical geometry cannot improve the result.
	if not settled_input or int(result.get("chain_cleanup_changes",0))>0:result = straighten(result)
	shape=inspect(result);clearance=_spacing(result)["score"]
	var changed: int = result.get("chain_cleanup_changes",0)
	var failed_cities := {}
	var edges := []
	for edge in result["traces"].size():
		var excess := _excess(_visible_route(result,edge))
		var bad := _bad_entries(result,edge)
		if excess > 0 or bad > 0:
			edges.append([edge,bad*1000+excess])
	edges.sort_custom(func(a,b): return a[1] > b[1])
	for entry: Array in edges.slice(0,MAX_EDGES):
		if int(work_budget["left"]) <= 0: break
		var edge: int = entry[0]
		var candidate := result.duplicate(true)
		var routed := Spacing._reroute(candidate,[edge],true,work_budget)
		var next: Dictionary = inspect(candidate) if routed else {}
		if not routed or not _improves(shape,next) or not _acceptable(candidate,clearance,result):
			candidate = _fix_entry(result,edge,clearance,failed_cities,work_budget)
			if candidate.is_empty(): continue
			next = inspect(candidate)
		# Both branches have already checked the candidate against result.
		result = candidate
		shape = next
		clearance = _spacing(result)["score"]
		changed += 1
		failed_cities.clear()
	var failed_regions := {}
	var dirty_regions := []
	for _pass in 2:
		var accepted := false
		var protected := {}
		for link: Dictionary in Spacing._straight_links(result):
			for id: String in link["rings"]: protected[id] = true
		var rings := []
		for id: String in result["rings"]:
			if protected.has(id): continue
			var incident := _incident(result,id)
			if incident.size() != 2: continue
			var joined:=Repair._simplify_path(_joined(result,id,incident))
			var excess := _excess(joined)
			# A monotone staircase has no excess Manhattan length. It still
			# needs cleanup when moving the marker can remove visible bends.
			if excess > 0 or joined.size()>=8:rings.append([id,excess*100+joined.size()])
		rings.sort_custom(func(a,b): return a[1] > b[1])
		for entry: Array in rings.slice(0,MAX_RINGS):
			var id: String = entry[0]
			if _pass > 0:
				var affected := false
				for region: Rect2 in dirty_regions:
					if failed_regions.has(id) and (failed_regions[id] as Rect2).intersects(region): affected = true
				if not affected: continue
			failed_regions[id] = _path_bounds(_joined(result,id,_incident(result,id))).grow(16)
			# A blocked junction must not spend the whole cleanup budget.
			# Direct L-shaped candidates remain available even after it is spent.
			var allowance := maxi(0,mini(4000,int(work_budget["left"])))
			var local_budget := {"left":allowance}
			var candidate := _shorten_ring(result,entry[0],local_budget)
			work_budget["left"] = maxi(0,int(work_budget["left"])-allowance+int(local_budget["left"]))
			if candidate.is_empty(): continue
			# _shorten_ring returns only an improving, validated candidate.
			dirty_regions.append(_changed_bounds(result,candidate).grow(6))
			failed_regions.erase(id)
			result = candidate
			shape = inspect(candidate)
			clearance = _spacing(result)["score"]
			changed += 1
			accepted = true
		if not accepted: break
	# Marker moves and entry repairs may have freed a lane that was blocked
	# earlier. Finish with a bounded search for simpler three-segment roads.
	var detours := []
	for edge in result["traces"].size():
		var path := _visible_route(result,edge)
		var excess := _excess(path)
		if path.size() >= 8: detours.append([edge,path.size()*100+excess])
	detours.sort_custom(func(a,b): return a[1]>b[1])
	for entry: Array in detours.slice(0,3):
		var opened := _few_bend_route(result,entry[0])
		if opened.is_empty(): continue
		result=opened;shape=inspect(result);clearance=_spacing(result)["score"];changed+=1
	# Zero-excess staircases must not compete with long detours for MAX_RINGS.
	# Try their two minimal L paths only; a zero budget disables pixel search.
	for id: String in result["rings"]:
		var incident:=_incident(result,id)
		if incident.size()!=2:continue
		var joined:=Repair._simplify_path(_joined(result,id,incident))
		if joined.size()<8 or not is_zero_approx(_excess(joined)):continue
		var candidate:=_place_ring(result,id,{"left":0})
		if candidate.is_empty():continue
		var next:=inspect(candidate)
		if _route_improves(shape,next) and _acceptable(candidate,clearance,result):
			result=candidate;shape=next;clearance=_spacing(result)["score"];changed+=1
	result["route_cleanup"] = {"before":before,"after":shape,"changed":changed,"work":work_limit-int(work_budget["left"]),"budget_exhausted":int(work_budget["left"]) <= 0}
	if result.has("spacing"): result["spacing"]["after"] = clearance
	result.erase("__spacing_metrics")
	result.erase("__chain_repair_signature")
	return result


static func straighten(s: Dictionary) -> Dictionary:
	var result:=s;var shape:=inspect(result);var clearance: int=_spacing(result)["score"]
	var changed:=0;var chains:=Chains.chains(result)
	for chain: Dictionary in chains:
		# A collinear complete chain already attains the zero-bend and direct
		# length lower bounds. Re-searching its marker pins cannot improve it.
		if _chain_is_straight(result,chain):continue
		var candidate:=Chains.straight(result,chain)
		if candidate.is_empty():candidate=Chains.straighten_cluster(result,chain,chains)
		if candidate.is_empty():continue
		var next:=inspect(candidate)
		if _route_improves(shape,next) and _acceptable(candidate,clearance,result):
			result=candidate;shape=next;clearance=_spacing(result)["score"];changed+=1
	result["chain_cleanup_changes"]=changed
	return result


static func _chain_is_straight(s: Dictionary,chain: Dictionary) -> bool:
	return Chains.is_straight(s,chain)


## After a boundary-row move, reconsider complete roads of that hub. Their
## old city-face pins and marker positions are no longer compulsory bends.
static func relax_boundary_routes(s: Dictionary) -> Dictionary:
	var result:=s;var work:={"left":40000};var changed:=0
	var groups: Dictionary=s.get("boundary_rows",{})
	for chain: Dictionary in Chains.chains(result):
		if _chain_is_straight(result,chain):continue
		var adjacent:=false
		for id: String in [chain["nodes"][0],chain["nodes"][-1]]:
			if groups.has(id.get_slice(":",0)):adjacent=true
		if not adjacent:continue
		var path:=_chain_visible_path(result,chain)
		# Global straighten already tested zero-bend corridors. A simple
		# monotone L road needs no new multi-lane search for the same pins.
		if path.size()<=6 and is_zero_approx(_excess(path)):continue
		var candidate:=Chains.reroute(result,chain,work)
		if not candidate.is_empty() and _route_improves(inspect(result),inspect(candidate)) and _acceptable(candidate,_spacing(result)["score"],result):result=candidate;changed+=1
	if result.has("route_cleanup"):
		result["route_cleanup"]["after"]=inspect(result)
		result["route_cleanup"]["changed"]+=changed
	if result.has("spacing"):result["spacing"]["after"]=_spacing(result)["score"]
	return result


static func _chain_visible_path(s: Dictionary,chain: Dictionary) -> Array:
	var path:=[]
	for k in chain["edges"].size():
		var edge: int=chain["edges"][k];var part: Array=s["traces"][edge]
		if s["trace_ends"][edge][0]!=chain["nodes"][k]:part=_reverse(part)
		path.append_array(part if path.is_empty() else part.slice(2))
	for end in 2:
		var city: String=chain["nodes"][0] if end==0 else chain["nodes"][-1]
		if not s["sites"].has(city):continue
		if end==1:path=_reverse(path)
		path=_trim_city(path,Repair._node_rect(s,city))
		if end==1:path=_reverse(path)
	return Repair._simplify_path(path)


static func inspect(s: Dictionary) -> Dictionary:
	var bends := 0
	var length := 0.0
	var detour := 0.0
	var bad_entries := 0
	var incident:=_incident_index(s)
	for edge in s["traces"].size():
		var f: Array = _visible_route(s,edge)
		bad_entries += _bad_entries(s,edge,incident)
		detour += _excess(f)
		for k in range(0,f.size()-2,2):
			length += Vector2(f[k],f[k+1]).distance_to(Vector2(f[k+2],f[k+3]))
		for k in range(2,f.size()-2,2):
			if not _hidden(s,edge,Vector2(f[k],f[k+1])):
				bends += 1
	for id: String in s["rings"]:
		var edges: Array=incident.get(id,[])
		if edges.size() == 2:
			detour += _excess(_joined(s,id,edges))
	return {"bends":bends,"length":length,"detour":detour,"bad_entries":bad_entries,
		"cost":bad_entries*1000.0+detour*10.0+bends*30.0+length*0.01}


## Enumerate simple orthogonal lanes explicitly. Weighted path search favours
## shorter staircases even when a slightly longer three-segment road is clear.
static func _few_bend_route(s: Dictionary, edge: int) -> Dictionary:
	var old: Array = s["traces"][edge]
	var start := Vector2(old[0],old[1])
	var finish := Vector2(old[-2],old[-1])
	for endpoint in 2:
		var id: String = s["trace_ends"][edge][endpoint]
		if not s["sites"].has(id): continue
		var at := Repair._node_rect(s,id).get_center().floor()
		if endpoint == 0: start=at
		else: finish=at
	var xs := {};var ys := {}
	xs[start.x]=true;xs[finish.x]=true;ys[start.y]=true;ys[finish.y]=true
	for id: String in s["sites"].keys()+s["rings"].keys():
		var box := Repair._node_rect(s,id)
		for gap in [3,7]:
			xs[box.position.x-gap]=true;xs[box.end.x+gap]=true
			ys[box.position.y-gap]=true;ys[box.end.y+gap]=true
	for path: Array in s["traces"]:
		for k in range(0,path.size(),2):
			xs[path[k]-5]=true;xs[path[k]+5]=true
			ys[path[k+1]-5]=true;ys[path[k+1]+5]=true
	var options := []
	var endpoints := [[start,finish]]
	# A city centre is not its only legal entry pin. Keep the current visible
	# face pins as another candidate: forcing a new central entry can create
	# a staircase around an unrelated road beside the destination city.
	var visible := _visible_route(s,edge)
	if visible.size()>=4:
		var pins := [Vector2(visible[0],visible[1]),Vector2(visible[-2],visible[-1])]
		if pins!=endpoints[0]:endpoints.append(pins)
	for pins: Array in endpoints:
		var a: Vector2=pins[0];var b: Vector2=pins[1]
		for x: float in xs:
			var path := Repair._simplify_path([a.x,a.y,x,a.y,x,b.y,b.x,b.y])
			options.append([path,path.size(),_path_length(path)])
		for y: float in ys:
			var path := Repair._simplify_path([a.x,a.y,a.x,y,b.x,y,b.x,b.y])
			options.append([path,path.size(),_path_length(path)])
	options.sort_custom(func(a,b): return a[1]<b[1] if a[1]!=b[1] else a[2]<b[2])
	var attempts := 0
	for option: Array in options:
		if not _lane_clear(s,edge,option[0]): continue
		var candidate := s.duplicate(true)
		candidate["traces"][edge]=option[0];candidate.erase("__spacing_metrics")
		if _bad_entries(candidate,edge) > _bad_entries(s,edge): continue
		if _route_improves(inspect(s),inspect(candidate)) and _acceptable(candidate,_spacing(s)["score"],s): return candidate
		attempts+=1
		if attempts >= 6: break
	return {}


static func _path_length(path: Array) -> float:
	var length := 0.0
	for k in range(0,path.size()-2,2): length+=absf(path[k+2]-path[k])+absf(path[k+3]-path[k+1])
	return length


static func _lane_clear(s: Dictionary, edge: int, path: Array) -> bool:
	var frame: Array = s.get("frame_bounds",[0,0,s["size"][0],s["size"][1]])
	var bounds := Rect2(frame[0],frame[1],frame[2],frame[3])
	for k in range(0,path.size(),2):
		if not bounds.has_point(Vector2(path[k],path[k+1])): return false
	for k in range(0,path.size()-2,2):
		var line := Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).expand(Vector2(path[k+2],path[k+3])).grow(0.01)
		var legend: Array = s.get("a2_legend",[])
		if legend.size() == 4 and line.intersects(Rect2(legend[0],legend[1],legend[2],legend[3]).grow(2)): return false
		for id: String in s["sites"].keys()+s["rings"].keys():
			if not s["trace_ends"][edge].has(id) and line.intersects(Repair._node_rect(s,id).grow(2)): return false
		for other in s["traces"].size():
			if other == edge: continue
			var f: Array = s["traces"][other]
			for j in range(0,f.size()-2,2):
				var segment := Rect2(Vector2(f[j],f[j+1]),Vector2.ZERO).expand(Vector2(f[j+2],f[j+3])).grow(0.01)
				# Reject hard contacts here. Preferred TRACE_GAP clearance is
				# compared per road pair by _acceptable; demanding it here would
				# reject a cleaner lane in an existing, equally narrow corridor.
				if not line.grow(1).intersects(segment): continue
				var contact := line.grow(1).intersection(segment)
				var shared := false
				for id: String in s["trace_ends"][edge]:
					if s["trace_ends"][other].has(id) and (s["sites"].has(id) or s["rings"].has(id)) and Repair._node_rect(s,id).grow(Spacing.TRACE_GAP).encloses(contact): shared=true
				if not shared: return false
	return true


static func _acceptable(s: Dictionary, _clearance: int, before: Dictionary = {}) -> bool:
	if not _keeps_port_entries(before,s) or not Spacing._valid(s) or (not before.is_empty() and not Spacing._keeps_straight_links(before,s)): return false
	if before.is_empty(): return true
	var current_incident:=_incident_index(s);var old_incident:=_incident_index(before)
	for edge in s["traces"].size():
		if _bad_entries(s,edge,current_incident) > _bad_entries(before,edge,old_incident): return false
	var old: Dictionary = _spacing(before)["tight"]
	var next: Dictionary = _spacing(s)["tight"]
	for key: String in next:
		if float(next[key]) > float(old.get(key,0)):
			return false
	return true



## If the clean road is blocked by another movable ring, open that corridor
## jointly rather than keeping a hook around the old marker location.
static func _shorten_ring(s: Dictionary, id: String, work_budget: Dictionary = {}) -> Dictionary:
	var baseline := inspect(s)
	var clearance: int = _spacing(s)["score"]
	var simple := _place_ring(s,id,work_budget)
	if not simple.is_empty() and _improves(baseline,inspect(simple)):
		return simple
	var incident := _incident(s,id)
	for edge: int in incident:
		for city: String in s["trace_ends"][edge]:
			if not s["sites"].has(city) or _bad_entries(s,edge) == 0: continue
			var refreshed := s.duplicate(true)
			var group := _incident(refreshed,city)
			if Spacing._reroute(refreshed,group,true,work_budget) and Spacing._valid(refreshed):
				var placed := _place_ring(refreshed,id,work_budget)
				if not placed.is_empty() and _improves(baseline,inspect(placed)) and _acceptable(placed,clearance,s): return placed
	var whole := _joined(s,id,incident)
	var start := Vector2(whole[0],whole[1])
	var finish := Vector2(whole[-2],whole[-1])
	var corridor := Rect2(start.min(finish),(start-finish).abs())
	var blockers := []
	for other: String in s["rings"]:
		if other == id:
			continue
		var p: Array = s["rings"][other]
		var at := Vector2(p[0],p[1])
		var nearest := at.clamp(corridor.position,corridor.end)
		if at.distance_to(nearest) <= 18:
			blockers.append([other,at-nearest,1])
	for edge: int in incident:
		for endpoint: String in s["trace_ends"][edge]:
			if not s["sites"].has(endpoint):
				continue
			var rect := Repair._node_rect(s,endpoint)
			var away := rect.get_center() - (finish if edge == incident[0] else start)
			blockers.append([endpoint,away,0])
	blockers.sort_custom(func(a,b): return a[2] < b[2] if a[2] != b[2] else (a[1] as Vector2).length_squared() < (b[1] as Vector2).length_squared())
	var tried := 0
	for blocker: Array in blockers:
		var shifts := [Vector2(-6,0),Vector2(6,0),Vector2(0,-6),Vector2(0,6),Vector2(-12,0),Vector2(12,0),Vector2(0,-12),Vector2(0,12)]
		shifts.sort_custom(func(a,b):
			var x := (a as Vector2).normalized().dot((blocker[1] as Vector2).normalized())
			var y := (b as Vector2).normalized().dot((blocker[1] as Vector2).normalized())
			return x > y if not is_equal_approx(x,y) else (a as Vector2).length_squared() < (b as Vector2).length_squared())
		for shift: Vector2 in shifts:
			var other: String = blocker[0]
			var rect := Repair._node_rect(s,other)
			if not Spacing._fits(s,other,Rect2(rect.position+shift,rect.size)):
				continue
			var moved := s.duplicate(true)
			var group := Spacing._move(moved,other,shift)
			if group.is_empty(): continue
			Spacing._add_affected(moved,other,group,s)
			tried += 1
			if Spacing._reroute(moved,group,true,work_budget) and Spacing._valid(moved):
				var candidate := _place_ring(moved,id,work_budget)
				if not candidate.is_empty() and _improves(baseline,inspect(candidate)) and _acceptable(candidate,clearance,s):
					return candidate
			if tried >= 2:
				return {}
	return {}


static func _improves(before: Dictionary, after: Dictionary) -> bool:
	return int(after["bad_entries"]) <= int(before["bad_entries"]) and (int(after["bad_entries"]) < int(before["bad_entries"]) or float(after["detour"]) <= float(before["detour"])) and float(after["cost"]) < float(before["cost"])-0.01


## Compare complete simple-lane candidates lexicographically. Hard geometry
## and unchanged city-entry quality are checked separately by _acceptable.
static func _route_improves(before: Dictionary, after: Dictionary) -> bool:
	if after["bad_entries"] > before["bad_entries"]: return false
	for key: String in ["bends","length"]:
		if not is_equal_approx(float(after[key]),float(before[key])):
			return float(after[key]) < float(before[key])
	return false


static func _place_ring(s: Dictionary, id: String, work_budget: Dictionary = {}) -> Dictionary:
	var incident := _incident(s,id)
	if incident.size() != 2:
		return {}
	var e: int = incident[0]
	var other: int = incident[1]
	var a := _outward(s,e,id)
	var b := _outward(s,other,id)
	var ends_a: Array = s["trace_ends"][e]
	var ends_b: Array = s["trace_ends"][other]
	var from: String = ends_a[1] if ends_a[0] == id else ends_a[0]
	var to: String = ends_b[1] if ends_b[0] == id else ends_b[0]
	# Try the two minimal orthogonal paths before asking the general router.
	# A movable marker must not force a U-shaped trip away from a clear road.
	var start := Vector2(a[-2],a[-1])
	var finish := Vector2(b[-2],b[-1])
	for corner: Vector2 in [Vector2(finish.x,start.y),Vector2(start.x,finish.y)]:
		var points: Array = [start.x,start.y]
		if corner != start and corner != finish: points.append_array([corner.x,corner.y])
		points.append_array([finish.x,finish.y])
		var direct := _split_ring_path(s,id,e,other,ends_a,ends_b,points,false)
		if not direct.is_empty(): return direct
	var view := s.duplicate(true)
	view["rings"].erase(id)
	view["trace_ends"][e] = [from,to]
	view["trace_ends"][other] = []
	view["traces"][e] = [a[-2],a[-1],b[-2],b[-1]]
	view["traces"][other] = []
	var reserve := view.duplicate(true)
	for ring: String in view["rings"]:
		if ring == from or ring == to: continue
		var box := Repair._node_rect(view,ring).grow(maxi(1,Metrics.RADIUS-3))
		reserve["sites"]["marker_reserve:"+ring] = {"rect":[box.position.x,box.position.y,box.size.x,box.size.y]}
	if Spacing._reroute(reserve,[e],true,work_budget):
		view = reserve
	elif not Spacing._reroute(view,[e],true,work_budget):
		return {}
	var path: Array = view["traces"][e]
	return _split_ring_path(s,id,e,other,ends_a,ends_b,path)


static func _split_ring_path(s: Dictionary, id: String, e: int, other: int, ends_a: Array, ends_b: Array, path: Array, reserve_marker := true) -> Dictionary:
	var original: Array = s["rings"][id]
	var baseline := inspect(s)
	var positions := []
	for k in range(0,path.size()-2,2):
		var start := Vector2(path[k],path[k+1])
		var finish := Vector2(path[k+2],path[k+3])
		var distance := int(start.distance_to(finish))
		var direction := (finish-start).normalized()
		for step in range(0,distance+1):
			var p := start+direction*step
			# Put a turn inside the marker, or leave a visible straight stub.
			if (step > 0 and step < Metrics.RADIUS+5) or (step < distance and distance-step < Metrics.RADIUS+5):
				continue
			positions.append([p,k,p.distance_squared_to(Vector2(original[0],original[1]))])
	positions.sort_custom(func(x,y): return x[2] < y[2])
	# Test nearest positions first; stop after the same six valid options.
	var valid_options := 0
	for option: Array in positions:
		var p: Vector2 = option[0]
		var rect := Rect2(p-Vector2.ONE*Metrics.RADIUS,Vector2.ONE*Metrics.DIAMETER)
		var corridor := s.duplicate(true)
		corridor["traces"][e] = path
		corridor["traces"][other] = []
		if not Spacing._fits(s,id,rect) or (reserve_marker and not _clear_marker(corridor,e,rect)): continue
		valid_options += 1
		if valid_options > 6: break
		var k: int = option[1]
		var left: Array = path.slice(0,k+2)
		if Vector2(left[-2],left[-1]) != p:
			left.append_array([p.x,p.y])
		var right: Array = [p.x,p.y]
		if Vector2(path[k+2],path[k+3]) != p:
			right.append_array(path.slice(k+2))
		else:
			right.append_array(path.slice(k+4))
		if left.size() < 4 or right.size() < 4:
			continue
		var candidate := s.duplicate(true)
		candidate["rings"][id] = [p.x,p.y]
		candidate["slots"][id]["x"] = p.x
		candidate["slots"][id]["y"] = p.y
		if ends_a[0] == id:
			left = _reverse(left)
		if ends_b[1] == id:
			right = _reverse(right)
		candidate["traces"][e] = left
		candidate["traces"][other] = right
		candidate.erase("__spacing_metrics")
		_align_port_entries(candidate,s)
		if not _improves(baseline,inspect(candidate)): continue
		if _acceptable(candidate,_spacing(s)["score"],s):
			return candidate
	return {}


static func _port_direction(s: Dictionary, edge: int, id: String) -> Vector2:
	var path := _outward(s,edge,id)
	return Vector2(path[2]-path[0],path[3]-path[1]).normalized()


static func _keeps_port_entries(before: Dictionary, after: Dictionary) -> bool:
	if before.is_empty(): return true
	for id: String in before["ports"]:
		var edges := _incident(before,id)
		if edges.size() != 2 or not after["ports"].has(id): continue
		if _port_direction(before,edges[0],id).is_equal_approx(-_port_direction(before,edges[1],id)) \
			and not _port_direction(after,edges[0],id).is_equal_approx(-_port_direction(after,edges[1],id)):
			return false
	return true


## A port is only a join on a road. Straightening one side may require
## straightening the other side too, so the join keeps opposite entries.
static func _align_port_entries(candidate: Dictionary, before: Dictionary) -> void:
	for id: String in candidate["ports"]:
		var edges := _incident(candidate,id)
		if edges.size() != 2: continue
		if _port_direction(candidate,edges[0],id).is_equal_approx(-_port_direction(candidate,edges[1],id)): continue
		for side in 2:
			var edge: int = edges[side]
			var other: int = edges[1-side]
			var desired := -_port_direction(candidate,other,id)
			var old := _outward(candidate,edge,id)
			var start := Vector2(old[0],old[1])
			var finish := Vector2(old[-2],old[-1])
			var corner := Vector2(finish.x,start.y) if desired.x != 0 else Vector2(start.x,finish.y)
			var path: Array = [start.x,start.y]
			if corner != start and corner != finish: path.append_array([corner.x,corner.y])
			path.append_array([finish.x,finish.y])
			if not Vector2(path[2]-path[0],path[3]-path[1]).normalized().is_equal_approx(desired): continue
			if candidate["trace_ends"][edge][1] == id: path = _reverse(path)
			var trial := candidate.duplicate(true)
			trial["traces"][edge] = path
			if _acceptable(trial,_spacing(before)["score"],before):
				candidate["traces"][edge] = path
				candidate.erase("__spacing_metrics")
				break


static func _clear_marker(s: Dictionary, own_edge: int, rect: Rect2) -> bool:
	for edge in s["traces"].size():
		if edge == own_edge:
			continue
		var f: Array = s["traces"][edge]
		for k in range(0,f.size()-2,2):
			var a := Vector2(f[k],f[k+1])
			var b := Vector2(f[k+2],f[k+3])
			if rect.grow(4).intersects(Rect2(a.min(b),(a-b).abs()+Vector2.ONE)):
				return false
	return true


static func _incident(s: Dictionary, id: String) -> Array:
	var edges := []
	for edge in s["trace_ends"].size():
		if (s["trace_ends"][edge] as Array).has(id):
			edges.append(edge)
	return edges


static func _outward(s: Dictionary, edge: int, id: String) -> Array:
	var f: Array = s["traces"][edge]
	return f.duplicate() if s["trace_ends"][edge][0] == id else _reverse(f)


static func _joined(s: Dictionary, id: String, incident: Array) -> Array:
	var a := _reverse(_outward(s,incident[0],id))
	a.append_array(_outward(s,incident[1],id).slice(2))
	for end in 2:
		var edge: int = incident[end]
		for node: String in s["trace_ends"][edge]:
			if not s["sites"].has(node): continue
			if end == 1: a = _reverse(a)
			a = _trim_city(a,Repair._node_rect(s,node))
			if end == 1: a = _reverse(a)
	return a


static func _reverse(f: Array) -> Array:
	var result := []
	for k in range(f.size()-2,-1,-2):
		result.append_array([f[k],f[k+1]])
	return result


static func _excess(f: Array) -> float:
	if f.size() < 4:
		return 0.0
	var distance := 0.0
	for k in range(0,f.size()-2,2):
		distance += absf(f[k+2]-f[k])+absf(f[k+3]-f[k+1])
	return distance-absf(f[-2]-f[0])-absf(f[-1]-f[1])


static func _hidden(s: Dictionary, edge: int, p: Vector2) -> bool:
	for id: String in s["trace_ends"][edge]:
		if s["sites"].has(id):
			if Repair._node_rect(s,id).has_point(p):
				return true
		elif s["rings"].has(id):
			var r: Array = s["rings"][id]
			if p.distance_squared_to(Vector2(r[0],r[1])) <= Metrics.RADIUS*Metrics.RADIUS+Metrics.RADIUS:
				return true
	return false


## A city is entered normally through a face, away from the corner, with
## a visible straight lead before the first outside bend.
static func _bad_entries(s: Dictionary, edge: int, incident: Dictionary = {}) -> int:
	var bad := 0
	for id: String in s["trace_ends"][edge]:
		if not s["sites"].has(id): continue
		var rect := Repair._node_rect(s,id)
		var f := _outward_through_ports(s,edge,id,incident)
		for k in range(0,f.size()-2,2):
			var a := Vector2(f[k],f[k+1])
			var b := Vector2(f[k+2],f[k+3])
			if rect.has_point(b): continue
			var horizontal := not is_zero_approx(a.x-b.x)
			var pin := a.y if horizontal else a.x
			var low := rect.position.y if horizontal else rect.position.x
			var high := rect.end.y-1 if horizontal else rect.end.x-1
			var border := (rect.end.x-1 if b.x > a.x else rect.position.x) if horizontal else (rect.end.y-1 if b.y > a.y else rect.position.y)
			var lead := absf((b.x if horizontal else b.y)-border)
			if pin < low+3 or pin > high-3 or lead < 6: bad += 1
			break
	return bad


## A technical join is not the end of the visible straight approach. Count
## its collinear continuation before judging the city stub's length.
static func _outward_through_ports(s: Dictionary,edge: int,id: String,incident: Dictionary = {}) -> Array:
	var flat:=_outward(s,edge,id).duplicate();var at:=id;var seen:={}
	while not seen.has(edge):
		seen[edge]=true
		var ends: Array=s["trace_ends"][edge]
		at=ends[1] if ends[0]==at else ends[0]
		if not s["ports"].has(at):break
		var onward:=-1
		for other: int in (incident[at] if incident.has(at) else _incident(s,at)):
			if other!=edge:
				if onward>=0:return Repair._simplify_path(flat)
				onward=other
		if onward<0:break
		flat.append_array(_outward(s,onward,at).slice(2));edge=onward
	return Repair._simplify_path(flat)


static func _incident_index(s: Dictionary) -> Dictionary:
	var result:={}
	for edge in s["trace_ends"].size():
		for id: String in s["trace_ends"][edge]:
			if not result.has(id):result[id]=[]
			result[id].append(edge)
	return result


static func _fix_entry(s: Dictionary, edge: int, clearance: int, failed_cities: Dictionary = {}, work_budget: Dictionary = {}) -> Dictionary:
	if _bad_entries(s,edge) == 0: return {}
	# Reroute the complete fan of a branching marker, starting with the
	# constrained city entry so a cheap earlier road cannot occupy its face.
	for ring: String in s["trace_ends"][edge]:
		if not s["rings"].has(ring) or _incident(s,ring).size() < 3: continue
		for shift: Vector2 in [Vector2(0,12),Vector2(12,0),Vector2(0,-12),Vector2(-12,0)]:
			var rect := Repair._node_rect(s,ring)
			if not Spacing._fits(s,ring,Rect2(rect.position+shift,rect.size)): continue
			var candidate := s.duplicate(true)
			var group := Spacing._move(candidate,ring,shift)
			if group.is_empty(): continue
			Spacing._add_affected(candidate,ring,group,s)
			group.erase(edge);group.push_front(edge)
			if Spacing._reroute(candidate,group,true,work_budget) and _improves(inspect(s),inspect(candidate)) and _acceptable(candidate,clearance,s): return candidate
	for city: String in s["trace_ends"][edge]:
		if not s["sites"].has(city): continue
		if failed_cities.has(city): continue
		var outward := _outward(s,edge,city)
		var outside := Vector2(outward[-2],outward[-1])
		var direction := outside-Repair._node_rect(s,city).get_center()
		var alignment := _entry_alignment(Repair._node_rect(s,city),outside)
		var shifts := [Vector2(6,0),Vector2(-6,0),Vector2(0,6),Vector2(0,-6)]
		shifts.sort_custom(func(a,b): return (a as Vector2).dot(direction) > (b as Vector2).dot(direction))
		for shift: Vector2 in shifts:
			var rect := Repair._node_rect(s,city)
			if not Spacing._fits(s,city,Rect2(rect.position+shift,rect.size)): continue
			if _entry_alignment(Rect2(rect.position+shift,rect.size),outside) >= alignment: continue
			var candidate := s.duplicate(true)
			var group := Spacing._move(candidate,city,shift)
			if group.is_empty(): continue
			Spacing._add_affected(candidate,city,group,s)
			if Spacing._reroute(candidate,group,true,work_budget) and _improves(inspect(s),inspect(candidate)) and _acceptable(candidate,clearance,s): return candidate
		failed_cities[city] = true
	return {}


## Only shift a city when it improves the available face/lead geometry.
## Otherwise retrying all four shifts just repeats the same blocked search.
static func _entry_alignment(rect: Rect2, p: Vector2) -> float:
	var dx := maxf(0,maxf(rect.position.x+3-p.x,p.x-rect.end.x+4))
	var dy := maxf(0,maxf(rect.position.y+3-p.y,p.y-rect.end.y+4))
	var vertical := maxf(p.y-rect.end.y+1,rect.position.y-p.y)
	var horizontal := maxf(p.x-rect.end.x+1,rect.position.x-p.x)
	return minf(dx*dx+pow(maxf(0,6-vertical),2),dy*dy+pow(maxf(0,6-horizontal),2))


static func _visible_route(s: Dictionary, edge: int) -> Array:
	var f: Array = (s["traces"][edge] as Array).duplicate()
	for end in 2:
		var node: String = s["trace_ends"][edge][end]
		if not s["sites"].has(node): continue
		if end == 1: f = _reverse(f)
		f = _trim_city(f,Repair._node_rect(s,node))
		if end == 1: f = _reverse(f)
	return f


static func _trim_city(f: Array, rect: Rect2) -> Array:
	for k in range(2,f.size(),2):
		var b := Vector2(f[k],f[k+1])
		if rect.has_point(b): continue
		var a := Vector2(f[k-2],f[k-1])
		if not rect.has_point(a): return f
		if a.x != b.x:
			a.x = rect.end.x-1 if b.x > a.x else rect.position.x
		else:
			a.y = rect.end.y-1 if b.y > a.y else rect.position.y
		var out := [a.x,a.y]
		out.append_array(f.slice(k))
		return out
	return f


static func _spacing(s: Dictionary) -> Dictionary:
	if not s.has("__spacing_metrics"):
		s["__spacing_metrics"] = Spacing.inspect(s)
	return s["__spacing_metrics"]


static func _path_bounds(f: Array) -> Rect2:
	var box := Rect2(Vector2(f[0],f[1]),Vector2.ZERO)
	for k in range(2,f.size(),2): box = box.expand(Vector2(f[k],f[k+1]))
	return box


static func _changed_bounds(before: Dictionary, after: Dictionary) -> Rect2:
	var area := Rect2()
	var first := true
	for edge in before["traces"].size():
		if before["traces"][edge] == after["traces"][edge]: continue
		var box := _path_bounds(before["traces"][edge]).merge(_path_bounds(after["traces"][edge]))
		area = box if first else area.merge(box)
		first = false
	return area
