extends "res://tests/ui_shot.gd"

## Deterministic footage recorder. Uses the actual game UI and resolver.
## All settings/profile writes are redirected to the trailer workspace.
var _duration := 8.0
var _kind := ""
var _menu: SetupScreen
var _loot: LootBoxReveal
var _cards: Array[CardView] = []

func _initialize() -> void:
	PlayerProfile.path_override = "user://trailer_profile.cfg"
	var settings := load("res://scenes/game_settings.gd")
	settings.path_override = "user://trailer_settings.cfg"
	settings.set_value("window_mode", "window")
	settings.set_value("language", "en")
	_kind = _arg("kind", "")
	_duration = float(_arg("duration", "8"))
	HsPlay.fixed_dt = 1.0 / 30.0
	if _kind in ["replay", "graphs"]:
		_build_replay()
	elif _kind == "cards":
		var bg := ColorRect.new()
		bg.color = Color("100b1b")
		bg.size = Vector2(960, 540)
		root.add_child(bg)
		var names: Array[String] = ["50004", "50104", "48426", "48535"]
		for i in names.size():
			var card := CardView.new(names[i], 176, 254)
			card.position = Vector2(80 + i * 202, 120)
			card.size = Vector2(176, 254)
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if i == 1: card.set_skin("gilded")
			root.add_child(card)
			_cards.append(card)
	elif _kind in ["newera", "bots"]:
		var ids := GameScreen.player_ids_for(4)
		var mode := "newera:ionia,void" if _kind == "newera" else GameSetup.MODE_RANDOM_4
		_screen = GameScreen.new(7, [], ids, mode)
		root.add_child(_screen)
		_seed_board()
	elif _kind in ["online", "modes", "collection", "loot", "leaderboard", "friends", "tutorial"]:
		_menu = SetupScreen.new(SetupScreen.PAGE_HOTSEAT)
		root.add_child(_menu)
		_show_menu.call_deferred()
	else:
		super._initialize()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(960, 540))
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Music.set_mood("turn")
	# The editor may have muted audio in a previous session; footage uses a fixed mix.
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, 0.0)
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0: AudioServer.set_bus_mute(music_bus, true)

func _build_replay() -> void:
	var ids := GameScreen.player_ids_for(4)
	var live := GameServer.new(GameSetup.new_game(ids, 4711, [], false, true, true, GameSetup.MODE_RANDOM_4))
	var log: Array = []
	for i in 320:
		if live.state.game_over: break
		var pid := live.resolver.pending.player_id if live.resolver.is_waiting() else live.state.current_player()
		var intent := BotPlayer.next_intent(live, pid)
		var result := live.apply_intent(intent)
		if int(result["error"]) == GameServer.Error.OK:
			log.append(intent.to_dict())
	var header := ReplayBook.header_for(live.state, ids, 4711, GameSetup.MODE_RANDOM_4, live.with_mulligan, {}, "red", "TRAILER", log)
	var replay: Dictionary = JSON.parse_string(JSON.stringify({"header": header, "intents": log}))
	_screen = GameScreen.new(4711, [], ids, GameSetup.MODE_RANDOM_4, {"replay": replay})
	root.add_child(_screen)
	_screen.replay_bar.seek(mini(180, log.size()))
	if _kind == "graphs":
		_screen.open_stats.call_deferred()
	else:
		_screen.replay_bar.speed = 4.0
		_screen.replay_bar.toggle_play()

func _seed_board() -> void:
	var st := _screen.server.state
	var guard := 0
	while _screen.server.resolver.is_waiting() and guard < 30:
		guard += 1
		var pd: PendingDecision = _screen.server.resolver.pending
		_screen.send(Intent.make_decision(pd.player_id, pd.legal_options[0]))
	var n := 0
	for slot in st.troops:
		if String(st.troops[slot]) == "" and n % 3 != 0:
			st.troops[slot] = st.turn_order[(n / 7) % st.turn_order.size()]
		n += 1
	_screen.refresh(StateView.for_player_with_pending(st, _screen.viewer_id, _screen.server.resolver.pending))
	_screen._turn_banner.hide()

func _show_menu() -> void:
	for i in 8: await process_frame
	match _kind:
		"online": _menu.show_page(SetupScreen.PAGE_ONLINE)
		"leaderboard": _menu.show_page(SetupScreen.PAGE_LEADERBOARD)
		"friends": _menu.show_page(SetupScreen.PAGE_FRIENDS)
		"tutorial": _menu.show_page(SetupScreen.PAGE_HOW_TO_PLAY)
		"modes":
			_menu.show_page(SetupScreen.PAGE_HOTSEAT)
			_menu._select_mode(GameSetup.MODE_NEW_ERA)
		"collection", "loot":
			SkinCollection.grant({"dust": 2400})
			_menu.show_page(SetupScreen.PAGE_PROFILE)
			var profile := _menu._tabs[SetupScreen.PAGE_PROFILE] as ProfileScreen
			for i in 4: await process_frame
			profile._show_tab("COLLECTION")
			profile._collection.show_faction("dragons")
			profile._collection.select("48426")
			if _kind == "loot":
				_loot = LootBoxReveal.new()
				root.add_child(_loot)
				var rewards: Array[Dictionary] = [{"tier": "legendary", "shader": "", "art": "48403_2", "duplicate": false, "dust": 0}]
				_loot.setup(rewards, 2, "48310")

func _process(_delta: float) -> bool:
	_frame += 1
	HsPlay.fixed_dt = 1.0 / 30.0
	for i in _cards.size():
		_cards[i].position.y = 120 + sin(float(_frame) / 40.0 + i * 0.8) * 6.0
	if _scenario not in ["alt_preview", "chat_wheel"]: _fake_hover()
	if _frame % 15 == 0:
		for node in root.find_children("*", "Button", true, false):
			if node.text == "2V2": node.hide()
	if is_instance_valid(_screen):
		if _scenario == "chat_wheel" and _frame == 45:
			_screen.set_process(false)
			var at := _screen._board_area.get_global_rect().get_center()
			_screen._wheel.open(at, PlayerProfile.load_phrases(), BoardPanel.PLAYER_COLORS["red"])
			_screen._wheel.set_process(false)
			_screen._wheel.point_at(_screen._wheel.centre() + Vector2(0, 30))
			_screen.show_phrase("blue", "Good luck, have fun!")
		if _frame > 45: _screen._turn_banner.hide()
		if _scenario == "control" and _frame == 35: _seed_board()
		if _scenario == "capture" and _frame == 55: _run_capture()
		if _scenario == "kill" and _frame == 55: _run_kill()
		if _scenario == "deploy" and _frame == 55: _run_deploy()
		if _answer_hs and _frame % 15 == 0 and not _screen._hs_play.is_busy() and _screen._hs_pending.is_empty() and _screen.server.resolver.is_waiting():
			var pd: PendingDecision = _screen.server.resolver.pending
			_screen.send(Intent.make_decision(pd.player_id, pd.legal_options[0]))
		if _kind == "bots" and _frame % 22 == 0 and not _screen._hs_play.is_busy():
			var pid := _screen.server.state.current_player()
			_screen.send(BotPlayer.next_intent(_screen.server, pid))
	if _frame >= int(_duration * 30):
		print("TRAILER_CAPTURE_OK frames=", _frame, " kind=", _kind, " scenario=", _scenario)
		return true
	return false
