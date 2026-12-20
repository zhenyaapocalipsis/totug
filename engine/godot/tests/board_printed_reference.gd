extends SceneTree
const Native=preload("res://core/map/prepared/native_fragments.gd")
const DIRS=["N","NE","SE","S","SW","NW"]
var checks:int=0
var failures:Array=[]

func _initialize():
	var reference:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/board_printed_reference.json"));var source:Dictionary=BoardData.load_all();var builder:=BoardData.make_builder();var city_of:Dictionary={}
	for sites:Array in source.sites.values():
		for city:Dictionary in sites:
			for troop:Dictionary in city.troop_slots:city_of[troop.id]=city.id
	for tile:String in reference.tiles:
		var spec:Dictionary=reference.tiles[tile];var expected:Array=spec.get("edges",[]).duplicate(true)
		for i:int in int(spec.get("spokes",0)):expected.append([tile+"_site0",tile+"_route"+str(i)])
		for pair:Array in expected:pair.sort()
		expected.sort_custom(func(a,b):return JSON.stringify(a)<JSON.stringify(b))
		for angle:int in range(0,360,60):
			var graph:=builder.build(2,{"a":tile},{"a":angle},false);var actual:Dictionary=Native.snapshot(graph,"a:")
			check(actual.edges==expected,[tile,angle,"printed_internal_edges",expected,actual.edges])
			for raw_index:int in 6:
				var raw:String=DIRS[raw_index];var world:String=DIRS[(raw_index+angle/60)%6];var active:bool=builder.hex_has_connection_facing(tile,world,angle)
				check(active==spec.ports.has(raw),[tile,angle,raw,"printed_open_edge"])
				if not spec.ports.has(raw):continue
				var node:String=builder.port_name(tile,BoardBuilder.raw_edge_facing_world(world,angle));node=city_of.get(node,node)
				check(node==spec.ports[raw],[tile,angle,raw,"printed_port_endpoint",spec.ports[raw],node])
	var state:=GameSetup.new_game(GameScreen.player_ids_for(2),11)
	check(not Array(state.graph.adjacent_slots("c_s1:C1_route3")).any(func(node):return not node.begins_with("c_s1:")),["seed11","internal_C1_circle_must_not_be_sewn_to_C6"])
	check(Array(state.graph.adjacent_slots("c_s2:C6_route3")).any(func(node):return state.graph.site_of_slot(node)=="c_s1:C1_site2"),["seed11","Magma_Gate_sewn_directly_to_printed_Black_Gate_stem"])
	var base:=builder.build(2,{"a":"C8"},{"a":0},false);var profile:Dictionary=Native.profile(builder,base,"C8",0,28,reference.tiles.C8.ports)
	check(not profile.is_empty() and int(profile.fragment.degrees.C8_route1)==5,["C8","printed_central_circle_has_five_connections"])
	var hashes:Dictionary={}
	for path:String in ["data/board/manual_adjacency.json","data/board/site_data.json","data/board/route_slots.json","data/board/hex_edges.json","tests/fixtures/board_printed_reference.json"]:hashes[path]=FileAccess.get_sha256("res://"+path)
	for tile:String in reference.tiles:
		var path:String="assets/hexes/hex_"+tile+".png";hashes[path]=FileAccess.get_sha256("res://"+path)
	var report:Dictionary={"checks":checks,"failed":failures.size(),"failures":failures,"source_sha256":hashes,"scope":reference.scope,"C8_degree_five_requires_drawing_exception":true};var file:=FileAccess.open("res://../../tools/board/work/printed_reference_verification.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close();print("PRINTED REFERENCE checks=",checks," failed=",failures.size()," first=",failures.slice(0,4));quit(0 if failures.is_empty() else 1)

func check(valid:bool,detail:Array)->void:
	checks+=1
	if not valid:failures.append(detail)
