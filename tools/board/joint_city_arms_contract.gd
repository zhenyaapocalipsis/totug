extends SceneTree

const Bank=preload("res://net/board_fixed_bank.gd")
const Builder=Bank.Builder
const Prepared=Builder.Prepared
const Optimizer=Prepared.Optimizer
const Rules=Prepared.Strict.Rules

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
	var entry:=bank.result
	var source:Dictionary=entry.schematic
	var original:=JSON.stringify(source)
	var expected:=[["c_n2:C6_site0","c_n2:C6_route4"],["c_n2:C6_site1","c_n2:C6_route4"]]
	_check(Prepared.Strict.score(source)==[0,0,0,22,2518.0],"original published A1 is still the input")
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
