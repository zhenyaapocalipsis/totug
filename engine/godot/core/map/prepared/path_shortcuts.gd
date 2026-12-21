extends RefCounted
const Tensor=preload("res://core/map/prepared/prepared_tensor.gd")
const Rules=Tensor.Rules
const Chains=Tensor.Chains

# Replace any detouring subpath by a straight segment or either L, while
# preserving the rest of the road. There is no limit on TOTAL road turns.
# Reassign every original intermediate marker, then apply the full gates.
static func improve(source:Dictionary,abort:Callable=Callable())->Dictionary:
	var result:Dictionary=source
	var changed:bool=true
	while changed:
		changed=false
		for chain:Dictionary in Chains.chains(result):
			if abort.is_valid() and abort.call():return result
			var path:Array=Chains.Repair._simplify_path(Rules.Router.System.Entries.joined(result,chain))
			var adapters:Dictionary=Tensor.endpoint_adapters(result,chain)
			# Preserve an authorised fifth radial entry verbatim; only its
			# orthogonal prefix is eligible for ordinary shortcut operations.
			for endpoint:int in adapters:
				var anchor:Array=adapters[endpoint].anchor;var at:int=-1
				for k:int in range(0,path.size(),2):
					if path[k]==anchor[0] and path[k+1]==anchor[1]:at=k;break
				if at<0:path=[];break
				path=path.slice(at) if endpoint==0 else path.slice(0,at+2)
			if path.size()<4:continue
			var old:Array=Rules.local_score(result,chain)
			var choices:Array=[];var seen:Dictionary={}
			for i:int in path.size()/2-1:
				for j:int in range(i+2,path.size()/2):
					var a:Array=path.slice(i*2,i*2+2);var b:Array=path.slice(j*2,j*2+2)
					var bridges:Array=[[a[0],a[1],b[0],b[1]]] if a[0]==b[0] or a[1]==b[1] else [[a[0],a[1],a[0],b[1],b[0],b[1]],[a[0],a[1],b[0],a[1],b[0],b[1]]]
					for bridge:Array in bridges:
						var candidate:Array=Chains.Repair._simplify_path(path.slice(0,i*2)+bridge+path.slice(j*2+2))
						var key:String=JSON.stringify(candidate)
						if seen.has(key):continue
						seen[key]=true
						var cost:Array=Rules.Router.System.path_score(result,chain,candidate)
						if Rules.Router.System.better(cost,old):choices.append({"path":candidate,"cost":cost})
			if choices.is_empty():continue
			choices.sort_custom(func(a,b):return Rules.Router.System.better(a.cost,b.cost))
			var work:Dictionary=Tensor.Cells.workspace(result,chain,true)
			work.adapters=adapters
			for choice:Dictionary in choices:
				if abort.is_valid() and abort.call():return result
				var candidate:Dictionary=Tensor.Cells.place(result,chain,choice.path,work)
				if candidate.is_empty():continue
				if not Tensor.Runtime.EntryPolicy.straight_lead_issues(candidate).is_empty():continue
				if not Rules.valid(candidate) or not Rules.Rendering.inspect(candidate).is_empty():continue
				result=candidate;changed=true;break
	return result
