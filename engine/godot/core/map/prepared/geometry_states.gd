extends RefCounted
const Prepared=preload("res://core/map/prepared/packets.gd")
const Bodies=preload("res://core/map/prepared/prune.gd")

# Whole-module states keep all exits mutually compatible.
static func select(packet:Dictionary,mask:int,profile:Dictionary)->Dictionary:
	var result:Dictionary=Prepared.for_mask(packet,mask)
	# A connector can be shared by several pruning masks. Its clearance
	# witness must reserve every prepared exit still anchored in this body,
	# rather than whichever subset happened to populate the cache first.
	var private_exits:Dictionary=result.exits.duplicate(false)
	result.prefab=Bodies.prune_body(result.prefab,profile.fragment.rings)
	for direction:String in private_exits.keys():
		var node:String=private_exits[direction].node
		if not result.prefab.sites.has(node) and not result.prefab.rings.has(node):private_exits.erase(direction)
	result.composition_exits=private_exits
	result.exits=result.exits.duplicate(false)
	for direction:String in result.exits.keys():
		if not profile.ports.has(direction):result.exits.erase(direction)
	result.variant=packet.geometry_state+"|mask="+str(mask)
	return result

static func available(family:Dictionary,mask:int,profile:Dictionary)->Array:
	var result:Array=[];var seen:Dictionary={}
	for tag:String in ["strict","optimized"]:
		var packet:Dictionary=Prepared.load_packet(family,"prefab_states/"+tag)
		if packet.is_empty() or seen.has(packet.packet_sha256):continue
		seen[packet.packet_sha256]=true;result.append(select(packet,mask,profile))
	return result

static func connector_variant(asset:Dictionary,cap:Dictionary)->String:
	# Exact equivalence, not a visual approximation. Different pruning
	# masks can expose the same complete local drawing and connector cap.
	return JSON.stringify([asset.prefab,cap,asset.get("composition_exits",asset.exits)]).sha256_text()
