class_name EventLogPanel
extends PanelContainer

## Журнал хода: человеко-читаемые строки из events, которые вернул сервер.
## Перевод типов событий в текст живёт здесь, а не в движке: движок пишет
## машинные события ({"type": "assassinate", ...}), интерфейс их переводит.
##
## Строки на выбранном языке, имя игрока окрашено в его цвет, вместо id
## слотов ("c_n1:C4_3_1") — названия локаций, начало каждого хода отделено
## заметной строкой.

const L10n := preload("res://scenes/localization.gd")
const EventText := preload("res://scenes/event_text.gd")
const GameText := preload("res://scenes/game_text.gd")

const MAX_LINES := 300

## Строки появляются по одной, а не пачкой: сыгранная карта часто порождает
## сразу несколько событий, и вывалившись разом они читаются как один мазок.
## Свежая строка короткое время подсвечена — видно, что именно добавилось.
const STAGGER := 0.09        # пауза между строками
const FRESH_TIME := 1.1      # сколько держится подсветка свежей строки
## Если событий привалило больше, чем влезет в разумное ожидание, лишние
## выводятся сразу: заставлять ждать конца длинной цепочки нельзя.
const QUEUE_LIMIT := 10
const FRESH_BG := "#2a1e4d"

## Статический снимок доски (StateView.board_snapshot) — для названий локаций.
var board: Dictionary = {}

var _text: RichTextLabel
var _lines: Array[Dictionary] = []
var _queue: Array[Dictionary] = []   # строки, ждущие своей очереди
var _next_in := 0.0
var _fresh_left := 0.0
var _fresh_index := -1


## Журнал живёт вкладкой в зоне чата (chat_panel.gd), поэтому своей рамки и
## заголовка у него нет.
func _init() -> void:
	L10n.events.changed.connect(_locale_changed)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_following = true
	_text.selection_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_text)
	set_process(false)


func add_events(events: Array) -> void:
	for e: Dictionary in events:
		_queue.append({"event": e.duplicate(true)})
		if String(e.get("type", "")) == "turn_ended" and not bool(e.get("game_over", false)):
			_queue.append({"separator": true})
	_start_queue()


func add_note(text: String) -> void:
	_queue.append({"note": text})
	_start_queue()


func _render(entry: Dictionary) -> String:
	if entry.has("separator"):
		return "[color=#8a8a95]------------[/color]"
	if entry.has("note"):
		return "[i][color=#c8b98a]%s[/color][/i]" % _escape(String(entry.note))
	var event: Dictionary = entry.event
	var who := String(event.get("player_id", ""))
	var line := EventText.describe(event, board)
	var pname := GameText.player_name(who)
	if who != "" and line.begins_with(pname):
		return "[b][color=%s]%s[/color][/b]%s" % [
			player_color(who).to_html(false), _escape(pname), _escape(line.substr(pname.length()))]
	return _escape(line)


func _locale_changed() -> void:
	var scroll := _text.get_v_scroll_bar()
	var value := scroll.value
	var following := _text.scroll_following
	_text.scroll_following = false
	_trim_and_show()
	_restore_scroll.call_deferred(value, following)


func _restore_scroll(value: float, following: bool) -> void:
	_text.get_v_scroll_bar().value = value
	_text.scroll_following = following


## Очередь длиннее разумного выводится сразу до остатка в QUEUE_LIMIT строк.
func _start_queue() -> void:
	while _queue.size() > QUEUE_LIMIT:
		_lines.append(_queue.pop_front())
	if not _queue.is_empty():
		set_process(true)
		if _next_in <= 0.0:
			_release_line()
	_trim_and_show()


func _release_line() -> void:
	_lines.append(_queue.pop_front())
	_fresh_index = _lines.size() - 1
	_fresh_left = FRESH_TIME
	_next_in = STAGGER


func _process(delta: float) -> void:
	var changed := false
	_next_in = maxf(_next_in - delta, 0.0)
	if _next_in <= 0.0 and not _queue.is_empty():
		_release_line()
		changed = true
	if _fresh_left > 0.0:
		_fresh_left = maxf(_fresh_left - delta, 0.0)
		if _fresh_left <= 0.0:
			_fresh_index = -1
			changed = true
	if changed:
		_trim_and_show()
	if _queue.is_empty() and _fresh_left <= 0.0:
		set_process(false)


func _trim_and_show() -> void:
	if _lines.size() > MAX_LINES:
		var cut := _lines.size() - MAX_LINES
		_lines = _lines.slice(cut)
		if _fresh_index >= 0:
			_fresh_index -= cut
	var shown: Array[String] = []
	for entry: Dictionary in _lines:
		shown.append(_render(entry))
	if _fresh_index >= 0 and _fresh_index < shown.size():
		shown[_fresh_index] = "[bgcolor=%s]%s[/bgcolor]" % [FRESH_BG, shown[_fresh_index]]
	_text.text = "\n".join(shown)


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


static func player_name(player_id: String) -> String:
	if player_id == GameState.WHITE:
		return "White"
	var own := PlayerProfile.name_of(player_id)
	if own != "":
		return own
	# 2 на 2: цветов два, поэтому без ника — "Red 1", "Red 2" (не "Green").
	var team := String(BoardPanel.team_of.get(player_id, ""))
	if team != "":
		return "%s %d" % [team.capitalize(), 1 if team == player_id else 2]
	return player_id.capitalize()


static func player_color(player_id: String) -> Color:
	return BoardPanel.colour(player_id, Color(0.75, 0.75, 0.78)).lightened(0.25)


static func card_name(card_id: String) -> String:
	var data: Dictionary = CardLibrary.card_data(card_id)
	return String(data.get("name", card_id)) if not data.is_empty() else card_id


## Название локации по id: "Caer Sidi". Без снимка доски — сам id.
static func site_name(site_id: String, board: Dictionary) -> String:
	var sites: Dictionary = board.get("sites", {})
	if sites.has(site_id):
		return String((sites[site_id] as Dictionary)["name"])
	return site_id


## Где стоит слот: название локации или "a tunnel".
static func slot_place(slot_id: String, board: Dictionary) -> String:
	var slots: Dictionary = board.get("slots", {})
	if not slots.has(slot_id):
		return slot_id
	var site_id := String((slots[slot_id] as Dictionary).get("site_id", ""))
	if site_id == "":
		return "a tunnel"
	return site_name(site_id, board)


static func describe(e: Dictionary, board: Dictionary = {}) -> String:
	var who := player_name(String(e.get("player_id", "")))
	var amount := int(e.get("amount", 0))
	var card := card_name(String(e.get("card_id", "")))
	var slot := slot_place(String(e.get("slot_id", "?")), board)
	var site := site_name(String(e.get("site_id", "?")), board)
	match String(e.get("type", "")):
		"play_card":
			return "%s plays %s" % [who, card]
		"gain_power":
			return "%s gains %d Power" % [who, amount]
		"gain_influence":
			return "%s gains %d Influence" % [who, amount]
		"vp_income":
			var parts: Array[String] = []
			if int(e.get("markers", 0)) > 0:
				var marked: Array = e.get("marker_sites", [])
				parts.append("%d for control markers (%s)" % [
					int(e["markers"]), ", ".join(PackedStringArray(marked))])
			if int(e.get("cluster_bonus", 0)) > 0:
				parts.append("%d for the A2 hex bonus" % int(e.get("cluster_bonus", 0)))
			if parts.is_empty():
				parts.append("unknown source")
			return "%s: end of turn, +%d VP (%s), total %d" % [
				who, int(e.get("granted", 0)), ", ".join(parts), int(e.get("total_vp", 0))]
		"gain_vp":
			return "%s gains %d VP" % [who, amount]
		"gain_per_n":
			return "%s gains %d %s" % [who, amount, e.get("resource", "")]
		"bribe":
			return "%s bribes %s with %d VP" % [who, player_name(String(e.get("to", ""))), amount]
		"draw_cards":
			return "%s draws %d card%s" % [who, amount, "" if amount == 1 else "s"]
		"discard":
			return "%s discards %s" % [who, card]
		"force_discard":
			return "%s is forced to discard %s" % [who, card]
		"deploy_troop":
			return "%s deploys a troop to %s (card effect)" % [who, slot]
		"place_spy":
			return "%s places a spy at %s" % [who, site]
		"move_troop":
			return "%s moves a troop from %s to %s" % [who,
				slot_place(String(e.get("from", "?")), board), slot_place(String(e.get("to", "?")), board)]
		"supplant":
			return "%s supplants %s's troop at %s" % [who, player_name(String(e.get("victim", "?"))), slot]
		"return_troop":
			var owner := String(e.get("owner", ""))
			if owner == "":
				return "%s returns a troop from %s to its owner's barracks" % [who, slot]
			return "%s returns %s's troop from %s" % [who, player_name(owner), slot]
		"return_own_spy":
			return "%s returns own spy from %s" % [who, site]
		"removed_to_supply":
			return "%s: %s leaves the game" % [who, card]
		"queued_end_of_turn":
			return "%s: effect will resolve at end of turn" % who
		"ghost_recruit":
			return "%s recruits %s from the devoured pile" % [who, card]
		"ghost_market":
			return "%s: top devoured card joins the market this turn" % who
		"put_deck_into_discard":
			return "%s puts their whole deck into the discard pile" % who
		"assassinate":
			var victim := String(e.get("victim", ""))
			if victim == "":
				return "%s assassinates a troop at %s" % [who, slot]
			return "%s assassinates %s's troop at %s" % [who, player_name(victim), slot]
		"deploy":
			return "%s deploys a troop to %s" % [who, slot]
		"recruit":
			if e.has("card_id"):
				return "%s recruits %s" % [who, card]
			return "%s recruits from market slot %s" % [who, e.get("market_index", "?")]
		"recruit_supply":
			return "%s recruits %s" % [who, card]
		"recruit_free":
			return "%s recruits %s for free" % [who, card]
		"return_spy":
			return "%s returns %s's spy from %s" % [who, player_name(String(e.get("spy_owner", "?"))), site]
		"take_trophy":
			# Чей зал — главное, о чём спрашивали игроки: "у кого взяли войско".
			var hall := String(e.get("hall", ""))
			var colour := String(e.get("color", "?")).capitalize()
			if hall == "":
				return "%s takes a %s troop from a trophy hall" % [who, colour]
			return "%s takes a %s troop from %s's trophy hall" % [who, colour, player_name(hall)]
		"choose_starting_site":
			return "%s starts at %s" % [who, site]
		"market_mulligan":
			var new_card := String(e.get("new_card_id", ""))
			return "%s replaces %s in the market with %s" % [who, card,
				card_name(new_card) if new_card != "" else "nothing"]
		"market_mulligan_skip":
			return "%s keeps the market" % who
		"turn_income":
			var parts: Array[String] = []
			if int(e.get("a2_power", 0)) + int(e.get("a2_influence", 0)) > 0:
				parts.append("A2 hex bonus: +%d Power, +%d Influence" % [int(e.get("a2_power", 0)), int(e.get("a2_influence", 0))])
			if int(e.get("marker_influence", 0)) > 0:
				parts.append("control markers: +%d Influence" % int(e.get("marker_influence", 0)))
			return "%s: start of turn — %s" % [who, "; ".join(parts)]
		"turn_ended":
			return "%s ends the turn%s" % [who, "  — GAME OVER" if bool(e.get("game_over", false)) else ""]
		"promote":
			return "%s promotes %s to the Inner Circle" % [who, card]
		"devour":
			return "%s devours %s" % [who, card]
		"game_abandoned":
			return "%s did not come back — GAME OVER, rating does not change" % who
		"give_insane_outcast":
			if bool(e.get("to_top", false)):
				return "%s receives Insane Outcast ×%s on top of their deck" % [who, e.get("count", 1)]
			return "%s receives Insane Outcast ×%s" % [who, e.get("count", 1)]
		# Icewind Dale (New Era Freljord)
		"frostbite":
			var twice := "" if int(e.get("times", 1)) < 2 else " (twice)"
			return "%s: Frostbite of %s%s" % [who, card, twice]
		"hill_giant_block":
			return "%s reveals Hill Giant and ignores the effect" % who
		"discard_to_hand":
			return "%s returns %s from the discard pile to hand" % [who, card]
		"reveal_hand":
			var shown: Array = e.get("cards", [])
			return "%s reveals %s" % [who, ", ".join(PackedStringArray(shown.map(func(c): return card_name(String(c)))))]
		"card_on_top":
			return "%s puts %s on top of their deck" % [who, card]
		# Calimshan (New Era Shurima)
		"devotion":
			return "%s: Devotion of %s" % [who, card]
		"ankheg_block":
			return "%s discards Ankheg and stops %s" % [who, e.get("what", "it")]
		"name_card":
			return "%s names %s: it can't be recruited this turn" % [who, card]
		"inner_to_hand":
			return "%s returns %s from the inner circle to hand" % [who, card]
		# Kara-Tur (New Era Ionia)
		"retain":
			if String(e.get("card_id", "")) == "":
				return "%s retains the top card of their deck" % who
			return "%s retains %s for the next turn" % [who, card]
		"oni_block":
			return "%s discards Oni and stops %s" % [who, e.get("what", "it")]
		"look_at_hand":
			return "%s looks at %s's hand" % [who, String(e.get("target", "")).capitalize()]
		# Feywild (New Era Bandle City)
		"glamour":
			return "%s spends 1 VP on Glamour" % who
		"market_discard":
			return "%s discards %s from the market" % [who, card]
		"board_vp":
			return "%s places a 1 VP token for %s at %s" % [who, player_name(String(e.get("owner", ""))), site]
		"board_vp_claim":
			return "%s takes the 1 VP token at %s" % [who, site]
		# Far Realm (New Era Void)
		"devour_hex":
			return "%s devours the hex of %s: %d enemy troops to the trophy hall, %d own troops home" % [
				who, site, int(e.get("taken", 0)), int(e.get("returned", 0))]
		"evolve":
			return "%s's Thri-kreen Marauder keeps %s for good" % [who, String(e.get("ability", ""))]
		"set_aside":
			return "%s sets aside %s with Eye Monger" % [who, card]
		"set_aside_play":
			return "%s plays set-aside %s" % [who, card]
		"reveal_top":
			return "%s reveals %s from the top of their deck" % [who, card]
		"market_reveal":
			return "%s reveals the top 3 cards of the market deck" % who
		"rival_play":
			return "%s plays %s from %s's deck" % [who, card, player_name(String(e.get("rival", "")))]
		"brute_reveal", "sylgar":
			return "%s reveals %s and gains %d VP" % [who, card, int(e.get("amount", 0))]
		"steal_vp":
			return "%s steals %d VP from %s" % [who, int(e.get("amount", 0)), player_name(String(e.get("from", "")))]
		"play_free":
			return "%s plays %s for free" % [who, card]
		"market_spy":
			return "%s places a spy on %s in the market" % [who, card]
		# Chult (New Era Ixtal)
		"explore":
			return "%s explores the top %d cards of their deck for %s" % [who, int(e.get("looked", 2)), String(e.get("what", "a card"))]
		"explore_take":
			return "%s reveals %s and puts it into their hand" % [who, card]
		"copy_card":
			return "%s copies %s" % [who, card]
		"marker_again":
			return "%s uses the control marker of %s once more" % [who, site]
		"market_troop":
			return "%s puts a troop on %s in the market" % [who, card]
		"shuffle_discard":
			return "%s shuffles their discard pile into their deck" % who
		"extra_turn":
			if int(e.get("cards", 0)) > 0:
				return "%s will take an extra turn (up to %d cards)" % [who, int(e.get("cards", 0))]
			return "%s will take an extra turn" % who
		_:
			return "%s: %s" % [who, e.get("type", "?")]
