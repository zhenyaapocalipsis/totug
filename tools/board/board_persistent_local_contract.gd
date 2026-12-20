extends SceneTree
const Original=preload("res://core/map/prepared/constructor.gd")
const Builder=preload("res://net/board_stock_builder.gd")
const Store=preload("res://net/board_stock_store.gd")
const ROOT="res://../../tools/board/work/"
const LocalSceneSource=preload("res://scenes/ui/game_scene.gd")
const ScreenSource=preload("res://scenes/ui/game_screen.gd")

class LocalGame extends "res://scenes/ui/game_scene.gd":
	func _ready():pass
	func _close_net():pass

var scene:Control
var directory:String
var reply:String
var packet:String
var stage:String="boot"
var began:int
var checks:int=0
var errors:Array=[]
var expected:Dictionary={}
var empty_stock:bool=false
var requested_at:int=0
var timings:Array=[]

func check(ok:bool,message:String):
	checks+=1
	if not ok:errors.append(message)

func _initialize():
	Original.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();packet=args[0];reply=args[1]
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+packet));empty_stock=job.get("group","")=="empty"
	directory=ProjectSettings.globalize_path(ROOT+reply.get_base_dir()+"/persistent_stock/local/")
	PlayerProfile.path_override=directory+"profile.cfg"
	var cache:Dictionary=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
	for players:int in [2,4]:
		var seed_value:int=2026122014 if players==2 else 2026122007
		var state:=GameSetup.new_game(GameScreen.player_ids_for(players),seed_value)
		var builder:=Original.new();var source:Dictionary=builder.seed_drawing(state,true)
		for drawing in cache.values():
			if drawing is Dictionary and drawing.get("trace_ends",[])==source.trace_ends and Builder.qualified(drawing) and builder.valid(drawing,source,state):expected[players]=drawing;break
		assert(expected.has(players),"A genuinely ready fixture is required")
		var stock_directory:String=directory+("two/" if players==2 else "")
		if not empty_stock:assert(Store.new(stock_directory,players).save_entry(Builder.entry_for(state,expected[players],Builder.fingerprint()),true))
	began=Time.get_ticks_msec();call_deferred("boot")

func boot():
	scene=LocalGame.new();root.add_child(scene)
	scene._local_stock=BoardStock.new(directory,{"generate":empty_stock,"rest_ms":4})
	if empty_stock:check(not FileAccess.file_exists(directory+"index.bin") and not FileAccess.file_exists(directory+"two/index.bin"),"Empty-stock test started with a populated user directory")
	requested_at=Time.get_ticks_msec()
	scene._start_game(GameScreen.player_ids_for(4),103,GameSetup.MODE_STANDARD)
	stage="hotseat"

func _process(_delta:float)->bool:
	if stage=="finished":return false
	if stage=="cleanup" and not is_instance_valid(scene):finish();return false
	if not errors.is_empty() or Time.get_ticks_msec()-began>30000:
		if errors.is_empty():errors.append("Local UI probe timed out: "+stage)
		stage="cleanup"
		if is_instance_valid(scene):scene.queue_free()
		return false
	if not is_instance_valid(scene):return false
	var screen:GameScreen=null
	for child:Node in scene.get_children():
		if child is GameScreen:screen=child;break
	if stage=="between" and screen==null:
		requested_at=Time.get_ticks_msec()
		scene._start_game(GameScreen.player_ids_for(2),104,GameSetup.MODE_RANDOM_3,true)
		stage="bots";return false
	if screen==null or screen.server==null:return false
	screen._local_pause=true
	var players:int=4 if stage=="hotseat" else 2
	var elapsed:int=Time.get_ticks_msec()-requested_at;timings.append({"players":players,"ms":elapsed})
	check(elapsed<10000,"Ready local startup exceeded ten seconds")
	check(screen.server.state.turn_order.size()==players,"Wrong number of local players")
	check(screen.bots.size()==(1 if stage=="bots" else 0),"Bots/hotseat mode changed")
	for field:String in ["sites","rings","traces","trace_ends"]:
		check(Original.same_value(screen.board_data.schematic[field],expected[players][field]),"Local start rebuilt ready "+field)
	check(screen.server.state.layout.independent_board_seed,"Local start lost the separate board seed")
	screen.server.state.game_over=true
	screen._record_local_completion();screen._record_local_completion()
	check(not screen._game_over_heard,"History waited for the end-game sound or animation")
	var stock_directory:String=directory+("two/" if players==2 else "")
	var history:=Store.new(stock_directory,players)
	check(history.completed.size()==1 and not history.available(Builder.layout_key(screen.server.state.layout)),"Local completion was not permanently recorded")
	screen.queue_free()
	if stage=="hotseat":stage="between"
	else:stage="cleanup";scene.queue_free()
	return false

func finish():
	stage="finished"
	var reopened:=BoardStock.new(directory,{"generate":false,"rest_ms":0});reopened.tick()
	check(reopened.count(2)==0 and reopened.count(4)==0,"Restart resurrected a completed bundled board")
	reopened.close()
	for folder:String in [directory+"two/",directory]:
		if not DirAccess.dir_exists_absolute(folder):continue
		for name:String in DirAccess.get_files_at(folder):DirAccess.remove_absolute(folder+name)
		DirAccess.remove_absolute(folder)
	var report:Dictionary={"complete":errors.is_empty(),"checks":checks,"empty_stock":empty_stock,"timings":timings,"errors":errors,"packet_sha256":FileAccess.get_sha256(ROOT+packet)}
	var file:=FileAccess.open(ROOT+reply,FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("PERSISTENT LOCAL ",report);quit(0 if errors.is_empty() else 1)
