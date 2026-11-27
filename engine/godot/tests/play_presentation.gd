extends SceneTree

## Integration check: visible resource glyphs, card stages and real SFX dispatch.
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	print("  ", "ok " if ok else "FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var sound := Sfx.new()
	root.add_child(sound)
	var screen := GameScreen.new(7, [], GameScreen.player_ids_for(2), GameSetup.MODE_STANDARD)
	root.add_child(screen)
	current_scene = screen
	for _i in 20: await process_frame
	var guard := 0
	while screen.server.resolver.is_waiting() and guard < 30:
		guard += 1
		var pending: PendingDecision = screen.server.resolver.pending
		screen.send(Intent.make_decision(pending.player_id, pending.legal_options[0]))
	for window_size: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 900)]:
		DisplayServer.window_set_size(window_size)
		for _i in 20: await process_frame
		check(DisplayServer.window_get_size() == window_size, "Window resized to %s" % window_size)
		screen._layout()
		screen._turn_banner.hide()
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		var screenshot := root.get_texture().get_image()
		if window_size.x == 960:
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--out="): screenshot.save_png(arg.substr(6))
			print("COUNTER: ", screen._res_power.text, " visible=", screen._res_power.is_visible_in_tree(), " rect=", screen._res_power.get_global_rect(), " color=", screen._res_power.get_theme_color("font_color"))
		var rect := screen._res_power.get_global_rect()
		var render_scale := Vector2(screenshot.get_size()) / screen.size
		rect = Rect2(rect.position * render_scale, rect.size * render_scale)
		var ink_top := screenshot.get_height()
		var ink_bottom := -1
		for y in range(maxi(0, int(rect.position.y) - 6), mini(screenshot.get_height(), int(rect.end.y) + 2)):
			for x in range(maxi(0, int(rect.position.x)), mini(screenshot.get_width(), int(rect.end.x))):
				var c := screenshot.get_pixel(x, y)
				var target := GameScreen.POWER_COLOR
				if absf(c.r - target.r) < 0.02 and absf(c.g - target.g) < 0.02 and absf(c.b - target.b) < 0.02:
					ink_top = mini(ink_top, y)
					ink_bottom = maxi(ink_bottom, y + 1)
		check(ink_bottom >= 0, "Resource glyphs rendered at %s" % window_size)
		var ink_y0 := float(ink_top) / render_scale.y
		var ink_y1 := float(ink_bottom) / render_scale.y
		var hand_top := INF
		for card in screen._hand_panel.find_children("*", "CardView", true, false):
			if card.visible: hand_top = minf(hand_top, card.get_global_rect().position.y)
		var mover: String = screen.server.state.current_player()
		var cid := String(screen.server.state.players[mover].deck.hand[0])
		var face := CardView.mini_texture(cid)
		var flight := screen._launch_play(cid, Rect2(), face, false)
		var appearance := flight.get_global_rect()
		flight._motion.custom_step(1.0)
		check(appearance.size == Vector2(9,13) and appearance.end.distance_to(flight.get_global_rect().end) <= 1.0,
			"Opponent card grows at the played-card stage")
		if window_size.x == 960:
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--out="): root.get_texture().get_image().save_png(arg.substr(6))
		var bottom := flight.get_global_rect().end.y
		print("  gaps: above=", ink_y0 - bottom, " below=", hand_top - ink_y1)
		check(absf((ink_y0 - bottom) - (hand_top - ink_y1)) <= 1.0, "Visible gaps above and below counters match")
		screen._decision_dialog._place(true)
		check(absf(screen._decision_dialog.get_global_rect().end.y - bottom) <= 1.0, "Dialog bottom matches card stage")
		check(absf(screen._piles_window._frame.get_global_rect().end.y - bottom) <= 1.0, "Pile choice shares card stage")
		for unique_id: String in ["49617", "49718", "50004", "48426"]:
			var fx := HsPlay.new()
			fx.size = screen._hs_play.size
			fx.play_bottom = screen._hs_play.play_bottom
			root.add_child(fx)
			fx.play(unique_id, HsPlay.face_of(unique_id), false, true)
			fx.set_process(false)
			fx._place_main()
			check(absf(fx._card_rect().end.y - bottom) <= 1.0, "%s shares ordinary card stage" % unique_id)
			var baked_center := Vector2(fx._script["card"]["center"])
			check((baked_center + fx._main.offset).distance_to(fx._card_rect().get_center() * HsPlay.DESIGN / fx.size) < 0.01, "Baked contour stays aligned with face")
			fx.queue_free()
		flight.queue_free()
		await process_frame
	for effect: String in ["overlorddrakuru", "baronessvashj", "archwitchwillow", "maruutstonebinder", "shudderblock"]:
		var host := HsPlay.new()
		root.add_child(host)
		var clip := HsPlay._Clip.new(host, effect, effect, false, true)
		clip.cues = HsPlay.SCRIPTS[effect]["cues"]
		var voice_index := sound._next
		clip.t = 0.0
		clip._cues()
		var voice := sound._voices[voice_index]
		check(sound._next != voice_index and voice.playing and voice.stream != null and voice.stream.get_length() > 1.0, "%s dispatches original audio" % effect)
		voice.stop()
		clip.free_layers()
		host.queue_free()
	screen.queue_free()
	await process_frame
	print("presentation: passed %d, failed %d" % [checks - failures, failures])
	quit(1 if failures else 0)
