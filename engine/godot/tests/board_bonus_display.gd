extends SceneTree

const Layout = preload("res://scenes/ui/board_bonus_layout.gd")
var failed := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if OS.get_cmdline_user_args().has("--render"):
		root.size = Vector2i(1282, 628)
		await create_timer(0.3).timeout
	var directory := "res://data/board/fixed_bank/"
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory + "manifest.json"))
	for row: Dictionary in manifest.entries:
		var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory + String(row.file)))
		var drawing: Dictionary = entry.schematic
		var before := JSON.stringify(drawing)
		var panel := BoardPanel.new()
		root.add_child(panel)
		panel.size = Vector2(1282, 628)
		panel.update_from_view({}, "red", {"schematic": drawing})
		var plate := panel._a2_plate()
		check(plate.has_area() == (row.center == "A2"), "legend presence: " + row.file)
		if row.center == "A2":
			check(plate.size == BoardSchematic.A2_LEGEND, "full legend size")
			check(Layout.clear(plate, [], drawing.traces), "legend clears roads")
			for site: Dictionary in drawing.sites.values():
				var r: Array = site.rect
				check(not plate.intersects(Rect2(r[0], r[1], r[2], r[3]).grow(2)), "legend clears city")
			for at: Array in drawing.rings.values():
				check(not plate.intersects(Rect2(Vector2(at[0], at[1]) - Vector2(8, 8), Vector2(17, 17))), "legend clears troop ring")
			check(panel._a2_rect().encloses(plate), "legend inside dashed region")
			print("A2 ", int(row.players), " players: ", plate)
		check(JSON.stringify(drawing) == before, "display must not mutate bank geometry")
		if OS.get_cmdline_user_args().has("--render"):
			root.size = Vector2i(1282, 628)
			panel._ensure_view()
			panel._zoom = 2.0
			panel.queue_redraw()
			for frame in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			for site: Dictionary in drawing.sites.values():
				if not site.get("marker", false):
					continue
				var at: Array = site.icons_at
				var glyph := PixelFontSmall.glyph(str(int(site.marker_vp)))
				var origin := panel._to_screen(Vector2(at[0], at[1]) + Vector2(6, 6))
				for y in glyph.size():
					for x in String(glyph[y]).length():
						if glyph[y][x] == "1":
							var pixel := Vector2i((origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * panel._zoom).floor())
							check(image.get_pixelv(pixel).is_equal_approx(SchematicPainter.INK), "visible crown VP pixel: " + row.file)
			if row.center == "A2":
				image.save_png("res://board_bonus_%d.png" % int(row.players))
		if row.center == "A2":
			panel.update_from_view({"removed_hexes": ["a"]}, "red", panel._board)
			check(not panel._a2_plate().has_area(), "removed A2 hides legend")
		panel.free()
	print("board bonuses: 8 boards checked, failed: ", failed)
	quit(0 if failed == 0 else 1)
