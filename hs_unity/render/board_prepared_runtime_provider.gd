extends RefCounted
const ROOT="res://data/board/"
static var snapshot:Dictionary={}
static var loaded:Dictionary={}
static var error:String=""

# Exported PCKs contain compiled scripts. Raw-source digests are bound by
# the packager's manifest there, while editor probes check the real files.
static func source_digest(path:String)->String:
	if FileAccess.file_exists(path):return FileAccess.get_sha256(path)
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"prepared_manifest4.json"))
	if not manifest is Dictionary:return ""
	var relative:String=path.trim_prefix("res://")
	return manifest.get("files",{}).get("engine/godot/"+relative,manifest.get("runtime_geometry_source_sha256",{}).get(relative,""))

# The packaging step verifies the original audit proofs and preserves
# every packet byte for byte. Runtime needs neither workbench scripts nor
# original PNG source bytes, which are not present in an exported PCK.
static func data()->Dictionary:
	if snapshot.is_empty():
		var manifest=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"prepared_manifest4.json"))
		if not manifest is Dictionary or manifest.get("catalogue_sha256","")!=FileAccess.get_sha256(ROOT+"prepared_catalogue4.json"):error="prepared_catalogue_digest_mismatch";return {}
		var value=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"prepared_catalogue4.json"))
		if not value is Dictionary or int(value.get("schema",0))!=1 or int(value.get("players",0))!=4:error="prepared_catalogue_invalid";return {}
		for path:String in value.data_sources:
			if FileAccess.get_sha256("res://"+path)!=value.data_sources[path]:error="prepared_catalogue_stale:"+path;return {}
		snapshot=value
	return snapshot

static func catalogue()->Dictionary:return {"families":data().get("families",[])}
static func inputs()->Dictionary:return data().get("inputs",{})
static func native()->Dictionary:return data().get("native",{})
static func geometry_sources()->Dictionary:return {"catalogue":FileAccess.get_sha256(ROOT+"prepared_catalogue4.json"),"manifest":FileAccess.get_sha256(ROOT+"prepared_manifest4.json")}

static func load_packet(family:Dictionary,directory:String)->Dictionary:
	var tag:String=directory.get_slice("/",1)
	if not family.assets.has(tag):return {}
	var key:String=family.assets[tag]
	if not loaded.has(key):
		var raw:String=data().get("packets",{}).get(key,"")
		if raw.sha256_text()!=key:error="prepared_packet_digest_mismatch";return {}
		var packet:Dictionary=JSON.parse_string(raw)
		if not packet.get("report",{}).get("complete",false) or not packet.report.get("optimisation",{}).get("complete",false) or packet.report.optimisation.get("stage","")!="full":error="prepared_packet_unaudited";return {}
		packet.packet_sha256=key;packet.geometry_state=tag;loaded[key]=packet
	return loaded[key]

static func for_mask(packet:Dictionary,mask:int)->Dictionary:
	var tag:String=str(mask);var result:Dictionary=packet.duplicate(false);result.variant="base"
	if packet.get("variants",{}).has(tag):result.prefab=packet.variants[tag].prefab;result.exits=packet.variants[tag].exits;result.variant=tag
	if packet.has("geometry_state"):result.variant=packet.geometry_state+"|"+result.variant
	return result
