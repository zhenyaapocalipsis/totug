extends RefCounted

const CITY_GAP := 10
const Chains=preload("res://core/map/board_chain_layout.gd")
const Quality=preload("res://core/map/board_quality.gd")


## A multi-city hub in the centre boundary column is anchored by its largest
## city, not by the bounding box of the primary and its satellites. Pack the
## satellites along the same boundary before routing the complete game graph.
## This rule depends on geometry and column membership, never on a seed/name.
static func pack(s: Dictionary, side := -1, gap := CITY_GAP) -> Dictionary:
	var axes: Array = s.get("column_axes",[])
	var frame: Array = s.get("frame_bounds",[])
	if axes.size() != 5 or frame.size() != 4: return s
	var groups := {}
	for id: String in s["sites"]:
		var hex := id.get_slice(":",0)
		if int(s.get("column_by_hex",{}).get(hex,-1)) != 2 or hex == "a": continue
		if not groups.has(hex): groups[hex]=[]
		groups[hex].append(id)
	var anchors: Dictionary = s.get("column_anchors",{})
	var rows: Dictionary = s.get("boundary_rows",{})
	var shifts := {}
	for hex: String in groups:
		var ids: Array = groups[hex]
		if ids.size() < 2: continue
		ids.sort_custom(func(a,b):
			var x: Array=s["sites"][a]["rect"];var y: Array=s["sites"][b]["rect"]
			return x[2]*x[3]>y[2]*y[3] if x[2]*x[3]!=y[2]*y[3] else a<b)
		var main: String = ids[0]
		var r: Array = s["sites"][main]["rect"]
		var top := is_equal_approx(float(r[1]),float(frame[1]))
		var bottom := is_equal_approx(float(r[1]+r[3]),float(frame[1]+frame[3]))
		if not top and not bottom: continue
		# side=0 aligns the row without changing any x coordinate. This is a
		# separate placement candidate when horizontal repacking cannot fit.
		var main_x := float(r[0]) if side==0 else float(axes[2])-floorf(float(r[2])*0.5)
		shifts[main]=Vector2(main_x-float(r[0]),0)
		var cursor := main_x-gap if side<0 else main_x+float(r[2])+gap
		for id: String in ids.slice(1):
			var box: Array=s["sites"][id]["rect"]
			var at := Vector2(float(box[0]) if side==0 else (cursor-float(box[2]) if side<0 else cursor),float(frame[1]) if top else float(frame[1]+frame[3]-box[3]))
			shifts[id]=at-Vector2(box[0],box[1])
			cursor=at.x-gap if side<0 else at.x+float(box[2])+gap
			var locked: Array=s.get("edge_sites",{}).get(id,[false,false])
			locked[1]=true;s["edge_sites"][id]=locked
		if side!=0:anchors[hex]=main
		rows[hex]="top" if top else "bottom"
	_translate(s,shifts)
	s["column_anchors"]=anchors;s["boundary_rows"]=rows
	return s


## Wire routing cannot cure overlapping fixed city frames or an outside city.
## Reject those placements before spending any routing budget on their roads.
static func frames_fit(s: Dictionary) -> bool:
	var f: Array=s["frame_bounds"];var frame:=Rect2(f[0],f[1],f[2],f[3]);var boxes:=[]
	for city: Dictionary in s["sites"].values():
		var r: Array=city["rect"];var box:=Rect2(r[0],r[1],r[2],r[3])
		if not frame.encloses(box):return false
		for other: Rect2 in boxes:
			if box.intersects(other):return false
		boxes.append(box)
	return true


## Release one co-pinned city together with the complete roads occupying
## its proposed position. Testing the city against immovable old markers
## would reject a feasible joint relocation before routing even starts.
static func open_chain_corridor(s: Dictionary,main: Dictionary,work: Dictionary) -> Dictionary:
	var frame: Array=s.get("frame_bounds",[])
	if frame.size()!=4:return {}
	var all:=Chains.chains(s);var quality:=Quality.inspect(s)
	var cities:=Chains.Repair._blocking_sites(s,quality)
	for city: String in s["sites"]:
		if not cities.has(city):cities.append(city)
	for city: String in cities:
		if s.get("fixed_sites",[]).has(city):continue
		var axes: Array=s.get("edge_sites",{}).get(city,[false,false])
		var box:=Chains.Repair._node_rect(s,city)
		for axis in 2:
			if not axes[axis]:continue
			var direction:=1 if is_equal_approx(box.position[axis],float(frame[axis])) else -1
			var shared:=false
			for other: String in s["sites"]:
				if other==city or other.get_slice(":",0)!=city.get_slice(":",0):continue
				var locks: Array=s.get("edge_sites",{}).get(other,[false,false])
				var other_box:=Chains.Repair._node_rect(s,other)
				if locks[axis] and (is_equal_approx(box.position[axis],other_box.position[axis]) if direction>0 else is_equal_approx(box.end[axis],other_box.end[axis])):shared=true
			if not shared:continue
			for distance in range(maxi(10,int(s.get("edge_snap",8))+2),66,2):
				if int(work["left"])<=0:return {}
				var shift:=Vector2.ZERO;shift[axis]=direction*distance
				var moved:=s.duplicate(true);_translate(moved,{city:shift})
				var locks: Array=axes.duplicate();locks[axis]=false;moved["edge_sites"][city]=locks
				if moved.has("boundary_rows"):moved["boundary_rows"].erase(city.get_slice(":",0))
				if not frames_fit(moved) or not Quality.layout_issues(moved).is_empty():continue
				var target:=Chains.Repair._node_rect(moved,city).grow(2)
				var plan:=[main]
				for chain: Dictionary in all:
					if chain==main:continue
					var affected: bool=chain["nodes"].has(city)
					for id: String in chain["nodes"]:
						if moved["rings"].has(id) and target.intersects(Chains.Repair._node_rect(moved,id)):affected=true
					for edge: int in chain["edges"]:
						var path: Array=moved["traces"][edge]
						for k in range(0,path.size()-2,2):
							if target.intersects(Rect2(Vector2(path[k],path[k+1]),Vector2.ZERO).expand(Vector2(path[k+2],path[k+3])).grow(0.01)):affected=true
					if affected:plan.append(chain)
				if plan.size()>10:continue
				for reverse_order in [false,true]:
					var order: Array=plan.slice(1)
					if reverse_order:order.reverse()
					order.push_front(main)
					var view:=moved.duplicate(true)
					for chain: Dictionary in plan:Chains._hide(view,chain)
					if Quality.inspect(view)["overlaps"]>0:continue
					var complete:=true
					for chain: Dictionary in order:
						Chains._restore(view,moved,chain)
						var routed:=Chains.straight(view,chain)
						if routed.is_empty():routed=Chains.reroute(view,chain,work)
						if routed.is_empty():complete=false;break
						view=routed
					if complete and Chains._valid(view):return view
	return {}


static func _translate(s: Dictionary, shifts: Dictionary) -> void:
	for id: String in shifts:
		var delta: Vector2=shifts[id]
		var site: Dictionary=s["sites"][id]
		site["rect"][0]+=delta.x;site["rect"][1]+=delta.y
		if site.has("icons_at"):
			site["icons_at"][0]+=delta.x;site["icons_at"][1]+=delta.y
		for slot: String in site.get("slots",{}):
			site["slots"][slot][0]+=delta.x;site["slots"][slot][1]+=delta.y
			s["slots"][slot]["x"]+=delta.x;s["slots"][slot]["y"]+=delta.y
	for edge in s["traces"].size():
		var path: Array=s["traces"][edge]
		for end in 2:
			var id: String=s["trace_ends"][edge][end]
			if not shifts.has(id):continue
			var at:=0 if end==0 else path.size()-2
			var adjacent:=2 if end==0 else path.size()-4
			var horizontal: bool=path[at+1]==path[adjacent+1]
			var delta: Vector2=shifts[id]
			path[at]+=delta.x;path[at+1]+=delta.y
			if path.size()>4:
				if horizontal:path[adjacent+1]+=delta.y
				else:path[adjacent]+=delta.x
		if path.size()==4 and path[0]!=path[2] and path[1]!=path[3]:
			s["traces"][edge]=[path[0],path[1],path[2],path[1],path[2],path[3]]
