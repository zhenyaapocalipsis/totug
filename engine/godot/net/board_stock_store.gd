extends RefCounted
const FORMAT=1
const MAX_ENTRIES=1000
var directory:String
var entries:Array=[]
var draft:Dictionary={}
var error:String=""

# The small index keeps only descriptors in RAM. Each drawing lives in
# one compressed, atomically replaced file; there is one resumable draft.
func _init(path:String):
	directory=ProjectSettings.globalize_path(path).simplify_path().trim_suffix("/")+"/"
	if FileAccess.file_exists(directory+"index.bin"):
		var value=read_value("index.bin")
		if value is Dictionary and int(value.get("format",0))==FORMAT:
			for item in value.get("entries",[]):
				if entries.size()>=MAX_ENTRIES:break
				if item is Dictionary and valid_descriptor(item) and not entries.any(func(old):return old.seed==item.seed):entries.append(item)
			var pending=value.get("draft",{})
			if pending is Dictionary and valid_descriptor(pending):draft=pending

static func valid_descriptor(item:Dictionary)->bool:
	return item.get("seed") is int and int(item.get("players",0))==4 and item.get("fingerprint") is String and item.get("digest") is String

static func digest(entry:Dictionary)->String:
	return JSON.stringify(entry,"",true,true).sha256_text()

func read_value(name:String):
	var file:=FileAccess.open_compressed(directory+name,FileAccess.READ,FileAccess.COMPRESSION_GZIP)
	if file==null:return null
	var value=file.get_var(false);file.close();return value

func write_value(name:String,value)->bool:
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:error="create_directory";return false
	var file:=FileAccess.open_compressed(directory+name+".pending",FileAccess.WRITE,FileAccess.COMPRESSION_GZIP)
	if file==null:error="open_pending";return false
	file.store_var(value,false);var status:int=file.get_error();file.close()
	if status!=OK:error="write_pending";DirAccess.remove_absolute(directory+name+".pending");return false
	if DirAccess.rename_absolute(directory+name+".pending",directory+name)!=OK:
		error="replace_file";DirAccess.remove_absolute(directory+name+".pending");return false
	error="";return true

func save_index()->bool:return write_value("index.bin",{"format":FORMAT,"entries":entries,"draft":draft})

func load_entry(item:Dictionary,is_draft:bool=false)->Dictionary:
	if not valid_descriptor(item):return {}
	var value=read_value("draft.bin" if is_draft else "4_"+str(int(item.seed))+".bin")
	if not value is Dictionary or digest(value)!=item.digest or int(value.get("seed",-1))!=int(item.seed):return {}
	return value

func save_entry(entry:Dictionary,ready:bool)->bool:
	if int(entry.get("players",0))!=4 or not entry.get("seed") is int:return false
	var item:Dictionary={"players":4,"seed":entry.seed,"fingerprint":entry.fingerprint,"digest":digest(entry),"uses":0}
	if ready:
		var before:Array=entries.duplicate(true);var before_draft:Dictionary=draft
		var found:int=-1
		for i:int in entries.size():
			if entries[i].seed==entry.seed:found=i;item.uses=entries[i].get("uses",0);break
		if found<0 and entries.size()>=MAX_ENTRIES:return false
		if not write_value("4_"+str(entry.seed)+".bin",entry):return false
		if found>=0:entries[found]=item
		else:entries.append(item)
		if draft.get("seed") == entry.seed:draft={}
		if not save_index():entries=before;draft=before_draft;return false
		if draft.is_empty() and FileAccess.file_exists(directory+"draft.bin"):DirAccess.remove_absolute(directory+"draft.bin")
	else:
		if not write_value("draft.bin",entry):return false
		var before:Dictionary=draft;draft=item
		if not save_index():draft=before;return false
	return true

func touch(seed_value:int):
	for item:Dictionary in entries:
		if int(item.seed)==seed_value:item.uses=int(item.get("uses",0))+1;save_index();return

func discard(seed_value:int,is_draft:bool=false):
	if is_draft:draft={}
	else:entries=entries.filter(func(item):return int(item.seed)!=seed_value)
	if save_index():
		var name:String="draft.bin" if is_draft else "4_"+str(seed_value)+".bin"
		if FileAccess.file_exists(directory+name):DirAccess.remove_absolute(directory+name)
