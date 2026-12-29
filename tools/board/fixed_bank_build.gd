extends SceneTree
## Offline publisher: only audited, completed optimiser passes enter the bank.
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=preload("res://core/map/prepared/constructor.gd")
const Candidates=preload("res://../../tools/board/fixed_bank_candidates.gd")
const CENTERS=["A1","A2","A3","A9"]
const QUOTA=1
const TOTAL=8*QUOTA
var work_dir:String
var output:String
var records:Array=[]
var identities:Dictionary={}
var signature:String
var epoch:String
var next_rest:int=0
var player_filter:int=0
var center_filter:String=""
var deferred:Dictionary={}
var active_job:Dictionary={}
var next_heartbeat:int=0
var starting_entries:Dictionary={}
const CANDIDATE_MS=1800000

func defer_candidate(state:GameState,center:String,entry:Dictionary,reason:String,draft_path:String):
	deferred[str(int(state.layout.seed))]={"center":center,"reason":reason,"score":Prepared.Strict.Rules.score(entry.schematic) if entry.has("schematic") else [],"attempts":entry.get("optimization_attempts",0)}
	save_json(work_dir+"/deferred.json",{"geometry_signature":signature,"seeds":deferred})
	# This is this publisher's single, explicitly named draft, never a bank file.
	if FileAccess.file_exists(draft_path):DirAccess.remove_absolute(draft_path)
	print("BANK DEFERRED ",player_filter,"p seed=",state.layout.seed," reason=",reason)

func save_json(path:String,value):
	var file:=FileAccess.open(path+".pending",FileAccess.WRITE)
	assert(file!=null);file.store_string(JSON.stringify(value,"",true,true));file.close()
	assert(DirAccess.rename_absolute(path+".pending",path)==OK)

func cancelled()->bool:
	if FileAccess.file_exists(work_dir+"/STOP") or FileAccess.file_exists(work_dir.get_base_dir()+"/STOP"):return true
	if Time.get_ticks_msec()>=next_heartbeat:
		save_json(work_dir+"/heartbeat.json",{"unix":Time.get_unix_time_from_system(),"active":active_job})
		next_heartbeat=Time.get_ticks_msec()+10000
	if Time.get_ticks_msec()>=next_rest:
		OS.delay_msec(1);next_rest=Time.get_ticks_msec()+8
	return false

func progress(active:Dictionary={}):
	var groups:Dictionary={}
	for players:int in [4,2]:
		for center:String in CENTERS:groups[str(players)+"/"+center]=0
	for row:Dictionary in records:groups[str(row.players)+"/"+row.center]+=1
	var target:int=QUOTA if center_filter!="" else (4*QUOTA if player_filter else TOTAL)
	save_json(work_dir+"/progress.json",{"ready":records.size(),"target":target,"groups":groups,"active":active,"geometry_signature":signature,"complete":records.size()==target})

func accept(entry:Dictionary,center:String)->bool:
	var players:int=int(entry.players)
	if player_filter and players!=player_filter:return false
	var state:=GameSetup.new_game(GameScreen.player_ids_for(players),int(entry.seed))
	if center_filter!="" and state.layout.hex_by_slot.get("a","")!=center_filter:return false
	if state.layout.hex_by_slot.get("a","")!=center or identities.has(entry.layout):return false
	if records.filter(func(row):return int(row.players)==players and row.center==center).size()>=QUOTA:return false
	# JSON round trip and a fresh full audit are required, not just stored flags.
	entry=JSON.parse_string(JSON.stringify(entry,"",true,true))
	if entry.get("schematic",{}).get("troop_diameter")!=Builder.Metrics.TROOP_DIAMETER:return false
	if state.layout.hex_by_slot.values().has("C8") and not entry.schematic.get("c8_formation",false):return false
	if not Builder.qualified(entry.schematic) or not Builder.validate(state,entry.schematic):return false
	entry.erase("fingerprint")
	var name:String=str(players)+"_"+str(int(entry.seed))+".json"
	save_json(output+"/"+name,entry)
	records.append({"players":players,"center":center,"seed":int(entry.seed),"file":name,"sha256":FileAccess.get_sha256(output+"/"+name),"score":Prepared.Strict.Rules.score(entry.schematic)})
	identities[entry.layout]=true
	progress();print("BANK READY ",records.size(),"/",TOTAL," ",players,"p ",center," seed=",entry.seed)
	return true

func _initialize():
	work_dir=OS.get_cmdline_user_args()[0].replace("\\","/")
	output=OS.get_cmdline_user_args()[1].replace("\\","/")
	if OS.get_cmdline_user_args().size()>2:player_filter=int(OS.get_cmdline_user_args()[2])
	if OS.get_cmdline_user_args().size()>3:center_filter=String(OS.get_cmdline_user_args()[3])
	assert(player_filter in [0,2,4])
	assert(center_filter=="" or player_filter==4 and center_filter in CENTERS)
	DirAccess.make_dir_recursive_absolute(work_dir);DirAccess.make_dir_recursive_absolute(output)
	Prepared.CACHE=work_dir+"/constructor_cache.bin"
	signature=Builder.bootstrap_signature();epoch=Builder.fingerprint()
	if FileAccess.file_exists(work_dir+"/deferred.json"):
		var saved=JSON.parse_string(FileAccess.get_file_as_string(work_dir+"/deferred.json"))
		if saved is Dictionary and saved.get("geometry_signature","")==signature:deferred=saved.get("seeds",{})
	# Migrate an explicit previous failure before progress() overwrites it.
	if FileAccess.file_exists(work_dir+"/progress.json"):
		var saved=JSON.parse_string(FileAccess.get_file_as_string(work_dir+"/progress.json"))
		if saved is Dictionary and saved.get("geometry_signature","")==signature:
			var failed:Dictionary=saved.get("active",{})
			if failed.get("blocked",false) and failed.get("error","")=="optimisation_not_settled":
				deferred[str(int(failed.seed))]={"reason":"optimisation_not_settled","attempts":16}
				save_json(work_dir+"/deferred.json",{"geometry_signature":signature,"seeds":deferred})
	# Resume only entries which still pass the full current audit.
	var stored_entries:Array=[]
	for directory:String in [output,ProjectSettings.globalize_path("res://../../tools/board/work/fixed_bank/reserve")]:
		if not DirAccess.dir_exists_absolute(directory):continue
		for name:String in DirAccess.get_files_at(directory):
			if not name.ends_with(".json") or name=="manifest.json":continue
			var entry=JSON.parse_string(FileAccess.get_file_as_string(directory+"/"+name))
			if entry is Dictionary:stored_entries.append(entry)
	stored_entries.sort_custom(func(a,b):return Prepared.Search.System.better(Prepared.Strict.Rules.score(a.schematic),Prepared.Strict.Rules.score(b.schematic)))
	for entry:Dictionary in stored_entries:
		if entry is Dictionary:
			var state:=GameSetup.new_game(GameScreen.player_ids_for(int(entry.players)),int(entry.seed))
			if (not player_filter or int(entry.players)==player_filter) and (center_filter=="" or state.layout.hex_by_slot.get("a","")==center_filter) and Builder.validate(state,entry.schematic):starting_entries[int(entry.seed)]=entry
			accept(entry,state.layout.hex_by_slot.get("a",""))
	# Existing genuinely qualified starters/supply are useful deliverables,
	# not a reason to run their optimiser again under an unrelated epoch.
	var starters=JSON.parse_string(FileAccess.get_file_as_string("res://data/board/prepared_stock_bootstrap.json"))
	if starters is Dictionary and starters.get("geometry_signature","")==signature:
		for entry:Dictionary in starters.get("entries",[]):
			var state:=GameSetup.new_game(GameScreen.player_ids_for(int(entry.players)),int(entry.seed))
			accept(entry,state.layout.hex_by_slot.get("a",""))
	var supply_dir:String=ProjectSettings.globalize_path("res://../../tools/board/work")
	for name:String in DirAccess.get_files_at(supply_dir):
		if not name.begins_with("supply_") or not name.ends_with(".bin"):continue
		var entry=FileAccess.open_compressed(supply_dir+"/"+name,FileAccess.READ,FileAccess.COMPRESSION_GZIP).get_var(false)
		if entry is Dictionary:
			var state:=GameSetup.new_game(GameScreen.player_ids_for(int(entry.players)),int(entry.seed))
			accept(entry,state.layout.hex_by_slot.get("a",""))
	# Prefer the retained control geometry over rebuilding the same layout.
	if player_filter and records.size()==(QUOTA if center_filter!="" else 4*QUOTA):
		progress();quit();return
	var preferred:Array=[]
	if player_filter==4:
		var controls:Dictionary=Candidates.controls(epoch,cancelled,center_filter)
		for seed_value:int in controls:
			preferred.append(seed_value)
			if not starting_entries.has(seed_value):starting_entries[seed_value]=controls[seed_value]
		print("BANK CONTROL CANDIDATES ",controls.size())
	for seed_value:int in starting_entries:
		if not preferred.has(seed_value):preferred.append(seed_value)
	# Previously settled geometry is the quickest safe starting point for
	# the remaining missing group; every entry still runs current optimisation.
	preferred.sort_custom(func(a,b):
		var left:Dictionary=starting_entries.get(a,{}).get("schematic",{})
		var right:Dictionary=starting_entries.get(b,{}).get("schematic",{})
		var ls:bool=left.get("prepared_optimization",{}).get("settled",false)
		var rs:bool=right.get("prepared_optimization",{}).get("settled",false)
		if ls!=rs:return ls
		return Prepared.Search.System.better(Prepared.Strict.Rules.score(left),Prepared.Strict.Rules.score(right)))
	progress()
	for quota:int in range(1,QUOTA+1):
		for players:int in [4,2]:
			if player_filter and players!=player_filter:continue
			for center:String in CENTERS:
				if center_filter!="" and center_filter!=center:continue
				var seed_value:int=2026122100
				var preferred_index:int=0
				while records.filter(func(row):return row.players==players and row.center==center).size()<quota:
					if cancelled():quit();return
					if deferred.size()>200:
						progress({"blocked":true,"error":"too_many_deferred_candidates"});quit(3);return
					var selected_seed:int
					if preferred_index<preferred.size():selected_seed=int(preferred[preferred_index]);preferred_index+=1
					else:selected_seed=seed_value;seed_value+=1
					if deferred.has(str(selected_seed)):continue
					var state:=GameSetup.new_game(GameScreen.player_ids_for(players),selected_seed)
					if state.layout.hex_by_slot.get("a","")!=center or identities.has(Builder.layout_key(state.layout)):continue
					var draft_path:String=work_dir+"/draft_"+str(players)+"_"+str(int(state.layout.seed))+".bin"
					var legacy_path:String=work_dir.get_base_dir()+"/"+str(players)+"/"+draft_path.get_file()
					if not FileAccess.file_exists(legacy_path):legacy_path=work_dir.get_base_dir()+"/"+draft_path.get_file()
					if center_filter!="" and not FileAccess.file_exists(draft_path) and FileAccess.file_exists(legacy_path):DirAccess.rename_absolute(legacy_path,draft_path)
					var entry:Dictionary=starting_entries.get(selected_seed,{})
					if FileAccess.file_exists(draft_path):
						entry=FileAccess.open_compressed(draft_path,FileAccess.READ,FileAccess.COMPRESSION_GZIP).get_var(false)
					# Retain the completed work of the preceding local-stock investigation.
					var supply:String=supply_dir+"/supply_"+str(players)+"_"+str(int(state.layout.seed))+".bin"
					if entry.is_empty() and FileAccess.file_exists(supply):
						entry=FileAccess.open_compressed(supply,FileAccess.READ,FileAccess.COMPRESSION_GZIP).get_var(false)
					if not entry.is_empty() and accept(entry,center):continue
					var candidate_started:int=Time.get_ticks_msec()
					for attempt:int in 16:
						var remaining:int=CANDIDATE_MS-(Time.get_ticks_msec()-candidate_started)
						if remaining<=0:
							defer_candidate(state,center,entry,"candidate_budget_exhausted",draft_path);break
						var multiplier:int=1<<mini(3,int(entry.get("optimization_attempts",0)))
						var budget:int=mini(180000,maxi(1,remaining/multiplier))
						active_job={"players":players,"center":center,"seed":int(state.layout.seed),"attempt":attempt,"budget_ms":mini(1800000,budget*multiplier),"started_unix":Time.get_unix_time_from_system(),"score":Prepared.Strict.Rules.score(entry.schematic) if entry.has("schematic") else []}
						progress(active_job)
						var result:Dictionary=Builder.build(state,entry,budget,cancelled,epoch,true)
						entry=result.get("entry",result.get("draft",{}))
						if not entry.is_empty():
							var file:=FileAccess.open_compressed(draft_path,FileAccess.WRITE,FileAccess.COMPRESSION_GZIP)
							assert(file!=null);file.store_var(entry,false);file.close()
						if cancelled():quit();return
						if result.get("ready",false) and accept(entry,center):
							DirAccess.remove_absolute(draft_path);break
						if entry.is_empty():
							defer_candidate(state,center,entry,String(result.get("error","construction_failed")),draft_path);break
						if attempt==15:
							defer_candidate(state,center,entry,"optimisation_not_settled",draft_path)
	if player_filter:
		assert(records.size()==(QUOTA if center_filter!="" else 4*QUOTA));progress();quit();return
	assert(records.size()==TOTAL)
	# Replace the legacy sealed starters with genuinely re-certified entries.
	var starters_out:Array=[]
	for players:int in [2,4]:
		var row:Dictionary=records.filter(func(item):return int(item.players)==players)[0]
		starters_out.append(JSON.parse_string(FileAccess.get_file_as_string(output+"/"+row.file)))
	var bootstrap_path:String=ProjectSettings.globalize_path("res://data/board/prepared_stock_bootstrap.json")
	save_json(bootstrap_path,{"format":1,"geometry_signature":signature,"entries":starters_out})
	var manifest_path:String=ProjectSettings.globalize_path("res://data/board/prepared_manifest4.json")
	var geometry_manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	geometry_manifest.files["engine/godot/data/board/prepared_stock_bootstrap.json"]=FileAccess.get_sha256(bootstrap_path)
	save_json(manifest_path,geometry_manifest)
	var targets:Dictionary={}
	for row:Dictionary in records:
		var group:String=str(int(row.players))+"/"+String(row.center);targets[group]=int(targets.get(group,0))+1
	save_json(output+"/manifest.json",{"format":1,"complete":true,"geometry_signature":signature,"group_targets":targets,"entries":records})
	var html:String="<!doctype html><meta charset=utf-8><title>Банк досок — 8</title><style>body{background:#101018;color:#eee;font:16px sans-serif}img{width:100%;image-rendering:pixelated}article{max-width:1320px;margin:32px auto;border-top:1px solid #888}h1,p{text-align:center}</style><h1>8 досок на утверждение</h1><p>По 1 A1, A2, A3, A9 для 4 и 2 игроков. Все геометрические проверки пройдены. Оптимизация завершена в рамках текущих операций; глобальный математический минимум не заявляется.</p>"
	for row:Dictionary in records:
		var entry:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(output+"/"+row.file))
		var image:Image=SchematicPainter.paint(entry.schematic)
		html+="<article><h2>%s игрока · %s · seed %s</h2><p>Повороты: %s · длина: %s</p><img loading='lazy' src='data:image/png;base64,%s'></article>"%[row.players,row.center,row.seed,row.score[3],row.score[4],Marshalls.raw_to_base64(image.save_png_to_buffer())]
	var report:=FileAccess.open(work_dir+"/review.html",FileAccess.WRITE);report.store_string(html);report.close()
	progress();print("BANK COMPLETE ",TOTAL,"/",TOTAL,"; awaiting owner approval; no server publication");quit()
