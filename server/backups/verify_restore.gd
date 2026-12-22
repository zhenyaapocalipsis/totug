extends SceneTree

func _initialize() -> void:
	var directory := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--backup-root="): directory = arg.trim_prefix("--backup-root=")
	if directory == "" or not directory.contains("/.work-"):
		printerr("BACKUP RESTORE REFUSED: private temporary sandbox required")
		quit(1)
		return
	var data := directory.path_join("godot")
	var valid := true
	var books := 0
	for file: String in DirAccess.get_files_at(data):
		if file.ends_with(".json"):
			var content: Variant = JSON.parse_string(FileAccess.get_file_as_string(data.path_join(file)))
			if not content is Dictionary: valid = false
			books += 1
		elif file.ends_with(".cfg"):
			var cfg := ConfigFile.new()
			if cfg.load(data.path_join(file)) != OK: valid = false
	var replays := 0
	var saves := 0
	for folder: String in ["game_records", "replays", "bot_games"]:
		var path := data.path_join(folder) + "/"
		if not DirAccess.dir_exists_absolute(path): continue
		for file: String in DirAccess.get_files_at(path):
			if not file.ends_with(".replay") and not file.ends_with(".json"): continue
			var stream := FileAccess.open_compressed(path + file,FileAccess.READ,FileAccess.COMPRESSION_GZIP) if file.ends_with(".replay") else FileAccess.open(path + file,FileAccess.READ)
			var replay: Variant = JSON.parse_string(stream.get_as_text()) if stream != null else null
			if not replay is Dictionary or not replay.get("intents") is Array or not replay.get("header") is Dictionary:
				valid = false
			replays += 1
	var saved_files := DirAccess.get_files_at(data.path_join("saves")) if DirAccess.dir_exists_absolute(data.path_join("saves")) else PackedStringArray()
	for file: String in saved_files:
		if not file.ends_with(".json"): continue
		var game: Variant = JSON.parse_string(FileAccess.get_file_as_string(data.path_join("saves").path_join(file)))
		if not game is Dictionary or not game.get("intents") is Array or not game.get("header") is Dictionary:
			valid = false
		saves += 1
	print("BACKUP GAME RESTORE ","PASSED" if valid and books > 0 else "FAILED"," books=",books," replays=",replays," saves=",saves)
	quit(0 if valid and books > 0 else 1)
