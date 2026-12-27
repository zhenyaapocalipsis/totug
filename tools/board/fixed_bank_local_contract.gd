extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const ROOT="res://../../tools/board/work/"

class LocalGame extends "res://scenes/ui/game_scene.gd":
	func _ready():pass
	func _close_net():pass

var scene:Control
var started:int=0
var index:int=0
var rows:Array=[]
var failed:bool=false

func _initialize():
	PlayerProfile.path_override=ProjectSettings.globalize_path(ROOT+"local_bank_test_profile.cfg")
	boot.call_deferred()

func boot():
	scene=LocalGame.new();root.add_child(scene)
	started=Time.get_ticks_msec()
	var players:=4 if index==0 else 2
	scene._local_stock=BoardStock.new("user://local_board_stock/")
	var bank:RefCounted=scene._local_stock.fixed_bank
	bank.entries[players]=bank.entries[players].filter(func(row):return row.center=="A1")
	scene._start_game(GameScreen.player_ids_for(players),8142,GameSetup.MODE_STANDARD,index==1)

func _process(_delta:float)->bool:
	if scene==null:return false
	if Time.get_ticks_msec()-started>10000:
		failed=true;push_error("Local bank startup exceeded 10 seconds");finish();return false
	for child:Node in scene.get_children():
		if not child is GameScreen or child.server==null:continue
		child._local_pause=true
		var players:int=4 if index==0 else 2
		var valid:bool=child.server.state.turn_order.size()==players and child.bots.size()==(1 if index==1 else 0) and scene._local_stock.fixed_bank!=null and scene._local_stock.pools.is_empty() and Builder.qualified_bundle(child.board_data.schematic) and Builder.validate(child.server.state,child.board_data.schematic)
		var aligned:=_aligned_a1(child.board_data,players)
		valid=valid and aligned
		failed=failed or not valid
		rows.append({"players":players,"bots":index==1,"ms":Time.get_ticks_msec()-started,"valid":valid,"aligned_a1":aligned})
		print("LOCAL BANK START ",rows[-1])
		scene.free();scene=null;index+=1
		if index<2:boot.call_deferred()
		else:finish()
		break
	return false

func _aligned_a1(board:Dictionary,players:int)->bool:
	var rings:Dictionary=board.schematic.rings
	if players==4:
		return int(board.seed)==2026122007 and rings["c_n2:C6_route1"][0]==rings["c_n3:C4_route2"][0]
	return int(board.seed)==2026122133 and rings["c_s2:C1_route1"][1]==rings["c_s2:C1_route3"][1]

func finish():
	if scene!=null:scene.free();scene=null
	for suffix:String in ["",".pending"]:DirAccess.remove_absolute(PlayerProfile.path_override+suffix)
	var file:=FileAccess.open(ROOT+"local_bank_start.json",FileAccess.WRITE);file.store_string(JSON.stringify({"passed":not failed,"rows":rows}));file.close()
	print("LOCAL BANK STARTUP ","FAILED" if failed else "PASSED");quit(1 if failed else 0)
