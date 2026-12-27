extends RefCounted

const Strict=preload("res://core/map/prepared/scored_choice.gd")
const Policy=preload("res://core/map/prepared/city_policy.gd")
const Spacing=preload("res://core/map/board_city_spacing.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const Identity=preload("res://core/map/prepared/identity.gd")
const Rules=Strict.Rules
const Quality=Rules.Router.Quality
const System=Rules.Router.System


## Replace two bent city arms of a shared junction with available normal
## faces. Solve both new shapes together with their existing radial lanes,
## city envelopes and adjacent junctions. No intermediate edit must improve
## the score or even fit the old placement.
static func improve(source:Dictionary,deadline:int,cancelled:Callable)->Dictionary:
	if not source.get("grid_routed",false) or not source.has("tile_zones") or not source.ports.is_empty():return {}
	var incident:Dictionary={}
	for edge:int in source.trace_ends.size():
		for id:String in source.trace_ends[edge]:
			if not source.rings.has(id):continue
			if not incident.has(id):incident[id]=[]
			incident[id].append(edge)
	var plans:=_plans(source,incident)
	var zones:=Policy.zones(source)
	var score:=Rules.score(source)
	var stop:Callable=func():return Time.get_ticks_msec()>=deadline or cancelled.is_valid() and cancelled.call()
	for plan:Dictionary in plans:
		if stop.call():return {}
		var moving_groups:=_moving_groups(source,incident,plan.junction,plan.tile)
		var placements:=_placements(source,plan.tile,moving_groups)
		var accept:Callable=func(drawing:Dictionary)->bool:
			if stop.call():return false
			var next:=Rules.score(drawing)
			if int(next[3])>=int(score[3]) or not Policy.valid(source,drawing,zones):return false
			for edge:int in plan.edges:
				if drawing.traces[edge].size()!=4:return false
			return (Strict.valid(drawing) and Strict.no_shoulders(drawing)
				and Identity.identity_entry_issues(drawing).is_empty()
				and Strict.EntryPolicy.straight_lead_issues(drawing).is_empty()
				and Rules.Rendering.trace_clearance_valid(drawing))
		for free_faces:Array in plan.faces:
			var faces:Dictionary={plan.edges[0]:(int(free_faces[0])+2)%4,plan.edges[1]:(int(free_faces[1])+2)%4}
			for placement:Dictionary in placements:
				if stop.call():return {}
				var candidate:=Spacing.search_straight_arms(source,placement,faces,accept,deadline,stop)
				if candidate.is_empty():continue
				candidate.erase("fixed_sites")
				if source.has("fixed_sites"):candidate.fixed_sites=source.fixed_sites
				candidate.prepared_joint_city_arms={"junction":plan.junction,"edges":plan.edges,"before":score,"after":Rules.score(candidate)}
				return candidate
	return {}


static func _plans(source:Dictionary,incident:Dictionary)->Array:
	var plans:Array=[]
	for junction:String in incident:
		var edges:Array=incident[junction]
		if edges.size()<3 or edges.size()>4:continue
		var groups:Dictionary={}
		var sides:Dictionary={}
		for edge:int in edges:
			sides[edge]=Quality.ring_exit_side(source,edge,junction)
			var ends:Array=source.trace_ends[edge]
			var city:String=ends[1] if ends[0]==junction else ends[0]
			if not source.sites.has(city):continue
			var tile:=city.get_slice(":",0)
			if tile=="a" or not source.tile_zones.has(tile):continue
			var chain:Dictionary={"nodes":[city,junction],"edges":[edge]}
			if int(Rules.local_score(source,chain)[1])==0:continue
			if not groups.has(tile):groups[tile]=[]
			groups[tile].append(edge)
		for tile:String in groups:
			var candidates:Array=groups[tile]
			for i:int in candidates.size():
				for j:int in range(i+1,candidates.size()):
					var pair:=[candidates[i],candidates[j]]
					var retained:Array=[]
					for edge:int in edges:
						if not pair.has(edge):retained.append(sides[edge])
					var assignments:Array=[]
					for a:int in 4:
						for b:int in 4:
							if a!=b and not retained.has(a) and not retained.has(b):assignments.append([a,b])
					assignments.sort_custom(func(a,b):
						return int(a[0]!=sides[pair[0]])+int(a[1]!=sides[pair[1]])<int(b[0]!=sides[pair[0]])+int(b[1]!=sides[pair[1]]))
					if not assignments.is_empty():plans.append({"junction":junction,"tile":tile,"edges":pair,"faces":assignments})
	return plans


static func _moving_groups(source:Dictionary,incident:Dictionary,junction:String,tile:String)->Dictionary:
	var groups:Dictionary={tile:true}
	for chain:Dictionary in Rules.Router.Chains.chains(source):
		var first:String=chain.nodes[0]
		var last:String=chain.nodes[-1]
		if first!=junction and last!=junction:continue
		var other:String=first if last==junction else last
		if incident.get(other,[]).size()<3:continue
		var group:=other.get_slice(":",0)
		if group!="a":groups[group]=true
	return groups


static func _placements(source:Dictionary,tile:String,groups:Dictionary)->Array:
	var reference:=source.duplicate(true)
	var locked:Array=reference.get("fixed_sites",[]).duplicate()
	for node:String in reference.sites:
		if not groups.has(node.get_slice(":",0)) and not locked.has(node):locked.append(node)
	reference.fixed_sites=locked
	var alternatives:=[reference]
	var horizontal:=Zones.reflect(reference,tile,0)
	var vertical:=Zones.reflect(reference,tile,1)
	for drawing:Dictionary in [horizontal,vertical]:
		if not drawing.is_empty() and drawing.sites!=reference.sites:alternatives.append(drawing)
	if not horizontal.is_empty() and not vertical.is_empty():
		var both:=Zones.reflect(horizontal,tile,1)
		if not both.is_empty() and not alternatives.any(func(drawing):return drawing.sites==both.sites):alternatives.append(both)
	return alternatives
