extends RefCounted
## Read-only, reusable catalogue shared by local, bot, lobby and server games.
## The offline publisher owns construction. Playing never starts an optimiser.
const Builder=preload("res://net/board_stock_builder.gd")
const DIRECTORY="res://data/board/fixed_bank/"
const MANIFEST=DIRECTORY+"manifest.json"
var entries:Dictionary={2:[],4:[]}
var ready:Dictionary={}
var requested:Array[int]=[]
var task:int=-1
var pending_players:int=0
var result:Dictionary={}
var error:String=""
var rng:=RandomNumberGenerator.new()

func _init(manifest_path:String=MANIFEST):
	rng.randomize()
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	error=manifest_error(manifest,Builder.bootstrap_signature())
	if error!="":push_error(error);return
	for row:Dictionary in manifest.entries:entries[int(row.players)].append(row)

static func manifest_error(value,signature:String)->String:
	if not value is Dictionary or value.get("format")!=1 or not value.get("complete",false):return "Board bank is incomplete"
	if value.get("geometry_signature","")!=signature:return "Board bank geometry signature mismatch"
	var targets:Dictionary={}
	for players:int in [2,4]:
		for center:String in ["A1","A2","A3","A9"]:targets[str(players)+"/"+center]=1
	var declared=value.get("group_targets",targets)
	if not declared is Dictionary or declared.size()!=8:return "Invalid board bank targets"
	var total:int=0
	for group:String in targets:
		if not declared.get(group) is float and not declared.get(group) is int:return "Invalid board bank target"
		if float(declared[group])!=int(declared[group]) or int(declared[group])<1:return "Board bank needs at least one board per group"
		total+=int(declared[group])
	if not value.get("entries") is Array or value.entries.size()!=total:return "Board bank does not match declared capacity"
	var groups:Dictionary={};var seeds:Dictionary={};var files:Dictionary={}
	for row in value.entries:
		if not row is Dictionary or not int(row.get("players",0)) in [2,4] or not row.get("center","") in ["A1","A2","A3","A9"]:return "Invalid board bank group"
		var group:String=str(int(row.players))+"/"+String(row.center)
		groups[group]=int(groups.get(group,0))+1
		var identity:String=str(int(row.players))+"/"+str(int(row.get("seed",0)))
		var name:String=String(row.get("file",""))
		if seeds.has(identity) or files.has(name) or name!=name.get_file() or name!=str(int(row.players))+"_"+str(int(row.get("seed",0)))+".json" or String(row.get("sha256","")).length()!=64:return "Invalid or duplicate board bank entry"
		seeds[identity]=true;files[name]=true
	if groups.size()!=8:return "Incomplete board bank groups"
	for group:String in targets:
		if groups.get(group,0)!=int(declared[group]):return "Board bank group does not match declared capacity"
	return ""

func request(players:int):
	if entries.has(players) and not ready.has(players) and players!=pending_players and not players in requested:requested.append(players)

func count(players:int)->int:return 1 if ready.has(players) else 0

func take(players:int)->Dictionary:
	if ready.has(players):
		var entry:Dictionary=ready[players];ready.erase(players);return entry
	request(players);return {}

func tick():
	if error!="":return
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task);task=-1
		if result.is_empty():error="Board bank entry failed its current geometry audit";push_error(error)
		else:ready[pending_players]=result
		result={};pending_players=0
	if task<0 and not requested.is_empty() and error=="":
		pending_players=requested.pop_front()
		var list:Array=entries[pending_players]
		var descriptor:Dictionary=list[rng.randi_range(0,list.size()-1)]
		var state:=GameSetup.new_game(GameScreen.player_ids_for(pending_players),int(descriptor.seed))
		task=WorkerThreadPool.add_task(load_entry.bind(descriptor,state),false)

func load_entry(row:Dictionary,state:GameState):
	var path:String=DIRECTORY+String(row.file)
	if FileAccess.get_sha256(path)!=row.sha256:return
	var entry=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not entry is Dictionary or int(entry.get("players",0))!=int(row.players) or int(entry.get("seed",0))!=int(row.seed):return
	if entry.get("layout","")!=Builder.layout_key(state.layout) or state.layout.hex_by_slot.get("a","")!=row.center:return
	var drawing:Dictionary=entry.get("schematic",{})
	if drawing.get("troop_diameter")!=Builder.Metrics.TROOP_DIAMETER:return
	if not Builder.qualified_bundle(drawing) or not Builder.validate(state,drawing):return
	result=entry

func close():
	if task>=0:WorkerThreadPool.wait_for_task_completion(task);task=-1
	requested.clear();ready.clear();result={}
