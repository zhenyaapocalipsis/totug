extends SceneTree

var passed := 0
var failed := 0

func check(ok: bool, message: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		printerr("CARD BALANCE FAIL: ", message)

func _initialize() -> void:
	check(ReplayBook.RULES_PROTOCOL == 58, "owner-reviewed card rules protocol")
	for version in range(49, 58):
		check(not ReplayBook.same_rules(version), "old replay rules rejected")
	check(ReplayBook.same_rules(58), "current replay rules supported")
	var names := GameSetup.available_half_decks()
	check(names.size() == 18, "all half-decks included")
	for name: String in names:
		var cards := GameSetup.expand_half_deck(name)
		check(cards.size() == 40, name + " total")
		for aspect in ["MALICE", "GUILE", "AMBITION", "CONQUEST"]:
			check(cards.filter(func(cid): return CardLibrary.card_aspect(cid) == aspect).size() == 10, name + " " + aspect)
	var aspects := {"49003":"AMBITION","49017":"CONQUEST","49019":"GUILE","49116":"CONQUEST","49117":"GUILE","49118":"AMBITION","49119":"MALICE","49122":"MALICE","49207":"MALICE","49210":"AMBITION","49215":"GUILE","49515":"AMBITION","49518":"GUILE","49522":"AMBITION","49617":"GUILE","49618":"AMBITION","49620":"AMBITION","49635":"CONQUEST","49713":"MALICE","49716":"CONQUEST","49717":"GUILE","49803":"GUILE","49805":"GUILE","49806":"CONQUEST","49820":"AMBITION","49900":"GUILE","49901":"GUILE","49905":"CONQUEST","49909":"GUILE","49913":"AMBITION","49917":"GUILE","49918":"MALICE","50002":"MALICE","50003":"MALICE","50005":"GUILE","50007":"AMBITION","50012":"MALICE","50014":"CONQUEST","50101":"MALICE","50108":"GUILE","50115":"CONQUEST","50116":"AMBITION","50117":"MALICE","50120":"GUILE"}
	aspects.merge({
		"49103":"AMBITION", "49104":"AMBITION", "49105":"GUILE", "49107":"GUILE",
		"49108":"AMBITION", "49109":"MALICE", "49115":"AMBITION",
		"49201":"MALICE", "49202":"MALICE", "49204":"AMBITION", "49205":"GUILE",
		"49206":"CONQUEST", "49208":"AMBITION", "49209":"GUILE", "49219":"AMBITION",
	}, true)
	for cid: String in aspects:
		check(CardLibrary.card_aspect(cid) == aspects[cid], "reviewed aspect " + cid)
	for pair in [["ionia","49805",2],["ionia","49813",4],["bandle","49915",2],["bandle","49917",3],["bandle","49916",4],["bandle","49919",4],["ixtal","50111",2],["ixtal","50112",4],["celestial","49002",2],["celestial","49014",4],["shadow","49100",4],["shadow","49102",4],["shadow","49103",2],["shadow","49104",2],["shadow","49106",4],["shadow","49107",2],["piltover","49201",2],["piltover","49204",2],["piltover","49206",4],["piltover","49209",3],["noxus","49500",2],["noxus","49506",4],["noxus","49507",2],["noxus","49512",4],["freljord","49603",2],["freljord","49604",4],["shurima","49702",2],["shurima","49703",2],["shurima","49705",4],["ionia","49804",2],["ionia","49818",3],["bandle","49911",2],["bandle","49912",2],["bandle","49918",4],["void","50011",4],["void","50012",2],["void","50015",2],["void","50016",4],["ixtal","50110",2],["ixtal","50116",2],["ixtal","50118",4],["ixtal","50120",4]]:
		check(int(GameSetup.half_deck_copies(pair[0])[pair[1]]) == pair[2], "reviewed copies " + pair[1])
	for pair in [["shadow","49105",3],["shadow","49108",3],["shadow","49109",3],["shadow","49115",1],
		["piltover","49202",4],["piltover","49205",4],["piltover","49207",2],
		["piltover","49208",3],["piltover","49210",2],["piltover","49215",1],["piltover","49219",1]]:
		check(int(GameSetup.half_deck_copies(pair[0])[pair[1]]) == pair[2], "final reviewed copies " + pair[1])
	var dir := "user://card_balance_release/saves/"
	GameJournal.save("OLD", {"protocol":57}, [], dir)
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
	room.board_seed = 2026122007
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/board/fixed_bank/4_2026122007.json"))
	room.cached_board = {"schematic": bank.schematic}
	room.server = GameServer.new(GameSetup.new_game(ids, room.game_seed, [], false, true, true, room.mode, false, [], [], [], room.board_seed))
	net._save_room(room)
	check(int(GameJournal.load_game("CURRENT", dir).header.protocol) == NetSession.PROTOCOL, "new journals record protocol")
	net._load_saved_rooms()
	check(net.rooms.has("CURRENT"), "current journals restored")
	if net.rooms.has("CURRENT"):
		check(net.rooms["CURRENT"].cached_board.schematic.troop_diameter == 17, "continued room keeps the 17px drawing")
	net.free()
	for code in ["OLD","UNVERSIONED","CURRENT"]: GameJournal.erase(code, dir)
	print("CARD BALANCE RELEASE passed=",passed," failed=",failed)
	quit(1 if failed else 0)
