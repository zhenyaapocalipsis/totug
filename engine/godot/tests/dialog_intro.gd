extends SceneTree

## Regression: defer question text until docking and keep its source independent of text width.
var passed := 0
var failed := 0
var _out := ""


func _shot(label: String) -> void:
	if _out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
			DirAccess.make_dir_recursive_absolute(_out)
	var screen := GameScreen.new(7, [], GameScreen.player_ids_for(2), GameSetup.MODE_STANDARD)
	root.add_child(screen)
	current_scene = screen
	for _i in 10: await process_frame
	var cid: String = screen.server.state.players[screen.server.state.current_player()].deck.hand[0]
	var site: String = screen._board_panel._board["schematic"]["sites"].keys()[0]
	var expected := Vector2(screen._board_area.global_position.x + DecisionDialog.SOURCE_INSET,
		screen._hs_play.play_bottom.y - CardView.MINI_SIZE.y)
	var view: Dictionary = screen._view.duplicate(true)
	view["pending_decision"] = {"player_id":screen.viewer_id, "source_card":cid,
		"choice_type":"target_site", "prompt":"Choose a site", "legal_options":[site]}
	for revealed in [false, true]:
		var event := {"type":"play_card", "player_id":screen.viewer_id, "card_id":cid}
		if revealed:
			event["hs_started"] = true
			event["revealed_face"] = CardView.mini_texture(cid)
			event["play_from"] = Rect2(screen._hs_play.play_bottom - Vector2(29,84), CardView.MINI_SIZE)
		screen._apply_result(GameServer.Error.OK, [event], view)
		var flight := screen._played_flight
		flight.set_process(false)
		check(screen._decision_dialog.visible and screen._decision_dialog.modulate.a == 0.0,
			"Dialog is measured invisibly during the play entrance: revealed=%s" % revealed)
		check(screen._decision_intro_active(), "Question input waits for the card")
		for _i in 8: await process_frame
		if not revealed:
			flight._motion.custom_step(1.0)
		await _shot("%s-stage" % revealed)
		flight._process(0.001)
		flight._process(0.001)
		flight._process(0.10)
		check(screen._decision_dialog.modulate.a == 0.0, "Question text stays hidden throughout the slide")
		check(flight._dock_target.position.is_equal_approx(expected), "Slide uses the fixed left source position")
		await _shot("%s-sliding" % revealed)
		var before := flight.get_global_rect()
		# A different-width question arrives while the card is still sliding.
		view["pending_decision"]["prompt"] = "Choose a different site with a much longer description of the available target"
		screen.refresh(view)
		for _i in 8: await process_frame
		flight._process(0.04)
		check(flight.global_position.x <= before.position.x and flight.global_position.y == expected.y,
			"Text reflow does not reverse or bend the moving card")
		check(screen._decision_dialog.modulate.a == 0.0, "Refreshing the prompt cannot reveal it before docking")
		await _shot("%s-reflow" % revealed)
		flight._process(0.30)
		check(flight.is_docked() and not flight.visible, "Card finishes docking before the question opens")
		check(screen._decision_dialog.modulate.a == 1.0 and not screen._decision_intro_active(),
			"Question text and input become available after docking")
		await _shot("%s-open" % revealed)
		for prompt in ["Choose", "Choose a site. ".repeat(20), "Choose another site"]:
			view["pending_decision"]["prompt"] = prompt
			screen.refresh(view)
			for _i in 8:
				await process_frame
				if DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					check(screen._decision_dialog.source_card().global_position.is_equal_approx(expected),
						"Every rendered reflow frame keeps the source card still")
			check(screen._decision_dialog.source_card().global_position.is_equal_approx(expected),
				"Changing the question width leaves the source card still")
		flight.finish_immediately()
		await process_frame
	# The large option window, its Hide/Show strip and the pile window share that anchor.
	view["pending_decision"].merge({"choice_type":"choose_option", "prompt":"Choose one",
		"legal_options":[0,1], "option_labels":["Gain Power", "Gain Influence"]}, true)
	screen.refresh(view)
	for _i in 8: await process_frame
	check(screen._decision_dialog.source_card().global_position.is_equal_approx(expected), "Option dialog keeps the fixed source anchor")
	await _shot("options")
	screen._decision_dialog.toggle_cards()
	for _i in 8: await process_frame
	check(screen._decision_dialog.source_card().global_position.is_equal_approx(expected), "Hide/Show does not move the source card")
	screen._decision_dialog.toggle_cards()
	for _i in 8: await process_frame
	check(screen._decision_dialog.source_card().global_position.is_equal_approx(expected), "Restoring options does not move the source card")
	view["pending_decision"] = {"tag":"explore", "player_id":screen.viewer_id, "source_card":cid,
		"prompt":"Explore", "data":{"cards":[cid]}, "legal_options":["plan:"]}
	screen._apply_result(GameServer.Error.OK, [{"type":"play_card", "player_id":screen.viewer_id, "card_id":cid}], view)
	var pile_flight := screen._played_flight
	pile_flight.set_process(false)
	check(screen._piles_window.visible and screen._piles_window.modulate.a == 0.0, "Explore also waits for the source-card slide")
	for _i in 8: await process_frame
	pile_flight._motion.custom_step(1.0)
	pile_flight._process(0.001)
	pile_flight._process(0.001)
	pile_flight._process(0.30)
	check(pile_flight.is_docked() and screen._piles_window.modulate.a == 1.0, "Explore opens after docking")
	check(screen._piles_window.source_card().global_position.is_equal_approx(expected), "Explore uses the same fixed source anchor")
	screen.queue_free()
	await process_frame
	print("dialog intro: passed %d, failed %d" % [passed, failed])
	quit(1 if failed else 0)
