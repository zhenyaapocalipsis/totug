class_name SetupScreen
extends Control

## Главное меню по образцу Dota 2 (макет владельца, 2026-10-06):
##
##   сверху полоса с названием игры;
##   под ней строка кнопок PROFILE, PLAY, LEADERBOARD, FRIENDS, SETTINGS, EXIT;
##   ниже окно с тем, что открыла кнопка:
##     PROFILE  — профиль (ProfileScreen): столбец STATS / EMBLEM / CHAT /
##                COLLECTION слева;
##     PLAY     — столбец ONLINE / LOBBY / HOTSEAT / HOW TO PLAY слева, большая
##                кнопка в правом нижнем углу (SEARCH, CREATE ROOM / HOST, JOIN,
##                START); HOW TO PLAY — само обучение прямо в окне;
##     LEADERBOARD — первые 100 по рейтингу, тираны, онлайн, в партиях
##                (LeaderboardPage, данные по связи меню — presence);
##     FRIENDS  — друзья: заявки по нику, профиль, почта, позвать в лобби
##                (FriendsPage, по той же связи меню);
##     SETTINGS — звук, экран, клавиши, игровые мелочи (SettingsPanel);
##   EXIT закрывает игру.
##
## Подсказок при наведении нет (владелец, 2026-10-06): что нужно знать — сразу
## текстом в окне.
##
## Страница меню — вкладка или раздел PLAY (current_page, show_page).
## GameScreen получает уже готовый список цветов — экран партии ничего не
## знает про меню. Вёрстка кодом по той же причине, что и в game_screen.gd:
## .tscn в этом проекте правится вслепую, без редактора.

## bots — за всех, кроме первого цвета, играют боты (BotPlayer).
## teams — режим 2 на 2 (этап Team-2): четверо, красные против синих.
## god — режим бога: проверка карт (GodPanel), без таймера.
signal started(player_ids: Array[String], mode: String, bots: bool, teams: bool, god: bool)
## Сетевая игра. kind: "create" / "join_code" — через сервер с кодами комнат,
## "host" / "join_ip" — напрямую по IP (локальная сеть, Radmin VPN),
## "find" — поиск игры на сервере (режим по размеру стола: NetSession.match_mode),
## "resume" — вернуться в незаконченную онлайн-партию (NetSession.saved_game).
## address — код комнаты (join_code) или IP хоста (join_ip), набранные в меню.
signal online_requested(kind: String, player_count: int, mode: String, address: String)
## WATCH в истории партий профиля — открыть реплей (файл ReplayBook).
signal replay_requested(file: String)
## FRIENDS: завести своё лобби (размер и режим — как выбраны в PLAY > LOBBY)
## и сразу позвать туда друга.
signal friend_invite_requested(friend_name: String, player_count: int, mode: String)
## FRIENDS: смотреть идущую партию друга.
signal friend_watch_requested(friend_name: String)
signal account_requested

const MODE_TITLES := {
	"standard": "STANDARD",
	"double": "DOUBLE",
	"random3": "RANDOM 3",
	"random4": "RANDOM 4",
	"random6": "RANDOM 6",
	"newera": "NEW ERA",
}
const MODE_NOTES := {
	"standard": "Market: two random half-decks.",
	"double": "Market: one random half-deck, taken twice.",
	"random3": "Market: 3 random half-decks, 20 cards of each aspect.",
	"random4": "Market: 4 random half-decks, 20 cards of each aspect.",
	"random6": "Market: 6 random half-decks, 20 cards of each aspect.",
	"newera": "Market: two New Era half-decks (pick them below).",
}
## Колоды New Era на кнопках переключателя.
const NEW_ERA_TITLES := {
	"celestial": "CELESTIAL",
	"shadow": "RAVENLOFT",
	"piltover": "WATERDEEP",
	"siege": "SIEGE",
	"mercenaries": "MERCENARIES",
	"noxus": "AVERNUS",
	"freljord": "ICEWIND DALE",
	"shurima": "CALIMSHAN",
	"ionia": "KARA-TUR",
	"bandle": "FEYWILD",
	"void": "FAR REALM",
	"ixtal": "CHULT",
}


## Название режима для надписей (NEW ERA с парой колод — с их именами).
static func mode_title(mode: String) -> String:
	if GameSetup.is_new_era(mode):
		var names: Array[String] = []
		for deck: String in GameSetup.new_era_pair(mode):
			names.append(String(NEW_ERA_TITLES.get(deck, deck)))
		return "NEW ERA (%s)" % " + ".join(names)
	return String(MODE_TITLES.get(mode, mode))

## Вкладки (кнопки под названием).
const PAGE_PROFILE := "profile"
const PAGE_PLAY := "play"
const PAGE_LEADERBOARD := "leaderboard"
const PAGE_FRIENDS := "friends"
const PAGE_SETTINGS := "settings"
const PAGE_SHOP := "shop"
const TABS: Array[String] = [PAGE_PROFILE, PAGE_PLAY, PAGE_LEADERBOARD, PAGE_FRIENDS, PAGE_SETTINGS, PAGE_SHOP]
## Разделы PLAY (столбец слева в окне).
const PAGE_ONLINE := "online"
const PAGE_LOBBY := "lobby"
const PAGE_HOTSEAT := "hotseat"
const PAGE_HOW_TO_PLAY := "how_to_play"
const PLAY_SECTIONS: Array[String] = [PAGE_ONLINE, PAGE_LOBBY, PAGE_HOTSEAT, PAGE_HOW_TO_PLAY]
const SECTION_TITLES := {PAGE_ONLINE: "ONLINE", PAGE_LOBBY: "LOBBY", PAGE_HOTSEAT: "HOTSEAT",
	PAGE_HOW_TO_PLAY: "HOW TO PLAY"}

const GAP := 2
const TAB_HEIGHT := 16.0
## Кнопки столбца слева — и в PLAY, и в профиле: столбцы одной ширины.
const SIDE_BUTTON := Vector2(76, 16)
const CORNER_BUTTON := Vector2(70, 16)
const BUTTON_SIZE := Vector2(90, 16)
const MENU_WIDTH := 400.0
const DOT := 7.0
## Кнопки бана полуколоды в поиске игры: ширина и сколько в ряду.
const BAN_BUTTON := 160.0
const BAN_PER_ROW := 3
## В чём фишка полуколоды — подсказка в таблице банов (владелец, 2026-10-15).
const DECK_TIPS := {
	"drow": "DROW: the classic toolkit.\nSpies, supplants and promotions, steady and even.",
	"dragons": "DRAGONS: lots of Influence and Power.\nBig dragons pay VP for sites, total control and trophies.",
	"demons": "DEMONS: madness.\nHand opponents Insane Outcasts, devour cards to thin your deck.",
	"elementals": "ELEMENTALS: Focus.\nA card gets a bonus if you play another card of its aspect.",
	"aberrations": "ABERRATIONS: mind control.\nOpponents discard; play cards from your inner circle or the market.",
	"undead": "UNDEAD: sacrifice.\nDevour your own cards for strong one-time effects.",
	"celestial": "CELESTIAL: order and growth.\nHouse Guards, spies, promotions; dragons Transform.",
	"shadow": "RAVENLOFT: curses.\nFloods the table with Insane Outcasts and profits from them.",
	"piltover": "WATERDEEP: Focus combos.\nObedience cards, Double Focus, even an extra turn.",
	"siege": "SIEGE: variety.\nPlay cards of different aspects in one turn to unlock bonuses.",
	"mercenaries": "MERCENARIES: Bribe.\nGive a rival 1 VP for a stronger effect; lots of VP.",
	"noxus": "AVERNUS: Execute and Might.\nDevour cards this turn to power up Might effects.",
	"freljord": "ICEWIND DALE: Frostbite.\nCards fire when discarded from hand; make others discard.",
	"shurima": "CALIMSHAN: Devotion.\nCards fire when recruited or promoted; recruit and promote a lot.",
	"ionia": "KARA-TUR: Retain.\nKeep cards in hand for your next turn and build big combos.",
	"bandle": "FEYWILD: Glamour.\nSpend 1 VP to switch on extra card abilities.",
	"void": "FAR REALM: the swarm.\nDeploy a lot and grow by controlling sites.",
	"ixtal": "CHULT: Explore.\nLook at the top of your deck and pull the cards you need into your hand.",
}
## Задник, обучение и настройки подключены файлом, а не по глобальному имени класса:
## глобальные имена собирает редактор, а проект часто запускается из
## командной строки, где нового имени ещё нет в кэше.
const UnderdarkBg := preload("res://scenes/ui/underdark_bg.gd")
const HowToPlay := preload("res://scenes/ui/how_to_play_screen.gd")
const SettingsPanel := preload("res://scenes/ui/settings_panel.gd")
const LeaderboardPage := preload("res://scenes/ui/leaderboard_page.gd")
const FriendsPage := preload("res://scenes/ui/friends_page.gd")

var _mode: String = GameSetup.MODE_STANDARD
## NEW ERA: какие две колоды New Era в рынке (переключатель под режимами).
var _new_era_pair: Array[String] = GameSetup.NEW_ERA_DEFAULT.duplicate()
var _new_era_row: Control
var _new_era_buttons := {}
var _count: int = GameScreen.MIN_PLAYERS
## HOTSEAT: соперники — боты (иначе люди за этим же компьютером).
var _bots := false
## HOTSEAT: режим бога для проверки карт (владелец, 2026-10-20).
var _god := false
## Режим 2 на 2 спрятан (решение владельца, 2026-10-13: идея неудачна, может,
## вернёмся): без этого флага нет кнопок 2V2 в HOTSEAT, своей комнате и SEARCH,
## вкладок 2V2 в LEADERBOARD и клавиши T в настройках. Движок, сеть и рейтинг
## 2v2 остаются в коде — вернуть режим = поставить true.
const TEAMS_ENABLED := false

## HOTSEAT: режим 2 на 2 (кнопка 2V2 рядом с числом игроков).
var _teams := false
## Кнопка 2V2 есть на текущей странице (HOTSEAT и своя комната в LOBBY).
var _teams_shown := false
var _hotseat_note: Label
## На сколько человек искать стол (SEARCH) — отдельно от своей комнаты.
var _match_count: int = GameScreen.MIN_PLAYERS
## SEARCH 2V2 (этап Team-5).
var _match_teams := false
var _match_casual := false
var _online_market: Label
var _online_rules: Label
var _ban_panel: Control
var _ban_hint: Label
var _ban_boxes: Array[CheckBox] = []
## LOBBY: войти к друзьям (иначе — своя игра), своя игра — напрямую по IP
## (иначе через сервер с кодом комнаты), вход — по IP (иначе по коду).
var _lobby_join := false
var _lobby_direct := false
var _join_by_ip := false
## Страница обучения, на которой остановились.
var _learn_page := 0
var _tab := PAGE_PLAY
var _section := PAGE_ONLINE
## С какой страницы меню открыли (к ней возвращаемся после замера окна).
var _first_page := PAGE_ONLINE
## Окно под кнопками и его содержимое по вкладкам (строится при первом показе).
var _window: PanelContainer
var _tabs: Dictionary = {}
const L10n := preload("res://scenes/localization.gd")
const TAB_TEXT_KEYS := {"PROFILE": "menu.profile", "PLAY": "menu.play", "LEADERBOARD": "menu.leaderboard",
	"FRIENDS": "menu.friends", "SETTINGS": "menu.settings", "SHOP": "menu.shop", "EXIT": "menu.exit"}
var _menu_captions: Array[Dictionary] = []
var _friend_badge := 0
var _tab_buttons: Dictionary = {}
var _section_buttons: Dictionary = {}
## Содержимое раздела PLAY — пересобирается при смене раздела.
var _col: VBoxContainer
## Низ окна PLAY: черта и строка с большой кнопкой в правом углу.
var _bottom: Array[Control] = []
var _action: Button
var _action_call := Callable()
## Надписи и фишки, которые меняются вместе с выбором режима и игроков.
var _mode_note: Label
var _dots: HBoxContainer
var _learn: HowToPlay
## Связь меню с сервером (NetSession.watch) — для LEADERBOARD; null без сети.
var presence: NetSession


## page — какую вкладку или раздел PLAY открыть (возврат из лобби).
func _init(page: String = PAGE_ONLINE) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = PixelTheme.theme()

	# Живой задник во всю силу: меню — единственное место, где фону не мешают
	# ни доска, ни карты.
	add_child(UnderdarkBg.make())

	# Меню — компактный блок по центру экрана, не на весь экран (владелец,
	# 2026-10-06).
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", GAP)
	centre.add_child(col)

	var title_bar := PanelContainer.new()
	# Под заглавными буквами у шрифта запас на хвосты строчных (вдвое больший
	# у крупного шрифта) — столько же отступа сверху, и надпись посередине.
	var title_box := GameScreen.zone_style(1)
	title_box.content_margin_top = 1 + 3 * PixelTheme.CAPS_SHIFT
	title_box.content_margin_bottom = 0
	title_bar.add_theme_stylebox_override("panel", title_box)
	col.add_child(title_bar)
	var title := Label.new()
	# Заголовок — тот же шрифт ровно вдвое крупнее (пиксель остаётся квадратным).
	title.text = "TYRANTS OF THE UNDERDARK"
	title.add_theme_font_size_override("font_size", PixelTheme.SIZE_BIG)
	title.add_theme_color_override("font_color", PixelTheme.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_bar.add_child(title)
	# BUG REPORT (этап Bug-1) — в правом краю полосы заголовка: вкладкам в ряду
	# и так тесно, а низ экрана занят кнопками разделов.
	var bug := _button("BUG REPORT", func(): BugReportWindow.open(self, presence, "menu", {},
		{"page": current_page()}))
	bug.size_flags_horizontal = Control.SIZE_SHRINK_END
	bug.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_bar.add_child(bug)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", GAP)
	col.add_child(bar)
	var group := ButtonGroup.new()
	for tab: String in TABS:
		var b := _tab_button(tab.to_upper())
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(_show_tab.bind(tab))
		bar.add_child(b)
		_tab_buttons[tab] = b
	var quit := _tab_button("EXIT")
	quit.pressed.connect(func(): get_tree().quit())
	bar.add_child(quit)

	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", GameScreen.zone_style(GAP))
	col.add_child(_window)

	_first_page = page
	show_page(page)
	L10n.events.changed.connect(_refresh_menu_language)


## Окно — по самому большому содержимому из всех вкладок и разделов, чтобы
## оно не прыгало при переключении. Мерить можно только в сцене: надписи
## перемеряются пиксельным шрифтом темы — поэтому на кадр позже.
func _ready() -> void:
	_fit_window.call_deferred()


func _fit_window() -> void:
	var need := Vector2.ZERO
	for tab: String in TABS:
		_show_tab(tab)
		var content: Control = _tabs[tab]
		if tab == PAGE_PLAY:
			for section: String in PLAY_SECTIONS:
				_show_section(section)
				need = need.max(content.get_combined_minimum_size())
				if section == PAGE_HOW_TO_PLAY:
					# Страницы обучения разной высоты — окно по самой высокой.
					var page := _learn_page
					for i in _learn.page_count():
						_learn.show_page(i)
						need = need.max(content.get_combined_minimum_size())
					_learn.show_page(page)
		elif tab == PAGE_PROFILE:
			# Профиль — простой Control, его размер — у строки внутри.
			var profile: ProfileScreen = content
			for page: String in ProfileScreen.TABS:
				profile._show_tab(page)
				if page == "COLLECTION":
					# Разделы коллекции равняются по самому большому при показе
					# раздела — теперь, когда надписи уже перемерены.
					profile._collection.show_section(CollectionPage.SECTIONS[0])
				need = need.max(profile._row.get_combined_minimum_size())
			profile._show_tab(ProfileScreen.TABS[0])
		else:
			need = need.max(content.get_combined_minimum_size())
	_window.custom_minimum_size = need + _window.get_theme_stylebox("panel").get_minimum_size()
	_section = _first_page if PLAY_SECTIONS.has(_first_page) else PAGE_ONLINE
	show_page(_first_page)


func current_page() -> String:
	return _section if _tab == PAGE_PLAY else _tab


## Вкладка (PAGE_PROFILE…) или раздел PLAY (PAGE_ONLINE…); PAGE_PLAY — последний
## открытый раздел.
func show_page(page: String) -> void:
	if PLAY_SECTIONS.has(page):
		_section = page
		_show_tab(PAGE_PLAY)
	elif TABS.has(page):
		_show_tab(page)
	else:
		_show_tab(PAGE_PLAY)


func _show_tab(tab: String) -> void:
	_tab = tab
	if not _tabs.has(tab):
		var content: Control
		match tab:
			PAGE_PROFILE:
				var profile := ProfileScreen.new()
				profile.account_changed.connect(func(): account_requested.emit())
				profile.replay_requested.connect(func(file: String): replay_requested.emit(file))
				profile.shop_requested.connect(func(key: String):
					_show_tab(PAGE_SHOP)
					(_tabs[PAGE_SHOP] as ShopPage).show_item(key))
				content = profile
			PAGE_SHOP:
				content = ShopPage.new()
			PAGE_SETTINGS:
				content = _build_settings()
			PAGE_LEADERBOARD:
				var board := LeaderboardPage.new(presence)
				board.profile_requested.connect(open_player)
				content = board
			PAGE_FRIENDS:
				var friends := FriendsPage.new(presence)
				friends.profile_requested.connect(open_player)
				friends.invite_requested.connect(func(fname: String):
					friend_invite_requested.emit(fname, _count, _chosen_mode()))
				friends.watch_requested.connect(func(fname: String): friend_watch_requested.emit(fname))
				friends.badge_changed.connect(func(n: int):
					_friend_badge = n
					_refresh_menu_language())
				content = friends
			_:
				content = _build_play()
		_tabs[tab] = content
		_window.add_child(content)
	for key: String in _tabs:
		(_tabs[key] as Control).visible = key == tab
	for key: String in _tab_buttons:
		(_tab_buttons[key] as Button).set_pressed_no_signal(key == tab)
	if tab == PAGE_PLAY:
		_show_section(_section)
	elif tab == PAGE_SHOP:
		(_tabs[tab] as ShopPage).refresh()


## Полный профиль другого игрока поверх меню (PlayerProfilePanel); WATCH в
## нём открывает реплей, как в своей истории.
func open_player(player_name: String) -> void:
	var panel := PlayerProfilePanel.new(presence, player_name)
	panel.replay_requested.connect(func(file: String): replay_requested.emit(file))
	add_child(panel)


# --- PLAY -------------------------------------------------------------------

func _build_play() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 2)
	row.add_child(side)
	var group := ButtonGroup.new()
	for section: String in PLAY_SECTIONS:
		var b := Button.new()
		L10n.scope(b)
		b.text = SECTION_TITLES[section]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = SIDE_BUTTON
		_style_button(b)
		b.pressed.connect(_show_section.bind(section))
		side.add_child(b)
		_section_buttons[section] = b
	row.add_child(VSeparator.new())

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 2)
	row.add_child(right)
	# Содержимое раздела — по центру окна (владелец, 2026-10-06).
	var centre := MarginContainer.new()
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(centre)
	_col = VBoxContainer.new()
	# Ширина постоянная: иначе описание режима, меняясь, двигало бы раздел.
	_col.custom_minimum_size.x = MENU_WIDTH
	_col.add_theme_constant_override("separation", 2)
	centre.add_child(_col)

	var line := HSeparator.new()
	right.add_child(line)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(bottom)
	_action = Button.new()
	_action.custom_minimum_size = CORNER_BUTTON
	_style_button(_action)
	_action.pressed.connect(func():
		if _action_call.is_valid():
			_action_call.call())
	bottom.add_child(_action)
	_bottom = [line, bottom]
	return row


func _show_section(section: String) -> void:
	_section = section
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL if section == PAGE_ONLINE else Control.SIZE_SHRINK_CENTER
	_col.size_flags_vertical = Control.SIZE_EXPAND_FILL if section == PAGE_ONLINE else Control.SIZE_SHRINK_CENTER
	for key: String in _section_buttons:
		(_section_buttons[key] as Button).set_pressed_no_signal(key == section)
	if _learn != null:
		_learn_page = _learn.current_page()
	for child in _col.get_children():
		_col.remove_child(child)
		child.queue_free()
	_mode_note = null
	_dots = null
	_learn = null
	# У обучения своя листалка внизу — большая кнопка в углу ему не нужна.
	for c: Control in _bottom:
		c.visible = section != PAGE_HOW_TO_PLAY
	match section:
		PAGE_LOBBY:
			_build_lobby()
		PAGE_HOTSEAT:
			_build_hotseat()
		PAGE_HOW_TO_PLAY:
			_build_how_to_play()
		_:
			_build_online()


## Большая кнопка в углу: надпись и что делает.
func _set_action(text: String, action: Callable) -> void:
	L10n.scope(_action)
	_action.text = text
	_action_call = action


## World chat on the left; player count, match type and bans on the right.
## Market composition still depends on table size (NetSession.match_mode).
func _build_online() -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	_col.add_child(row)
	var chat_panel := PanelContainer.new()
	chat_panel.add_theme_stylebox_override("panel", GameScreen.zone_style(6))
	chat_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chat_panel)
	chat_panel.add_child(preload("res://scenes/ui/world_chat_panel.gd").new(presence))
	var options := VBoxContainer.new()
	options.custom_minimum_size.x = 280
	options.add_theme_constant_override("separation", 6)
	row.add_child(options)
	var players := _online_card(options, "online.players")
	var counts: Array = []
	var group := ButtonGroup.new()
	for count in GameScreen.AVAILABLE_PLAYER_COUNTS:
		var b := _toggle(str(count), group, count == _match_count and not _match_teams, 42)
		b.pressed.connect(func():
			_match_count = count
			_match_teams = false
			_refresh_online_options())
		counts.append(b)
	players.add_child(_row(counts))
	_online_market = Label.new()
	_online_market.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	players.add_child(_online_market)
	var modes := _online_card(options, "online.match_type")
	group = ButtonGroup.new()
	var ranked := _toggle("", group, not _match_casual, 124)
	L10n.bind(ranked, "online.ranked")
	var casual := _toggle("", group, _match_casual, 124)
	L10n.bind(casual, "online.casual")
	ranked.pressed.connect(func(): _match_casual = false; _refresh_online_options())
	casual.pressed.connect(func(): _match_casual = true; _refresh_online_options())
	modes.add_child(_row([ranked, casual]))
	_online_rules = Label.new()
	_online_rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_online_rules.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	modes.add_child(_online_rules)
	var bans := _online_card(options, "online.ban_title")
	_ban_panel = bans
	_add_ban_choice(bans, 2, 128)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	options.add_child(spacer)
	var note := Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	L10n.bind(note, "online.auto_start")
	options.add_child(note)
	_refresh_online_options()
	if not NetSession.saved_game().is_empty():
		_col.add_child(HSeparator.new())
		var back := _button("RETURN TO GAME", func(): online_requested.emit("resume", 0, "", ""))
		_col.add_child(back)
	_set_action("SEARCH", func():
		online_requested.emit("find", _match_count, NetSession.match_mode(_match_count), ""))


func _online_card(parent: Control, key: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GameScreen.zone_style(6))
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", PixelTheme.GOLD)
	L10n.bind(title, key)
	col.add_child(title)
	return col


func _refresh_online_options() -> void:
	L10n.bind(_online_market, "online.market", {"mode": mode_message(NetSession.match_mode(_match_count))})
	L10n.bind(_online_rules, "online.casual_note" if _match_casual else "online.ranked_note")
	for box: CheckBox in _ban_boxes:
		box.disabled = _match_casual
	_ban_panel.modulate.a = 0.45 if _match_casual else 1.0
	L10n.bind(_ban_hint, "online.no_bans" if _match_casual else "online.ban_hint")


func wants_casual(kind: String) -> bool:
	return kind == "find" and _match_casual


## Предпочтительный бан: одна полуколода, карт которой игрок не хочет в рынке.
## Выбор сразу пишется в профиль (PlayerProfile.save_ban) и уходит с поиском.
## Таблица с галочками (владелец, 2026-10-15): отметить можно одну колоду,
## снять галочку — без бана. Наведение — подсказка, в чём фишка колоды.
func _add_ban_choice(parent: VBoxContainer, columns: int, width: float) -> void:
	_ban_boxes.clear()
	var current := PlayerProfile.ban()
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 1)
	var centre := CenterContainer.new()
	centre.add_child(grid)
	parent.add_child(centre)
	for deck: String in ban_choices():
		var box := CheckBox.new()
		bind_deck_title(box, deck)
		box.clip_text = true
		box.button_pressed = deck == current
		box.focus_mode = Control.FOCUS_NONE
		box.custom_minimum_size.x = width
		box.set_meta("half_deck", deck)
		L10n.bind(box, "setup.deck_tip_" + deck, {}, "tooltip_text")
		box.toggled.connect(_toggle_ban.bind(deck))
		_ban_boxes.append(box)
		grid.add_child(box)
	_ban_hint = _add_dim_to(parent, "")
	_ban_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ban_hint.custom_minimum_size = Vector2(260, 24)


func _toggle_ban(on: bool, deck: String) -> void:
	if on:
		for box: CheckBox in _ban_boxes:
			box.set_pressed_no_signal(String(box.get_meta("half_deck")) == deck)
	PlayerProfile.save_ban(deck if on else "")


## Полуколоды, которые можно забанить, в порядке вкладок коллекции.
static func ban_choices() -> Array[String]:
	var pool := GameSetup.available_half_decks()
	var out: Array[String] = []
	for deck: String in CollectionPage.FACTIONS:
		if pool.has(deck):
			out.append(deck)
	for deck: String in pool:
		if not out.has(deck):
			out.append(deck)
	return out


## Название полуколоды на кнопках: New Era — как в меню NEW ERA.
static func deck_title(deck: String) -> String:
	return String(NEW_ERA_TITLES.get(deck, deck.to_upper()))


func _match_market_text() -> String:
	return "Market: %s." % MODE_TITLES[NetSession.match_mode(_match_count)]


## Игра с друзьями: сверху выбор CREATE / JOIN, под ним — только то, что нужно
## для выбранного; кнопка в углу делает именно это (владелец, 2026-10-06).
func _build_lobby() -> void:
	var group := ButtonGroup.new()
	var create := _toggle("CREATE", group, not _lobby_join, 70)
	create.pressed.connect(func(): _set_lobby(false, _lobby_direct, _join_by_ip))
	var join := _toggle("JOIN", group, _lobby_join, 70)
	join.pressed.connect(func(): _set_lobby(true, _lobby_direct, _join_by_ip))
	_col.add_child(_row([create, join]))
	_col.add_child(HSeparator.new())
	if _lobby_join:
		_build_lobby_join()
	else:
		_build_lobby_create()


func _set_lobby(join: bool, direct: bool, by_ip: bool) -> void:
	# Щелчок по уже выбранному — ничего не пересобирать (набранное в поле
	# не стирать).
	if join == _lobby_join and direct == _lobby_direct and by_ip == _join_by_ip:
		return
	_lobby_join = join
	_lobby_direct = direct
	_join_by_ip = by_ip
	_show_section(PAGE_LOBBY)


## Своя игра: режим, игроки и как друзья войдут — по коду комнаты на нашем
## сервере или прямо по IP этого компьютера.
func _build_lobby_create() -> void:
	_add_game_options(true)
	_col.add_child(_heading("CONNECTION"))
	var group := ButtonGroup.new()
	var server := _toggle("SERVER", group, not _lobby_direct, 70)
	server.pressed.connect(func(): _set_lobby(false, false, _join_by_ip))
	var direct := _toggle("DIRECT IP", group, _lobby_direct, 70)
	direct.pressed.connect(func(): _set_lobby(false, true, _join_by_ip))
	_col.add_child(_row([server, direct]))
	if _lobby_direct:
		_add_dim("Friends join by your IP: home network or Radmin VPN.")
		_set_action("HOST", func(): online_requested.emit("host", _count, _chosen_mode(), ""))
	else:
		_add_dim("You get a room code on our server. Send it to friends.")
		_set_action("CREATE ROOM", func(): online_requested.emit("create", _count, _chosen_mode(), ""))


## Войти к друзьям: по коду комнаты или по IP того, кто открыл игру (HOST).
func _build_lobby_join() -> void:
	var group := ButtonGroup.new()
	var by_code := _toggle("BY CODE", group, not _join_by_ip, 70)
	by_code.pressed.connect(func(): _set_lobby(true, _lobby_direct, false))
	var by_ip := _toggle("BY IP", group, _join_by_ip, 70)
	by_ip.pressed.connect(func(): _set_lobby(true, _lobby_direct, true))
	_col.add_child(_row([by_code, by_ip]))
	var edit := LineEdit.new()
	edit.custom_minimum_size = Vector2(120, 16)
	edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _join_by_ip:
		_col.add_child(_heading("HOST IP"))
		L10n.bind(edit, "lobby.ip_example", {}, "placeholder_text")
		edit.text = LobbyScreen._load("last_ip", "")
		_col.add_child(edit)
		_add_dim("The friend who pressed HOST sees their IP.")
	else:
		_col.add_child(_heading("ROOM CODE"))
		edit.max_length = NetSession.CODE_LENGTH
		edit.placeholder_text = "ABCD"
		_col.add_child(edit)
		_add_dim("The friend who pressed CREATE ROOM got the code.")
	var kind := "join_ip" if _join_by_ip else "join_code"
	var go := func(): online_requested.emit(kind, 0, _mode, edit.text.strip_edges())
	edit.text_submitted.connect(func(_t: String): go.call())
	_set_action("JOIN", go)


func _build_hotseat() -> void:
	_col.add_child(_heading("OPPONENTS"))
	var group := ButtonGroup.new()
	var people := _toggle("PEOPLE", group, not _bots, 60)
	var bots := _toggle("BOTS", group, _bots, 60)
	people.pressed.connect(func(): _select_bots(false))
	bots.pressed.connect(func(): _select_bots(true))
	_col.add_child(_row([people, bots]))
	_hotseat_note = _add_dim("")
	_select_bots(_bots)
	var god := _toggle("GOD MODE", null, _god, 80)
	L10n.bind(god, "setup.god_tip", {}, "tooltip_text")
	god.toggled.connect(func(on: bool): _god = on)
	_col.add_child(_row([god]))
	_col.add_child(HSeparator.new())
	_add_game_options(true)
	_set_action("START", func(): started.emit(GameScreen.player_ids_for(_count), _chosen_mode(), _bots, _teams, _god))


func _select_bots(on: bool) -> void:
	_bots = on
	if _hotseat_note != null:
		_hotseat_note.text = "You play against bots.\nThe first player is drawn at random." if on \
			else "Players take turns at this computer.\nThe first player is drawn at random."


## Обучение — прямо в окне (владелец, 2026-10-06: без лишней кнопки OPEN),
## с той страницы, где остановились.
func _build_how_to_play() -> void:
	_learn = HowToPlay.new(_learn_page)
	_learn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_col.add_child(_learn)


## Режим рынка и число игроков — общие для hotseat и новой сетевой партии.
func _add_game_options(with_teams: bool = false) -> void:
	_col.add_child(_heading("GAME MODE"))
	var modes: Array[Button] = []
	var group := ButtonGroup.new()
	for mode: String in GameSetup.MODES:
		var b := _toggle(MODE_TITLES[mode], group, mode == _mode, 60)
		b.pressed.connect(func(): _select_mode(mode))
		modes.append(b)
	_col.add_child(_row(modes))
	# NEW ERA: любые две колоды New Era — третья нажатая снимает самую старую.
	var decks: Array[Button] = []
	_new_era_buttons.clear()
	for deck: String in GameSetup.NEW_ERA_DECKS:
		var d := _toggle("", null, _new_era_pair.has(deck), BAN_BUTTON)
		bind_deck_title(d, deck)
		d.clip_text = true
		L10n.bind(d, "setup.deck_tip_" + deck, {}, "tooltip_text")
		d.pressed.connect(func(): _toggle_new_era_deck(deck))
		_new_era_buttons[deck] = d
		decks.append(d)
	_new_era_row = CenterContainer.new()
	var deck_grid := GridContainer.new()
	deck_grid.columns = BAN_PER_ROW
	deck_grid.add_theme_constant_override("h_separation", 2)
	deck_grid.add_theme_constant_override("v_separation", 2)
	for deck_button: Button in decks:
		deck_grid.add_child(deck_button)
	_new_era_row.add_child(deck_grid)
	_new_era_row.visible = _mode == GameSetup.MODE_NEW_ERA
	_col.add_child(_new_era_row)
	_mode_note = _add_dim(MODE_NOTES[_mode])
	_mode_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# С переносом слов надпись без ширины считает себя очень высокой (по
	# слову в строке) и раздувает окно при замере — ширина задана заранее.
	_mode_note.custom_minimum_size.x = MENU_WIDTH

	_col.add_child(_heading("PLAYERS"))
	var counts: Array[Button] = []
	group = ButtonGroup.new()
	with_teams = with_teams and TEAMS_ENABLED
	_teams_shown = with_teams
	for count in GameScreen.AVAILABLE_PLAYER_COUNTS:
		var b := _toggle(str(count), group, count == _count and not (with_teams and _teams), 24)
		b.pressed.connect(func(): _select_count(count))
		counts.append(b)
	# 2V2 (этапы Team-2, Team-3): четверо, красные против синих — хотсит и своя комната.
	if with_teams:
		var duo := _toggle("2V2", group, _teams and _count == GameScreen.MAX_PLAYERS, 32)
		duo.pressed.connect(func(): _select_count(GameScreen.MAX_PLAYERS, true))
		counts.append(duo)
	var row := _row(counts)
	# Фишки тех, кто сядет за стол: блок постоянной ширины (место под все
	# четыре), чтобы кнопки не прыгали при смене числа игроков.
	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", 3)
	_dots.custom_minimum_size = Vector2(
		DOT * GameScreen.MAX_PLAYERS + 3.0 * (GameScreen.MAX_PLAYERS - 1), 0)
	row.add_child(_dots)
	_col.add_child(row)
	_refresh_dots()


func _select_mode(mode: String) -> void:
	_mode = mode
	if _mode_note != null:
		_mode_note.text = MODE_NOTES[mode]
	if _new_era_row != null:
		_new_era_row.visible = mode == GameSetup.MODE_NEW_ERA


func _toggle_new_era_deck(deck: String) -> void:
	if _new_era_pair.has(deck):
		# Колод всегда две: снять можно, только выбрав другую.
		(_new_era_buttons[deck] as Button).set_pressed_no_signal(true)
		return
	_new_era_pair.append(deck)
	if _new_era_pair.size() > 2:
		var dropped: String = _new_era_pair.pop_front()
		(_new_era_buttons[dropped] as Button).set_pressed_no_signal(false)


## Своя комната (CREATE ROOM / HOST) или приглашение друга — 2 на 2 (Team-3).
func wants_teams(kind: String) -> bool:
	if kind == "find":
		return _match_teams
	return _teams and _count == GameScreen.MAX_PLAYERS and kind in ["create", "host", "invite"]


## Режим, который уходит в партию: NEW ERA — вместе с выбранной парой колод.
func _chosen_mode() -> String:
	if _mode == GameSetup.MODE_NEW_ERA:
		return GameSetup.new_era_mode(_new_era_pair)
	return _mode


func _select_count(count: int, teams: bool = false) -> void:
	if not count in GameScreen.AVAILABLE_PLAYER_COUNTS:return
	_count = count
	_teams = teams
	_refresh_dots()


func _refresh_dots() -> void:
	if _dots == null:
		return
	for child in _dots.get_children():
		_dots.remove_child(child)
		child.queue_free()
	var ids := GameScreen.player_ids_for(_count)
	var team_of: Dictionary = GameSetup.team_map(ids) if _teams and _teams_shown and ids.size() == 4 else {}
	for pid: String in ids:
		var dot := ColorRect.new()
		dot.color = BoardPanel.PLAYER_COLORS.get(String(team_of.get(pid, pid)), Color.GRAY)
		dot.custom_minimum_size = Vector2(DOT, DOT)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_dots.add_child(dot)


# --- SETTINGS ---------------------------------------------------------------

## Все настройки игры (SettingsPanel — та же панель, что в меню по Esc).
func _build_settings() -> Control:
	var centre := CenterContainer.new()
	centre.add_child(SettingsPanel.new())
	return centre


# --- мелкие детали вёрстки ---------------------------------------------------

## Кнопка под названием: все четыре одной ширины, вместе — во всю ширину меню.
func _tab_button(text: String) -> Button:
	var b := Button.new()
	var key := String(TAB_TEXT_KEYS.get(text, ""))
	L10n.scope(b)
	b.text = text if key.is_empty() else L10n.text(key)
	if not key.is_empty():
		_menu_captions.append({"control": b, "key": key})
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = TAB_HEIGHT
	_style_button(b)
	return b


func _add_dim(text: String) -> Label:
	return _add_dim_to(_col, text)


func _add_dim_to(parent: Control, text: String) -> Label:
	var label := Label.new()
	L10n.scope(label)
	label.text = text
	label.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _heading(text: String, colour: Color = PixelTheme.TEXT_DIM) -> Label:
	var label := GameScreen.section_label(text)
	L10n.scope(label)
	label.add_theme_color_override("font_color", colour)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	L10n.scope(b)
	b.text = text
	b.custom_minimum_size = BUTTON_SIZE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(b)
	b.pressed.connect(action)
	return b


## Кнопка-переключатель: нажатая в своей группе остаётся подсвеченной.
func _toggle(text: String, group: ButtonGroup, on: bool, width: float) -> Button:
	var b := Button.new()
	L10n.scope(b)
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = on
	b.custom_minimum_size = Vector2(width, 16)
	_style_button(b)
	return b


func _row(items: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for item: Control in items:
		row.add_child(item)
	return row


## Без своего стиля кнопки темы по умолчанию выглядят как простой текст —
## на тёмном фоне непонятно, что на них надо нажимать.
static func _style_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal",
		PixelTheme.button_box(PixelTheme.PANEL_HI, PixelTheme.BORDER))
	button.add_theme_stylebox_override("hover",
		PixelTheme.button_box(PixelTheme.BORDER, PixelTheme.GOLD))
	button.add_theme_stylebox_override("pressed",
		PixelTheme.button_box(PixelTheme.GOLD, PixelTheme.GOLD))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", PixelTheme.TEXT)
	button.add_theme_color_override("font_hover_color", PixelTheme.GOLD)
	button.add_theme_color_override("font_pressed_color", PixelTheme.BG)


## Кнопка 2V2 на странице SEARCH (только с TEAMS_ENABLED).
func _search_duo(group: ButtonGroup, market: Label) -> Button:
	var duo := _toggle("2V2", group, _match_teams, 32)
	duo.pressed.connect(func():
		_match_count = GameScreen.MAX_PLAYERS
		_match_teams = true
		market.text = _match_market_text())
	return duo


func _refresh_menu_language() -> void:
	for entry: Dictionary in _menu_captions:
		entry.control.text = L10n.text(entry.key)
	if _friend_badge > 0:
		(_tab_buttons[PAGE_FRIENDS] as Button).text += " %d" % _friend_badge


## Presentation only: mode and half-deck IDs stay unchanged in signals and saves.
static func deck_message(deck: String) -> Dictionary:
	var key := "setup.deck_celestial" if deck == "celestial" else "ban.deck." + deck
	return {"l10n_key": key} if L10n.catalog("en").has(key) else {"l10n_key": "lobby.raw", "parameters": {"value": deck_title(deck)}}


static func bind_deck_title(control: Control, deck: String) -> void:
	var message := deck_message(deck)
	L10n.bind(control, message.l10n_key, message.get("parameters", {}))


static func mode_message(mode: String) -> Dictionary:
	if GameSetup.is_new_era(mode):
		var pair := GameSetup.new_era_pair(mode)
		return {"l10n_key": "setup.mode_pair", "parameters": {"first": deck_message(pair[0]), "second": deck_message(pair[1])}}
	var key := "setup." + mode
	return {"l10n_key": key} if L10n.catalog("en").has(key) else {"l10n_key": "lobby.raw", "parameters": {"value": mode_title(mode)}}
