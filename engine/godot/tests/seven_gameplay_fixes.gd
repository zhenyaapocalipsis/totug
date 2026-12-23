extends SceneTree

var passed := 0
var failed := 0

func check(ok: bool, message: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		push_error(message)

func make_state() -> GameState:
	var graph := MapGraph.new()
	graph.add_site("site", "Site", 1, "TEST")
	graph.add_slot("slot", "TEST", Vector2.ZERO, "site")
	graph.finalize()
	var state := GameState.new(graph, 11)
	state.add_player("red", [])
	state.add_player("blue", [])
	state.supplies = Supplies.standard(true, true)
	state.market = Market.build(["48340", "48343"] as Array[String], ["48340", "48343"] as Array[String], state.rng)
	return state

func _initialize() -> void:
	for kind in ["classic", "noxus", "azalin"]:
		var might_state := make_state()
		might_state.players.red.deck.hand.append(ShadowCards.OUTCAST)
		var might_resolver := EffectResolver.new()
		var effect: CardEffect = DevourCard.new("hand")
		if kind == "noxus": effect = NoxusCards.devour(["hand"], false)
		if kind == "azalin": effect = ShadowCards._HagDevour.new()
		might_resolver.apply(effect, "red", might_state)
		might_resolver.resume(might_state, ShadowCards.OUTCAST)
		check(NoxusCards.devours(might_state) == 1, "Outcast counts for Might: " + kind)
		var power: int = might_state.players.red.power
		might_resolver.apply(NoxusCards.Might.new(1, func(): return GainPower.new(3)), "red", might_state)
		check(might_state.players.red.power == power + 3, "Might bonus activates after Outcast: " + kind)
	for zone in ["hand", "discard"]:
		for cid in [ShadowCards.OUTCAST, "48340"]:
			var state := make_state()
			var d: Deck = state.players.red.deck
			if zone == "hand": d.hand.append(cid)
			else: d.discard_pile.append(cid)
			var r := EffectResolver.new()
			r.apply(CardLibrary.get_effect("49121"), "red", state)
			r.resume(state, zone + ":" + cid)
			check(state.players.red.power == (5 if cid == ShadowCards.OUTCAST else 4), "Azalin power from " + zone + ": " + cid)
			check(state.players.red.vp_tokens == 0, "Azalin grants Power, not VP tokens")
			check(not r.is_waiting(), "Azalin finishes with empty opponent hand")
			if cid == ShadowCards.OUTCAST:
				check(state.supplies.remaining(cid) == 31 and not state.devoured_pile.has(cid), "Outcast returns to supply while Azalin grants +2 Power")
	var state := make_state()
	var red: PlayerState = state.players.red
	red.deck.hand.assign([ShadowCards.OUTCAST, MercenaryCards.SYLGAR])
	var r := EffectResolver.new()
	TurnEngine.play_card(state, "red", ShadowCards.OUTCAST, r)
	r.resume(state, MercenaryCards.SYLGAR)
	check(red.vp_tokens == 1 and red.deck.hand.has(MercenaryCards.SYLGAR) and red.deck.discard_pile.is_empty(), "Sylgar stays in hand and grants VP when paying Outcast discard")
	check(not red.deck.played_pile.has(ShadowCards.OUTCAST) and state.supplies.remaining(ShadowCards.OUTCAST) == 31, "Outcast removal completes with Sylgar replacement")
	for source in ["this", "top_of_deck", "hand", "discard", "played_other"]:
		state = make_state()
		red = state.players.red
		red.deck.draw_pile.assign(["48340", "48343", "48344"])
		match source:
			"this", "played_other": red.deck.played_pile.append(ShadowCards.TWIG_BLIGHT)
			"top_of_deck": red.deck.draw_pile.append(ShadowCards.TWIG_BLIGHT)
			"hand": red.deck.hand.append(ShadowCards.TWIG_BLIGHT)
			"discard": red.deck.discard_pile.append(ShadowCards.TWIG_BLIGHT)
		var before := red.deck.hand.size()
		r = EffectResolver.new()
		r.apply(PromoteCard.new(source, ShadowCards.TWIG_BLIGHT if source == "this" else ""), "red", state)
		if r.is_waiting(): r.resume(state, ShadowCards.TWIG_BLIGHT)
		check(red.deck.inner_circle.is_empty() and state.supplies.remaining(ShadowCards.TWIG_BLIGHT) == 5, "Familiar returns to supply: " + source)
		check(red.deck.hand.size() == before + 2 - (1 if source == "hand" else 0), "Familiar draws two cards: " + source)
	state = make_state()
	red = state.players.red
	red.deck.draw_pile.assign(["48340", "48343", "48344"])
	var peek := IxtalCards._Peek.new("50100", "promote", "Top cards", Callable())
	peek._shown.append(ShadowCards.TWIG_BLIGHT)
	r = EffectResolver.new()
	peek._take(state, "red", ShadowCards.TWIG_BLIGHT, r)
	r.apply(SequenceEffect.new([]), "red", state)
	check(red.deck.inner_circle.is_empty() and red.deck.hand.size() == 2, "Top-card promotion also resolves Familiar replacement and draw")
	for mode in ["action", "effect", "market"]:
		state = make_state()
		state.players.blue.deck.hand.append(SiegeCards.BRUTE)
		state.spies["site"] = ["blue", "red"]
		state.players.red.power = 10
		r = EffectResolver.new()
		match mode:
			"action": check(Actions.return_enemy_spy(state, "red", "site", "blue"), "Spy action succeeds")
			"effect": ReturnTroopOrSpy._resolve_choice(state, "spy|site|blue", r, "red")
			"market":
				state.market_spies["0"] = {"owner": "blue", "card": state.market.display[0]}
				check(VoidCards.pay_market_spy(state, "red", 0), "Market spy payment succeeds")
		check(state.players.blue.vp_tokens == 1, "Guardian Brute grants VP for spy return: " + mode)
	var hex_graph := MapGraph.new()
	hex_graph.add_site("gone:site", "Gone", 1, "gone")
	hex_graph.add_slot("gone:slot", "gone", Vector2.ZERO, "gone:site")
	hex_graph.finalize()
	var hex_state := GameState.new(hex_graph, 11)
	hex_state.add_player("red", [])
	hex_state.add_player("blue", [])
	hex_state.players.blue.deck.hand.append(SiegeCards.BRUTE)
	hex_state.spies["gone:site"] = ["blue"]
	VoidCards.remove_hex(hex_state, "gone", "red", EffectResolver.new())
	check(hex_state.players.blue.vp_tokens == 1, "Guardian Brute reacts when opponent returns board spy by removing its hex")
	for shield in [false, true]:
		state = make_state()
		state.players.blue.deck.hand.append(SiegeCards.BRUTE)
		if shield: state.players.blue.deck.hand.append(ShieldGuard.CARD)
		state.spies["site"] = ["blue", "red"]
		state.players.red.power = 10
		var game_server := GameServer.new(state, false, false, false)
		var result := game_server.apply_intent(Intent.return_spy("red", "site", "blue"))
		if shield:
			check(game_server.resolver.is_waiting(), "Board spy return offers Shield Guardian reaction")
			result = game_server.apply_intent(Intent.make_decision("blue", false))
		check(int(result.error) == GameServer.Error.OK and state.players.blue.vp_tokens == 1, "Server board spy return grants Guardian Brute VP")
		check(int(result.views.blue.players.blue.vp_tokens) == 1, "Spy owner's network view includes earned VP")
		check((result.events as Array).any(func(e): return e.type == "brute_reveal"), "Board spy return sends Guardian Brute reaction event")
	var room := GameRoom.new("TEST", 2, "standard")
	room.started = true
	room.server = GameServer.new(make_state(), false, false, false)
	room.tick_clock(37.0)
	var remaining := room.clock_left
	check(remaining == 53.0, "Room tracks elapsed turn time")
	room.mark_absent("red")
	room.tick_clock(10.0)
	room.keys.red = "key"
	check(room.claim(17, "key") == "red", "Reconnect claims same seat")
	check(room.timed_view("red").clock.left == remaining, "Reconnect and absence do not refill timer")
	room.server.state.players.red.deck.hand.append("48344")
	var played := room.apply(17, Intent.play_card("red", "48344").to_dict())
	check(int(played.error) == GameServer.Error.OK and room.clock_left == remaining + 10.0, "Room awards play bonus exactly once")
	room.server.state.players.blue.deck.hand.append("48344")
	room.server.resolver.apply(ForceDiscard.new("victim", 0, "blue"), "red", room.server.state)
	room.tick_clock(8.0)
	check(room.clock_left == remaining + 10.0 and room.clock_decision_left == 22.0, "Opponent response consumes its own clock and pauses turn clock")
	check(room.timed_view("blue").clock.decision_left == 22.0, "Reconnect snapshot retains opponent decision time")
	room.clock_decision = null
	room.server.resolver.pending = null
	print("seven gameplay fixes: passed %d, failed %d" % [passed, failed])
	quit(1 if failed else 0)
