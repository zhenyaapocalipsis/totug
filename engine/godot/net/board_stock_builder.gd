extends RefCounted
const Prepared=preload("res://core/map/prepared/constructor.gd")
const Factory=preload("res://core/map/constructor/factory.gd")
const VERSION=1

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
	var builder:=Prepared.new();var reference:Dictionary=reference_for(builder,state,drawing)
	var good:bool=not reference.is_empty() and Prepared.Zones.issues(drawing).is_empty() and Prepared.Strict.Rules.Rendering.inspect(drawing).is_empty() and Prepared.Strict.Rules.Rendering.entry_issues(drawing).is_empty() and Prepared.Strict.EntryPolicy.straight_lead_issues(drawing).is_empty()
	Factory.prepared_mutex.unlock();return good

static func qualified(drawing:Dictionary)->bool:
	var proof:Dictionary=drawing.get("prepared_optimization",{})
	return bool(proof.get("settled",false)) and int(proof.get("moves_revision",0))==Prepared.Optimizer.MOVES_REVISION and int(proof.get("rejected_amendments",0))==0 and Prepared.same_value(proof.get("after",[]),Prepared.Strict.Rules.score(drawing)) and Prepared.Strict.EntryPolicy.straight_lead_issues(drawing).is_empty()

static func build(state:GameState,entry:Dictionary,budget_ms:int,cancelled:Callable,epoch:String)->Dictionary:
	Factory.prepared_mutex.lock()
	var result:Dictionary=build_locked(state,entry,budget_ms,cancelled,epoch)
	Factory.prepared_mutex.unlock();return result

static func build_locked(state:GameState,entry:Dictionary,budget_ms:int,cancelled:Callable,epoch:String)->Dictionary:
	var started:int=Time.get_ticks_msec();var builder:=Prepared.new();var drawing:Dictionary=entry.get("schematic",{})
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

static func entry_for(state:GameState,drawing:Dictionary,epoch:String)->Dictionary:
	return {"players":int(state.layout.player_count),"seed":int(state.layout.seed),"layout":layout_key(state.layout),"fingerprint":epoch,"independent_deal":true,"schematic":drawing}
