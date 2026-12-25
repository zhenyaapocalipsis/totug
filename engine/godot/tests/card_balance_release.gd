extends SceneTree

var passed := 0
var failed := 0

func check(ok: bool, message: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		printerr("CARD BALANCE FAIL: ", message)

func _initialize() -> void:
	check(NetSession.PROTOCOL == 55, "online menu transport protocol")
	for version in range(49, 54):
		check(not ReplayBook.same_rules(version), "old replay rules rejected")
	check(ReplayBook.same_rules(54), "current replay rules supported")
	var names := GameSetup.available_half_decks()
	check(names.size() == 18, "all half-decks included")
	for name: String in names:
		var cards := GameSetup.expand_half_deck(name)
		check(cards.size() == 40, name + " total")
		for aspect in ["MALICE", "GUILE", "AMBITION", "CONQUEST"]:
			check(cards.filter(func(cid): return CardLibrary.card_aspect(cid) == aspect).size() == 10, name + " " + aspect)
	var aspects := {"49003":"AMBITION", "49017":"CONQUEST", "49117":"GUILE", "49118":"CONQUEST", "49119":"CONQUEST", "49207":"CONQUEST", "49210":"GUILE", "49215":"GUILE", "49518":"GUILE", "49522":"GUILE", "49617":"GUILE", "49618":"AMBITION", "49620":"AMBITION", "49803":"GUILE", "49805":"GUILE", "49806":"CONQUEST", "49900":"GUILE", "49901":"GUILE", "49913":"GUILE", "49917":"GUILE", "49918":"MALICE", "50003":"MALICE", "50012":"AMBITION", "50115":"GUILE", "50117":"GUILE"}
	for cid: String in aspects:
		check(CardLibrary.card_aspect(cid) == aspects[cid], "reviewed aspect " + cid)
	for pair in [["ionia","49805",2],["ionia","49813",4],["bandle","49915",2],["bandle","49917",2],["bandle","49916",4],["bandle","49919",4],["ixtal","50111",4],["ixtal","50112",2]]:
		check(int(GameSetup.half_deck_copies(pair[0])[pair[1]]) == pair[2], "reviewed copies " + pair[1])
	var dir := "user://card_balance_release/saves/"
	GameJournal.save("OLD", {"protocol":53}, [], dir)
	GameJournal.save("UNVERSIONED", {}, [], dir)
	var net := NetSession.new()
	net.saves_dir = dir
	net._load_saved_rooms()
	check(net.rooms.is_empty(), "old journals never reconstructed with new rules")
	check(GameJournal.list_codes(dir).size() == 2, "old journals retained")
	var ids: Array[String] = ["red","blue","green","purple"]
	var room := GameRoom.new("CURRENT", 4, GameSetup.MODE_RANDOM_4)
	room.ids = ids
	room.game_seed = 4711
	room.board_seed = 1257878398
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/board/fixed_bank/4_1257878398.json"))
	room.cached_board = {"schematic": bank.schematic}
	room.server = GameServer.new(GameSetup.new_game(ids, room.game_seed, [], false, true, true, room.mode, false, [], [], [], room.board_seed))
	net._save_room(room)
	check(int(GameJournal.load_game("CURRENT", dir).header.protocol) == 55, "new journals record protocol")
	net._load_saved_rooms()
	check(net.rooms.has("CURRENT"), "current journals restored")
	net.free()
	for code in ["OLD","UNVERSIONED","CURRENT"]: GameJournal.erase(code, dir)
	print("CARD BALANCE RELEASE passed=",passed," failed=",failed)
	quit(1 if failed else 0)
