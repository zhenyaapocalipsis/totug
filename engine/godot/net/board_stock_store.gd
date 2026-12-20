extends RefCounted
const FORMAT=1
# The target counts FREE boards. Room reservations must not fill the
# physical index and prevent replacement while those games are running.
const MAX_ENTRIES=2048
var directory:String
var entries:Array=[]
var draft:Dictionary={}
var error:String=""
var players:int=4
var completed:Dictionary={}
var reserved:Dictionary={}
var healthy:bool=true
var history_pending:bool=false
var _lock_depth:int=0
var _empty_lock_since:int=0

# The small index keeps only descriptors in RAM. Each drawing lives in
# one compressed, atomically replaced file; there is one resumable draft.
func _init(path:String,player_count:int=4):
	players=player_count
	directory=ProjectSettings.globalize_path(path).simplify_path().trim_suffix("/")+"/"
	if FileAccess.file_exists(directory+"index.bin"):
		var value=read_value("index.bin")
		if value is Dictionary and int(value.get("format",0))==FORMAT:
			if not value.get("completed",{}) is Dictionary:
				healthy=false;error="invalid_completion_history";return
			completed=value.get("completed",{})
			for item in value.get("entries",[]):
				if entries.size()>=MAX_ENTRIES:break
				if item is Dictionary and valid_descriptor(item) and int(item.players)==players and not completed.has(item.get("layout_id","")) and not entries.any(func(old):return old.seed==item.seed):entries.append(item)
			var pending=value.get("draft",{})
			if pending is Dictionary and valid_descriptor(pending) and int(pending.players)==players:draft=pending
		else:healthy=false;error="invalid_stock_index"

static func valid_descriptor(item:Dictionary)->bool:
	return item.get("seed") is int and int(item.get("players",0)) in [2,4] and item.get("fingerprint") is String and item.get("digest") is String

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

func _merge_history()->bool:
	if not FileAccess.file_exists(directory+"index.bin"):return healthy
	var current=read_value("index.bin")
	if not current is Dictionary or int(current.get("format",0))!=FORMAT or not current.get("completed",{}) is Dictionary:
		healthy=false;error="invalid_completion_history";return false
	completed.merge(current.get("completed",{}),false)
	return healthy

func refresh():
	if not healthy or history_pending or not FileAccess.file_exists(directory+"index.bin"):return
	var current=read_value("index.bin")
	if not current is Dictionary or int(current.get("format",0))!=FORMAT or not current.get("completed",{}) is Dictionary:
		healthy=false;error="invalid_stock_index";return
	completed.merge(current.get("completed",{}),false)
	entries=[]
	for item in current.get("entries",[]):
		if entries.size()>=MAX_ENTRIES:break
		if item is Dictionary and valid_descriptor(item) and int(item.players)==players and not completed.has(item.get("layout_id","")) and not entries.any(func(old):return old.seed==item.seed):entries.append(item)
	var pending=current.get("draft",{})
	draft=pending if pending is Dictionary and valid_descriptor(pending) and int(pending.players)==players else {}

# Atomic directory creation serialises the short disk transactions between
# game windows. A dead owner's lock is recoverable after a process crash.
func _lock()->bool:
	if _lock_depth>0:_lock_depth+=1;return true
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:return false
	var path:String=directory+"write.lock"
	if DirAccess.make_dir_absolute(path)!=OK:
		var owner:int=0
		if FileAccess.file_exists(path+"/owner"):owner=int(FileAccess.get_file_as_string(path+"/owner"))
		if owner>0 and not OS.is_process_running(owner):
			DirAccess.remove_absolute(path+"/owner");DirAccess.remove_absolute(path)
		elif owner==0:
			if _empty_lock_since==0:_empty_lock_since=Time.get_ticks_msec()
			elif Time.get_ticks_msec()-_empty_lock_since>5000 and DirAccess.get_files_at(path).is_empty():DirAccess.remove_absolute(path)
		error="stock_write_busy";return false
	var file:=FileAccess.open(path+"/owner",FileAccess.WRITE)
	if file==null:DirAccess.remove_absolute(path);return false
	file.store_string(str(OS.get_process_id()));file.close();_lock_depth=1;_empty_lock_since=0;return true

func _unlock():
	_lock_depth-=1
	if _lock_depth==0:
		DirAccess.remove_absolute(directory+"write.lock/owner");DirAccess.remove_absolute(directory+"write.lock")

func save_index()->bool:
	if not healthy or not _lock():return false
	var saved:bool=false
	if _merge_history():
		entries=entries.filter(func(item):return not completed.has(item.get("layout_id","")))
		saved=write_value("index.bin",{"format":FORMAT,"entries":entries,"draft":draft,"completed":completed})
	_unlock()
	if saved:history_pending=false
	return saved

static func layout_id(layout:String)->String:return layout.sha256_text()

func available(layout:String)->bool:
	var key:String=layout_id(layout)
	return healthy and not history_pending and not completed.has(key) and not reserved.has(key)

func reserve(layout:String)->bool:
	if not _merge_history():return false
	if not available(layout):return false
	reserved[layout_id(layout)]=true;return true

func release(layout:String):reserved.erase(layout_id(layout))

# The identity contains tile positions and rotations, never the deal seed
# or drawing coordinates. Rebuilding geometry cannot resurrect a played map.
# No automatic reset and no size-based eviction of completion history.
func complete_layout(layout:String)->bool:
	var key:String=layout_id(layout)
	if completed.has(key) and not history_pending:return true
	completed[key]=int(Time.get_unix_time_from_system());reserved.erase(key)
	history_pending=true
	var obsolete:Array=entries.filter(func(item):return item.get("layout_id","")==key)
	if not save_index():return false
	for item:Dictionary in obsolete:discard(int(item.seed))
	return true

func file_name(seed_value:int)->String:return str(players)+"_"+str(seed_value)+".bin"

func load_entry(item:Dictionary,is_draft:bool=false)->Dictionary:
	if not valid_descriptor(item):return {}
	var value=read_value("draft.bin" if is_draft else file_name(int(item.seed)))
	if not value is Dictionary or digest(value)!=item.digest or int(value.get("seed",-1))!=int(item.seed) or int(value.get("players",0))!=players:return {}
	return value

func save_entry(entry:Dictionary,ready:bool)->bool:
	if not healthy or not _lock():return false
	var saved:bool=false
	if _merge_history():saved=_save_entry_locked(entry,ready)
	_unlock();return saved

func _save_entry_locked(entry:Dictionary,ready:bool)->bool:
	if not healthy or int(entry.get("players",0))!=players or not entry.get("seed") is int or completed.has(layout_id(String(entry.get("layout","")))):return false
	var item:Dictionary={"players":players,"seed":entry.seed,"fingerprint":entry.fingerprint,"digest":digest(entry),"uses":0,"layout_id":layout_id(String(entry.get("layout","")))}
	if ready:
		var before:Array=entries.duplicate(true);var before_draft:Dictionary=draft
		var found:int=-1
		for i:int in entries.size():
			if entries[i].seed==entry.seed:found=i;item.uses=entries[i].get("uses",0);break
		if found<0 and entries.size()>=MAX_ENTRIES:return false
		if not write_value(file_name(int(entry.seed)),entry):return false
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
	if not _lock():return
	if is_draft:draft={}
	else:entries=entries.filter(func(item):return int(item.seed)!=seed_value)
	if save_index():
		var name:String="draft.bin" if is_draft else file_name(seed_value)
		if FileAccess.file_exists(directory+name):DirAccess.remove_absolute(directory+name)
	_unlock()
