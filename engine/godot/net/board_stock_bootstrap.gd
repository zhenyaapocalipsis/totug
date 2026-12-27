extends RefCounted
const Builder=preload("res://net/board_stock_builder.gd")
const PATH="res://data/board/prepared_stock_bootstrap.json"
static var snapshot:Dictionary={}

static func entries(players:int)->Array:
	if snapshot.is_empty():
		var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://data/board/prepared_manifest4.json"))
		if not manifest is Dictionary or not FileAccess.file_exists(PATH):return []
		var raw:String=FileAccess.get_file_as_string(PATH)
		if raw.sha256_text()!=manifest.get("files",{}).get("engine/godot/data/board/prepared_stock_bootstrap.json",""):return []
		var bundle=JSON.parse_string(raw)
		if not bundle is Dictionary or int(bundle.get("format",0))!=1 or bundle.get("geometry_signature","")!=Builder.bootstrap_signature():return []
		snapshot=bundle
	var result:Array=[]
	for entry:Dictionary in snapshot.get("entries",[]):
		if int(entry.get("players",0))==players and Builder.qualified_bundle(entry.get("schematic",{})):result.append(entry.duplicate(true))
	return result
