extends RefCounted

const Chains=preload("res://core/map/board_chain_layout.gd")


## A branching marker and every incident complete connection form one
## choice of geometry. Degree-two markers retain their exact order inside
## each leg. Cities are shared immutable terminals, not merge vertices.
## This partitions original edges and physical road markers exactly once.
static func split(drawing: Dictionary) -> Array:
	var result:=[]
	for leg: Dictionary in Chains.chains(drawing):
		var group:={"legs":[leg],"junctions":{},"nodes":leg.nodes.duplicate(),"edges":leg.edges.duplicate()}
		for id: String in [leg.nodes[0],leg.nodes[-1]]:
			if drawing.rings.has(id):group.junctions[id]=true
		var changed:=true
		while changed:
			changed=false
			for i in range(result.size()-1,-1,-1):
				if not group.junctions.keys().any(func(id):return result[i].junctions.has(id)):continue
				var other: Dictionary=result.pop_at(i);group.legs.append_array(other.legs);group.edges.append_array(other.edges);group.junctions.merge(other.junctions);changed=true
				for id: String in other.nodes:
					if not group.nodes.has(id):group.nodes.append(id)
		result.append(group)
	for i in result.size():
		if result[i].legs.size()==1:result[i]=result[i].legs[0]
	return result
