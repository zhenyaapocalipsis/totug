extends SceneTree
const Bank=preload("res://net/board_fixed_bank.gd")
var failures:int=0

func check(condition:bool,message:String):
	if not condition:failures+=1;push_error(message)

func _initialize():
	var rows:Array=[]
	for players:int in [2,4]:
		for center:String in ["A1","A2","A3","A9"]:
			for i:int in 1:
				var seed_value:int=rows.size()+1
				rows.append({"players":players,"center":center,"seed":seed_value,"file":str(players)+"_"+str(seed_value)+".json","sha256":"a".repeat(64)})
	var manifest:Dictionary={"format":1,"complete":true,"geometry_signature":"test-geometry","entries":rows}
	check(Bank.manifest_error(manifest,"test-geometry")=="","Valid 8x1 catalogue rejected")
	check(Bank.manifest_error(manifest,"wrong")!="","Stale geometry accepted")
	var changed:Dictionary=manifest.duplicate(true);changed.complete=false
	check(Bank.manifest_error(changed,"test-geometry")!="","Incomplete catalogue accepted")
	changed=manifest.duplicate(true);changed.entries.pop_back()
	check(Bank.manifest_error(changed,"test-geometry")!="","7 entries accepted")
	changed=manifest.duplicate(true);changed.entries[0].center="A2"
	check(Bank.manifest_error(changed,"test-geometry")!="","0/2 split accepted")
	changed=manifest.duplicate(true);changed.entries[0]=changed.entries[1].duplicate()
	check(Bank.manifest_error(changed,"test-geometry")!="","Repeated board accepted")
	changed=manifest.duplicate(true);changed.entries[0].file="../escape.json"
	check(Bank.manifest_error(changed,"test-geometry")!="","Out-of-bank file accepted")
	changed=manifest.duplicate(true);changed.group_targets={}
	for players:int in [2,4]:
		for center:String in ["A1","A2","A3","A9"]:changed.group_targets[str(players)+"/"+center]=1
	changed.group_targets["2/A1"]=2
	changed.entries.append({"players":2,"center":"A1","seed":1001,"file":"2_1001.json","sha256":"b".repeat(64)})
	check(Bank.manifest_error(changed,"test-geometry")=="","Approved capacity growth rejected")
	changed.group_targets["2/A1"]=0
	check(Bank.manifest_error(changed,"test-geometry")!="","Group below initial capacity accepted")
	print("FIXED BANK CONTRACT: 9 checks, failures=",failures)
	quit(1 if failures else 0)
