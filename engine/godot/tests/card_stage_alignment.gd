extends SceneTree

## Shared source-card level, entrance/slide sequencing and rapid-play replacement.
## Run with --headless --script res://tests/card_stage_alignment.gd.
var passed := 0
var failed := 0
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, message: String) -> void:
	if ok: passed+=1
	else: failed+=1;push_error(message)
func _run() -> void:
	var screen:=GameScreen.new(7,[],GameScreen.player_ids_for(2),GameSetup.MODE_STANDARD)
	root.add_child(screen);current_scene=screen
	for _i in 10:await process_frame
	var cid: String=screen.server.state.players[screen.server.state.current_player()].deck.hand[0]
	var stage_y:=screen._hs_play.play_bottom.y
	for kind in ["target_site","target_player","choose_option"]:
		for other in [false,true]:
			var view: Dictionary=screen._view.duplicate(true)
			var decider: String=screen.server.state.turn_order[1] if other else screen.viewer_id
			view["pending_decision"]={"player_id":decider,"source_card":cid,"choice_type":kind,"prompt":"Choose an option","legal_options":[0,1],"option_labels":["Gain Power","Gain Influence"]}
			screen._decision_dialog.update_from_view(view,screen.viewer_id)
			for _i in 8:await process_frame
			var card:=screen._decision_dialog.source_card()
			check(card!=null and absf(card.get_global_rect().end.y-stage_y)<0.01,"Dialog source shares stage: %s other=%s"%[kind,other])
			check(card.get_global_rect().size==CardView.MINI_SIZE,"Source card retains miniature size")
	for kind in ["explore","lamia"]:
		screen._piles_window.show_decision({"tag":kind,"player_id":screen.viewer_id,"source_card":cid,"data":{"cards":[cid],"step":"split"}},screen.viewer_id)
		for _i in 8:await process_frame
		var source:=screen._piles_window.source_card()
		check(source!=null and absf(source.get_global_rect().end.y-stage_y)<0.01,"Pile dialog source shares stage: "+kind)
	var long_view: Dictionary=screen._view.duplicate(true)
	long_view["pending_decision"]={"player_id":screen.viewer_id,"source_card":cid,"choice_type":"target_site","prompt":"A long question. ".repeat(60),"legal_options":[0]}
	screen._decision_dialog.update_from_view(long_view,screen.viewer_id)
	for _i in 10:await process_frame
	check(absf(screen._decision_dialog.source_card().get_global_rect().end.y-stage_y)<0.01,"Long scrolling prompt keeps source card aligned")
	screen._decision_dialog._strip_scroll.scroll_vertical=40
	for _i in 4:await process_frame
	check(absf(screen._decision_dialog.source_card().get_global_rect().end.y-stage_y)<0.01,"Scrolling the prompt does not move source card")
	var flight:=screen._launch_play(cid,Rect2(),CardView.mini_texture(cid),false)
	var start:=flight.get_global_rect()
	flight._motion.custom_step(1.0)
	check(start.size==Vector2(9,13) and start.end.distance_to(flight.get_global_rect().end)<1.0,"Appearance grows from stage corner")
	check(absf(flight.get_global_rect().end.y-stage_y)<0.01,"Ordinary played card shares dialog level")
	# Fast play: a question replaces a previous card even during its exit.
	var slot:=screen._feed.add_played(screen.viewer_id,cid)
	flight.park_at(slot,screen._feed)
	flight.depart()
	var question_view: Dictionary=screen._view.duplicate(true)
	question_view["pending_decision"]={"player_id":screen.viewer_id,"source_card":"49617","choice_type":"target_site","prompt":"Choose a site","legal_options":[0]}
	screen._show_decision(question_view)
	check(flight.is_queued_for_deletion() and not flight.visible,"Question immediately clears an ordinary card that is still exiting")
	check(slot.modulate.a==1.0,"Replacing a play restores its recap thumbnail")
	for _i in 8:await process_frame
	# Exercise both ordinary entrance and an already revealed unique card.
	for revealed in [false,true]:
		var source:=screen._decision_dialog.source_card()
		var stage:=Rect2(Vector2(screen._hs_play.play_bottom.x-29,stage_y-84),CardView.MINI_SIZE)
		var mover:=screen._launch_play("49617",stage if revealed else Rect2(),HsPlay.face_of("49617"),revealed)
		mover.dock_to(screen._play_choice_card.bind("49617"),screen.viewer_id)
		if revealed:
			mover._process(0.001) # First settled layout frame before the slide.
		if not revealed:
			check(mover._arriving and source.modulate.a==0.0,"Ordinary dialog card completes the common entrance before sliding")
			mover._process(0.15)
			check(mover._dock_time==0.0 and mover.visible,"Docking waits for the entrance instead of interrupting it")
			mover._motion.custom_step(1.0)
		check(mover.get_global_rect().position.distance_to(stage.position)<1.0,"Dialog transition starts at the common play stage: unique=%s"%revealed)
		mover._process(0.10)
		check(absf(mover.get_global_rect().end.y-stage_y)<0.01,"Dialog card slides horizontally without an arc: unique=%s"%revealed)
		check(mover.global_position.x<stage.position.x and mover.global_position.x>source.global_position.x,"Dialog card moves left toward the source slot")
		mover._process(0.30)
		check(not mover.visible and source.modulate.a==1.0,"Only the dialog source remains after the slide")
		mover.finish_immediately()
		await process_frame
	var first:=screen._launch_play(cid,Rect2(),CardView.mini_texture(cid),false)
	var second:=screen._launch_play(cid,Rect2(),CardView.mini_texture(cid),false)
	check(first.is_queued_for_deletion() and not first.visible and second.visible,"Consecutive fast plays leave only the newest presentation")
	# Real result dispatch must choose the same two-part route, not just dock_to in isolation.
	var ordinary_view: Dictionary=screen._view.duplicate(true)
	var target_site: String=screen._board_panel._board["schematic"]["sites"].keys()[0]
	ordinary_view["pending_decision"]={"player_id":screen.viewer_id,"source_card":cid,"choice_type":"target_site","prompt":"Choose a site","legal_options":[target_site]}
	screen._apply_result(GameServer.Error.OK,[{"type":"play_card","player_id":screen.viewer_id,"card_id":cid}],ordinary_view)
	var dispatched:=screen._played_flight
	check(dispatched!=second and second.is_queued_for_deletion() and not second.visible,"A real play result replaces the preceding ordinary card")
	check(dispatched.is_docking() and dispatched._arriving,"A real dialog result waits for the ordinary entrance")
	for _i in 8:await process_frame
	dispatched._motion.custom_step(1.0)
	dispatched._process(0.10)
	check(absf(dispatched.get_global_rect().end.y-stage_y)<0.01,"A real dialog result slides along the shared level")
	dispatched._process(0.30)
	check(not dispatched.visible and screen._decision_dialog.source_card().modulate.a==1.0,"A real dialog result leaves one visible source card")
	check(screen._board_panel.clip_contents,"Board has a hard clipping rectangle")
	check(screen._board_panel.get_global_rect().end.y<stage_y,"Board clip stays above card stage")
	screen.queue_free();await process_frame
	print("card stage alignment: passed %d, failed %d"%[passed,failed])
	quit(1 if failed else 0)
