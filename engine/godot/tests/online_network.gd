extends SceneTree

const PORT := 7796
const DIR := "user://online_network/"
var checks := 0
var failures := 0
var branches := 0
var sessions: Array[NetSession] = []
var views := {}
var boards := {}

class DelayedAccounts extends Node:
	var account_id := "login-timing-fixture"
	var game_address := "127.0.0.1"
	var note := ""
	var key := ""
	var waiting := false
	func game_ticket() -> String:
		waiting = true
		await get_tree().create_timer(0.4).timeout
		waiting = false
		return key


func _initialize() -> void:
	PlayerProfile.path_override = DIR + "profile.cfg"
	NetSession.resume_path = DIR + "resume.cfg"
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ONLINE NETWORK FAIL: " + message)


func until(condition: Callable, message: String) -> bool:
	var end := Time.get_ticks_msec() + 15000
	while not condition.call() and Time.get_ticks_msec() < end:
		await process_frame
	var ok: bool = condition.call()
	check(ok, message)
	return ok


func session() -> NetSession:
	branches += 1
	var branch := Node.new()
	branch.name = "Online%d" % branches
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var net := NetSession.new()
	net.name = "Net"
	net.rating_key = "%032d" % branches
	net.profile = {"name": "Tyrant %d" % branches, "emblem": ""}
	net.saves_dir = DIR + "saves/"
	net.records_dir = DIR + "records/"
	net.replays_dir = DIR + "replays/"
	net.bug_outbox = DIR + "bugs/"
	branch.add_child(net)
	net.game_started.connect(func(_seat, board, view): views[net] = view; boards[net] = board)
	sessions.append(net)
	return net


func run() -> void:
	for code: String in GameJournal.list_codes(DIR + "saves/"):
		GameJournal.erase(code, DIR + "saves/")
	var server := session()
	server.accounts_per_ip = 30
	server.ratings = RatingBook.new(DIR + "ratings.json")
	check(server.serve(PORT, true, BoardStock.new(DIR + "unused_bank/")) == OK, "server starts")
	var ranked := session()
	var casual: Array[NetSession] = [session()]
	ranked.find_match("127.0.0.1", PORT, 4, false, "dragons")
	casual[0].find_match("127.0.0.1", PORT, 4, false, "dragons", true)
	if not await until(func(): return server.queued.size() == 2, "both queue requests arrive"):
		await finish(); return
	check(server.queues.get(4, []).size() == 1 and server.queues.get(104, []).size() == 1, "ranked and casual have separate queues")
	for i in 3:
		casual.append(session())
		casual.back().find_match("127.0.0.1", PORT, 4, false, "demons", true)
	if not await until(func(): return casual.all(func(p): return views.has(p)), "four-player casual match starts"):
		await finish(); return
	var room: GameRoom = server.rooms[casual[0].room_code]
	check(room.casual and not room.teams and room.matched, "casual room is an individual matchmaking game")
	check(room.banned.is_empty() and room.card_bans.is_empty() and not room.ban_phase, "server discards casual bans and skips ban phase")
	check(not views[casual[0]].clock.enabled, "client receives disabled clock")
	var screen := GameScreen.new(0, [], [], GameSetup.MODE_STANDARD,
		{"session": casual[0], "seat": casual[0].seat, "board": boards[casual[0]], "view": views[casual[0]]})
	root.add_child(screen)
	screen._time_left = 0.0
	screen._decision_left = 0.0
	var log_size := room.log.size()
	screen._process(10000.0)
	check(screen._timer_label.text == "--:--" and not screen._auto_answered and room.log.size() == log_size, "casual client never auto-answers or ends a turn on timeout")
	screen.queue_free()
	await process_frame
	check(server.queued.size() == 1 and not views.has(ranked), "ranked player remains in ranked queue")
	var before := room.clock_left
	room.tick_clock(10000.0)
	check(room.clock_left == before, "casual server clock does not tick")
	server._save_room(room)
	var saved := GameJournal.load_game(room.code, server.saves_dir)
	check(saved.header.get("casual", false), "casual mode is saved")
	var restored := GameRoom.restore(saved.header, saved.intents)
	check(restored.casual and not restored.timed_view("red").clock.enabled, "server restart retains casual mode")
	var legacy_header: Dictionary = saved.header.duplicate(true)
	legacy_header.protocol = 54
	legacy_header.erase("casual")
	var legacy := GameRoom.restore(legacy_header, saved.intents)
	check(not ReplayBook.same_rules(54) and not legacy.casual and legacy.timed_view("red").clock.enabled,
		"legacy ranked metadata is preserved, but old card rules are rejected")
	var returning: NetSession = casual.back()
	views.erase(returning)
	returning.close()
	await until(func(): return room.seats.size() == 3, "disconnect is observed")
	returning.enter_room("127.0.0.1", PORT, room.code)
	await until(func(): return views.has(returning), "casual client reconnects")
	check(not views.get(returning, {}).get("clock", {}).get("enabled", true), "reconnect retains disabled clock")
	var observer := session()
	observer.watch("127.0.0.1", PORT)
	await until(func(): return server.peer_account.size() >= 6, "menu presence is authenticated")
	observer.subscribe_world_chat()
	casual[0].subscribe_world_chat()
	await until(func(): return server._world_subscribers.size() == 2, "menu and game subscribe to the same world chat")
	observer.send_world_chat("Hello\n[b]tyrants[/b]")
	if not await until(func(): return casual[0].world_messages.size() == 1, "world message crosses room boundaries"):
		await finish(); return
	var message: Dictionary = casual[0].world_messages[0]
	check(message.name == observer.profile.name and message.text == "Hello [b]tyrants[/b]", "server uses authenticated name and cleans message controls")
	check(ranked.world_messages.is_empty(), "unsubscribed clients do not receive world traffic")
	var rejected := []
	observer.world_chat_rejected.connect(func(reason): rejected.append(reason))
	observer.send_world_chat("flood")
	await until(func(): return not rejected.is_empty(), "rapid duplicate send is rejected")
	check(server._world.messages.size() == 1, "rejected messages never enter history")
	if server._world.available():
		await until(func(): return casual[0].world_messages[0].translations.has("ru") and casual[0].world_messages[0].translations.has("en"), "server translates both client languages")
		check(casual[0].world_messages[0].translations.get("ru") == "Привет, тираны!", "translated response is delivered to clients")
	else:
		check(message.translations.is_empty() and not casual[0].world_translation_available, "unconfigured translation keeps original messages")
	var late := session()
	var accounts := DelayedAccounts.new()
	accounts.name = "Accounts"
	accounts.key = late.rating_key
	root.add_child(accounts)
	var arrived := [0]
	late.world_chat_received.connect(func(_messages, _available):
		if arrived[0] == 0: arrived[0] = Time.get_ticks_msec())
	var panel := preload("res://scenes/ui/world_chat_panel.gd").new(late)
	root.add_child(panel)
	var began := Time.get_ticks_msec()
	late.watch("127.0.0.1", PORT)
	await until(func(): return accounts.waiting, "account ticket is deliberately delayed")
	check(not late.is_connected_to_server(), "menu waits for credentials before sending authenticated requests")
	await until(func(): return late.world_messages.size() == 1, "late subscriber receives bounded recent history")
	check(arrived[0] > 0 and arrived[0] - began < 1500, "first login receives history immediately after credentials, without five-second retry")
	late.close()
	await process_frame
	arrived[0] = 0
	began = Time.get_ticks_msec()
	late.watch("127.0.0.1", PORT)
	await until(func(): return accounts.waiting, "reconnect obtains a fresh account ticket")
	check(not late.is_connected_to_server(), "reconnect resets credential readiness")
	await until(func(): return arrived[0] > 0, "reconnect refreshes cached chat history")
	check(arrived[0] - began < 1500, "reconnect also avoids five-second retry")
	panel.queue_free()
	accounts.queue_free()
	await process_frame
	var ratings_before := server.ratings.accounts.duplicate(true)
	var records_before := server.ratings.records.table.duplicate(true)
	room.server.state.game_over = true
	server._rate_room(room)
	check(server.ratings.accounts == ratings_before, "casual completion does not change ratings, rated wins or rated game counts")
	check(server.ratings.records.table == records_before, "casual completion does not set world records")
	await finish()


func finish() -> void:
	for net in sessions:
		for code: String in GameJournal.list_codes(net.saves_dir): GameJournal.erase(code, net.saves_dir)
		net.close()
	for net in sessions: net.get_parent().queue_free()
	await process_frame
	print("ONLINE NETWORK PASSED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
