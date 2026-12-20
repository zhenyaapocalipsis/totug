extends RefCounted
const Core=preload("res://core/map/constructor/module_geometry.gd")
const Router=Core.Router
const Interfaces=preload("res://core/map/constructor/interfaces.gd")
const Connectivity=preload("res://core/map/constructor/corridor_connectivity.gd")

## Fit a terminal circle's declared one-dimensional interface parameter to
## its actual neighbour's normal entry band. Every accepted instance keeps
## cities and graph IDs fixed and passes the full global geometry audit.
static func align(source:Dictionary,ends:Array,until:int)->Dictionary:
	var s:Dictionary=source.duplicate(true);s.interface_parameter_values={}
	for round:int in 2:
		var changed:=false
		for edge:int in ends.size():
			if Time.get_ticks_msec()>=until:break
			var pair:Array=ends[edge]
			if pair[0].get_slice(":",0)==pair[1].get_slice(":",0):continue
			if not direct(s,pair,edge).is_empty():continue
			var edge_changed:=false
			for end:int in 2:
				var id:String=pair[end];var other:String=pair[1-end]
				if not s.port_sliders.has(id):continue
				var rule:Dictionary=s.port_sliders[id];var direction:=Vector2i(rule.direction[0],rule.direction[1]);var axis:int=0 if direction.x!=0 else 1;var rect:Rect2=Router.Chains.Repair._node_rect(s,other)
				var values:Array=[floorf(rect.get_center()[axis])]
				if s.sites.has(other):values.append_array([rect.position[axis]+3,rect.end[axis]-4,clampf(s.rings[id][axis],rect.position[axis]+3,rect.end[axis]-4)])
				else:values=[s.rings[other][axis]]
				values.sort_custom(func(a,b):return absf(a-rule.origin[axis])<absf(b-rule.origin[axis]))
				for value:float in values:
					var amount:int=roundi((value-rule.origin[axis])*direction[axis])
					if amount<0 or amount>int(rule.max_extension):continue
					var candidate:Dictionary=s.duplicate(true);var at:=Vector2i(rule.origin[0],rule.origin[1])+direction*amount;candidate.rings[id]=[at.x,at.y];candidate.slots[id].x=at.x;candidate.slots[id].y=at.y
					var path:Array=candidate.traces[int(rule.edge)];var index:int=0 if candidate.trace_ends[int(rule.edge)][0]==id else path.size()-2;path[index]=at.x;path[index+1]=at.y
					if not Router.new()._valid(candidate) or not Router.Quality.rendered_entry_issues(candidate,false).is_empty():continue
					if direct(candidate,pair,edge).is_empty():continue
					candidate.interface_parameter_values[id]=amount;s=candidate;changed=true;edge_changed=true;break
				if edge_changed:break
		if not changed:break
	# A moved circle's centre is its sole normal pin. Candidate leads are
	# subsequently checked against all actual neighbours by the route audit.
	for id:String in s.port_sliders:
		var p:Array=s.rings[id];var windows:Array=[]
		for side:int in 4:
			var axis:int=side%2;var across:int=1-axis;var direction:Vector2i=Router.Visibility.DIRECTIONS[side]
			windows.append({"side":side,"across":across,"first":p[across],"last":p[across],"pin_along":p[axis],"lead_along":p[axis]+direction[axis]*12})
		s.external_contract.nodes[id].windows=windows
	return s

static func refresh_contract(s:Dictionary)->void:
	for id:String in s.external_contract.nodes:
		var windows:Array=[]
		if s.rings.has(id):
			var p:Array=s.rings[id]
			for side:int in 4:
				var axis:int=side%2;var across:int=1-axis;var direction:Vector2i=Router.Visibility.DIRECTIONS[side]
				windows.append({"side":side,"across":across,"first":p[across],"last":p[across],"pin_along":p[axis],"lead_along":p[axis]+direction[axis]*12})
		elif s.sites.has(id):
			var r:Array=s.sites[id].rect
			for side:int in 4:
				var axis:int=side%2;var across:int=1-axis;var positive:bool=side<2
				windows.append({"side":side,"across":across,"first":r[across]+3,"last":r[across]+r[across+2]-4,"pin_along":r[axis]+r[axis+2]-4 if positive else r[axis]+3,"lead_along":r[axis]+r[axis+2]+5 if positive else r[axis]-6})
		s.external_contract.nodes[id].windows=windows

static func cofacial(source:Dictionary,ends:Array,until:int)->Dictionary:
	var s:Dictionary=source.duplicate(true);s.interface_parameter_poses={};var remaining:Array=[]
	for edge:int in ends.size():
		if ends[edge][0].get_slice(":",0)!=ends[edge][1].get_slice(":",0):remaining.append(edge)
	refresh_contract(s);var diagnosis:Dictionary=space_issues(s,remaining,ends,until);var attempts:=0
	for round:int in 8:
		if diagnosis.is_empty() or Time.get_ticks_msec()>=until:break
		var count:int=diagnosis.get("conflicts",[]).size();var changed:=false
		for id:String in diagnosis.get("nodes",[]):
			if not s.port_attachments.has(id):continue
			var rule:Dictionary=s.port_attachments[id];var city:String=rule.city;var r:Array=s.sites[city].rect;var pair:Array=ends[int(diagnosis.edge)];var other:String=pair[1] if pair[0]==id else pair[0];var other_box:Rect2=Router.Chains.Repair._node_rect(s,other);var centre:=Vector2(r[0]+r[2]*0.5,r[1]+r[3]*0.5);var directions:Array=[0,1,2,3]
			directions.sort_custom(func(a,b):return Vector2(Router.Visibility.DIRECTIONS[a]).dot(other_box.get_center()-centre)>Vector2(Router.Visibility.DIRECTIONS[b]).dot(other_box.get_center()-centre))
			for side:int in directions:
				var axis:int=side%2;var across:int=1-axis;var direction:Vector2i=Router.Visibility.DIRECTIONS[side];var pins:Array=[roundi(clampf(other_box.get_center()[across],r[across]+3,r[across]+r[across+2]-4)),floori(centre[across]),int(r[across])+3,int(r[across]+r[across+2])-4]
				for pin:int in pins:
					for extra:int in [0,3,7,11]:
						if Time.get_ticks_msec()>=until:break
						var point:=Vector2i.ZERO;var inside:=Vector2i.ZERO;inside[across]=pin;point[across]=pin;inside[axis]=int(r[axis]+r[axis+2])-4 if side<2 else int(r[axis])+3;point[axis]=int(r[axis]+r[axis+2])+10+extra if side<2 else int(r[axis])-11-extra
						var candidate:Dictionary=s.duplicate(true);var edge:int=int(rule.edge);candidate.rings[id]=[point.x,point.y];candidate.slots[id].x=point.x;candidate.slots[id].y=point.y;candidate.traces[edge]=[point.x,point.y,inside.x,inside.y] if candidate.trace_ends[edge][0]==id else [inside.x,inside.y,point.x,point.y];attempts+=1
						if not Router.new()._valid(candidate) or not Router.Quality.rendered_entry_issues(candidate,false).is_empty():continue
						candidate.interface_parameter_poses[id]={"position":[point.x,point.y],"pin":[inside.x,inside.y],"side":side};refresh_contract(candidate)
						var next:Dictionary=space_issues(candidate,remaining,ends,until)
						if not next.is_empty() and next.get("conflicts",[]).size()>=count:continue
						s=candidate;diagnosis=next;changed=true;break
					if changed:break
				if changed:break
			if changed:break
		if not changed:break
	s.interface_space_diagnostics=diagnosis;s.interface_pose_attempts=attempts;return s

static func space_issues(s:Dictionary,remaining:Array,ends:Array,until:int)->Dictionary:
	var nodes:Dictionary={}
	for edge:int in remaining:
		for id:String in ends[edge]:nodes[id]=s.external_contract.nodes[id]
	var available:Dictionary=Interfaces.available(s,nodes);var diagnosis:Dictionary={}
	Connectivity.compatible(s,remaining,ends,available,until,diagnosis,func(view,pair,edge):return not direct(view,pair,edge).is_empty())
	return diagnosis

static func instance_issues(before:Dictionary,after:Dictionary)->Array:
	var issues:Array=[]
	if before.sites!=after.sites:issues.append("changed_city")
	if before.trace_ends!=after.trace_ends:issues.append("changed_graph")
	var original_ids:Array=before.rings.keys();var ids:Array=after.rings.keys();original_ids.sort();ids.sort()
	if original_ids!=ids:return ["changed_marker_ids"]
	var expected:Array=before.traces.duplicate(true)
	for id:String in before.rings:
		if before.rings[id]==after.rings[id]:continue
		if after.get("interface_parameter_poses",{}).has(id):
			if not before.port_attachments.has(id):issues.append("undeclared_attachment:"+id);continue
			var rule:Dictionary=before.port_attachments[id];var pose:Dictionary=after.interface_parameter_poses[id];var side:int=int(pose.side);var axis:int=side%2;var across:int=1-axis;var r:Array=before.sites[rule.city].rect;var point:Array=pose.position;var pin:Array=pose.pin;var edge:int=rule.edge
			if side<0 or side>3 or pin[across]<r[across]+3 or pin[across]>r[across]+r[across+2]-4 or point[across]!=pin[across] or not same_pixels(after.rings[id],point):issues.append("invalid_attachment:"+id)
			var normal:int=int(r[axis]+r[axis+2])-4 if side<2 else int(r[axis])+3
			if pin[axis]!=normal or ((point[axis]<r[axis]+r[axis+2]+10) if side<2 else (point[axis]>r[axis]-11)):issues.append("invalid_attachment_normal:"+id)
			expected[edge]=[point[0],point[1],pin[0],pin[1]] if before.trace_ends[edge][0]==id else [pin[0],pin[1],point[0],point[1]]
			if after.slots[id].x!=point[0] or after.slots[id].y!=point[1]:issues.append("stale_marker_hit_target:"+id)
			continue
		if not before.port_sliders.has(id):issues.append("undeclared_marker:"+id);continue
		var rule:Dictionary=before.port_sliders[id];var amount:int=int(after.interface_parameter_values.get(id,-1));var target:Array=[int(rule.origin[0])+int(rule.direction[0])*amount,int(rule.origin[1])+int(rule.direction[1])*amount]
		if amount<0 or amount>int(rule.max_extension) or not same_pixels(after.rings[id],target):issues.append("invalid_parameter:"+id)
		var edge:int=int(rule.edge);var index:int=0 if before.trace_ends[edge][0]==id else expected[edge].size()-2;expected[edge][index]=target[0];expected[edge][index+1]=target[1]
		if after.slots[id].x!=target[0] or after.slots[id].y!=target[1]:issues.append("stale_marker_hit_target:"+id)
	for edge:int in expected.size():
		if not same_pixels(expected[edge],after.traces[edge]):issues.append("changed_unrelated_internal_lane:"+str(edge))
	if not Router.new()._valid(after) or not Router.Quality.rendered_entry_issues(after,false).is_empty():issues.append("geometry_or_raster")
	return issues

static func same_pixels(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	for i:int in a.size():
		if absf(float(a[i])-roundf(a[i]))>0.0001 or absf(float(b[i])-roundf(b[i]))>0.0001 or roundi(a[i])!=roundi(b[i]):return false
	return true

static func direct(s:Dictionary,pair:Array,edge:int)->Array:
	var a:Rect2=Router.Chains.Repair._node_rect(s,pair[0]);var b:Rect2=Router.Chains.Repair._node_rect(s,pair[1])
	for across:int in 2:
		var lo:int=ceili(maxf(a.position[across]+3,b.position[across]+3));var hi:int=floori(minf(a.end[across]-4,b.end[across]-4));var along:int=1-across
		for id:String in pair:
			if s.rings.has(id):lo=maxi(lo,int(s.rings[id][across]));hi=mini(hi,int(s.rings[id][across]))
		if lo>hi or (a.position[along]<b.end[along] and b.position[along]<a.end[along]):continue
		for pin:int in [lo,(lo+hi)/2,hi]:
			var from:Vector2=a.get_center().floor();var to:Vector2=b.get_center().floor();from[across]=pin;to[across]=pin;var path:Array=[from.x,from.y,to.x,to.y];var view:Dictionary=s.duplicate(true);view.trace_ends[edge]=pair.duplicate();view.traces[edge]=path
			if Router.new()._valid(view) and Router.Quality.rendered_entry_issues(view,false).is_empty():return path
	return []
