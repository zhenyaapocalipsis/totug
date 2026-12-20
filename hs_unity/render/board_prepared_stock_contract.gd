extends SceneTree
const ROOT="res://../../Codex outputs/board_constructor/connector_bank/"

class FakeStock extends BoardStock:
	var started:Array=[]
	func _start(players:int)->void:started.append(players)

func _initialize():
	var args:=OS.get_cmdline_user_args();var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var stock:=FakeStock.new();var now:int=Time.get_ticks_msec()
	stock._building={"players":2,"seed":1,"layout":"fixture"};stock._result={};stock._finish_result(now)
	assert(stock.count(2)==0 and stock._retry_after[2]==now+2000)
	stock.tick();assert(stock.started==[4],"Failed two-player construction starved the next supported count")
	stock._retry_after[4]=now+60000;stock.started=[];stock.tick();assert(stock.started.is_empty(),"Hidden three-player boards are still being built")
	for i:int in 20:stock._finish_result(now)
	assert(stock._retry_after[2]==now+60000,"Failure backoff is unbounded")
	stock._result={"grid":true,"quality_issues":["invalid"]};stock._finish_result(now);assert(stock.count(2)==0)
	stock._result={"grid":false};stock._finish_result(now);assert(stock.count(2)==0)
	stock._result={"grid":true,"certified":"fixture"};stock._finish_result(now)
	assert(stock.count(2)==1 and not stock._retry_after.has(2) and not stock._failures.has(2))
	assert(stock.take(2).schematic.certified=="fixture" and stock.count(2)==0)
	stock.close()
	var report:Dictionary={"complete":true,"checked":8,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close();print("STOCK CONTRACT ",report);quit()
