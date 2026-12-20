extends SceneTree
const Pool=preload("res://net/board_stock_pool.gd")
const ROOT="res://../../Codex outputs/board_constructor/connector_bank/"
const Launcher=preload("res://scenes/launcher.gd")

class RecordingPool extends Pool:
	var jobs:Array=[]
	func start(job:Dictionary):jobs.append(job)

func _initialize():
	var args:=OS.get_cmdline_user_args()
	var directory:String=ROOT+String(args[1]).get_base_dir()+"/persistent_stock/"
	var settings:Dictionary=BoardStock.server_settings();settings.fingerprint="capacity-test";settings.bootstrap=false
	var stock:=BoardStock.new(directory,settings)
	assert(stock.pools[2].target==1000 and stock.pools[4].target==1000,"Server did not get independent reserves of 1000")
	assert(Pool.HOT_SIZE==2,"Increasing disk capacity inflated the RAM cache")
	stock.close()
	var local:=BoardStock.new(directory,{"fingerprint":"capacity-test","bootstrap":false})
	assert(local.pools[2].target==32 and local.pools[4].target==32,"Server settings changed the local reserve")
	local.close()
	ProjectSettings.set_setting("board/server_stock_target",500)
	assert(BoardStock.server_settings().target==500)
	ProjectSettings.set_setting("board/server_stock_target",null)
	var pool:=RecordingPool.new(directory,settings)
	# Pure descriptors: this test never creates a thousand board files.
	for seed_value:int in 1000:
		pool.store.entries.append({"players":4,"seed":seed_value,"fingerprint":"capacity-test","digest":"test","layout_id":str(seed_value)})
	pool.ready=[{"seed":0,"layout":"first"},{"seed":1,"layout":"second"}]
	pool.tick();assert(pool.jobs.is_empty(),"A full reserve continued generating")
	pool.store.reserved["0"]=true
	pool.tick();assert(pool.jobs.size()==1 and pool.jobs[0].has("seed"),"A reserved board was not replaced")
	var entry:Dictionary={"players":4,"seed":2000,"fingerprint":"capacity-test","layout":"replacement","schematic":{}}
	assert(pool.store.save_entry(entry,true) and pool.store.entries.size()==1001,"Physical capacity blocked replacement for an active game")
	assert(Pool.Store.new(directory).entries.size()==1001,"The larger index was truncated on restart")
	pool.close()
	for name:String in ["index.bin","4_2000.bin"]:
		if FileAccess.file_exists(directory+name):DirAccess.remove_absolute(ProjectSettings.globalize_path(directory+name))
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	var report:Dictionary={"complete":true,"checks":8,"server_target_per_count":1000,"local_target_per_count":32,"hot_per_count":2,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("STOCK CAPACITY ",report);quit()
