extends RefCounted
const Store=preload("res://net/board_stock_store.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const Bootstrap=preload("res://net/board_stock_bootstrap.gd")
const HOT_SIZE=2
const MAX_TARGET=1000
var store:RefCounted
var ready:Array=[]
var epoch:String
var target:int
var budget_ms:int
var pause_ms:int
var rest_ms:int
var generating:bool=true
var task:int=-1
var result:Dictionary={}
var building:Dictionary={}
var retry_after:int=0
var failures:int=0
var last_error:String=""
var blocked:Dictionary={}
var rng:=RandomNumberGenerator.new()
var cancel_mutex:=Mutex.new()
var closing:bool=false
var next_yield:int=0
var options:Dictionary={}
var players:int=4
var next_refresh:int=0
var bootstrap:Array=[]
var interrupted:bool=false

func _init(directory:String,settings:Dictionary={}):
	players=int(settings.get("players",4))
	options=settings;store=Store.new(directory,players);rng.randomize()
	epoch=String(settings.fingerprint) if settings.has("fingerprint") else Builder.fingerprint()
	target=clampi(int(settings.get("target",ProjectSettings.get_setting("board/stock_target",32))),2,MAX_TARGET)
	budget_ms=maxi(1,int(settings.get("budget_ms",ProjectSettings.get_setting("board/stock_budget_ms",180000))))
	pause_ms=maxi(0,int(settings.get("pause_ms",ProjectSettings.get_setting("board/stock_pause_ms",10000))))
	rest_ms=maxi(0,int(settings.get("rest_ms",4)))
	generating=bool(settings.get("generate",true))
	if bool(settings.get("bootstrap",true)) and not settings.has("builder"):bootstrap=Bootstrap.entries(players)

func count()->int:return ready.filter(func(entry):return store.available(entry.layout)).size()
func stored_count()->int:return store.entries.size()

func take()->Dictionary:
	while not ready.is_empty():
		var entry:Dictionary=ready.pop_front()
		if store.reserve(entry.layout):store.touch(int(entry.seed));return entry.duplicate(true)
	return {}

func complete_layout(layout:String)->bool:
	ready=ready.filter(func(entry):return String(entry.layout)!=layout)
	return store.complete_layout(layout)

func release(layout:String):store.release(layout)

func cancelled()->bool:
	cancel_mutex.lock();var stopped:bool=closing or interrupted;cancel_mutex.unlock()
	if stopped:return true
	var now:int=Time.get_ticks_msec()
	if rest_ms>0 and now>=next_yield:OS.delay_msec(rest_ms);next_yield=Time.get_ticks_msec()+8
	return false

func yield_to_request():
	cancel_mutex.lock();interrupted=true;cancel_mutex.unlock()

func has_ready_candidate()->bool:
	if bootstrap.any(func(entry):return store.available(String(entry.layout))):return true
	return store.entries.any(func(item):return item.fingerprint==epoch and not store.completed.has(item.get("layout_id","")) and not store.reserved.has(item.get("layout_id","")))

func tick():
	if closing:return
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task);task=-1;finish();return
	var now:int=Time.get_ticks_msec()
	if not store.healthy:return
	if store.history_pending and not store.save_index():return
	if now>=next_refresh:store.refresh();next_refresh=now+1000
	if now<retry_after:return
	# A clean install must first validate an already optimised bundled board,
	# rather than block the first match on hours of background stock filling.
	if ready.size()<HOT_SIZE:
		while not bootstrap.is_empty():
			var entry:Dictionary=bootstrap.pop_front()
			if not store.available(String(entry.layout)) or ready.any(func(old):return old.layout==entry.layout):continue
			start({"seed":int(entry.seed),"bootstrap":entry});return
	# Warm an existing disk entry before generating anything new. On every
	# restart and every change of epoch it passes the current whole-board
	# verifier in this single background worker, never in the server frame.
	var candidates:Array=store.entries.duplicate()
	candidates.sort_custom(func(a,b):return int(a.get("uses",0))<int(b.get("uses",0)))
	if ready.size()<HOT_SIZE:
		for item:Dictionary in candidates:
			if store.completed.has(item.get("layout_id","")) or store.reserved.has(item.get("layout_id","")):continue
			if ready.any(func(old):return int(old.seed)==int(item.seed)) or now<int(blocked.get(item.seed,0)):continue
			start({"descriptor":item,"draft":false});return
	if not generating:return
	if not store.draft.is_empty():start({"descriptor":store.draft,"draft":true});return
	var available_count:int=store.entries.filter(func(item):return not store.reserved.has(item.get("layout_id","")) and not store.completed.has(item.get("layout_id",""))).size()
	if available_count>=target:return
	var seed_value:int=rng.randi()
	while store.entries.any(func(item):return int(item.seed)==seed_value):seed_value=rng.randi()
	start({"seed":seed_value})

func start(job:Dictionary):
	var seed_value:int=int(job.get("seed",job.get("descriptor",{}).get("seed",0)))
	var ids:Array[String]=["red","blue","green","purple"]
	ids=ids.slice(0,players)
	var state:=GameSetup.new_game(ids,seed_value)
	var layout:String=Builder.layout_key(state.layout)
	if not store.available(layout):
		if job.has("descriptor") and store.completed.has(Store.layout_id(layout)):store.discard(seed_value,bool(job.get("draft",false)))
		retry_after=Time.get_ticks_msec()+100;return
	building=job.duplicate(true);building.seed=seed_value
	next_yield=Time.get_ticks_msec()+8
	task=WorkerThreadPool.add_task(work.bind(state,job),false)

func work(state:GameState,job:Dictionary):
	var entry:Dictionary={}
	if job.has("bootstrap"):
		entry=job.bootstrap.duplicate(true)
		if not Builder.qualified_bundle(entry.schematic) or not Builder.validate(state,entry.schematic):result={"error":"bootstrap_audit_failed"};return
		# Only the sealed, source-bound bundle may inherit its completed
		# optimisation proof. The full current native/raster audit still runs.
		entry.fingerprint=epoch
	elif job.has("descriptor"):
		entry=store.load_entry(job.descriptor,bool(job.get("draft",false)))
		if entry.is_empty():result={"error":"damaged_disk_entry"};return
	if options.get("builder") is Callable:result=options.builder.call(state,entry,budget_ms,cancelled,epoch)
	else:result=Builder.build(state,entry,budget_ms,cancelled,epoch)
	cancel_mutex.lock();var yielded:bool=interrupted;cancel_mutex.unlock()
	if yielded and result.is_empty():result={"cancelled":true}

func finish():
	var now:int=Time.get_ticks_msec();var entry:Dictionary=result.get("entry",{})
	cancel_mutex.lock();interrupted=false;cancel_mutex.unlock()
	if result.get("cancelled",false):
		if result.get("draft") is Dictionary:store.save_entry(result.draft,false)
		result={};building={};retry_after=now+pause_ms;return
	if not entry.is_empty() and not store.available(String(entry.get("layout",""))):result={};building={};return
	if not entry.is_empty() and store.save_entry(entry,bool(result.get("ready",false))):
		failures=0;last_error=""
		if result.get("ready",false):
			if ready.size()<HOT_SIZE and not ready.any(func(old):return old.seed==entry.seed):ready.append(entry)
			blocked.erase(entry.seed)
		else:blocked[entry.seed]=now+maxi(1000,pause_ms)
		retry_after=now+(0 if ready.size()<HOT_SIZE and result.get("ready",false) else pause_ms)
	else:
		failures=mini(7,failures+1);retry_after=now+mini(60000,1000*(1<<failures))
		last_error=String(result.get("error",store.error if store.error!="" else "empty_build_result"))
		if (last_error=="damaged_disk_entry" or result.get("invalid_source",false)) and building.has("descriptor"):store.discard(int(building.seed),bool(building.get("draft",false)))
		if building.has("descriptor"):blocked[building.seed]=retry_after
	result={};building={}

func close():
	cancel_mutex.lock();closing=true;cancel_mutex.unlock()
	if task>=0:
		WorkerThreadPool.wait_for_task_completion(task);task=-1
		if result.get("draft") is Dictionary:store.save_entry(result.draft,false)
		elif not result.get("entry",{}).is_empty():store.save_entry(result.entry,bool(result.get("ready",false)))
	if store.history_pending:
		for attempt:int in 20:
			if store.save_index():break
			OS.delay_msec(5)
	result={};building={}
