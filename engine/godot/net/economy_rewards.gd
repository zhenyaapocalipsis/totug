extends RefCounted

## The game process alone writes this private durable outbox. The HTTPS
## service consumes each event transactionally with a unique match/recipient ID.
static func enqueue(directory: String, event: Dictionary) -> Error:
	var target := directory.path_join(String(event.id) + ".json")
	if FileAccess.file_exists(target): return OK
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if err != OK: return err
	var file := FileAccess.open(target + ".tmp",FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string(JSON.stringify(event))
	file.flush()
	err = file.get_error()
	file.close()
	if err != OK: return err
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(target + ".tmp"),ProjectSettings.globalize_path(target))
