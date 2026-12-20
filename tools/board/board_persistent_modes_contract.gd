extends SceneTree
const Runtime=preload("res://core/map/prepared/constructor.gd")
const Original=preload("res://core/map/prepared/constructor.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const Pool=preload("res://net/board_stock_pool.gd")
const Store=Pool.Store
const ROOT="res://../../tools/board/work/"
var checks:int=0

class FailingStore extends Store:
	var fail_writes:bool=true
	func write_value(name:String,value)->bool:
		return false if fail_writes else super.write_value(name,value)

class RecordingPool extends Pool:
	var jobs:Array=[]
	func start(job:Dictionary):jobs.append(job)

func verify(ok:bool,message:String):
	assert(ok,message);checks+=1

func wait_job(pool:RefCounted):
	while pool.task>=0 and not WorkerThreadPool.is_task_completed(pool.task):OS.delay_msec(1)
	if pool.task>=0:WorkerThreadPool.wait_for_task_completion(pool.task);pool.task=-1;pool.finish()

func _initialize():
	Original.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var trials:Array=[]
	for seed in job.seeds:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(2),int(seed))
		var runtime:=Runtime.new();var original:=Original.new()
		var built:Dictionary=runtime.build(state,10000,false,false)
		verify(built.get("complete",false),"Two-player construction failed: "+str(seed)+" "+str(built))
		if not built.get("complete",false):quit(1);return
		var drawing:Dictionary=runtime.for_game(built,state)
		var source:Dictionary=original.seed_drawing(state,bool(built.optimized_body))
		verify(original.valid(drawing,source,state) and Builder.validate(state,drawing),"Two-player graph or geometry failed")
		var independent:=GameSetup.new_game(GameScreen.player_ids_for(2),42,[],false,true,true,GameSetup.MODE_RANDOM_3,false,[],[],[],int(seed))
		verify(Builder.layout_key(independent.layout)==Builder.layout_key(state.layout),"Two-player board changed with the deck mode")
		trials.append({"seed":seed,"players":2,"ms":built.ms,"score":Runtime.Strict.Rules.score(drawing)})
		print("TWO PLAYER ",trials[-1])
	var directory:String=ROOT+String(args[1]).get_base_dir()+"/persistent_stock/"
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),2026122007)
	var layout:String=Builder.layout_key(state.layout)
	var entry:Dictionary={"players":4,"seed":2026122007,"layout":layout,"fingerprint":"history-test","independent_deal":true,"schematic":{}}
	var store:=Store.new(directory)
	verify(store.save_entry(entry,true),"Cannot save a ready entry")
	var settings:Dictionary={"fingerprint":"history-test","generate":false,"pause_ms":0,"rest_ms":0,"builder":func(_state,pending,_budget,_cancelled,_epoch):return {"ready":true,"entry":pending}}
	var pool:=Pool.new(directory,settings);pool.tick();wait_job(pool)
	verify(not pool.take().is_empty(),"Cannot reserve a ready board")
	pool.tick();wait_job(pool)
	verify(pool.take().is_empty(),"A running board was served a second time")
	pool.release(layout);pool.tick();wait_job(pool)
	verify(not pool.take().is_empty(),"Leaving an unfinished game consumed its board")
	verify(pool.complete_layout(layout),"Cannot persist a completed board")
	pool.close()
	var reopened:=Store.new(directory)
	verify(reopened.completed.size()==1 and not reopened.available(layout),"Restart forgot the completed layout")
	var alias:Dictionary=entry.duplicate(true);alias.seed=123
	verify(not reopened.save_entry(alias,true),"A different seed resurrected the same completed layout")
	verify(reopened.complete_layout(layout) and reopened.completed.size()==1,"Completion is not idempotent")
	var other:=GameSetup.new_game(GameScreen.player_ids_for(4),2026122012)
	verify(reopened.available(Builder.layout_key(other.layout)),"Completion blocked a genuinely different board")
	var failed:=FailingStore.new(directory)
	var stale:=Store.new(directory)
	var other_layout:String=Builder.layout_key(other.layout)
	verify(not failed.complete_layout(other_layout) and not failed.available(other_layout),"A failed history write allowed reuse")
	failed.fail_writes=false;verify(failed.save_index() and Store.new(directory).completed.size()==2,"Completion retry forgot an earlier record")
	verify(stale.save_index() and Store.new(directory).completed.size()==2,"Another window overwrote completion history")
	var refill_store:=Store.new(directory)
	for seed_value:int in [2026122013,2026122014]:
		var pending:=GameSetup.new_game(GameScreen.player_ids_for(4),seed_value)
		var spare:Dictionary=entry.duplicate(true);spare.seed=seed_value;spare.layout=Builder.layout_key(pending.layout)
		verify(refill_store.save_entry(spare,true),"Cannot prepare the refill fixture")
	var refill_settings:Dictionary=settings.duplicate();refill_settings.generate=true;refill_settings.target=2
	var refill:=RecordingPool.new(directory,refill_settings)
	for descriptor:Dictionary in refill.store.entries:refill.store.reserve(String(refill.store.load_entry(descriptor).layout))
	refill.tick()
	verify(refill.jobs.size()==1 and refill.jobs[0].has("seed"),"Running games stopped stock replenishment")
	refill.close()
	var setup:=SetupScreen.new();verify(GameScreen.AVAILABLE_PLAYER_COUNTS==[2,4] and setup._count!=3,"Hidden player count remains selectable");setup.free()
	verify(load("res://scenes/ui/game_scene.gd")!=null,"Local game entry point failed to load")
	var net:=NetSession.new();verify(net.host(7789,3,GameSetup.MODE_STANDARD)==ERR_INVALID_PARAMETER,"LAN accepted a three-player table");net.free()
	for name:String in ["index.bin","index.bin.pending","4_2026122007.bin","4_123.bin","4_2026122013.bin","4_2026122014.bin"]:
		if FileAccess.file_exists(directory+name):DirAccess.remove_absolute(ProjectSettings.globalize_path(directory+name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	var report:Dictionary={"complete":true,"checks":checks,"two_player_trials":trials,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("PERSISTENT MODES ",report);quit()
