extends SceneTree

## Exercise the actual layout after moving the played-card/dialog stage.
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for pair in [[2,7],[2,42],[3,9],[4,7],[4,1795711946]]:
		var screen := GameScreen.new(pair[1],[],GameScreen.player_ids_for(pair[0]),GameSetup.MODE_STANDARD)
		root.add_child(screen)
		for _i in 4: await process_frame
		screen._layout()
		var panel := screen._board_panel
		panel._ensure_view()
		var drawing: Dictionary = panel._board["schematic"]
		var raster := SchematicPainter.paint(drawing,false,false)
		var visible := Rect2(Vector2.ZERO,panel.size)
		for site: Dictionary in drawing["sites"].values():
			var r: Array = site["rect"]
			var box := Rect2(roundf(r[0]),roundf(r[1]),roundf(r[2]),roundf(r[3]))
			var drawn := Rect2(panel._to_screen(box.position),box.size)
			check(visible.encloses(drawn),"%s %s: whole city frame survives clipping" % [pair,site["name"]])
			var last := Vector2i.ZERO
			for at: Array in site["slots"].values():
				var p := Vector2i(roundi(at[0]),roundi(at[1]))
				if p.y > last.y: last = p
			var circle_bottom := last.y + BoardSchematic.SLOT_R
			var frame_bottom := roundi(box.end.y)-1
			check(frame_bottom-circle_bottom-1 >= 1,"%s: at least one pixel below troops" % site["name"])
			var fill := SchematicPainter.MARKER_FILL if site.get("marker",false) else (SchematicPainter.BOX_DARK if site.get("starting",false) else SchematicPainter.BOX_LIGHT)
			check(raster.get_pixel(last.x,circle_bottom+1).is_equal_approx(fill),"%s: gap is painted in city fill" % site["name"])
		screen.queue_free()
		await process_frame
	print("board stage bounds: passed %d, failed %d" % [passed,failed])
	quit(1 if failed else 0)

func check(ok: bool,message: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		push_error(message)
