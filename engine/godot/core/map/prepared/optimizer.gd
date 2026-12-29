extends RefCounted
const Tensor=preload("res://core/map/prepared/prepared_tensor.gd")
const Alignment=preload("res://core/map/prepared/city_alignment.gd")
const Fan=Alignment.Fan
const Pair=preload("res://core/map/prepared/joint_pair_optimizer.gd")
const Shortcuts=preload("res://core/map/prepared/path_shortcuts.gd")
const CityArms=preload("res://core/map/prepared/joint_city_arms.gd")
const RingAlignment=preload("res://core/map/prepared/ring_alignment.gd")
const C8=preload("res://core/map/prepared/c8_formation.gd")
const MarkedCorners=preload("res://core/map/prepared/joint_marked_corners.gd")
const VrithSide=preload("res://core/map/prepared/vrith_side.gd")
const MOVES_REVISION=11
const Policy=Alignment.Policy
const Rules=Tensor.Rules
const System=Rules.Router.System
var operations:Array=[]
var rejected_amendments:int=0
var stage_reports:Array=[]

# Roads, branch fans and balanced city moves share the routing objective.
# Ring alignment can also improve at equal turn count and road length.
# A deadline only interrupts exploration; incomplete drafts never escape.
func optimise(source:Dictionary,validator:Callable,budget_ms:int=600000,cancelled:Callable=Callable())->Dictionary:
	operations=[];rejected_amendments=0;stage_reports=[]
	if not validator.call(source):return {"drawing":source,"settled":false,"invalid_input":true,"operations":[]}
	var began:int=Time.get_ticks_msec();var until:int=began+budget_ms
	var abort:Callable=func():return Time.get_ticks_msec()>=until or cancelled.is_valid() and cancelled.call()
	var formation := C8.describe(source, Policy.zones(source)) if source.get("c8_formation", false) else {}
	var checked := func(value): return C8.matches(value, formation) and validator.call(value)
	var result:Dictionary=Tensor.repair_leads(source,abort);var settled:bool=false;var passes:int=0
	if not C8.matches(result, formation):result=source
	while not abort.call():
		passes+=1;var changed:bool=false;var interrupted:bool=false
		var stages:Array=["vrith_side","joint_city_arms","marked_corners","marked_doglegs","shortcuts","roads","clearance","junction_clearance","city_translation","cities","junctions","connected_fans","ring_alignment"]
		var weights:Array=[5,15,15,12,10,10,10,15,5,30,10,20,10]
		if not formation.is_empty():
			stages.push_front("c8_vertical")
			weights.push_front(10)
		for index:int in stages.size():
			var stage:String=stages[index]
			if abort.call():break
			var started:int=Time.get_ticks_msec();var candidate:Dictionary={}
			var aligned:Array=[]
			# Every transformation gets a share of the same absolute deadline.
			# A truncated stage cannot certify a local fixed point. With a long
			# offline budget these shares are correspondingly large; the search
			# neighbourhood and strict acceptance rule do not change.
			var remaining_weight:int=0
			for weight:int in weights.slice(index):remaining_weight+=weight
			var stage_until:int=mini(until,started+maxi(1,(until-started)*int(weights[index])/remaining_weight))
			var stage_abort:Callable=func():return Time.get_ticks_msec()>=stage_until or cancelled.is_valid() and cancelled.call()
			if stage=="c8_vertical":candidate=C8.improve(result,formation,checked,stage_abort)
			elif stage=="vrith_side":candidate=VrithSide.improve(result,stage_abort,checked)
			elif stage=="joint_city_arms":candidate=CityArms.improve(result,stage_until,stage_abort)
			elif stage=="marked_corners":candidate=MarkedCorners.improve(result,stage_until,stage_abort,checked)
			elif stage=="marked_doglegs":candidate=MarkedCorners.improve(result,stage_until,stage_abort,checked,true)
			elif stage=="shortcuts":candidate=Shortcuts.improve(result,stage_abort)
			elif stage=="roads":candidate=Tensor.select(result,stage_abort,func(value): return C8.matches(value,formation))
			elif stage=="clearance":candidate=Alignment.clearance_improve(result,Policy.zones(source),stage_abort)
			elif stage=="junction_clearance":candidate=Alignment.junction_clearance(result,Policy.zones(source),stage_abort)
			elif stage=="connected_fans":candidate=Pair.improve(result,stage_abort)
			elif stage=="city_translation":candidate=Alignment.quick_improve(result,Policy.zones(source),stage_abort)
			elif stage=="ring_alignment":
				var alignment:=RingAlignment.improve(result,checked,stage_abort)
				candidate=alignment.get("drawing",{})
				aligned=alignment.get("pairs",[])
			elif stage=="cities":
				var groups:Dictionary={}
				for node:String in result.sites:groups[node.get_slice(":",0)]=true
				var sweep:Dictionary=result
				var group_sizes:Dictionary={}
				for node:String in result.sites:
					var id:String=node.get_slice(":",0);group_sizes[id]=int(group_sizes.get(id,0))+1
				var ordered_groups:Array=Alignment.priority_groups(sweep).filter(func(group):return group!="a" and int(group_sizes.get(group,0))>=2)
				for group_index:int in ordered_groups.size():
					var group:String=ordered_groups[group_index]
					var group_began:int=Time.get_ticks_msec()
					# Complete one unchanged neighbourhood before slicing the
					# next one. Equal per-group shares restarted slow groups
					# indefinitely even after increasing the offline budget.
					var group_until:int=stage_until
					var group_abort:Callable=func():return Time.get_ticks_msec()>=group_until or cancelled.is_valid() and cancelled.call()
					while not group_abort.call():
						var amendment:Dictionary=Alignment.improve(sweep,Policy.zones(source),group,group_abort)
						if amendment.is_empty() or not System.better(Rules.score(amendment),Rules.score(sweep)):break
						if not C8.matches(amendment,formation):break
						if not validator.call(amendment):rejected_amendments+=1;break
						sweep=amendment
					if group_abort.call():interrupted=true
					if OS.get_environment("PREPARED_OPT_PROFILE")=="1":print("OPT GROUP ",group," ms=",Time.get_ticks_msec()-group_began)
				candidate=sweep
			else:candidate=Fan.improve(result,stage_abort)
			var cut:bool=stage_abort.call();interrupted=interrupted or cut
			stage_reports.append({"stage":stage,"pass":passes,"ms":Time.get_ticks_msec()-started,"truncated":cut})
			if candidate.is_empty() or not C8.matches(candidate,formation):continue
			var before:=Rules.score(result)
			var after:=Rules.score(candidate)
			if aligned.is_empty():
				if not System.better(after,before):continue
				if not validator.call(candidate):rejected_amendments+=1;continue
			var operation:Dictionary={"stage":stage,"before":before,"after":after,"ms":Time.get_ticks_msec()-started}
			if not aligned.is_empty():operation.pairs=aligned
			operations.append(operation)
			result=candidate;changed=true
			print("PREPARED OPT ",stage," ",Rules.score(result))
		if not changed and not interrupted and not abort.call():settled=true;break
	var moves:Array=[]
	for node:String in source.sites:
		var a:Array=source.sites[node].rect;var b:Array=result.sites[node].rect
		if a[0]!=b[0] or a[1]!=b[1]:moves.append({"city":node,"delta":[b[0]-a[0],b[1]-a[1]]})
	return {"drawing":result,"before":Rules.score(source),"after":Rules.score(result),"ms":Time.get_ticks_msec()-began,
		"settled":settled and rejected_amendments==0 and Tensor.Runtime.EntryPolicy.straight_lead_issues(result).is_empty(),"moves_revision":MOVES_REVISION,"global_optimum_proven":false,"passes":passes,"operations":operations.duplicate(true),"stage_reports":stage_reports,"city_moves":moves,"rejected_amendments":rejected_amendments}
