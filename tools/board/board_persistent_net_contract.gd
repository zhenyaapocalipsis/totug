extends SceneTree
const Original=preload("res://core/map/prepared/constructor.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const Store=preload("res://net/board_stock_store.gd")
const ROOT="res://../../tools/board/work/"
var server:NetSession
var clients:Array=[]
var boards:Dictionary={}
var errors:Array=[]
var stage:String="boot"
var directory:String
var reply:String
var packet:String
var began:int
var start_requested:int=0
var expected:Dictionary
var port:int
var expected_game_seed:int=0
var players:int=4
var board_seed:int=2026122007
var lan:bool=false

func session(index:int)->NetSession:
	var branch:=Node.new();branch.name="StockSide"+str(index);root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(),branch.get_path())
	var net:=NetSession.new();net.name="Net";net.saves_dir=directory;net.replays_dir=directory;net.records_dir=directory;net.bugs_dir=directory;net.bug_outbox=directory
	branch.add_child(net);return net

func _initialize():
	Original.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();packet=args[0];reply=args[1]
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+packet))
	if job.get("group","")=="two":players=2;board_seed=2026122014
	lan=job.get("group","")=="lan"
	directory=ProjectSettings.globalize_path(ROOT+reply.get_base_dir()+"/persistent_stock/network/")
	assert(directory.begins_with(ProjectSettings.globalize_path(ROOT+"sector_inputs/frontier_sessions/")))
	PlayerProfile.path_override=directory+"profile.cfg";NetSession.resume_path=directory+"resume.cfg"
	var ids:Array[String]=GameScreen.player_ids_for(players);var state:=GameSetup.new_game(ids,board_seed)
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	var verifier:=Original.new();var source:Dictionary=verifier.seed_drawing(state,true)
	for drawing in cache.values():
		if drawing is Dictionary and drawing.get("trace_ends",[])==source.trace_ends and verifier.valid(drawing,source,state) and Builder.qualified(drawing):expected=drawing;break
	assert(not expected.is_empty(),"A genuinely completed native fixture is required")
	var stock_directory:String=directory+("two/" if players==2 else "")
	var store:=Store.new(stock_directory,players);assert(store.save_entry(Builder.entry_for(state,expected,Builder.fingerprint()),true))
	var rng:=RandomNumberGenerator.new();rng.randomize();port=rng.randi_range(24000,44000)
	began=Time.get_ticks_msec()
	call_deferred("boot")

func boot():
	server=session(0);server.ratings=RatingBook.new(directory+"ratings.json")
	var stock:=BoardStock.new(directory,{"target":2,"generate":false,"rest_ms":0,"bootstrap":false})
	if lan:server.board_stock=stock
	if (server.host(port,players,GameSetup.MODE_STANDARD) if lan else server.serve(port,true,stock))!=OK:errors.append("Cannot bind local UDP test port");finish();return
	for i:int in players:
		var client:NetSession=server if lan and i==0 else session(i+1)
		client.profile={"name":["StockAlpha","StockBeta","StockGamma","StockDelta"][i]};client.rating_key="%032d"%(i+1)
		client.game_started.connect(func(seat,board,view):boards[client.get_instance_id()]={"board":board,"view":view})
		client.connection_lost.connect(func(reason):errors.append(reason))
		clients.append(client)
	if not lan:clients[0].create_room("127.0.0.1",port,players,GameSetup.MODE_STANDARD)
	stage="created"

func _process(_delta:float)->bool:
	if stage=="finished":return false
	if not errors.is_empty() or Time.get_ticks_msec()-began>20000:
		if server!=null and server.board_stock!=null and server.board_stock.persistent!=null:
			var pool:RefCounted=server.board_stock.persistent
			print("NETWORK DIAGNOSTIC hot=",pool.count()," stored=",pool.stored_count()," error=",pool.last_error," task=",pool.task," result=",pool.result.get("error",pool.result.get("ready","pending")))
		for client:NetSession in clients:print("NETWORK CLIENT seat=",client.seat," full=",client.is_full())
		if errors.is_empty():errors.append("Network probe timed out at "+stage)
		finish();return false
	if stage=="created" and clients[0].room_code!="":
		for i:int in range(1,players):
			if lan:clients[i].join("127.0.0.1",port)
			else:clients[i].enter_room("127.0.0.1",port,clients[0].room_code)
		stage="joined"
	elif stage=="joined" and server.rooms.has(clients[0].room_code) and server.rooms[clients[0].room_code].is_full() and clients.all(func(client):return client.seat!="") and server.board_stock.count(players)>0:
		server._rng.seed=104;var predictor:=RandomNumberGenerator.new();predictor.seed=104;expected_game_seed=predictor.randi()
		if lan:expected_game_seed=104
		start_requested=Time.get_ticks_msec();clients[0].start_game(104);stage="dealt"
	elif stage=="dealt" and boards.size()==players:
		for received:Dictionary in boards.values():
			var schematic:Dictionary=received.board.get("schematic",{})
			for field:String in ["sites","rings","traces","trace_ends"]:
				if not Original.same_value(schematic.get(field),expected[field]):errors.append("UDP snapshot changed "+field)
		var room:GameRoom=server.rooms[clients[0].room_code]
		if room.game_seed!=expected_game_seed or room.board_seed!=board_seed:errors.append("UDP start mixed board and deal seeds")
		if room.board_task>=0:errors.append("UDP start rebuilt an already prepared board")
		room.server.state.game_over=true
		if not server._complete_board(room):errors.append("Server did not persist completion")
		var stock_directory:String=directory+("two/" if players==2 else "")
		var saved:=Store.new(stock_directory,players)
		if saved.available(Builder.layout_key(room.server.state.layout)):errors.append("Server restart could reuse a completed layout")
		finish()
	return false

func finish():
	stage="finished"
	var elapsed:int=Time.get_ticks_msec()-start_requested if start_requested>0 else 0
	for client:NetSession in clients:client.close()
	if server!=null:server.close()
	var two:String=directory+"two/"
	if DirAccess.dir_exists_absolute(two):
		for name:String in DirAccess.get_files_at(two):DirAccess.remove_absolute(two+name)
		DirAccess.remove_absolute(two)
	for name:String in DirAccess.get_files_at(directory):DirAccess.remove_absolute(directory+name)
	DirAccess.remove_absolute(directory)
	var report:Dictionary={"complete":errors.is_empty(),"players":players,"lan":lan,"clients":boards.size(),"start_ms":elapsed,"errors":errors,"packet_sha256":FileAccess.get_sha256(ROOT+packet)}
	var file:=FileAccess.open(ROOT+reply,FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("PERSISTENT UDP ",report);quit(0 if errors.is_empty() else 1)
