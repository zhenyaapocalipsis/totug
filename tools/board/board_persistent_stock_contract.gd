extends SceneTree
const Original=preload("res://core/map/prepared/constructor.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const Pool=preload("res://net/board_stock_pool.gd")
const Store=Pool.Store
const ROOT="res://../../tools/board/work/"
var checks:int=0

class CaptureSession extends NetSession:
	var messages:Array=[]
	var delivered:Dictionary={}
	func _send(peer:int,method:String,args:Array)->void:messages.append([peer,method])
	func _deliver(room:GameRoom,board:Dictionary,views:Dictionary)->void:
		room.cached_board=board;delivered=board;_save_room(room)

func verify(ok:bool,message:String):
	assert(ok,message);checks+=1

static func deal_key(state:GameState)->String:
	var hands:Array=[]
	for pid:String in state.turn_order:hands.append([pid,state.players[pid].deck.hand,state.players[pid].deck.draw_pile])
	return JSON.stringify([state.half_decks,state.market.display,state.market.deck,hands,state.turn_order,state.rng.state])

func wait_job(pool:RefCounted):
	while pool.task>=0 and not WorkerThreadPool.is_task_completed(pool.task):OS.delay_msec(1)
	if pool.task>=0:WorkerThreadPool.wait_for_task_completion(pool.task);pool.task=-1;pool.finish()

func _initialize():
	Original.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var directory:String=ROOT+String(args[1]).get_base_dir()+"/persistent_stock/"
	var ids:Array[String]=["red","blue","green","purple"];var seed_value:int=2026122007
	var board:=GameSetup.new_game(ids,seed_value)
	var first:=GameSetup.new_game(ids,101,[],false,true,true,GameSetup.MODE_STANDARD,false,[],[],[],seed_value)
	var second:=GameSetup.new_game(ids,102,[],false,true,true,GameSetup.MODE_STANDARD,false,[],[],[],seed_value)
	verify(Builder.layout_key(first.layout)==Builder.layout_key(second.layout),"Reused board changed with the deal seed")
	verify(deal_key(first)!=deal_key(second),"Reused board repeated the deal")
	var other:=GameSetup.new_game(ids,101,[],false,true,true,GameSetup.MODE_STANDARD,false,[],[],[],seed_value+1)
	verify(deal_key(first)==deal_key(other),"Board choice consumed the independent deal stream")
	var legacy:=GameSetup.new_game(ids,101,[],false,true,true)
	var absent:=GameSetup.new_game(ids,101,[],false,true,true,GameSetup.MODE_STANDARD,false,[],[],[],null)
	verify(deal_key(legacy)==deal_key(absent) and legacy.layout==absent.layout,"Legacy seeds changed")
	var live:=GameServer.new(first)
	var header:Dictionary=ReplayBook.header_for(first,ids,101,GameSetup.MODE_STANDARD,live.with_mulligan,{},"","TEST",[])
	var replay:=ReplayBook.start({"header":header,"intents":[]})
	verify(deal_key(first)==deal_key(replay.state) and first.layout==replay.state.layout,"Replay lost the independent board seed")
	verify(ReplayBook.same_rules(48),"Existing replays were unnecessarily invalidated")
	var room:=GameRoom.new("TEST",4,GameSetup.MODE_STANDARD)
	for i:int in ids.size():room.add(i+2)
	room.begin_bans(101,seed_value);var preview_order:Array=room.turn_order.duplicate();var preview_decks:Array=room.ban_decks.duplicate()
	room.deal(101)
	verify(room.server.state.turn_order==preview_order and room.server.state.half_decks==preview_decks and room.server.state.layout.seed==seed_value,"Ban preview and deal diverged")
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	var drawing:Dictionary={};var initial_score:Array=[];var constructor:=Original.new();var reference:Dictionary=constructor.seed_drawing(board,true)
	for saved in cache.values():
		if not saved is Dictionary or saved.get("trace_ends",[])!=reference.trace_ends:continue
		var score:Array=Original.Strict.Rules.score(saved)
		if (drawing.is_empty() or Original.Search.System.better(score,initial_score) or Original.same_value(score,initial_score) and Builder.qualified(saved) and not Builder.qualified(drawing)) and constructor.valid(saved,reference,board):drawing=saved;initial_score=score
	verify(not drawing.is_empty(),"Missing real four-player fixture")
	var epoch:String=Builder.fingerprint();var entry:Dictionary=Builder.entry_for(board,drawing,epoch)
	# A real native graph is optimised to a completed local fixed point;
	# an interrupted result is never relabelled as ready for these tests.
	var built:Dictionary=Builder.build(board,entry,int(job.get("budget_ms",180000)),func():return false,epoch)
	if not built.get("entry",{}).is_empty():
		Original.store(cache,"persistent-qualified/4/"+str(seed_value),built.entry.schematic)
	if not built.get("ready",false):
		print("Persistent fixture saved as draft; attempt=",built.get("entry",{}).get("optimization_attempts",0))
		built=Builder.build(board,built.get("entry",{}),int(job.get("budget_ms",180000)),func():return false,epoch)
		if not built.get("entry",{}).is_empty():Original.store(cache,"persistent-qualified/4/"+str(seed_value),built.entry.schematic)
	verify(built.get("ready",false),"Real background optimisation did not finish its fixed-point audit")
	if not built.get("ready",false):quit(1);return
	entry=built.entry
	verify(Builder.validate(board,entry.schematic) and Builder.qualified(entry.schematic),"A ready board failed the independent whole-board gate")
	header.board_schematic=entry.schematic
	var restored:=GameRoom.restore(header,[])
	verify(restored.board_seed==seed_value and deal_key(restored.server.state)==deal_key(first) and restored.cached_board.schematic==entry.schematic,"Journal restore lost the board or deal seed")
	var store:=Store.new(directory)
	verify(store.save_entry(entry,true),"Cannot atomically save a board")
	var reopened:=Store.new(directory)
	verify(reopened.entries.size()==1 and reopened.load_entry(reopened.entries[0])==entry,"Board did not survive a fresh store instance")
	var settings:Dictionary={"fingerprint":epoch,"target":2,"budget_ms":100,"pause_ms":0,"rest_ms":0,"generate":false,"bootstrap":false}
	var pool:=Pool.new(directory,settings);pool.tick();wait_job(pool)
	verify(pool.count()==1,"Disk board was not verified and warmed")
	var taken:Dictionary=pool.take()
	verify(taken.seed==seed_value and taken.independent_deal and BoardStock.same_layout(taken,first),"Ready board was not served with independent deal metadata")
	verify(pool.count()==0 and pool.stored_count()==1,"Taking a reusable board deleted it from disk")
	pool.tick();wait_job(pool);verify(pool.count()==0,"Reserved board was issued to another game")
	pool.release(String(taken.layout));pool.tick();wait_job(pool);verify(pool.count()==1,"Unfinished board was not released");pool.close()
	var session:=CaptureSession.new();session.dedicated=true;session.is_host=true;session.saves_dir=ProjectSettings.globalize_path(directory)
	session.board_stock=BoardStock.new(directory,settings)
	var waiting:=GameRoom.new("WAIT",4,GameSetup.MODE_STANDARD)
	for i:int in 4:waiting.add(i+2)
	session.rooms[waiting.code]=waiting
	session._start_room(waiting,103)
	verify(not waiting.started and session._waiting_for_stock.has("WAIT") and session.delivered.is_empty(),"An empty stock published a partial board")
	session.board_stock.tick();wait_job(session.board_stock.persistent);session._tick_stock_waiters()
	verify(waiting.started and waiting.game_seed==103 and waiting.board_seed==seed_value and not session.delivered.is_empty(),"A ready board did not resume the waiting room with its original deal seed")
	var journal:Dictionary=GameJournal.load_game("WAIT",session.saves_dir)
	verify(journal.header.seed==103 and journal.header.board_seed==seed_value,"Server journal lost the independent seeds")
	var fresh:=GameRoom.restore(journal.header,journal.intents)
	verify(Original.same_value(fresh.cached_board.schematic,waiting.cached_board.schematic),"Server restart changed the ready board")
	verify(deal_key(fresh.server.state)==deal_key(waiting.server.state),"Server restart changed the cards or RNG")
	session.board_stock.close();session.board_stock=null;session.free()
	store=Store.new(directory)
	var draft:Dictionary=entry.duplicate(true);draft.fingerprint="old";draft.schematic.prepared_optimization.settled=false
	verify(store.save_entry(draft,false),"Draft progress was not persisted")
	var unfinished:=Store.new(directory);verify(not unfinished.draft.is_empty(),"Draft was lost across restart")
	verify(not Builder.qualified(draft.schematic),"Truncated optimisation was marked ready")
	var calls:Array=[]
	var fake:Callable=func(state,pending,budget,cancelled,fingerprint):
		calls.append(pending.fingerprint)
		return {"ready":false,"entry":draft}
	var stale_settings:Dictionary=settings.duplicate();stale_settings.fingerprint="new";stale_settings.builder=fake
	var stale:=Pool.new(directory,stale_settings);stale.tick();wait_job(stale)
	verify(calls==[epoch] and stale.count()==0,"Stale rules bypassed revalidation")
	stale.close()
	var cancel_settings:Dictionary=settings.duplicate();cancel_settings.builder=func(state,pending,budget,cancelled,fingerprint):
		while not cancelled.call():OS.delay_msec(1)
		return {"cancelled":true,"draft":draft}
	var cancelling:=Pool.new(directory,cancel_settings);cancelling.tick();var began:int=Time.get_ticks_msec();cancelling.close()
	verify(Time.get_ticks_msec()-began<1000 and cancelling.task<0,"Closing left the background worker running")
	var damaged:=Store.new(directory);var file:=FileAccess.open(directory+"4_"+str(seed_value)+".bin",FileAccess.WRITE);file.store_string("damaged");file.close()
	verify(damaged.load_entry(damaged.entries[0]).is_empty(),"Damaged drawing was accepted")
	damaged.discard(seed_value);verify(damaged.entries.is_empty(),"Damaged descriptor blocked replacement generation")
	# Delete only this test's exact files, then its now-empty directory.
	for name:String in ["index.bin","index.bin.pending","draft.bin","draft.bin.pending","WAIT.json","4_"+str(seed_value)+".bin"]:
		if FileAccess.file_exists(directory+name):DirAccess.remove_absolute(ProjectSettings.globalize_path(directory+name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	var report:Dictionary={"complete":true,"checks":checks,"seed":seed_value,"background_ms":built.ms,"score":Original.Strict.Rules.score(entry.schematic),"settled":true,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var out:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);out.store_string(JSON.stringify(report));out.close();print("PERSISTENT STOCK ",report);quit()
