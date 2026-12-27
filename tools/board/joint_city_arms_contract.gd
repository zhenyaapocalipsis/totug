extends SceneTree

const Bank=preload("res://net/board_fixed_bank.gd")
const Builder=Bank.Builder
const Prepared=Builder.Prepared
const Optimizer=Prepared.Optimizer
const Rules=Prepared.Strict.Rules
const BEFORE="res://../../tools/board/fixtures/a1_city_arms_before.json"

var failures:=0


func _initialize()->void:
	_run.call_deferred()


func _run()->void:
	var bank:=Bank.new()
	if bank.error!="":
		quit(1)
		return
	var source_row:Dictionary=bank.entries[4].filter(func(row):return row.center=="A1")[0]
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(source_row.seed))
	bank.load_entry(source_row,state)
	if bank.result.is_empty():
		quit(2)
		return
	var entry:=bank.result.duplicate(true)
	var source:Dictionary=entry.schematic
	if not _restore_before(source):
		push_error("Cannot restore the A1 city arms fixture")
		quit(3)
		return
	var original:=JSON.stringify(source)
	var expected:=[["c_n2:C6_site0","c_n2:C6_route4"],["c_n2:C6_site1","c_n2:C6_route4"]]
	_check(Prepared.Strict.score(source)==[0,0,0,22,2555.0],"A1 starts with the original bent arms and the current Lolth layout")
	_check(Builder.validate(state,source),"the restored starting position passes the full audit")
	_check(_turns(source,expected)==[1,1],"both native roads start with one turn")
	_check(Optimizer.CityArms.improve(source,Time.get_ticks_msec()+1000,func():return true).is_empty(),"cancel before any placement work")
	_check(JSON.stringify(source)==original,"cancel leaves input intact")
	var started:=Time.get_ticks_msec()
	var result:=Builder.build(state,entry,90000,func():return false,Builder.fingerprint())
	_check(result.get("ready",false),"the regular optimiser completes with a fresh proof")
	var candidate:Dictionary=result.get("entry",{}).get("schematic",{})
	if candidate.is_empty():
		quit(3)
		return
	var proof:Dictionary=candidate.prepared_optimization
	var wire:Dictionary=JSON.parse_string(JSON.stringify(result.entry,"",true,true))
	var decoded:Dictionary=wire.schematic
	_check(_turns(decoded,expected)==[0,0],"both expected roads are straight after serialisation")
	_check(Builder.validate(state,decoded),"all graph, zone, normal entry and clearance rules")
	_check(Builder.qualified(decoded),"saved proof qualifies under the new revision")
	_check(decoded.trace_ends==source.trace_ends,"all native edges and their storage order are unchanged")
	_check(decoded.prepared_joint_city_arms.edges.size()==2,"the two routes were solved in one amendment")
	_check(proof.operations.any(func(item):return item.stage=="joint_city_arms"),"the new search made the improvement")
	_check(int(proof.after[3])<=20 and Rules.Router.System.better(proof.after,proof.before),"strict whole-board improvement")
	_check(JSON.stringify(source)==original,"optimisation leaves the published source intact")
	if failures==0 and not OS.get_cmdline_user_args().is_empty():
		var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
		if file==null:
			quit(4)
			return
		file.store_string(JSON.stringify(result.entry,"",true,true))
		file.close()
	print("JOINT CITY ARMS CONTRACT ",proof.before," -> ",proof.after," ms=",Time.get_ticks_msec()-started," failures=",failures)
	quit(1 if failures>0 else 0)


func _restore_before(source:Dictionary)->bool:
	var before=JSON.parse_string(FileAccess.get_file_as_string(BEFORE))
	if not before is Dictionary:return false
	for node:String in before.cities:
		if not source.sites.has(node):return false
		var point:Array=before.cities[node]
		var rect:Array=source.sites[node].rect
		Prepared.Zones.translate_frame(source,node,Vector2(point[0]-rect[0],point[1]-rect[1]))
	for node:String in before.rings:
		if not source.rings.has(node):return false
		var point:Array=before.rings[node]
		source.rings[node]=point
		source.slots[node].x=point[0]
		source.slots[node].y=point[1]
	for road:Array in before.roads:
		var edge:int=source.trace_ends.find(road[0])
		if edge<0:return false
		source.traces[edge]=road[1]
	source.erase("prepared_joint_city_arms")
	source.erase("prepared_optimization")
	return true


func _turns(drawing:Dictionary,expected:Array)->Array:
	var turns:Array=[]
	for ends:Array in expected:
		var edge:int=drawing.trace_ends.find(ends)
		if edge<0:turns.append(-1)
		else:turns.append(Rules.local_score(drawing,{"nodes":ends,"edges":[edge]})[1])
	return turns


func _check(condition:bool,message:String)->void:
	if not condition:
		failures+=1
		push_error(message)
