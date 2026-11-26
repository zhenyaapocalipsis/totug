extends SceneTree

## Source canvas edges must remain outside the screen after stage movement/shake.
func _initialize() -> void:
	var failed := 0
	var passed := 0
	var path := ProjectSettings.globalize_path("res://").path_join("../../hs_unity/data/fx_canvas_audit_20261127.json").simplify_path()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for row: Dictionary in manifest["effects"]:
		var frames := HsPlay._Frames.new(row["effect"])
		var offset := Vector2(row["offset"][0],row["offset"][1])
		var margin := float(row["max_shake"]) + 1.0
		var shifted := Rect2(frames.canvas.position+offset,frames.canvas.size).grow(-margin)
		var texture := frames.texture("f",0)
		if not shifted.encloses(Rect2(Vector2.ZERO,HsPlay.DESIGN)):
			failed += 1;push_error("Exposed canvas: "+row["effect"])
		else: passed += 1
		if Vector2(texture.get_size())*2.0 != frames.canvas.size:
			failed += 1;push_error("Texture/canvas scale changed: "+row["effect"])
		else: passed += 1
		if frames.count != int(row["frames"]) or frames.under.size() != int(row["under_frames"]):
			failed += 1;push_error("Track timing changed: "+row["effect"])
		else: passed += 1
	# Unpadded older metadata must retain the original 960x540 projection.
	var old := HsPlay._Frames.new("kelthuzad")
	if old.canvas == Rect2(Vector2.ZERO,HsPlay.DESIGN): passed += 1
	else: failed += 1;push_error("Legacy canvas changed")
	print("fx canvas bounds: passed %d, failed %d" % [passed,failed])
	quit(1 if failed else 0)
