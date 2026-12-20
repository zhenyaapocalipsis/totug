extends SceneTree
const Cities=preload("res://core/map/board_city_spacing.gd")
const Joint=preload("res://core/map/board_joint_compaction.gd")
const Geometry=preload("res://core/map/board_trace_geometry.gd")
func _initialize():
	var file:=ProjectSettings.globalize_path("res://../../tools/board/work/legacy/candidate_unverified_4_3.json")
	var candidate: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file));var original:=var_to_bytes(candidate)
	var started:=Time.get_ticks_msec();var diagnostics:={};var result:=Cities.try_joint_budgeted(candidate,started+4000,diagnostics)
	var report:={"complete":not result.is_empty(),"ms":Time.get_ticks_msec()-started,"source_sha256":FileAccess.get_sha256(file),"diagnostics":diagnostics,"input_unchanged":var_to_bytes(candidate)==original}
	if not result.is_empty():report["valid"]=Joint._valid(result) and Geometry.visible_strokes(result).issues.is_empty()
	print("JOINT CANDIDATE ",JSON.stringify(report));quit()
