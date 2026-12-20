extends RefCounted
const Search=preload("res://core/map/board_prepared_router.gd")
const Packets=preload("res://../../hs_unity/render/board_connector_prepared_packets.gd")
const States=preload("res://../../hs_unity/render/board_connector_geometry_states.gd")
const Native=preload("res://../../hs_unity/render/board_connector_native_fragments.gd")
const Strict=preload("res://../../hs_unity/render/board_connector_scored_choice.gd")
const Identity=preload("res://../../hs_unity/render/board_connector_sector_prepared_routes.gd")
const Compose=preload("res://../../hs_unity/render/board_connector_compose.gd")
const CityPolicy=preload("res://../../hs_unity/render/board_connector_city_policy.gd")
const Optimizer=preload("res://core/map/board_prepared_optimizer.gd")
const Zones=preload("res://core/map/board_tile_zones.gd")
const CACHE=Packets.ROOT+"constructor_cache.bin"
var profiles:Array=[]

# Attach the exact UI/stock metadata only after a complete construction.
# No city, marker or road coordinate changes here. The painter must use
# the same chamfer implementation that passed the independent pixel gate.
func for_game(result:Dictionary,state:GameState)->Dictionary:
	if not result.get("complete",false):return {}
	var reference:Dictionary=seed_drawing(state,bool(result.optimized_body))
	var drawing:Dictionary=result.drawing.duplicate(true);var frame:Array=drawing.frame_bounds
	drawing.column_by_hex={};drawing.row_by_hex={};drawing.edge_sites={}
	for slot:String in drawing.tile_cells:
		drawing.column_by_hex[slot]=int(drawing.tile_cells[slot][0]);drawing.row_by_hex[slot]=int(drawing.tile_cells[slot][1])
	for node:String in drawing.sites:
		var r:Array=reference.sites[node].rect;var pins:Array=[]
		for axis:int in 2:pins.append(r[axis]==frame[axis] or r[axis]+r[axis+2]==frame[axis]+frame[axis+2])
		drawing.edge_sites[node]=pins
	drawing=Zones.attach(drawing,false);drawing.grid=true;drawing.grid_routed=true;drawing.trace_rendering_revision=1;drawing.geometry_rules_version=13
	drawing.system_routing={"complete":true,"after":Strict.Rules.score(drawing)}
	drawing.constructor_generation={"complete":true,"ms":result.ms,"time_limit_ms":10000,"optimisation_settled":result.get("optimization_settled",false),"prepared":true}
	if not valid(drawing,reference,state) or not Zones.issues(drawing).is_empty():return {}
	# Publication uses the original full raster audit, independently of
	# incremental caches used to reject thousands of search candidates.
	if not Strict.Rules.Rendering.inspect(drawing).is_empty() or not Strict.Rules.Rendering.entry_issues(drawing).is_empty() or not Strict.EntryPolicy.straight_lead_issues(drawing).is_empty():return {}
	return drawing

func seed_drawing(state:GameState,optimized:bool=true)->Dictionary:
	assert(int(state.layout.player_count) in [2,4])
	var players:int=int(state.layout.player_count)
	var catalogue:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Packets.ROOT+"prefab_bodies.json"))
	if catalogue.get("families",[]).is_empty():return {}
	var inputs:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Packets.ROOT+"../inputs.json"))
	var native:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Packets.ROOT+"native_fragments.json"))
	var families:Dictionary={}
	for family:Dictionary in catalogue.families:
		if int(family.players)==players:families[family.slot+"/"+family.tile+"/"+str(int(family.rotation))]=family
	var result:Dictionary={"size":[641,314],"frame_bounds":[4,4,633,306],"sites":{},"rings":{},"slots":{},"ports":{},
		"traces":[],"trace_ends":[],"normal_city_entries":true,"city_gap":4,"ring_gap":4,"ring_city_gap":4,
		"city_trace_gap":2,"parallel_trace_gap":2,"ring_trace_gap":2,"city_corner_gap":2,"short_diagonal_ring_nodes":[],
		"tile_cells":inputs.layouts[str(players)].cells,"grid":false}
	profiles=[];var local_profiles:Dictionary={};var assets:Dictionary={};var builder:=BoardData.make_builder()
	for slot:String in state.layout.hex_by_slot:
		var tile:String=state.layout.hex_by_slot[slot];var angle:int=int(state.layout.rotations[slot])
		var family:Dictionary=families.get(slot+"/"+tile+"/"+str(angle),{})
		if family.is_empty():return {}
		var mask:int=Native.effective_mask(state,slot,inputs.layouts[str(players)],builder)
		var profile:Dictionary=native.get("profiles",{}).get(tile+"/"+str(angle),{}).get(str(mask),{})
		if profile.is_empty():return {}
		var choices:Array=States.available(family,mask,profile)
		if choices.is_empty():return {}
		var asset:Dictionary=choices[-1] if optimized else choices[0]
		assets[slot]=asset
		var part:Dictionary=asset.prefab;local_profiles[slot]=profile;profiles.append({"prefix":slot,"profile":profile})
		for node:String in part.sites:
			var city:Dictionary=part.sites[node].duplicate(true);var troop:Dictionary={}
			for member:String in city.slots:troop[renamed(member,slot)]=city.slots[member]
			city.slots=troop;result.sites[renamed(node,slot)]=city
		for node:String in part.rings:result.rings[renamed(node,slot)]=part.rings[node].duplicate()
		for node:String in part.slots:result.slots[renamed(node,slot)]=part.slots[node].duplicate(true)
		for i:int in part.trace_ends.size():
			result.trace_ends.append(part.trace_ends[i].map(func(node):return renamed(node,slot)))
			result.traces.append(part.traces[i].duplicate())
		for node:String in profile.rendering.short_diagonal_ring_nodes:result.short_diagonal_ring_nodes.append(slot+":"+node)
	for wire:Dictionary in inputs.layouts[str(players)].adjacency:
		var opposite:String=BoardBuilder.OPPOSITE_DIR[wire.dir]
		if not local_profiles[wire.a].ports.has(wire.dir) or not local_profiles[wire.b].ports.has(opposite):continue
		var a:String=wire.a+":"+local_profiles[wire.a].ports[wire.dir]
		var b:String=wire.b+":"+local_profiles[wire.b].ports[opposite]
		result.trace_ends.append([a,b]);var pa:=Search.Chains.Repair._node_rect(result,a).get_center().floor()
		var pb:=Search.Chains.Repair._node_rect(result,b).get_center().floor()
		var left:Array=assets[wire.a].exits[wire.dir].points
		var right:Array=Identity.Key.reverse(assets[wire.b].exits[opposite].points)
		var ga:Array=left.slice(-2);var gb:Array=right.slice(0,2);var joined:Array=[]
		if ga==gb:joined=Compose.join(left,right)
		else:
			for middle:Array in [[ga[0],ga[1],gb[0],ga[1],gb[0],gb[1]],[ga[0],ga[1],ga[0],gb[1],gb[0],gb[1]]]:
				var first:Array=Compose.join(left,Compose.normalise(middle))
				if first.is_empty():continue
				var proposal:Array=Compose.join(first,right)
				if not proposal.is_empty() and (joined.is_empty() or proposal.size()<joined.size()):joined=proposal
		result.traces.append(joined if not joined.is_empty() else [pa.x,pa.y,pb.x,pa.y,pb.x,pb.y])
	assert(Native.matches_drawing(result,profiles))
	result.fixed_sites=result.sites.keys()
	return result

static func renamed(node:String,slot:String)->String:return slot+":"+node.get_slice(":",1)

static func same_value(a,b)->bool:
	if (a is int or a is float) and (b is int or b is float):return a==b
	if typeof(a)!=typeof(b):return false
	if a is Array:
		if a.size()!=b.size():return false
		for i:int in a.size():
			if not same_value(a[i],b[i]):return false
		return true
	if a is Dictionary:
		if a.size()!=b.size():return false
		for key in a:
			if not b.has(key) or not same_value(a[key],b[key]):return false
		return true
	return a==b

func valid(drawing:Dictionary,source:Dictionary,state:GameState)->bool:
	if drawing.get("traces",[]).size()!=source.trace_ends.size():return false
	for path:Array in drawing.traces:
		if path.size()<4:return false
	for field:String in ["size","frame_bounds","tile_cells","city_gap","ring_gap","ring_city_gap","city_trace_gap","parallel_trace_gap","ring_trace_gap","city_corner_gap","normal_city_entries","short_diagonal_ring_nodes"]:
		if not same_value(drawing.get(field),source.get(field)):return false
	for node:String in source.rings:
		if not drawing.get("rings",{}).has(node) or not drawing.get("slots",{}).has(node):return false
		var expected:Dictionary=source.slots[node].duplicate(true)
		expected.x=drawing.rings[node][0];expected.y=drawing.rings[node][1]
		if not same_value(expected,drawing.slots[node]):return false
	return not drawing.is_empty() and CityPolicy.valid(source,drawing,CityPolicy.zones(source)) and drawing.get("trace_ends",[])==source.trace_ends \
		and Native.matches_drawing(drawing,profiles) and Search.Quality.topology_issues(drawing,state.graph).is_empty() \
		and Identity.identity_entry_issues(drawing).is_empty() and Strict.valid(drawing) and Strict.no_shoulders(drawing)

func build(state:GameState,budget_ms:int=10000,use_cache:bool=true,persist_cache:bool=true)->Dictionary:
	var started:int=Time.get_ticks_msec()
	var until:int=started+budget_ms
	assert(FileAccess.get_sha256("res://core/map/board_frame_router.gd")==Search.PARENT_SHA,"Prepared search must be reviewed after parent search changes")
	var epoch:Dictionary=Packets.geometry_sources()
	for path:String in ["res://core/map/board_prepared_constructor.gd","res://core/map/board_prepared_router.gd","res://core/map/board_prepared_optimizer.gd","res://../../hs_unity/render/board_connector_joint_fan_optimizer.gd","res://../../hs_unity/render/board_connector_joint_pair_optimizer.gd","res://../../hs_unity/render/board_connector_city_alignment.gd","res://../../hs_unity/render/board_connector_prepared_tensor.gd","res://../../hs_unity/render/board_connector_scored_choice.gd","res://../../hs_unity/render/board_connector_drawing_rules.gd","res://../../hs_unity/render/board_connector_sector_prepared_routes.gd","res://../../hs_unity/render/board_connector_city_policy.gd","res://core/map/board_trace_rendering.gd"]:epoch[path]=FileAccess.get_sha256(path)
	var candidates:Array=[];var keys:Dictionary={}
	for optimized:bool in [true,false]:
		var source:Dictionary=seed_drawing(state,optimized)
		if source.is_empty():return {"complete":false,"reason":"prepared_module_missing"}
		var key:String=JSON.stringify([source,epoch],"",true,true).sha256_text()
		if not keys.has(key):candidates.append({"source":source,"key":key,"optimized":optimized});keys[key]=true
	var cache:Dictionary={}
	if FileAccess.file_exists(CACHE):
		var stored=FileAccess.open(CACHE,FileAccess.READ).get_var(false)
		if stored is Dictionary:cache=stored
	# A previously improved drawing remains useful across decoder changes,
	# but never inherits its old verdict. Recheck the exact native graph,
	# balanced city policy and every current physical rule before reuse.
	if use_cache:
		var retained:Dictionary={};var retained_score:Array=[]
		for candidate:Dictionary in candidates:
			for old in cache.values():
				if not old is Dictionary or not old.has("sites") or old.get("trace_ends",[])!=candidate.source.trace_ends:continue
				if not CityPolicy.valid(candidate.source,old,CityPolicy.zones(candidate.source)):continue
				var score:Array=Strict.Rules.score(old)
				if (retained.is_empty() or Search.System.better(score,retained_score)) and valid(old,candidate.source,state):retained={"drawing":old,"key":candidate.key,"optimized":candidate.optimized};retained_score=score
		if not retained.is_empty():
			if persist_cache:store(cache,retained.key,retained.drawing)
			var proof:Dictionary=retained.drawing.get("prepared_optimization",{})
			return {"complete":true,"drawing":retained.drawing,"cache_hit":true,"ms":Time.get_ticks_msec()-started,"key":retained.key,"optimized_body":retained.optimized,"optimization_settled":int(proof.get("moves_revision",0))==Optimizer.MOVES_REVISION and proof.get("settled",false)}
	for candidate:Dictionary in candidates:
		if use_cache and cache.has(candidate.key) and cache[candidate.key] is Dictionary and valid(cache[candidate.key],candidate.source,state):
			return {"complete":true,"drawing":cache[candidate.key],"cache_hit":true,"ms":Time.get_ticks_msec()-started,"key":candidate.key,"optimized_body":candidate.optimized}
	# A failed search on body A must not delay an already valid drawing B.
	# Check every complete prepared composition before expanding any roads.
	var direct:Dictionary={};var direct_score:Array=[]
	for candidate:Dictionary in candidates:
		if not valid(candidate.source,candidate.source,state):continue
		var score:Array=Strict.Rules.score(candidate.source)
		if direct.is_empty() or Search.System.better(score,direct_score):direct=candidate;direct_score=score
	if not direct.is_empty():
		var selected:Dictionary={"drawing":direct.source,"source":direct.source,"key":direct.key,"optimized":direct.optimized}
		var seed_attempts:Array=[]
		# A valid prepared composition is a safe fallback, not a reason to
		# retain all of its long exit prefixes. Spend a bounded part of the
		# SAME deadline on the existing whole-road constructor and retain
		# only a strictly better, independently validated complete seed.
		var seed_until:int=mini(until-1000,Time.get_ticks_msec()+maxi(0,(until-Time.get_ticks_msec())/3))
		for candidate:Dictionary in candidates:
			var remaining:int=seed_until-Time.get_ticks_msec()
			if remaining<=0:break
			var solver:=Search.new();solver.extra_port_seed=false
			var trial:Dictionary=solver.build_prepared(state,candidate.source,remaining)
			seed_attempts.append({"complete":trial.complete,"ms":trial.ms,"reason":trial.get("reason","")})
			if trial.complete and valid(trial.drawing,candidate.source,state) and Search.System.better(Strict.Rules.score(trial.drawing),Strict.Rules.score(selected.drawing)):
				selected={"drawing":trial.drawing,"source":candidate.source,"key":candidate.key,"optimized":candidate.optimized}
				break
		var drawing:Dictionary=refine(selected.drawing,selected.source,state,until)
		if persist_cache:store(cache,selected.key,drawing)
		return {"complete":true,"drawing":drawing,"cache_hit":false,"ms":Time.get_ticks_msec()-started,
			"key":selected.key,"optimized_body":selected.optimized,"routing_strategy":"validated_prepared_composition_with_seed_refinement","seed_attempts":seed_attempts,"optimization_settled":drawing.get("prepared_optimization",{}).get("settled",false)}
	var attempts:Array=[];var result:Dictionary={}
	var prepared_ms:int=Time.get_ticks_msec()-started
	for index:int in candidates.size():
		var candidate:Dictionary=candidates[index]
		var remaining:int=until-Time.get_ticks_msec()-200
		if remaining<=0:break
		var solver:=Search.new();solver.extra_port_seed=true
		result=solver.build_prepared(state,candidate.source,maxi(1,remaining/(candidates.size()-index)))
		result.phase_ms=solver.timings;result.prepared_ms=prepared_ms
		if result.complete and valid(result.drawing,candidate.source,state):
			result.drawing=refine(result.drawing,candidate.source,state,until)
			if persist_cache:store(cache,candidate.key,result.drawing)
			result.cache_hit=false;result.key=candidate.key;result.optimized_body=candidate.optimized;result.ms=Time.get_ticks_msec()-started
			return result
		var audit:Dictionary={}
		if result.has("drawing"):
			var d:Dictionary=result.drawing
			var moves:Array=[]
			for id:String in d.sites:
				if not same_value(d.sites[id].rect,candidate.source.sites[id].rect):moves.append([id,candidate.source.sites[id].rect,d.sites[id].rect])
			audit={"same_cities":d.sites==candidate.source.sites,"same_edge_order":d.trace_ends==candidate.source.trace_ends,
				"native":Native.matches_drawing(d,profiles),"topology":Search.Quality.topology_issues(d,state.graph).slice(0,3),
				"identity":Identity.identity_entry_issues(d).slice(0,3),"raw":Strict.raw_valid(d),"score":Strict.Rules.score(d),
				"painted":Strict.Rules.Rendering.inspect(d).slice(0,3),"entries":Strict.Rules.Rendering.entry_issues(d).slice(0,3),"no_shoulders":Strict.no_shoulders(d),"city_moves":moves.slice(0,5)}
		result.erase("drawing");result.complete=false
		result.empty_groups=[]
		for i:int in solver.bank.size():
			if solver.bank[i].is_empty():result.empty_groups.append(solver.connections[i].nodes)
		attempts.append({"optimized_body":candidate.optimized,"reason":result.get("reason","strict_final_audit"),"ms":result.ms,"empty_groups":result.empty_groups,"audit":audit})
	if result.is_empty():result={"complete":false,"reason":"deadline"}
	result.attempts=attempts;result.ms=Time.get_ticks_msec()-started
	return result

func refine(drawing:Dictionary,reference:Dictionary,state:GameState,until:int)->Dictionary:
	var available:int=until-Time.get_ticks_msec()-800
	if available<=0:return drawing
	var optimizer:=Optimizer.new()
	var refinement:Dictionary=optimizer.optimise(drawing,func(value):return valid(value,reference,state),available)
	var result:Dictionary=refinement.drawing;refinement.erase("drawing");result.prepared_optimization=refinement
	if not valid(result,reference,state):return drawing
	return result

static func store(cache:Dictionary,key:String,drawing:Dictionary)->bool:
	cache[key]=drawing
	while cache.size()>32:
		var oldest:String=cache.keys()[0]
		if oldest==key:oldest=cache.keys()[1]
		cache.erase(oldest)
	var file:=FileAccess.open(CACHE+".pending",FileAccess.WRITE)
	if file==null:return false
	file.store_var(cache,false);var write_error:int=file.get_error();file.close()
	var pending:String=ProjectSettings.globalize_path(CACHE+".pending")
	if write_error!=OK:
		DirAccess.remove_absolute(pending);return false
	var renamed:int=DirAccess.rename_absolute(pending,ProjectSettings.globalize_path(CACHE))
	if renamed!=OK:DirAccess.remove_absolute(pending)
	return renamed==OK
