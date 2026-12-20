extends RefCounted
const DATA="res://data/board/"
var library:Dictionary=_read(DATA+"constructor_library.json")
var interfaces:Dictionary=_read(DATA+"constructor_interfaces.json")
var inputs:Dictionary=_read(DATA+"constructor_inputs.json")
var raw_modules:Dictionary={}

static func _read(path:String)->Dictionary:
	var value:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

func module_data(digest:String)->Dictionary:
	if raw_modules.is_empty():raw_modules=_read(DATA+"constructor_modules.json")
	var raw:String=raw_modules.get(digest,"")
	if raw.is_empty() or raw.sha256_text()!=digest:return {}
	var value:Variant=JSON.parse_string(raw)
	return value if value is Dictionary else {}
