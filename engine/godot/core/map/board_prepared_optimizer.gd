extends RefCounted
const Tensor=preload("res://../../hs_unity/render/board_connector_prepared_tensor.gd")
const Alignment=preload("res://../../hs_unity/render/board_connector_city_alignment.gd")
const Fan=Alignment.Fan
const Policy=Alignment.Policy
const Rules=Tensor.Rules
const System=Rules.Router.System
var operations:Array=[]
var rejected_amendments:int=0

# Roads, branch fans and balanced city moves share one strict objective.
# No tile names, seed numbers or coordinates select special-case repairs.
# A deadline only interrupts exploration; incomplete drafts never escape.
func optimise(source:Dictionary,validator:Callable,budget_ms:int=600000)->Dictionary:
	operations=[];rejected_amendments=0
	if not validator.call(source):return {"drawing":source,"settled":false,"invalid_input":true,"operations":[]}
	var began:int=Time.get_ticks_msec();var until:int=began+budget_ms
	var abort:Callable=func():return Time.get_ticks_msec()>=until
	var result:Dictionary=source;var settled:bool=false;var passes:int=0
	while not abort.call():
		passes+=1;var changed:bool=false
		for stage:String in ["roads","city_translation","cities","junctions"]:
			if abort.call():break
			var started:int=Time.get_ticks_msec();var candidate:Dictionary={}
			if stage=="roads":candidate=Tensor.select(result,abort)
			elif stage=="city_translation":candidate=Alignment.quick_improve(result,Policy.zones(source),abort)
			elif stage=="cities":
				var groups:Dictionary={}
				for node:String in result.sites:groups[node.get_slice(":",0)]=true
				var sweep:Dictionary=result
				for group:String in Alignment.priority_groups(sweep):
					var group_began:int=Time.get_ticks_msec()
					while not abort.call():
						var amendment:Dictionary=Alignment.improve(sweep,Policy.zones(source),group,abort)
						if amendment.is_empty() or not System.better(Rules.score(amendment),Rules.score(sweep)):break
						if not validator.call(amendment):rejected_amendments+=1;break
						sweep=amendment
					if OS.get_environment("PREPARED_OPT_PROFILE")=="1":print("OPT GROUP ",group," ms=",Time.get_ticks_msec()-group_began)
				candidate=sweep
			else:candidate=Fan.improve(result,abort)
			if candidate.is_empty() or not System.better(Rules.score(candidate),Rules.score(result)):continue
			if not validator.call(candidate):rejected_amendments+=1;continue
			operations.append({"stage":stage,"before":Rules.score(result),"after":Rules.score(candidate),"ms":Time.get_ticks_msec()-started})
			result=candidate;changed=true
			print("PREPARED OPT ",stage," ",Rules.score(result))
		if not changed and not abort.call():settled=true;break
	var moves:Array=[]
	for node:String in source.sites:
		var a:Array=source.sites[node].rect;var b:Array=result.sites[node].rect
		if a[0]!=b[0] or a[1]!=b[1]:moves.append({"city":node,"delta":[b[0]-a[0],b[1]-a[1]]})
	return {"drawing":result,"before":Rules.score(source),"after":Rules.score(result),"ms":Time.get_ticks_msec()-began,
		"settled":settled and rejected_amendments==0,"global_optimum_proven":false,"passes":passes,"operations":operations.duplicate(true),"city_moves":moves,"rejected_amendments":rejected_amendments}
