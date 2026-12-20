@tool
extends EditorPlugin

var exporter:EditorExportPlugin

func _enter_tree():
	exporter=SourceProvenance.new()
	add_export_plugin(exporter)

func _exit_tree():
	remove_export_plugin(exporter)

class SourceProvenance extends EditorExportPlugin:
	func _get_name()->String:return "BoardSourceProvenance"

	func _export_begin(_features:PackedStringArray,_debug:bool,_path:String,_flags:int):
		# The server uses an official editor-capable engine. Its existing
		# parent-router checksum must read the genuine source, not a GDC
		# remap or a substituted expected digest. ResourceLoader still uses
		# the normally exported compiled script; FileAccess reads these bytes.
		var source:String="res://core/map/board_frame_router.gd"
		add_file(source,FileAccess.get_file_as_bytes(source),false)
