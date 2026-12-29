extends RefCounted
const Prepared=preload("res://core/map/prepared/constructor.gd")
const Factory=preload("res://core/map/constructor/factory.gd")
const Metrics=preload("res://core/map/board_metrics.gd")
const Rendering=Prepared.Strict.Rules.Rendering
const Quality=Rendering.Quality
const C8=Prepared.Optimizer.C8
const VERSION=2
const PUBLISHED_MOVES_REVISIONS=[5,6]

# Independent of the bootstrap file and its containing manifest, avoiding
# a circular digest. A bundled fixed-point proof must bind every current
# geometry module, data input, renderer and optimisation revision.
static func bootstrap_signature()->String:
	var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://data/board/prepared_manifest4.json"))
	if not manifest is Dictionary:return ""
	var sources:Dictionary={}
	for path:String in manifest.files:
		if path.ends_with("/prepared_stock_bootstrap.json"):continue
		var resource:String="res://"+path.trim_prefix("engine/godot/")
		sources[resource]=Prepared.Packets.source_digest(resource)
	for path:String in manifest.get("runtime_geometry_source_sha256",{}):sources["res://"+path]=Prepared.Packets.source_digest("res://"+path)
	for path:String in Prepared.Packets.data().get("data_sources",{}):sources["res://"+path]=FileAccess.get_sha256("res://"+path)
	return JSON.stringify([VERSION,Prepared.Optimizer.MOVES_REVISION,sources],"",true,true).sha256_text()

static func fingerprint()->String:
	var sources:Dictionary=Prepared.Packets.geometry_sources()
	var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://data/board/prepared_manifest4.json"))
	if not manifest is Dictionary:return ""
	for path:String in manifest.files:
		var resource:String="res://"+path.trim_prefix("engine/godot/")
		if FileAccess.file_exists(resource):sources[resource]=FileAccess.get_sha256(resource)
	for path:String in Prepared.Packets.data().get("data_sources",{}):sources[path]=FileAccess.get_sha256("res://"+path)
	return JSON.stringify([VERSION,Prepared.Optimizer.MOVES_REVISION,sources],"",true,true).sha256_text()

static func layout_key(layout:Dictionary)->String:
	return JSON.stringify([layout.get("player_count"),layout.get("hex_by_slot",{}),layout.get("rotations",{})],"",true,true)

static func reference_for(builder:RefCounted,state:GameState,drawing:Dictionary)->Dictionary:
	for optimized:bool in [true,false]:
		var source:Dictionary=builder.seed_drawing(state,optimized)
		if not source.is_empty() and builder.valid(drawing,source,state):return {"drawing":source,"optimized":optimized}
	return {}

static func validate(state:GameState,drawing:Dictionary)->bool:
	if drawing.is_empty() or not int(state.layout.get("player_count",0)) in [2,4]:return false
	Factory.prepared_mutex.lock()
	var good:=_validate_locked(state,drawing)
	Factory.prepared_mutex.unlock()
	return good


static func _validate_locked(state:GameState,drawing:Dictionary)->bool:
	var builder:=Prepared.new()
	var good:=false
	if drawing.get("troop_diameter") == Metrics.TROOP_DIAMETER:
		good=_validate_current(state,drawing,builder)
	elif not drawing.has("troop_diameter") or drawing.troop_diameter==Metrics.DIAMETER:
		good=not reference_for(builder,state,drawing).is_empty()
	return good and Quality.layout_issues(drawing).is_empty() and Rendering.inspect(drawing).is_empty() \
		and Rendering.entry_issues(drawing).is_empty() and Prepared.Strict.EntryPolicy.straight_lead_issues(drawing).is_empty()

## The precomputed 13px modules supply the independent native graph and
## city metadata. Their coordinates and city dimensions are version-specific.
static func _validate_current(state:GameState, drawing:Dictionary, builder:RefCounted)->bool:
	var pad:=Metrics.FRAME_PADDING
	var frame:=Metrics.BANK_FRAME
	if not Prepared.same_value(drawing.get("frame_bounds"),[pad,pad,frame.x,frame.y]):return false
	if not Prepared.same_value(drawing.get("size"),[frame.x+2*pad,frame.y+2*pad]):return false
	if not drawing.get("grid_routed",false) or drawing.get("trace_rendering_revision",0)!=1:return false
	var reference:Dictionary=builder.seed_drawing(state,true)
	if reference.is_empty():return false
	for field:String in ["tile_cells","city_gap","ring_gap","ring_city_gap","city_trace_gap","ring_trace_gap",
			"parallel_trace_gap","city_corner_gap","normal_city_entries","short_diagonal_ring_nodes"]:
		if not Prepared.same_value(drawing.get(field),reference[field]):return false
	if drawing.traces.size()!=drawing.trace_ends.size() or not drawing.ports.is_empty():return false
	if not Prepared.Native.matches_drawing(drawing,builder.profiles) or not Quality.topology_issues(drawing,state.graph).is_empty():return false
	if not _current_city_shapes(drawing,reference):return false
	if drawing.get("c8_formation",false):
		var formation := C8.describe(drawing, Prepared.CityPolicy.zones(drawing))
		if formation.is_empty() or not C8.matches(drawing, formation):return false
	return (Prepared.Identity.identity_entry_issues(drawing).is_empty() and Prepared.Strict.valid(drawing)
		and Prepared.Strict.no_shoulders(drawing) and Rendering.trace_clearance_valid(drawing))


static func _current_city_shapes(drawing:Dictionary,reference:Dictionary)->bool:
	if not drawing.slots.has_all(reference.slots.keys()):return false
	for id:String in reference.slots:
		var expected:Dictionary=reference.slots[id].duplicate()
		expected.x=drawing.slots[id].x
		expected.y=drawing.slots[id].y
		if not Prepared.same_value(expected,drawing.slots[id]):return false
	for id:String in drawing.sites:
		var city:Dictionary=drawing.sites[id]
		var original:Dictionary=reference.sites[id]
		var rect:Array=city.rect
		if rect.size()!=4 or not city.slots.has_all(original.slots.keys()) or city.slots.size()!=original.slots.size():return false
		for field:String in ["name","vp","starting","marker","marker_vp"]:
			if not Prepared.same_value(city.get(field),original.get(field)):return false
		var box:=BoardSchematic.site_box(city.name,city.slots.size(),city.marker,Metrics.TROOP_RADIUS)
		if not Prepared.same_value(rect.slice(2),[box.w,box.h]):return false
		var positions:Array=[]
		for id_slot:String in city.slots:
			var point:Array=city.slots[id_slot]
			positions.append(Vector2(point[0]-rect[0],point[1]-rect[1]))
		for point:Vector2 in box.slots:
			if not positions.has(point):return false
	return true

static func qualified(drawing:Dictionary,revision:int=Prepared.Optimizer.MOVES_REVISION)->bool:
	var proof:Dictionary=drawing.get("prepared_optimization",{})
	return bool(proof.get("settled",false)) and int(proof.get("moves_revision",0))==revision and int(proof.get("rejected_amendments",0))==0 and Prepared.same_value(proof.get("after",[]),Prepared.Strict.Rules.score(drawing)) and Prepared.Strict.EntryPolicy.straight_lead_issues(drawing).is_empty()


## Only use at the bundled-data gate after verifying its file digest.
## Reopening an approved board still requires the current geometry audit.
static func qualified_bundle(drawing:Dictionary)->bool:
	return qualified(drawing) or PUBLISHED_MOVES_REVISIONS.any(func(revision):return qualified(drawing,revision))

static func build(state:GameState,entry:Dictionary,budget_ms:int,cancelled:Callable,epoch:String,form_c8:bool=false)->Dictionary:
	Factory.prepared_mutex.lock()
	var result:Dictionary=build_locked(state,entry,budget_ms,cancelled,epoch,form_c8)
	Factory.prepared_mutex.unlock();return result

static func build_locked(state:GameState,entry:Dictionary,budget_ms:int,cancelled:Callable,epoch:String,form_c8:bool=false)->Dictionary:
	var started:int=Time.get_ticks_msec();var builder:=Prepared.new();var drawing:Dictionary=entry.get("schematic",{})
	if drawing.get("troop_diameter")==Metrics.TROOP_DIAMETER:
		return _refine_current(state,entry,budget_ms,cancelled,epoch,started,form_c8)
	var reference:Dictionary={}
	if not drawing.is_empty() and layout_key(state.layout)==entry.get("layout",""):reference=reference_for(builder,state,drawing)
	if reference.is_empty():
		drawing={}
		if cancelled.call():return {}
		var initial:Dictionary=builder.build(state,10000,false,false)
		if not initial.get("complete",false):return {"error":initial.get("reason","construction"),"invalid_source":not entry.is_empty()}
		drawing=initial.drawing;reference={"drawing":builder.seed_drawing(state,bool(initial.optimized_body)),"optimized":initial.optimized_body}
	if cancelled.call():return {}
	# A matching epoch still gets the full current geometry audit before
	# entering the two-item hot cache. Stale epochs additionally re-optimise.
	if entry.get("fingerprint","")!=epoch or not qualified(drawing):
		var optimizer:=Prepared.Optimizer.new()
		# A difficult unchanged neighbourhood must not restart forever with
		# the same too-small share. Resume its best drawing and increase the
		# next cancellable slice, with a bounded 30-minute ceiling.
		var allowance:int=mini(1800000,budget_ms*(1<<mini(3,int(entry.get("optimization_attempts",0)))))
		var proof:Dictionary=optimizer.optimise(drawing,func(value):return builder.valid(value,reference.drawing,state),allowance,cancelled)
		drawing=proof.drawing;proof.erase("drawing");drawing.prepared_optimization=proof
		entry=entry.duplicate(false);entry.optimization_attempts=int(entry.get("optimization_attempts",0))+1
	if cancelled.call():
		var draft:Dictionary=entry_for(state,drawing,epoch);draft.optimization_attempts=entry.get("optimization_attempts",0)
		return {"cancelled":true,"draft":draft}
	var ready:bool=qualified(drawing)
	if not ready and not Prepared.Strict.EntryPolicy.straight_lead_issues(drawing).is_empty():
		var pending:Dictionary=entry_for(state,drawing,epoch);pending.optimization_attempts=entry.get("optimization_attempts",0)
		return {"ready":false,"entry":pending,"ms":Time.get_ticks_msec()-started}
	var built:Dictionary={"complete":true,"drawing":drawing,"optimized_body":reference.optimized,"ms":Time.get_ticks_msec()-started,"optimization_settled":ready}
	drawing=builder.for_game(built,state)
	if drawing.is_empty():return {"error":"full_publication_audit"}
	drawing.constructor_generation.time_limit_ms=budget_ms;drawing.constructor_generation.background=true
	var saved:Dictionary=entry_for(state,drawing,epoch);saved.optimization_attempts=entry.get("optimization_attempts",0)
	return {"ready":ready,"entry":saved,"ms":Time.get_ticks_msec()-started}


static func _refine_current(state:GameState,entry:Dictionary,budget_ms:int,cancelled:Callable,epoch:String,started:int,form_c8:bool)->Dictionary:
	if cancelled.call():return {"cancelled":true,"draft":entry}
	var drawing:Dictionary=entry.schematic
	if layout_key(state.layout)!=entry.get("layout",""):
		return {"error":"invalid_current_bank_drawing","invalid_source":true}
	var should_form_c8:bool=form_c8 and state.layout.hex_by_slot.values().has("C8")
	if not _validate_locked(state,drawing):
		if not should_form_c8 or not drawing.get("c8_formation",false):
			return {"error":"invalid_current_bank_drawing","invalid_source":true}
		# Refit a draft from the earlier movable-city rule after auditing
		# the rest of its geometry. Its old optimisation proof is discarded.
		drawing=drawing.duplicate(false)
		drawing.erase("c8_formation")
		if not _validate_locked(state,drawing):
			return {"error":"invalid_current_bank_drawing","invalid_source":true}
	if should_form_c8 and not drawing.get("c8_formation",false):
		var deadline := started + budget_ms
		var formed := prepare_c8(state,drawing,func():return cancelled.call() or Time.get_ticks_msec()>=deadline)
		if cancelled.call():return {"cancelled":true,"draft":entry}
		if formed.is_empty():return {"error":"c8_formation_routing","invalid_source":false}
		drawing=formed
	if qualified(drawing) and entry.get("fingerprint","")==epoch:
		return {"ready":true,"entry":entry,"ms":Time.get_ticks_msec()-started}
	var attempts:int=int(entry.get("optimization_attempts",0))
	var allowance:int=mini(1800000,budget_ms*(1<<mini(3,attempts)))
	var optimizer:=Prepared.Optimizer.new()
	var proof:Dictionary=optimizer.optimise(drawing,func(value):return _validate_locked(state,value),allowance,cancelled)
	drawing=proof.drawing.duplicate(false)
	proof.erase("drawing")
	drawing.prepared_optimization=proof
	drawing.system_routing={"complete":true,"after":proof.get("after",[])}
	var saved:=entry_for(state,drawing,epoch)
	saved.optimization_attempts=attempts+1
	if cancelled.call():return {"cancelled":true,"draft":saved}
	return {"ready":qualified(drawing),"entry":saved,"ms":Time.get_ticks_msec()-started}


## Caller holds the same prepared lock as the ordinary optimiser.
static func prepare_c8(state:GameState,drawing:Dictionary,stop:Callable)->Dictionary:
	var formation := C8.describe(drawing, Prepared.CityPolicy.zones(drawing))
	if formation.is_empty():return {}
	var formed := C8.fit(drawing,formation,func(value):return _validate_locked(state,value),stop)
	if formed.is_empty():return {}
	formed.c8_formation=true
	formed.erase("prepared_optimization")
	formed.system_routing={"complete":true,"after":Prepared.Strict.score(formed)}
	return formed


static func entry_for(state:GameState,drawing:Dictionary,epoch:String)->Dictionary:
	return {"players":int(state.layout.player_count),"seed":int(state.layout.seed),"layout":layout_key(state.layout),"fingerprint":epoch,"independent_deal":true,"schematic":drawing}
