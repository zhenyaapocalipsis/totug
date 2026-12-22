extends SceneTree

const Settings := preload("res://scenes/game_settings.gd")
const L10n := preload("res://scenes/localization.gd")
const PageText := preload("res://scenes/page_text.gd")
var failed := 0
var passed := 0

func _initialize() -> void:
	Settings.path_override = "user://replay_board_ui_settings.cfg"
	PlayerProfile.path_override = "user://replay_board_ui_profile.cfg"
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", message)

func check_captions(node: Node) -> void:
	if node is Label or node is Button:
		var font: Font = node.get_theme_font("font")
		var width := font.get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, node.get_theme_font_size("font_size")).x
		var padding: float = node.get_theme_stylebox("normal").get_minimum_size().x if node is Button else 0.0
		check(width + padding <= node.size.x, "caption fits (%s): %s" % [L10n.locale(), node.text])
	for child in node.get_children():
		check_captions(child)

func check_animation_layers(screen: GameScreen) -> void:
	var at := screen.replay_bar.position + Vector2(screen.replay_bar.size.x - 70, 9)
	for spy in [false, true]:
		var token: FlyingToken = screen._spy_token("green") if spy else screen._troop_token("green")
		token.texture = null
		token.colour = Color.MAGENTA
		screen._fly(token, at, at, 0, Callable(), Callable(), Callable())
		check(token.z_index > screen.replay_bar.z_index, "flying spy/troop is above replay controls")
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var pixel := screen.get_global_transform_with_canvas() * token.position
			var colour := root.get_texture().get_image().get_pixelv(Vector2i(pixel))
			check(colour.is_equal_approx(Color.MAGENTA), "flying spy/troop remains visible over the replay bar")
		token.free()
	for host: Control in [screen._hs_play._under_box, screen._hs_play._over_box, screen._showcase]:
		var overlay := ColorRect.new()
		overlay.color = Color.MAGENTA
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.position = at - host.get_global_position() + screen.get_global_position() - Vector2(4, 4)
		overlay.size = Vector2(8, 8)
		host.add_child(overlay)
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var pixel := screen.get_global_transform_with_canvas() * at
			var colour := root.get_texture().get_image().get_pixelv(Vector2i(pixel))
			check(colour.is_equal_approx(Color.MAGENTA), "fullscreen/card effect remains visible over the replay bar")
		overlay.free()

func _run() -> void:
	root.get_node("SharpScale").queue_free()
	await process_frame
	var ids := GameScreen.player_ids_for(4)
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/board/fixed_bank/4_1257878398.json"))
	var state := GameSetup.new_game(ids, 4711, [], false, true, true, GameSetup.MODE_RANDOM_4,
		false, [], [], [], int(bank.seed))
	var header := ReplayBook.header_for(state, ids, 4711, GameSetup.MODE_RANDOM_4, true, {}, "blue", "", [], bank.schematic)
	var dir := "user://replay_board_ui/"
	var file := ReplayBook.save(header, [], dir)
	var replay := ReplayBook.load_replay(file, dir)
	check(ReplayBook.same_version(replay), "current replay available")
	for version in [47, 48, NetSession.PROTOCOL + 1]:
		check(not ReplayBook.same_rules(version), "incompatible protocol rejected: %d" % version)
	var yesterday := replay.duplicate(true)
	yesterday.header.protocol = 49
	yesterday.header.erase("board_schematic")
	check(ReplayBook.same_version(yesterday), "protocol 49 remains available")
	check(JSON.stringify(ReplayBook.board_drawing(yesterday)) == JSON.stringify(bank.schematic), "protocol 49 loads its exact bank drawing")
	var legacy_screen := GameScreen.new(0, [], [], GameSetup.MODE_STANDARD, {"replay": yesterday})
	root.add_child(legacy_screen)
	check(legacy_screen._board_panel._schematic_on(), "protocol 49 displays the game board")
	check(legacy_screen.server.state.market.display == state.market.display, "protocol 49 preserves the original deal")
	legacy_screen.free()
	var missing := yesterday.duplicate(true)
	missing.header.board_seed = -1
	check(ReplayBook.board_drawing(missing).is_empty(), "missing bank entry is never replaced with another board")
	var screen := GameScreen.new(0, [], [], GameSetup.MODE_STANDARD, {"replay": replay})
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.theme = PixelTheme.theme()
	root.add_child(screen)
	var live := GameScreen.new(4711, [], ids, GameSetup.MODE_RANDOM_4, {}, [], false, false,
		{"state": StateCopy.copy_state(state), "board": StateView.board_snapshot(state, bank.schematic)})
	live.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.add_child(live)
	live.hide()
	for dimensions in [Vector2(960, 540), Vector2(1280, 720)]:
		screen.size = dimensions
		screen._layout()
		live.size = dimensions
		live._layout()
		screen._board_panel._ensure_view()
		live._board_panel._ensure_view()
		check(screen._board_panel.get_global_rect() == live._board_panel.get_global_rect(), "live and replay board viewport bounds match")
		check(screen._board_panel._screen_origin() == live._board_panel._screen_origin(), "live and replay drawing origins match")
		check(not screen._timer_label.visible and not screen._end_turn_area.visible, "turn controls hidden")
		check(screen.replay_bar.get_rect().end.y <= screen._board_area.position.y, "replay bar above board")
		check(screen._board_panel._schematic_on(), "schematic displayed")
		for language in ["en", "ru"]:
			L10n.set_locale(language)
			for caption in ["SETUP", "TURN 999/999", "END 999/999"]:
				PageText.bind(screen.replay_bar._turn_label, caption)
				for running in [false, true]:
					PageText.bind(screen.replay_bar._play, "PAUSE" if running else "PLAY")
					for i in 2: await process_frame
					screen._layout()
					check_captions(screen.replay_bar)
					check(screen.replay_bar.size.x <= screen._board_area.size.x, "panel stays within board column")
					check(screen.replay_bar.get_rect().end.y <= screen._board_area.position.y, "panel never overlaps board viewport")
			if dimensions == Vector2(960, 540) and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://../../engine/replay-layout-" + language + ".png")
	check(JSON.stringify(screen.board_data.schematic) == JSON.stringify(bank.schematic), "exact bank drawing survives disk roundtrip")
	screen.replay_bar.set_eye("green")
	screen.replay_bar.seek(0)
	check(JSON.stringify(screen.board_data.schematic) == JSON.stringify(bank.schematic), "seek and viewer changes preserve drawing")
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(960, 540))
		screen.size = Vector2(960, 540)
		screen._layout()
		for i in 4: await process_frame
		await check_animation_layers(screen)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../../engine/replay-fixes-ui.png")
	screen.free()
	live.free()
	ReplayBook.erase(file, dir)
	DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(Settings.path_override)
	print("replay board UI: passed ", passed, ", failed ", failed)
	quit(1 if failed else 0)
