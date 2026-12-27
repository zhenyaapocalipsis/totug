class_name GameScreen
extends Control

## Главный экран партии (этап 7). Хотсит: 2-4 человека за одним экраном,
## зритель переключается вместе с ходом.
##
## Единственный способ что-то изменить — послать Intent в GameServer и
## перерисоваться из того, что он вернул. Экран не читает и не правит
## GameState напрямую (кроме статической геометрии доски, которую берёт один
## раз при старте через StateView.board_snapshot) и не содержит ни одного
## правила игры: что сейчас можно нажать, ему сообщает view["legal"].
##
## Вся вёрстка собрана кодом, а не в .tscn. Причина практическая: сцены Godot
## в текстовом виде плохо читаются и правятся вслепую, а весь проект собирается
## и проверяется в контейнере без редактора. .tscn остаётся тонкой обёрткой —
## один узел со скриптом.

## Кнопка MAIN MENU в меню по Esc: вернуться к экрану выбора режима
## (его показывает обёртка game_scene.gd).
signal board_generation_requested
signal main_menu_requested
signal local_game_completed

## Все цвета, за какие можно сесть, в порядке рассадки: партия на N человек
## берёт первые N. Цвета — те же, что у фишек на доске (BoardPanel.PLAYER_COLORS).
const ALL_PLAYER_IDS: Array[String] = ["red", "blue", "green", "purple"]
const MIN_PLAYERS := 2
const AVAILABLE_PLAYER_COUNTS: Array[int] = [2,4]
const MAX_PLAYERS := 4
## Задник экрана подключён файлом, а не по глобальному имени класса:
## глобальные имена собирает редактор, а проект часто запускается из
## командной строки, где нового имени ещё нет в кэше.
const L10n := preload("res://scenes/localization.gd")
const PhraseText := preload("res://scenes/phrase_text.gd")
const GameText := preload("res://scenes/game_text.gd")
const NetworkText := preload("res://scenes/network_text.gd")

const UnderdarkBg := preload("res://scenes/ui/underdark_bg.gd")
const TurnBanner := preload("res://scenes/ui/turn_banner.gd")
const GameSettings := preload("res://scenes/game_settings.gd")
const ReplayBar := preload("res://scenes/ui/replay_bar.gd")
const ReplayStatsPanel := preload("res://scenes/ui/replay_stats_panel.gd")
const PlayedCardFlight := preload("res://scenes/ui/played_card_flight.gd")

# Сетка экрана в пикселях расчётного размера 960x540 (пиксель-арт: цифры
# только целые, отступы маленькие). Раскладка по макету владельца
# (2026-09-24): доска слева на всё свободное место (6), под ней прозрачная
# рука (5); справа одна колонка шириной с рынок, сверху вниз:
#   бараки (1), таблица игроков (2), рынок с мелкими картами целиком (3),
#   кнопки высотой с руку (4) — стопки Discard / Inner Circle / Devoured и
#   End turn.
# Слева — сводка ходов, в левом нижнем углу — чат с журналом (2026-09-27).
# Power/Influence ходящего — прозрачной плашкой над рукой.
# Чей сейчас ход, написано на самой кнопке End turn.
const MARGIN := 1.0
const GAP := 2.0
## Полёт купленной карты в стопку сброса: сколько летит и насколько выгнута
## дуга. По прямой полёт читается как рывок.
const FLIGHT_TIME := 0.42
const FLIGHT_ARC := 26.0
## На какой доле полёта купленная карта принимает образ покупателя.
const SKIN_ON_FLIGHT := 0.3
## Войска и шпионы вылетают из барака на доску (см. _launch_token):
## выскакивают из барака на TOKEN_HOP пикселей, зависают, потом летят по дуге
## с разгоном и врезаются в место. TOKEN_STAGGER — пауза между фишками одного
## хода (карта может выставить сразу несколько). На посадке войска игра
## замирает на TOKEN_HITSTOP — «стоп-кадр» удара.
const TOKEN_HOP := 8.0
const TOKEN_HOP_TIME := 0.1
const TOKEN_HANG_TIME := 0.07
const TOKEN_FLIGHT_TIME := 0.36
const TOKEN_STAGGER := 0.14
const TOKEN_ARC := 56.0
## До какой доли полёта фишка увеличена вдвое («поднята к камере»).
const TOKEN_BIG_UNTIL := 0.65
const TOKEN_HITSTOP := 0.055
## Насколько трясти доску: убийство и вытеснение — заметно, возврат войска или
## шпиона — чуть.
const SHAKE_KILL := 4.0
const SHAKE_NUDGE := 2.0
## Удар по убитому войску: стоп-кадр чуть длиннее посадки.
const KILL_HITSTOP := 0.08
## Ширина правой колонки — ширина рынка в две мелкие карты; все зоны колонки
## той же ширины (макет владельца, 2026-09-24). Таблица игроков под эту
## ширину — по две строки на игрока (трофеи второй строкой). Колонка шире
## рынка на HALL_EXTRA: четыре двузначных числа зала трофеев обычным шрифтом
## (владелец, 2026-10-11: «не уменьшать цифры»); рынок — по центру.
const HALL_EXTRA := 30.0
const COL := float(MarketPanel.WIDTH) + HALL_EXTRA
## Дектрекер — полоса в мелкую карту и корешок шириной во всю высоту экрана между
## сводкой ходов и доской (владелец, 2026-09-28). Зона доски — 598 при самой
## широкой 4p-схеме 596, схема 1:1.
const TRACKER_W := float(DeckTracker.WIDTH)
## Высота стопок INNER и DEVOUR под дектрекером.
const PILES_H := 48.0
const TURN_BAR_H := float(PlayerProfile.SIZE)
const END_TURN_W := 96.0
const TIMER_W := 44.0
const TURN_EMBLEM_SIZE := float(PlayerProfile.SIZE)
## Высота нижнего ряда: мелкое лицо карты (76) плюс отступы подложки руки.
const BOTTOM_H := 80.0
## Permanent space for the source card, prompt and buttons, even between plays.
const DECISION_H := 86.0
const BOARD_GAP := 8.0
const DEPLOY_H := 13.0
## Цвета ресурсов хода — те же, что и на картах.
const POWER_COLOR := Color(0.95, 0.45, 0.35)
const INFLUENCE_COLOR := Color(0.45, 0.75, 0.98)
## Power от Young White Dragon (на войска её не потратить) — «лёд».
const ICE_COLOR := Color(0.82, 0.96, 1.0)
const RES_TIP := "Power and Influence of the player to move"
const ICE_TIP := "ICE Power (Young White Dragon) cannot be spent to deploy troops." \
	+ " Assassinate and returning a spy spend ICE Power first, then your normal Power."
## Таймер хода: полторы минуты на старте, по нулю ход завершается сам.
## Каждая сыгранная карта добавляет TURN_BONUS_SECONDS — но не
## выше TURN_MAX_SECONDS (решение владельца игры, «шахматная» добавка).
const TURN_SECONDS := 90.0
const TURN_BONUS_SECONDS := 10.0
## Столько секунд до конца своего хода — звуковое предупреждение.
const TIME_LOW_SECONDS := 10.0
const TURN_MAX_SECONDS := 300.0
## Таймер ответа на чужую карту (сбросить карту и т. п.): по нулю ответ
## выбирается сам.
const DECISION_SECONDS := 30.0
## Период пульсации кнопки End turn в свой ход, секунд.
const PULSE_PERIOD := 1.6

## Хотсит: партия живёт прямо здесь. В сетевой партии null — партия у хоста
## в NetSession, а экран знает только свой срез.
var server: GameServer
## Сетевая партия: через неё уходят намерения и чат. null — хотсит.
var net: NetSession
## Просмотр реплея (Replay-2): партию двигает полоса ReplayBar, щелчки по
## игре ничего не делают, таймеров нет. null — обычная партия.
var replay_bar: ReplayBar
## Зритель чужой сетевой партии (друг; NetSession.watch_started): только
## смотрит — без руки, без ходов и вопросов, с задержкой в ход.
var watching := false
## 2 на 2 (этап Team-3): показаны рука и дектрекер союзника (клавиша ally_hand, T).
var show_ally := false
## Экран STATS реплея (Replay-3); собирается при первом открытии.
var stats_panel: ReplayStatsPanel
## Статистика окончившейся партии (ReplayStats.collect); пусто, пока не готова.
var _stats: Dictionary = {}
## Хотсит: для статистики в конце — сид, цвета в порядке раздачи, режим и
## принятые ходы. Пусто — партию по ходам не повторить (полуколоды заданы).
var _replay_seed := 0
var _replay_ids: Array[String] = []
var _replay_mode := GameSetup.MODE_STANDARD
var _replay_log: Array = []
var _setup_evidence: Dictionary = {}

## Tab (решение владельца, 2026-09-29): короткое нажатие — пинг под курсором,
## зажатие дольше WHEEL_HOLD — колесо чата с фразами из профиля.
const WHEEL_HOLD := 0.25
var _tab_down := false
var _tab_time := 0.0
var _tab_at := Vector2.ZERO
var _pings: PingLayer
var _wheel: ChatWheel
var _bubbles: ChatBubbles
## Свои пинги и фразы за последние секунды (NetSession.rate_ok).
var _said_times: Array = []
## Последний полученный срез — всё, что экран знает о партии.
var _view: Dictionary = {}
## Кто сидит за экраном, в порядке рассадки. Очередь хода — отдельно: её
## перемешивает GameSetup, чтобы первый ходящий выбирался случайно.
var player_ids: Array[String] = ALL_PLAYER_IDS.slice(0, MIN_PLAYERS)
var viewer_id: String = "red"
var board_data: Dictionary = {}

var _barracks: BarracksBar
var _players_panel: PlayersPanel
var _hand_panel: HandPanel
var _showcase: CardShowcase
## Розыгрыш карты с эффектом в духе Hearthstone (карта летит в центр доски).
var _hs_play: HsPlay
var _turn_banner: TurnBanner
## Рамка по краю экрана, пока чужая карта заставляет отвечать (см. _announce_turn).
var _forced_glow: ForcedGlow
## Для кого баннер хода уже показан и на какой вопрос уже мигали в панели
## задач — чтобы не повторять на каждом обновлении среза.
var _banner_player := ""
var _attention_key := ""
static var _DIGITS := RegEx.create_from_string("[0-9]+")
## Цвет кнопки End turn и фаза её пульсации, пока ход свой.
var _end_turn_colour := Color(0.6, 0.6, 0.6)
var _pulse_time := 0.0
## Ход заканчивается удержанием клавиши конца хода (пробел; сколько секунд —
## GameSettings.hold_seconds); пока она зажата, кнопку End turn слева направо
## заливает полоса _space_fill.
var _space_held := false
var _space_hold := 0.0
var _hold_hint_seconds := -1.0
var _space_fill: ColorRect
var _feed: TurnFeed
var _market_panel: MarketPanel
var _note_toast: NoteToast
var _board_panel: BoardPanel
var _board_area: Control
var _decision_dialog: DecisionDialog
var _res_frame: PanelContainer
var _res_zone: HBoxContainer
var _res_title: Label
var _res_power: CounterLabel
var _res_ice: Label
var _res_influence: CounterLabel
## Что на плашке ресурсов было показано в прошлый раз и чьё оно — по этому
## считается, на сколько всплыть цифре изменения.
var _res_player := ""
var _res_power_shown := 0
var _res_influence_shown := 0
var _piles_column: VBoxContainer
var _pile_inner: PileZone
## Колода и сброс зрителя лесенкой по цене (вместо кнопки DISCARD).
var _deck_tracker: DeckTracker
## Общая для всех стопка сожранных карт — кнопкой рядом со своими стопками.
var _pile_devour: PileZone
## Стопка DEVOUR предлагает карту как ответ на вопрос карты о рынке, а не покупку.
var _ghost_choice := false
var _pile_dialog: PileDialog
## Окно раскладки по стопкам: Explore и Lamia (PilesWindow).
var _piles_window: PilesWindow
var _end_turn_area: Control
var _end_turn_button: Button
var _end_turn_style: StyleBoxFlat
## Две строки поверх кнопки End turn: чей ход (в цвет игрока) и сама надпись.
## Кнопка Godot однострочная, поэтому текст лежит отдельными подписями.
var _turn_label: Label
var _turn_emblem: TextureRect
var _turn_emblem_key := ""
var _played_flight: PlayedCardFlight
var _end_label: Label
var _timer_label: Label
var _board_seed_label: Label
## Пометка «начался последний круг» — отдельной строкой: в узкую колонку
## End turn она рядом с таймером не помещается.
var _last_round_label: Label
var _deploy_vp_button: Button
## Справа от End turn: пауза (в сети — общая, в хотсите — своя) и меню Esc.
var _pause_button: Button
var _menu_button: Button
## Своя пауза хотсита кнопкой PAUSE: стоят таймеры и боты.
var _local_pause := false
var _preview: CardPreview
var _pause_menu: PauseMenu
var _game_over_panel: GameOverPanel
var _game_over_heard := false
var _local_completion_recorded := false
## Связь оборвалась (только сетевая партия): кнопка вручную повторить попытку.
var _reconnect_banner: PanelContainer
var _reconnect_status: Label
## Пауза сетевой партии: последняя пауза от сервера (NetSession.pause_changed),
## сколько секунд прошло с её прихода, и плашка с затемнением.
var _pause: Dictionary = {}
var _pause_elapsed := 0.0
var _pause_overlay: Control
var _pause_lines: VBoxContainer
var _pause_hint: Label
var _pause_resume: Button

## Таймер хода: сколько секунд осталось и чей ход сейчас отсчитываем — смена
## ходящего перезапускает отсчёт.
var _time_left := TURN_SECONDS
var _timed_player := ""
## Для добавки времени: сколько карт ходящего уже учтено в played_pile.
var _timed_played := 0
## Добавки, уже выданные до обновления стопки (щелчок / ответ сервера до HS).
var _early_played := 0
var _bonus_request := ""
var _bonus_request_seconds := 0.0
var _auto_ending := false
## Таймер ответа: какой вопрос отсчитываем (смена вопроса перезапускает) и
## сколько секунд на него осталось.
var _decision_key := ""
var _decision_left := DECISION_SECONDS
var _auto_answered := false

## Хотсит против ботов: за эти цвета ходит BotPlayer, экран всё время
## показывает партию глазами человека.
var bots: Array[String] = []
## Пауза перед каждым действием бота (игровые секунды: скорость анимаций
## из настроек ускоряет и ботов), чтобы за ним можно было уследить.
const BOT_DELAY := 0.6
var _bot_wait := BOT_DELAY
## Сколько намерений бота подряд сервер отклонил (тогда — запасной ход).
var _bot_rejects := 0
## Режим бога (хотсит): панель GodPanel слева, правка партии мимо правил
## (GodMode, GameServer.apply_god), таймеров хода и ответа нет.
var god := false
var _god_panel: GodPanel

## Сколько бот думает над решением (BotSearch, мс); 0 — простой Bot-1 сразу.
var bot_budget_ms := BotSearch.DEFAULT_BUDGET_MS
## Поток, в котором бот ищет ход; null — не думает.
var _bot_thread: Thread


## Чьими глазами смотреть в локальной партии: того, кто сейчас действует
## (решает вопрос карты или ходит), а если действует бот — человека.
func _local_viewer() -> String:
	var actor := BotPlayer.acting_player(server)
	if actor == "" or bots.has(actor):
		for pid: String in player_ids:
			if not bots.has(pid):
				return pid
		return viewer_id
	return actor


## Ход бота: одно намерение раз в BOT_DELAY, пока действует бот. С
## bot_budget_ms > 0 решение ищет BotSearch (Bot-3) в отдельном потоке —
## экран не замирает, пока бот думает; пауза BOT_DELAY идёт одновременно с
## раздумьем. Пока поток работает, партию никто не меняет: ход бота, а
## человеку сервер откажет (NOT_YOUR_TURN), ничего не тронув.
func _tick_bots(delta: float) -> void:
	var actor := BotPlayer.acting_player(server)
	if _bot_thread != null:
		_bot_wait -= delta
		if _bot_thread.is_alive() or _bot_wait > 0.0:
			return
		var thought = _bot_thread.wait_to_finish()
		_bot_thread = null
		if thought is Intent and bots.has(actor) and (thought as Intent).player_id == actor:
			_send_bot(thought)
		return
	if not bots.has(actor) or _clock_stopped():
		_bot_wait = BOT_DELAY
		return
	if bot_budget_ms > 0 and _bot_rejects == 0:
		var budget := bot_budget_ms
		var srv := server
		_bot_thread = Thread.new()
		_bot_thread.start(func(): return BotSearch.next_intent(srv, actor, budget))
		return
	_bot_wait -= delta
	if _bot_wait > 0.0:
		return
	_send_bot(BotPlayer.next_intent(server, actor) if _bot_rejects == 0 else BotPlayer.fallback_intent(server, actor))


func _send_bot(intent: Intent) -> void:
	_bot_wait = BOT_DELAY
	if _bot_rejects > 2:
		intent = Intent.end_turn(intent.player_id)
	var logged := _replay_log.size()
	send(intent)
	_bot_rejects = 0 if _replay_log.size() > logged else _bot_rejects + 1


## Какие цвета раздать на партию из count человек.
static func player_ids_for(count: int) -> Array[String]:
	var ids: Array[String] = ALL_PLAYER_IDS.slice(0, clampi(count, MIN_PLAYERS, MAX_PLAYERS))
	return ids


## online — сетевая партия: {session, seat, board, view} из NetSession.game_started,
## или реплей: {replay} (ReplayBook.load_replay).
## Пустой — хотсит, партию собирает сам экран.
## bot_ids — цвета, за которые в хотсите играет BotPlayer.
## teams — хотсит 2 на 2 (этап Team-2).
func _init(game_seed: int = 0, half_decks: Array[String] = [], ids: Array[String] = [],
		mode: String = GameSetup.MODE_STANDARD, online: Dictionary = {},
		bot_ids: Array[String] = [], teams: bool = false, god_mode: bool = false, prepared: Dictionary = {}) -> void:
	bots = bot_ids.duplicate()
	god = god_mode and online.is_empty()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = PixelTheme.theme()
	if online.has("replay"):
		replay_bar = ReplayBar.new(online["replay"])
		replay_bar.screen = self
		replay_bar.exit_requested.connect(func(): main_menu_requested.emit())
		replay_bar.stats_requested.connect(open_stats)
		server = replay_bar.server
		player_ids = []
		for pid in replay_bar.ids():
			player_ids.append(String(pid))
		var drawing := ReplayBook.board_drawing(online["replay"])
		# Missing drawings are an error, never a request to run the constructor.
		board_data = StateView.board_snapshot(server.state, drawing if not drawing.is_empty() else {"grid": false})
		viewer_id = replay_bar.viewer()
		_build_layout()
		add_child(replay_bar)
		refresh(StateView.for_player_with_pending(server.state, viewer_id, server.resolver.pending))
		_note("Replay. Space: play or pause, arrows: step, Shift+arrows: turn.")
		return
	if not online.is_empty():
		net = online["session"]
		viewer_id = String(online["seat"])
		watching = bool(online.get("watch", false))
		board_data = online["board"]
		net.result_received.connect(_on_result)
		net.player_left.connect(func(who: String):
			_note("%s has disconnected." % EventLogPanel.player_name(who)))
		net.player_rejoined.connect(func(who: String):
			_note("%s is back." % EventLogPanel.player_name(who)))
		net.connection_lost.connect(func(reason: String):
			_note_toast.show_message({"l10n_key": "lobby.reason", "parameters": {"reason": NetworkText.message(reason)}})
			_reconnect_banner.visible = true
			L10n.bind(_reconnect_status, "lobby.reason", {"reason": NetworkText.message(reason)}))
		net.rating_changed.connect(func(result: Dictionary): _game_over_panel.set_ratings(result))
		net.replay_received.connect(_on_replay_received)
		net.pause_changed.connect(_on_pause_changed)
		net.ping_received.connect(show_ping)
		net.chat_received.connect(show_phrase)
		_build_layout()
		refresh(online["view"])
		_on_pause_changed(net.pause_status)
		if watching:
			_note("Watching %s. One turn behind, hands hidden. Esc: leave." % EventLogPanel.player_name(viewer_id))
		else:
			_note("Online game started. You play %s." % EventLogPanel.player_name(viewer_id))
		return
	if ids.size() >= MIN_PLAYERS:
		player_ids = ids.duplicate()
	var state: GameState = prepared.get("state")
	if state == null:
		state = GameSetup.new_game(player_ids, game_seed, half_decks, false, true, true, mode, teams)
	_setup_evidence = BugReport.starting_evidence(state)
	server = GameServer.new(state)
	# В режиме бога партию по ходам не повторить — ни статистики, ни записи.
	if half_decks.is_empty() and not god:
		_replay_seed = game_seed
		_replay_ids = player_ids.duplicate()
		_replay_mode = mode
	board_data = prepared["board"] if prepared.has("board") else StateView.board_snapshot(state)
	viewer_id = _local_viewer()
	_build_layout()
	refresh(StateView.for_player_with_pending(server.state, viewer_id, server.resolver.pending))
	if god:
		_note("God mode: no turn timer. G hides the god panel.")


## Общий вид зон экрана: рамка в один пиксель, без скруглений.
static func zone_style(margin: float = 2.0) -> StyleBoxFlat:
	return PixelTheme.box(PixelTheme.PANEL, PixelTheme.BORDER, 1, int(margin), int(margin))


## Мелкий заголовок зоны капсом.
static func section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	return label


## Заголовок части колонки — светлый текст на полосе цвета рамки: MOVES над
## сводкой (владелец, 2026-10-03: серые
## подписи терялись среди карт).
static func band_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.clip_text = true
	label.add_theme_color_override("font_color", PixelTheme.TEXT)
	label.add_theme_stylebox_override("normal", PixelTheme.box(PixelTheme.BORDER, PixelTheme.BORDER, 0, 2, 0))
	return label


func _build_layout() -> void:
	L10n.events.changed.connect(_refresh_resource_language, CONNECT_DEFERRED)
	BoardPanel.team_of = board_data.get("teams", {})
	# Тот же задник, что в меню, но приглушённый: за доской и картами он
	# должен только слегка дышать, а не спорить с ними за внимание.
	add_child(UnderdarkBg.make(UnderdarkBg.GAME_FADE, board_data.get("half_decks", [])))

	# 3a. Левый верхний угол: бараки всех игроков цветными квадратами.
	_barracks = BarracksBar.new()
	add_child(_barracks)

	# 2. Расклад по игрокам — под бараками. Пока раздают стартовые локации,
	# под таблицей стоит вопрос «выбери стартовую локацию» (решение владельца,
	# 2026-09-20): плашка над доской закрывала как раз те локации, по которым
	# надо щёлкнуть.
	_players_panel = PlayersPanel.new()
	_players_panel.player_chosen.connect(_on_decision_answer)
	_players_panel.trophy_chosen.connect(_on_decision_answer)
	add_child(_players_panel)

	# 4. Доска лежит в простом Control, чтобы поверх неё (а не поверх маркета)
	# можно было повесить диалог решения и подсказку.
	_board_area = Control.new()
	add_child(_board_area)

	_board_panel = BoardPanel.new()
	_board_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_board_panel.slot_clicked.connect(_on_slot_clicked)
	_board_panel.site_clicked.connect(_on_site_clicked)
	_board_panel.spy_clicked.connect(_on_spy_clicked)
	_board_panel.kill_struck.connect(_on_kill_struck)
	_board_area.add_child(_board_panel)

	_decision_dialog = DecisionDialog.new()
	_decision_dialog.board = board_data  # чтобы подписывать цели названиями локаций
	_decision_dialog.option_chosen.connect(_on_decision_answer)
	_decision_dialog.source_rebuilt.connect(_refresh_decision_dock)
	_board_area.add_child(_decision_dialog)

	# 6. Маркет.
	_market_panel = MarketPanel.new()
	_market_panel.market_card_clicked.connect(_on_market_clicked)
	_market_panel.supply_card_clicked.connect(_on_supply_clicked)
	_market_panel.choice_clicked.connect(_on_decision_answer)
	_market_panel.set_half_decks(board_data.get("half_decks", []))
	add_child(_market_panel)

	# Колода и сброс — дектрекер слева от рынка.
	_deck_tracker = DeckTracker.new()
	add_child(_deck_tracker)

	# 3. Стопки кнопками одна под другой под дектрекером: свой Внутренний круг и
	# общая для всех стопка сожранных карт (из неё же берётся «призрак»,
	# Ghost). По щелчку — весь список карт стопки.
	_piles_column = VBoxContainer.new()
	_piles_column.add_theme_constant_override("separation", int(GAP))
	add_child(_piles_column)
	_pile_inner = PileZone.new("INNER")
	_pile_inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pile_inner.clicked.connect(func(): _open_pile("inner"))
	_piles_column.add_child(_pile_inner)
	_pile_devour = PileZone.new("DEVOUR")
	L10n.bind(_pile_devour, "game.pile_devoured_tip", {}, "tooltip_text")
	_pile_devour.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pile_devour.clicked.connect(func(): _open_pile("devour"))
	_piles_column.add_child(_pile_devour)

	# 7. End turn — над доской рядом с таймером. Цвет указывает, чей ход.
	_end_turn_area = Control.new()
	_end_turn_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_end_turn_area)
	_end_turn_button = _square_button()
	_end_turn_button.pressed.connect(func(): _on_action_requested("end_turn"))
	# Без фокуса: иначе после щелчка пробел жал бы кнопку сразу, мимо удержания.
	_end_turn_button.focus_mode = Control.FOCUS_NONE
	L10n.bind(_end_turn_button, "game.end_tip", {"seconds": str(GameSettings.hold_seconds()).trim_suffix(".0")}, "tooltip_text")
	_end_turn_area.add_child(_end_turn_button)
	_space_fill = ColorRect.new()
	_space_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_space_fill.color = Color(1.0, 0.95, 0.7, 0.35)
	_space_fill.size = Vector2.ZERO
	_end_turn_area.add_child(_space_fill)
	# Подписи лежат ПОВЕРХ кнопки и не ловят мышь, поэтому щелчок по любой из
	# них — это щелчок по кнопке.
	_turn_label = Label.new()
	L10n.scope(_turn_label)
	_turn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_label.clip_text = true
	_end_turn_area.add_child(_turn_label)
	_turn_emblem = TextureRect.new()
	_turn_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_end_turn_area.add_child(_turn_emblem)
	_end_label = Label.new()
	L10n.scope(_end_label)
	_end_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.text = "END TURN"
	_end_turn_area.add_child(_end_label)
	_board_seed_label = Label.new()
	_board_seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_seed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_board_seed_label.clip_text = true
	_board_seed_label.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	add_child(_board_seed_label)
	_board_seed_label.visible = replay_bar == null
	_timer_label = Label.new()
	L10n.scope(_timer_label)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	L10n.bind(_timer_label, "game.timer_tip", {}, "tooltip_text")
	add_child(_timer_label)
	_timer_label.visible = replay_bar == null
	_end_turn_area.visible = replay_bar == null
	var turn_bar_style := PixelTheme.button_box(PixelTheme.PANEL, PixelTheme.BORDER, 1, 1)
	_timer_label.add_theme_stylebox_override("normal", turn_bar_style)
	_last_round_label = Label.new()
	L10n.scope(_last_round_label)
	_last_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_last_round_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_last_round_label.text = "LAST ROUND"
	_last_round_label.visible = false
	_last_round_label.add_theme_color_override("font_color", PixelTheme.GOLD)
	add_child(_last_round_label)
	_last_round_label.add_theme_stylebox_override("normal", turn_bar_style)
	_pause_button = _side_button("PAUSE", _on_pause_pressed)
	# Реплей ставят на паузу своей полосой, зрителю пауза не положена.
	_pause_button.hide()
	_menu_button = _side_button("MENU", func(): _pause_menu.visible = true)
	L10n.bind(_menu_button, "game.menu_tip", {}, "tooltip_text")
	_menu_button.hide()

	# 1. Рука — поверх остальных зон: поднятая, она накрывает зону сыгранных карт.
	_hand_panel = HandPanel.new()
	# Без этой строки карты в руке молча не работали: сигнал от карты
	# отправлялся, но его никто не слушал. Ни один тест этого не видел, потому
	# что все они дёргали сервер напрямую, минуя щелчки мышью.
	_hand_panel.card_clicked.connect(_on_hand_card_clicked)
	_hand_panel.choice_clicked.connect(_on_decision_answer)
	add_child(_hand_panel)

	# 1b. Над рукой — чей ход и его Power/Influence (решение владельца,
	# 2026-09-27). Рамка прозрачная и лежит поверх низа доски, чтобы доску не
	# пришлось ужимать. Под поднятой картой руки: та рисуется выше.
	_res_zone = HBoxContainer.new()
	_res_zone.add_theme_constant_override("separation", 12)
	L10n.bind(_res_zone, "game.resource_tip", {}, "tooltip_text")
	_res_zone.mouse_filter = Control.MOUSE_FILTER_STOP  # чтобы работала подсказка
	_res_frame = PanelContainer.new()
	var no_frame := StyleBoxEmpty.new()
	no_frame.set_content_margin_all(0)
	_res_frame.add_theme_stylebox_override("panel", no_frame)
	_res_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_res_frame.add_child(_res_zone)
	add_child(_res_frame)
	_res_title = Label.new()
	_res_zone.add_child(_res_title)
	_res_power = CounterLabel.make_localized("game.power", POWER_COLOR)
	_res_zone.add_child(_res_power)
	# Young White Dragon: POWER — обычная (на всё), рядом «+3 ICE» — только не на
	# войска; видна, пока такая Power есть (владелец, 2026-10-24: было непонятно,
	# какие мечи какие и какие тратятся).
	_res_ice = Label.new()
	_res_ice.add_theme_color_override("font_color", ICE_COLOR)
	_res_ice.visible = false
	_res_zone.add_child(_res_ice)
	_res_influence = CounterLabel.make_localized("game.influence", INFLUENCE_COLOR)
	_res_zone.add_child(_res_influence)
	# Крупно — вдвое, целым масштабом шрифта; обводка — чтобы читалось на доске.
	# Remove empty font leading while keeping every glyph at the same 2x size.
	var resource_font := FontVariation.new()
	resource_font.base_font = PixelTheme.theme().default_font
	resource_font.spacing_top = -2
	resource_font.spacing_bottom = -2
	for label: Label in [_res_title, _res_power, _res_ice, _res_influence]:
		label.add_theme_font_override("font", resource_font)
		label.add_theme_font_size_override("font_size", PixelTheme.SIZE_BIG)
		label.add_theme_color_override("font_outline_color", PixelTheme.BG)
		label.add_theme_constant_override("outline_size", 2)
	# Deploy for VP remains beside the resource counters, away from End Turn.
	_deploy_vp_button = Button.new()
	L10n.bind(_deploy_vp_button, "game.deploy_vp")
	L10n.bind(_deploy_vp_button, "game.deploy_tip", {}, "tooltip_text")
	_deploy_vp_button.visible = false
	_deploy_vp_button.pressed.connect(func(): _on_action_requested("deploy_for_vp"))
	add_child(_deploy_vp_button)

	# Витрина: крупный показ чужих покупок, промоутов и съеденных карт — поверх
	# доски и руки, но под диалогами (999+) и крупным просмотром карты.
	_showcase = CardShowcase.new()
	_showcase.board_area = _board_area
	_showcase.set_anchors_preset(Control.PRESET_FULL_RECT)
	_showcase.z_index = 950
	add_child(_showcase)
	_showcase.finished.connect(func():
		if not _view.is_empty():
			_show_decision(_view))
	# Розыгрыш с эффектом: под витриной, над доской и рукой; без затемнения.
	_hs_play = HsPlay.new()
	_hs_play.board_area = _board_area
	_hs_play.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hs_play.z_index = 940
	add_child(_hs_play)
	_hs_play.camera_offset.connect(func(off: Vector2): _board_panel.camera_offset = off)
	_hs_play.released.connect(_hs_flush)
	_turn_banner = TurnBanner.new()
	add_child(_turn_banner)
	_forced_glow = ForcedGlow.new()
	add_child(_forced_glow)

	# Сводка ходов — постоянная колонка у левого края, слева от доски.
	_feed = TurnFeed.new()
	# Наведение на строку действия сводки — доска зажигает, где это было.
	_feed.places_hovered.connect(func(places: Array) -> void: _board_panel.show_places(places))
	add_child(_feed)

	# Режим бога: панель поверх сводки и дектрекера (доска открыта щелчкам),
	# над рукой — её поднятая карта рисуется с z_index до 901.
	if god:
		_god_panel = GodPanel.new(player_ids)
		_god_panel.z_index = 930
		_god_panel.action_requested.connect(send_god)
		_god_panel.board_generation_requested.connect(func(): board_generation_requested.emit())
		_god_panel.hs_play = _hs_play
		# FX: анимация розыгрыша прямо на доске — только картинка, ход не меняется
		# (раньше была в меню Esc; владелец, 2026-10-28 — перенести сюда).
		_god_panel.fx_requested.connect(func(cid: String):
			if not _hs_play.is_busy():
				_hs_play.play(cid, HsPlay.face_of(cid, PlayerProfile.art_of(viewer_id, cid)), false, true))
		add_child(_god_panel)

	# Список карт стопки — поверх экрана, но под увеличенной копией карты.
	_piles_window = PilesWindow.new()
	_piles_window.answered.connect(_on_decision_answer)
	_board_area.add_child(_piles_window)  # в зоне окон вопросов, как DecisionDialog
	_pile_dialog = PileDialog.new()
	add_child(_pile_dialog)
	# Верхняя сожранная карта, которую можно купить (Ghost, Relentless
	# Nightmare), — золотая в окне стопки DEVOUR (владелец, 2026-11-03): в
	# рынке она добавляла ряд и сжимала таблицу игроков.
	_pile_dialog.offer_pressed.connect(func(_cid: String):
		if _ghost_choice:
			_on_decision_answer(Market.DEVOURED_TOP_INDEX)
		else:
			_on_market_clicked(Market.DEVOURED_TOP_INDEX))

	# Чата и журнала больше нет (решение владельца, 2026-09-27): ход виден в
	# сводке слева, а подсказки и отказы («не та цель», «время вышло») —
	# всплывающей строкой над счётчиками Power/Influence.
	_note_toast = NoteToast.new()
	_note_toast.area = _board_area
	_note_toast.above = _res_frame
	_note_toast.dialog = _decision_dialog
	add_child(_note_toast)

	# Пинги, облачка фраз и колесо чата (Tab) — поверх игры, под меню и паузой.
	_pings = PingLayer.new()
	_pings.z_index = 1000
	add_child(_pings)
	_bubbles = ChatBubbles.new()
	_bubbles.z_index = 1000
	add_child(_bubbles)
	_wheel = ChatWheel.new()
	_wheel.z_index = 1001
	add_child(_wheel)

	# Увеличенная копия карты под курсором (с зажатым Alt) — над всем экраном.
	_preview = CardPreview.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_preview)

	# Пауза сетевой партии: затемнение (щелчки до игры не доходят) и плашка —
	# кого ждём и сколько. Раньше меню по Esc в дереве: оно должно оставаться
	# доступным и во время паузы.
	_build_pause_overlay()

	# Меню по Esc: главное меню или выход из игры; в сети — ещё и общая пауза.
	_pause_menu = PauseMenu.new()
	_pause_menu.main_menu_requested.connect(func(): main_menu_requested.emit())
	_pause_menu.bug_report_requested.connect(open_bug_report)
	if net != null:
		_pause_menu.add_button("PAUSE FOR ALL", func():
			_pause_menu.visible = false
			net.request_pause(true))
	add_child(_pause_menu)

	# Связь оборвалась (этап 7): заметная плашка сверху с кнопкой переподключения.
	# Скрыта, пока не пришёл net.connection_lost; хотсит её не показывает вовсе.
	_reconnect_banner = PanelContainer.new()
	_reconnect_banner.add_theme_stylebox_override("panel", zone_style(4))
	_reconnect_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_reconnect_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_reconnect_banner.position.y = 30
	_reconnect_banner.z_index = 1200
	_reconnect_banner.visible = false
	var reconnect_row := HBoxContainer.new()
	reconnect_row.add_theme_constant_override("separation", 6)
	_reconnect_banner.add_child(reconnect_row)
	_reconnect_status = Label.new()
	_reconnect_status.custom_minimum_size.x = 300
	_reconnect_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reconnect_status.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	reconnect_row.add_child(_reconnect_status)
	var reconnect_button := Button.new()
	L10n.bind(reconnect_button, "game.reconnect")
	reconnect_button.custom_minimum_size = Vector2(90, 16)
	SetupScreen._style_button(reconnect_button)
	reconnect_button.pressed.connect(func():
		L10n.bind(_reconnect_status, "game.reconnecting")
		if net.reconnect() != OK:
			L10n.bind(_reconnect_status, "game.reconnect_error"))
	reconnect_row.add_child(reconnect_button)
	add_child(_reconnect_banner)

	# Итоги партии — открываются сами после GAME OVER.
	_game_over_panel = GameOverPanel.new()
	_game_over_panel.main_menu_requested.connect(func(): main_menu_requested.emit())
	add_child(_game_over_panel)

	_layout()


func _build_pause_overlay() -> void:
	_pause_overlay = Control.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Над картами, баннером хода и подсказками, под итогами и меню по Esc.
	_pause_overlay.z_index = 1040
	_pause_overlay.visible = false
	var dim := ColorRect.new()
	dim.color = PixelTheme.DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(dim)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(centre)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", zone_style(6))
	centre.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var title := Label.new()
	L10n.bind(title, "game.paused")
	title.add_theme_font_size_override("font_size", PixelTheme.SIZE_BIG)
	title.add_theme_color_override("font_color", PixelTheme.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	_pause_lines = VBoxContainer.new()
	_pause_lines.add_theme_constant_override("separation", 2)
	col.add_child(_pause_lines)
	_pause_hint = Label.new()
	_pause_hint.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	_pause_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_pause_hint)
	_pause_resume = Button.new()
	L10n.bind(_pause_resume, "game.resume")
	_pause_resume.custom_minimum_size = Vector2(90, 16)
	_pause_resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	SetupScreen._style_button(_pause_resume)
	_pause_resume.pressed.connect(func(): net.request_pause(false))
	col.add_child(_pause_resume)
	add_child(_pause_overlay)


## Новая пауза от сервера (NetSession.pause_changed): кто отключился, кто
## поставил общую паузу. Отсчёт дальше тикает здесь же, в _tick_pause.
func _on_pause_changed(status: Dictionary) -> void:
	var was_paused := is_paused()
	_pause = status.duplicate(true)
	_pause_elapsed = 0.0
	var paused := is_paused()
	if paused and not was_paused and is_inside_tree():
		_request_attention()
	elif was_paused and not paused and not bool(_view.get("game_over", false)):
		_note_toast.show_message({"l10n_key": "game.goes_on"})
	_rebuild_pause_lines()
	_tick_pause(0.0)


## Сетевая партия стоит: кто-то отключился или поставил общую паузу.
func is_paused() -> bool:
	if net == null or _pause.is_empty() or bool(_view.get("game_over", false)):
		return false
	return not (_pause.get("absent", {}) as Dictionary).is_empty() or String(_pause.get("by", "")) != ""


## Строки плашки: по одной на отключившегося и на общую паузу. Счёт времени
## в них обновляет _tick_pause.
func _rebuild_pause_lines() -> void:
	for child in _pause_lines.get_children():
		_pause_lines.remove_child(child)
		child.queue_free()
	var absent: Dictionary = _pause.get("absent", {})
	for pid: String in absent:
		_pause_lines.add_child(_pause_line(pid, {"l10n_key": "game.disconnected", "parameters": {"name": GameText.player_message(pid, true)}}))
	var by := String(_pause.get("by", ""))
	if by != "":
		var who: Dictionary = {"l10n_key": "game.you_upper"} if by == viewer_id and not watching else GameText.player_message(by, true)
		_pause_lines.add_child(_pause_line(by, {"l10n_key": "game.paused_by", "parameters": {"name": who}}))
	L10n.bind(_pause_hint, "game.absent_hint" if not absent.is_empty() else "game.pause_hint")
	_pause_resume.visible = by == viewer_id and absent.is_empty() and not watching


func _pause_line(pid: String, message: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var name_label := Label.new()
	L10n.bind(name_label, message.l10n_key, message.get("parameters", {}))
	name_label.add_theme_color_override("font_color", EventLogPanel.player_color(pid))
	row.add_child(name_label)
	var time_label := Label.new()
	time_label.add_theme_color_override("font_color", PixelTheme.TEXT)
	row.add_child(time_label)
	return row


## Плашка паузы видна, пока партия стоит; время в строках убывает.
func _tick_pause(delta: float) -> void:
	var paused := is_paused()
	_pause_overlay.visible = paused
	if not paused:
		return
	_pause_elapsed += delta
	var lefts: Array[float] = []
	var absent: Dictionary = _pause.get("absent", {})
	for pid: String in absent:
		lefts.append(float(absent[pid]))
	if String(_pause.get("by", "")) != "":
		lefts.append(float(_pause.get("left", 0.0)))
	var rows := _pause_lines.get_children()
	for i in mini(rows.size(), lefts.size()):
		var left := int(ceilf(maxf(0.0, lefts[i] - _pause_elapsed)))
		((rows[i] as HBoxContainer).get_child(1) as Label).text = "%d:%02d" % [left / 60, left % 60]


## Мелкая кнопка справа от End turn (PAUSE, MENU); место задаёт _layout.
func _side_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	L10n.scope(button)
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	SetupScreen._style_button(button)
	button.pressed.connect(action)
	add_child(button)
	return button


## PAUSE: в сети — общая пауза (снимает её RESUME на плашке паузы), в хотсите —
## своя: таймеры и боты стоят, пока не нажать кнопку ещё раз.
func _on_pause_pressed() -> void:
	if net != null:
		net.request_pause(true)
		return
	_local_pause = not _local_pause
	_pause_button.text = "RESUME" if _local_pause else "PAUSE"
	_pause_button.add_theme_color_override("font_color",
		PixelTheme.GOLD if _local_pause else PixelTheme.TEXT)
	_note_toast.show_message({"l10n_key": "game.pause_note" if _local_pause else "game.resume_note"})


func _square_button() -> Button:
	var button := Button.new()
	button.text = ""  # надписи лежат поверх кнопки отдельными Label
	_end_turn_style = StyleBoxFlat.new()
	_end_turn_style.set_corner_radius_all(0)
	_end_turn_style.set_border_width_all(1)
	_end_turn_style.anti_aliasing = false
	_end_turn_style.shadow_size = 0
	var states := {
		"normal": _end_turn_style,
		"hover": _end_turn_style.duplicate(),
		"pressed": _end_turn_style.duplicate(),
		"disabled": _end_turn_style.duplicate(),
		"focus": StyleBoxEmpty.new(),
	}
	for key: String in states:
		button.add_theme_stylebox_override(key, states[key])
	button.add_theme_color_override("font_color", Color(1, 0.95, 0.85))
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_disabled_color", Color(0.5, 0.48, 0.55))
	return button


## Цвет квадратной кнопки — в цвет ходящего игрока, недоступная — серая.
func _style_end_turn(colour: Color) -> void:
	var normal: StyleBoxFlat = _end_turn_style
	normal.bg_color = colour.darkened(0.45)
	normal.border_color = Color(0.92, 0.75, 0.35)
	normal.shadow_color = Color(colour, 0.35)
	var hover: StyleBoxFlat = _end_turn_button.get_theme_stylebox("hover")
	hover.bg_color = colour.darkened(0.25)
	hover.border_color = Color(1.0, 0.86, 0.5)
	hover.shadow_color = Color(colour, 0.6)
	var pressed: StyleBoxFlat = _end_turn_button.get_theme_stylebox("pressed")
	pressed.bg_color = colour.darkened(0.6)
	pressed.border_color = Color(0.8, 0.62, 0.3)
	var disabled: StyleBoxFlat = _end_turn_button.get_theme_stylebox("disabled")
	disabled.bg_color = Color(0.14, 0.135, 0.17)
	disabled.border_color = Color(0.28, 0.27, 0.33)
	disabled.shadow_color = Color(0, 0, 0, 0.3)


## Пока End turn доступна (ход свой), кнопка мягко пульсирует в цвет игрока:
## фон и рамка светлеют и темнеют четырьмя ступенями — по-пиксельному, без
## плавного перелива. Недоступная кнопка серая и не пульсирует.
func _pulse_end_turn(delta: float) -> void:
	if _end_turn_button.disabled:
		_pulse_time = 0.0
		return
	_pulse_time += delta
	var wave := (sin(_pulse_time * TAU / PULSE_PERIOD) + 1.0) * 0.5
	var step := floorf(wave * 3.99) / 3.0
	_end_turn_style.bg_color = _end_turn_colour.darkened(0.45 - 0.25 * step)
	_end_turn_style.border_color = Color(0.92, 0.75, 0.35).lerp(Color(1.0, 0.95, 0.7), step)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _board_area != null:
		_layout()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _wheel != null:
		# Отпускание Tab в чужом окне сюда не придёт — колесо не должно зависнуть.
		_cancel_tab()


# --- Tab: пинг и колесо чата -------------------------------------------------

## Tab нажали (at — где мышь) или отпустили.
func tab_key(pressed: bool, at: Vector2) -> void:
	if pressed:
		_tab_down = true
		_tab_time = 0.0
		_tab_at = at
	else:
		_release_tab()


func _tick_tab(delta: float) -> void:
	if not _tab_down or _wheel.visible:
		return
	_tab_time += delta
	if _tab_time >= WHEEL_HOLD:
		var messages := PhraseText.messages()
		_wheel.open(_tab_at, PhraseText.texts(messages), _speaker_colour(), messages)


## Отпустили Tab: из колеса — фраза, после короткого нажатия — пинг.
func _release_tab() -> void:
	if _wheel.visible:
		var text := _wheel.close()
		if text != "":
			say(text)
	elif _tab_down:
		ping_at(_tab_at)
	_tab_down = false


func _cancel_tab() -> void:
	_tab_down = false
	_wheel.close()


## Кто говорит с этого экрана: свой цвет в сети, ходящий — за одним экраном.
func _speaker() -> String:
	return viewer_id


func _speaker_colour() -> Color:
	return BoardPanel.colour(_speaker(), PixelTheme.TEXT)


## Общие для всех игроков зоны, где можно пинговать: рука, колода и сводка у
## каждого свои, там пинг ничего бы не значил. Доска — в координатах схемы.
func _ping_zones() -> Dictionary:
	return {"market": _market_panel, "players": _players_panel, "barracks": _barracks, "board": _board_area}


## Пинг в точке экрана. false — там нет общей зоны или пингов слишком много.
func ping_at(pos: Vector2) -> bool:
	var global := get_global_transform() * pos
	var zones := _ping_zones()
	for zone: String in zones:
		var area: Control = zones[zone]
		if not area.get_global_rect().has_point(global):
			continue
		if not NetSession.rate_ok(_said_times, Time.get_ticks_msec()):
			return false
		var local: Vector2 = area.get_global_transform().affine_inverse() * global
		if zone == "board":
			local = _board_panel.world_at(_board_panel.get_global_transform().affine_inverse() * global)
		show_ping(_speaker(), zone, local)
		if net != null:
			net.send_ping(zone, local)
		return true
	return false


## Нарисовать пинг игрока pid (свой или пришедший по сети).
func show_ping(pid: String, zone: String, pos: Vector2) -> void:
	var zones := _ping_zones()
	if not zones.has(zone):
		return
	var global: Vector2
	if zone == "board":
		global = _board_panel.get_global_transform() * _board_panel.local_of_world(pos)
	else:
		global = (zones[zone] as Control).get_global_transform() * pos
	Sfx.play("ping")
	_pings.ping(_pings.get_global_transform().affine_inverse() * global,
		BoardPanel.colour(pid, PixelTheme.TEXT))


## Фраза из колеса: в сети — всем через чат (своё облачко придёт эхом),
## за одним экраном — сразу облачком ходящего.
func say(text: String) -> bool:
	var clean := PlayerProfile.clean_phrase(text)
	if clean == "" or not NetSession.rate_ok(_said_times, Time.get_ticks_msec()):
		return false
	if net != null:
		net.send_chat(clean)
	else:
		show_phrase(_speaker(), clean)
	return true


func show_phrase(pid: String, text: String) -> void:
	var clean := PlayerProfile.clean_phrase(text)
	var row: Variant = _players_panel.row_rect(pid)
	if clean == "" or row == null:
		return
	Sfx.play("phrase")
	var anchor: Rect2 = _bubbles.get_global_transform().affine_inverse() * (row as Rect2)
	_bubbles.say(pid, clean, anchor, BoardPanel.colour(pid, PixelTheme.TEXT))


func bubble_text(pid: String) -> String:
	return _bubbles.text_of(pid)


func ping_count() -> int:
	return _pings.count()


## Esc из строки чата снимает с неё фокус. Tab глотаем целиком (иначе он
## уводит фокус по кнопкам) и ведём сами: пинг или колесо чата. Пока печатают, буквенные
## клавиши игры не срабатывают.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null and not event is InputEventMouseButton:
		return
	# Отпускание пробела сбрасывает удержание при любом состоянии экрана.
	if GameSettings.is_key(event, "end_turn") and not event.is_pressed():
		_space_held = false
	# The question is laid out invisibly until its source card reaches the left slot.
	if _decision_intro_active() and not _pause_menu.visible:
		get_viewport().set_input_as_handled()
		return
	# Окно BUG REPORT (открыто из меню Esc, оно остаётся под ним): клавиши — его
	# полю текста, иначе ветка меню паузы ниже глотала всё и писать было нельзя.
	if get_viewport().gui_get_focus_owner() is TextEdit:
		return
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	if replay_bar != null and not _pause_menu.visible and not _game_over_panel.visible \
			and not (stats_panel != null and stats_panel.visible) and key != null and replay_bar.handle_key(key):
		get_viewport().set_input_as_handled()
		return
	if _pause_menu.visible and key == null:
		return  # Мышь нужна кнопкам меню и панели назначения.
	if _pause_menu.visible:
		# Под меню паузы клавиши до игры не доходят; Esc его закрывает, из
		# настроек — назад к кнопкам меню.
		if key.keycode == KEY_ESCAPE and event.is_pressed() and not event.is_echo():
			if _pause_menu.settings_open():
				_pause_menu.show_settings(false)
			else:
				_pause_menu.visible = false
		_cancel_tab()
		get_viewport().set_input_as_handled()
	elif GameSettings.is_key(event, "ping") and not (typing and key != null and key.keycode != KEY_TAB):
		# Tab глотаем и при наборе (иначе он уводит фокус); буквенную клавишу
		# пинга при наборе отдаём строке чата.
		get_viewport().set_input_as_handled()
		if event.is_echo():
			return
		if not (event.is_pressed() and typing):
			tab_key(event.is_pressed(), get_local_mouse_position())
	elif typing:
		if key != null and key.keycode == KEY_ESCAPE and event.is_pressed():
			get_viewport().gui_get_focus_owner().release_focus()
			get_viewport().set_input_as_handled()
	elif GameSettings.is_key(event, "end_turn"):
		# Пробел глотаем целиком, чтобы он не жал кнопку в фокусе; сам конец
		# хода — в _tick_space_hold, после удержания (GameSettings.hold_seconds).
		if event.is_pressed() and not event.is_echo():
			_space_held = true
		get_viewport().set_input_as_handled()
	elif GameSettings.is_key(event, "ally_hand"):
		if event.is_pressed() and not event.is_echo():
			toggle_ally_hand()
		get_viewport().set_input_as_handled()
	elif key != null and key.keycode == KEY_G and event.is_pressed() and not event.is_echo() and _god_panel != null:
		toggle_god_panel()
		get_viewport().set_input_as_handled()
	elif key != null and _god_panel != null and _god_panel.visible and event.is_pressed() \
			and key.keycode in [KEY_P, KEY_LEFT, KEY_RIGHT]:
		# Анимации розыгрыша: P — пауза, стрелки — кадр назад и вперёд (держать — листать).
		if key.keycode == KEY_P:
			if not event.is_echo():
				_god_panel.toggle_pause()
		else:
			_god_panel.step(-1 if key.keycode == KEY_LEFT else 1)
		get_viewport().set_input_as_handled()
	elif key != null and key.keycode == KEY_B and event.is_pressed() and not event.is_echo():
		# Stage 0 фонового арта гексов (PixelLab) — временная клавиша, пока
		# владелец не решил, входит ли это в игру насовсем.
		_board_panel.set_art_layer(not _board_panel.art_layer)
	elif key != null and key.keycode == KEY_O and event.is_pressed() and not event.is_echo():
		# Тематические объекты на 5 плитках (PixelLab) — временная клавиша,
		# пока владелец не решил, входит ли это в игру насовсем.
		_board_panel.set_object_layer(not _board_panel.object_layer)


## Esc открывает меню паузы. Через unhandled — чтобы сперва свой Esc получили
## окна поменьше (список карт стопки закрывается им).
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.keycode == KEY_ESCAPE and key.pressed and not key.echo:
		# После конца партии Esc возвращает спрятанные итоги (VIEW BOARD).
		if bool(_view.get("game_over", false)) and not _game_over_panel.visible:
			_game_over_panel.visible = true
		else:
			_pause_menu.visible = true
		get_viewport().set_input_as_handled()


## Первый кадр: минимальные размеры панелей к этому моменту уже посчитаны, и
## _place кладёт зоны ровно в отведённые прямоугольники. Без этого панель
## игрока оставалась раздутой до своего раннего минимума и уезжала за экран.
func _ready() -> void:
	_layout()
	call_deferred("_layout")


## Раскладка зон по сетке. Считается от размера экрана, а не контейнерами:
## так края зон гарантированно совпадают по линейке.
func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var a_x := MARGIN
	var d_x := w - MARGIN - COL
	var top_y := MARGIN
	var bottom_y := h - MARGIN - BOTTOM_H
	var piles_y := h - MARGIN - PILES_H

	# Справа бараки, таблица и рынок с общими стопками до нижнего края.
	_place(_barracks, d_x, top_y, COL, BarracksBar.BOX_H)
	var market_h := _market_panel.get_combined_minimum_size().y
	var market_y := h - MARGIN - market_h
	_place(_market_panel, d_x, market_y, COL, market_h)
	var players_y := top_y + BarracksBar.BOX_H + GAP
	_place(_players_panel, d_x, players_y, COL, market_y - GAP - players_y)

	# Слева — сводка ходов во всю высоту экрана (решение владельца,
	# 2026-09-27: чат убран, сводка — до низа), за ней дектрекер тоже во всю
	# высоту; доска — всё между ним и правой колонкой, от таймера до руки.
	# Ширины сводки доске не жалко: масштаб схемы от неё не падает ни на
	# двоих, ни на четверых.
	var turn_bar_y := top_y - 1.0
	var board_y := turn_bar_y + TURN_BAR_H + BOARD_GAP
	var board_h := bottom_y - GAP - board_y
	_place(_feed, a_x, top_y, TurnFeed.WIDTH, h - MARGIN - top_y)
	var tracker_x := a_x + TurnFeed.WIDTH + GAP
	_place(_deck_tracker, tracker_x, top_y, TRACKER_W, piles_y - GAP - top_y)
	_place(_piles_column, tracker_x, piles_y, TRACKER_W, PILES_H)
	var board_x := tracker_x + TRACKER_W + BOARD_GAP
	if replay_bar != null:
		_place(replay_bar, board_x, 0,
			d_x - BOARD_GAP - board_x, replay_bar.get_combined_minimum_size().y)
	_place(_board_area, board_x, board_y, d_x - BOARD_GAP - board_x, board_h)
	if _god_panel != null:
		_place(_god_panel, a_x, top_y, board_x - BOARD_GAP - a_x, h - MARGIN - top_y)

	# Рука — под доской, без подложки; запас сверху нужен карте под
	# курсором — она выдвигается выше края ряда.
	var hand_x := board_x
	var hand_top := bottom_y - HandPanel.HOVER_LIFT - 2.0
	_place(_hand_panel, hand_x, hand_top, d_x - GAP - hand_x, h - MARGIN - hand_top)
	_place_res_frame()

	var timer_x := board_x + floorf((_board_area.size.x - TIMER_W - GAP - END_TURN_W) * 0.5)
	var end_turn_x := timer_x + TIMER_W + GAP
	_place(_board_seed_label,board_x+2,turn_bar_y,maxf(1,timer_x-board_x-GAP-2),TURN_BAR_H)
	_place(_timer_label, timer_x, turn_bar_y, TIMER_W, TURN_BAR_H)
	_place(_end_turn_area, end_turn_x, turn_bar_y, END_TURN_W, TURN_BAR_H)
	_place(_last_round_label, end_turn_x + END_TURN_W + GAP, turn_bar_y, 90, TURN_BAR_H)
	var caption_y := floorf((TURN_BAR_H - PixelTheme.LINE_H) * 0.5) + PixelTheme.CAPS_SHIFT
	_place(_end_turn_button, 0, 0, END_TURN_W, TURN_BAR_H)
	_place(_turn_label, 0, caption_y, END_TURN_W, PixelTheme.LINE_H)
	_place(_turn_emblem, 4, floorf((TURN_BAR_H - TURN_EMBLEM_SIZE) * 0.5), TURN_EMBLEM_SIZE, TURN_EMBLEM_SIZE)
	var end_text_x := 4 + TURN_EMBLEM_SIZE + GAP
	_place(_end_label, end_text_x, caption_y, END_TURN_W - end_text_x, PixelTheme.LINE_H)


## Resources sit between the action strip and hand with equal gaps.
## Deploy for VP sits beside the counters so it cannot move the board.
func _place_res_frame() -> void:
	var res_size := _res_frame.get_combined_minimum_size()
	var deploy_w := _deploy_vp_button.get_combined_minimum_size().x if _deploy_vp_button.visible else 0.0
	var row_w := res_size.x + (GAP + deploy_w if _deploy_vp_button.visible else 0.0)
	var x := _hand_panel.position.x + floorf((_hand_panel.size.x - row_w) * 0.5)
	var cards_top := _hand_panel.position.y + _hand_panel.size.y - HandPanel.BOTTOM_MARGIN - HandPanel.CARD_SIZE.y
	# Two equal gaps; hovering lifts a card only as far as the bottom gap.
	var resource_gap := HandPanel.HOVER_LIFT
	var y := cards_top - resource_gap - res_size.y
	_place(_res_frame, x, y, res_size.x, res_size.y)
	if _deploy_vp_button.visible:
		var width := _deploy_vp_button.get_combined_minimum_size().x
		_place(_deploy_vp_button, x + res_size.x + GAP, y + floorf((res_size.y - DEPLOY_H) * 0.5), width, DEPLOY_H)
	# PixelFont capitals end at the baseline; the label also contains empty
	# descent space. Mirror the visible gap below the counter, not its box.
	var font := _res_power.get_theme_font("font")
	var font_size := _res_power.get_theme_font_size("font_size")
	var baseline := y + font.get_ascent(font_size)
	var capitals_height := float(PixelFont.HEIGHT) * font_size / PixelTheme.SIZE
	var visible_gap := cards_top - baseline
	var strip_y := baseline - capitals_height - visible_gap
	if _hs_play != null:
		_hs_play.play_bottom = Vector2(_board_area.position.x + _board_area.size.x * 0.5, strip_y) - _hs_play.position
	_place(_board_panel, 0, 0, _board_area.size.x,
		maxf(120.0, strip_y - DECISION_H - BOARD_GAP - _board_area.position.y))
	_decision_dialog.set_strip_bottom(_board_area.position.y + _board_area.size.y - strip_y)
	_piles_window.set_strip_bottom(_board_area.position.y + _board_area.size.y - strip_y)


static func _place(control: Control, x: float, y: float, width: float, height: float) -> void:
	control.position = Vector2(x, y).round()
	control.size = Vector2(width, height).round()


# --- отправка намерений ------------------------------------------------------

## Всё, что делает интерфейс, проходит здесь. Ошибку сервера показываем в
## журнале, а не глотаем: если UI предложил недопустимое действие, это его
## баг, и он должен быть виден.
func send(intent: Intent) -> void:
	if replay_bar != null or watching:
		return
	if net != null:
		# Ответ придёт позже сигналом result_received -> _on_result.
		net.send_intent(intent)
		return
	var result: Dictionary = server.apply_intent(intent)
	_record_local_completion()
	if int(result["error"]) == GameServer.Error.OK:
		_replay_log.append(intent.to_dict())

	# Ход мог перейти к другому игроку — в локальном режиме зритель следует
	# за ходом, кроме случая, когда решение ждут от кого-то конкретного.
	var pending: PendingDecision = server.resolver.pending
	if not server.state.game_over:
		viewer_id = _local_viewer()

	var views: Dictionary = result["views"]
	var view: Dictionary = views.get(viewer_id, {})
	if view.is_empty():
		view = StateView.for_player_with_pending(server.state, viewer_id, pending)
	_on_result(int(result["error"]), result["events"], view)
	# Статистика — после того, как итоги уже на экране: партия проигрывается
	# заново целиком, это доли секунды.
	if server.state.game_over and _stats.is_empty():
		_collect_hotseat_stats.call_deferred()


## Режим бога: правка партии (GodMode) от имени того, чьими глазами смотрим, —
## тем же путём ответа, что и намерение.
func send_god(action: Dictionary) -> void:
	if not god or server == null:
		return
	if not action.has("player_id"):
		action["player_id"] = viewer_id
	var result: Dictionary = server.apply_god(action)
	_record_local_completion()
	if not server.state.game_over:
		viewer_id = _local_viewer()
	var view: Dictionary = (result["views"] as Dictionary).get(viewer_id, {})
	if view.is_empty():
		view = StateView.for_player_with_pending(server.state, viewer_id, server.resolver.pending)
	_on_result(int(result["error"]), result["events"], view)


## Клавиша G: спрятать панель бога (инструмент доски выключается) или показать.
func toggle_god_panel() -> void:
	_god_panel.visible = not _god_panel.visible
	if not _god_panel.visible:
		_god_panel.set_tool(GodPanel.TOOL_OFF)


## Щелчок по доске с инструментом панели бога. slot_id / site_id / spy_owner —
## что попало под курсор (шпион — site_id и spy_owner). false — инструмента
## нет, щелчок идёт обычным путём.
func _god_board_click(slot_id: String, site_id: String, spy_owner: String = "") -> bool:
	if _god_panel == null or not _god_panel.visible or _god_panel.tool == GodPanel.TOOL_OFF:
		return false
	var colour := _god_panel.colour
	var troops: Dictionary = _view.get("troops", {})
	match _god_panel.tool:
		GodPanel.TOOL_TROOP:
			if slot_id == "":
				_refuse("Click a troop space")
			else:
				var same := String(troops.get(slot_id, "")) == colour
				send_god({"op": "troop", "slot_id": slot_id, "owner": "" if same else colour})
		GodPanel.TOOL_SPY:
			if site_id == "":
				site_id = _site_of_slot(slot_id)
			if site_id == "":
				_refuse("Click a site")
			else:
				send_god({"op": "spy", "site_id": site_id, "owner": colour})
		GodPanel.TOOL_ERASE:
			if spy_owner != "":
				send_god({"op": "spy", "site_id": site_id, "owner": spy_owner})
			elif slot_id != "" and String(troops.get(slot_id, "")) != "":
				send_god({"op": "troop", "slot_id": slot_id, "owner": ""})
			elif site_id != "" or _site_of_slot(slot_id) != "":
				send_god({"op": "clear_site", "site_id": site_id if site_id != "" else _site_of_slot(slot_id)})
			else:
				_refuse("Nothing to remove here")
	return true


## Подсказка или отказ — всплывающей строкой над счётчиками Power/Influence.
func _note(text: String) -> void:
	_note_toast.show_source(text)


## Отказ: та же строка, но с глухим «бзз».
func _refuse(text: String) -> void:
	Sfx.play("error")
	_note(text)


## Ответы сервера, которые ждут конца розыгрыша с эффектом (HsPlay): [err, events, view].
var _hs_pending: Array = []


## Ответ сервера — свой или пришедший по сети. Если в нём разыгрывается карта с эффектом
## (HsPlay), карта сразу уходит из руки, идёт эффект, а сам ответ (доска, счётчики,
## вопросы, действия карты) применяется после него — как в Hearthstone (владелец,
## 2026-10-19). Ответы, пришедшие во время эффекта, ждут в очереди по порядку.
func _on_result(err: int, events: Array, view: Dictionary) -> void:
	if view.has("clock"):
		view["clock_received_at"] = Time.get_ticks_msec()
	_credit_play_time(err, events)
	_restore_room_clock(view)
	if _hs_play.is_busy() or not _hs_pending.is_empty():
		_hs_pending.append([err, events, view])
		return
	_present_result(err, events, view)


func _present_result(err: int, events: Array, view: Dictionary) -> void:
	for evt: Dictionary in events:
		if String(evt.get("type", "")) == "play_card" and HsPlay.has(String(evt.get("card_id", ""))) \
				and not evt.has("hs_started"):
			evt["hs_started"] = true
			_hs_pending.push_front([err, events, view])
			_hs_start(evt, view)
			return
	_apply_result(err, events, view)


## Розыгрыш с эффектом: своя карта исчезает из руки (рука обновляется сразу), эффект
## начинается.
func _hs_start(evt: Dictionary, view: Dictionary) -> void:
	var pid := String(evt.get("player_id", ""))
	var cid := String(evt.get("card_id", ""))
	if is_instance_valid(_played_flight):
		_played_flight.finish_immediately()
	_play_origin(pid, cid)  # скрыть сыгранную миниатюру при обновлении руки
	if pid == viewer_id:
		_hand_panel.update_from_view(view, viewer_id)
	var face := HsPlay.face_of(cid, PlayerProfile.art_of(pid, cid))
	_decision_dialog.visible = false
	_piles_window.visible = false
	_hs_play.play(cid, face, pid != viewer_id, false, func(rect: Rect2):
		evt["play_from"] = rect
		evt["revealed_face"] = face)


## Эффект закончился: отложенные ответы — по порядку (следующий может снова начать эффект).
func _hs_flush() -> void:
	while not _hs_pending.is_empty() and not _hs_play.is_busy():
		var r: Array = _hs_pending.pop_front()
		_present_result(int(r[0]), r[1], r[2])


func _play_origin(pid: String, cid: String) -> Rect2:
	if watching or (net != null and pid != viewer_id):
		return Rect2()
	return _hand_panel.play_origin(pid, cid)


func _launch_play(cid: String, from: Rect2, face: Texture2D, revealed: bool) -> PlayedCardFlight:
	if face == null or not is_inside_tree():
		return null
	if is_instance_valid(_played_flight):
		_played_flight.finish_immediately()
	var flight := PlayedCardFlight.new(cid, face)
	flight.z_index = 939
	add_child(flight)
	if revealed:
		flight.global_position = from.position
		flight.size = from.size
	else:
		var board := _board_area.get_global_rect()
		var card_size := CardView.MINI_SIZE
		var x := board.get_center().x - card_size.x * 0.5
		var stage := Rect2(Vector2(x, board.end.y - _decision_dialog.strip_bottom - card_size.y), card_size)
		if not from.has_area():
			from = Rect2(stage.end - Vector2(9, 13), Vector2(9, 13))
		stage.position -= global_position
		flight.enter(from, stage)
	_played_flight = flight
	return flight


func _play_has_choice(cid: String) -> bool:
	var pd: Dictionary = _view.get("pending_decision", {})
	return replay_bar == null and not watching and String(pd.get("source_card", "")) == cid


func _play_choice_card(cid: String) -> CardView:
	var card := _piles_window.source_card() if _piles_window.visible else _decision_dialog.source_card()
	return card if card != null and card.card_id == cid else null


func _decision_intro_active() -> bool:
	return (is_instance_valid(_played_flight) and not _played_flight.is_queued_for_deletion()
		and _played_flight.is_docking() and not _played_flight.is_docked()
		and _play_has_choice(_played_flight.card_id)
		and _play_choice_card(_played_flight.card_id) != null)


func _sync_decision_intro() -> void:
	var alpha := 0.0 if _decision_intro_active() else 1.0
	_decision_dialog.modulate.a = alpha
	_decision_dialog._dim.modulate.a = alpha
	_piles_window.modulate.a = alpha


func _refresh_decision_dock() -> void:
	if is_instance_valid(_played_flight) and _play_has_choice(_played_flight.card_id):
		_played_flight.refresh_dock()


func _apply_result(err: int, events: Array, view: Dictionary) -> void:
	if err != GameServer.Error.OK:
		_refuse("Not allowed: %s" % _error_name(err))
	for evt: Dictionary in events:
		if evt.get("type") == "play_card" and not evt.has("hs_started"):
			evt["play_from"] = _play_origin(String(evt["player_id"]), String(evt["card_id"]))
	refresh(view)
	_react_to_events(events)
	_show_looks(events, view)
	# Витрина (крупный показ повышенной, купленной, съеденной карты) запускается
	# событиями — уже после refresh. Вопрос ждёт конца показа: иначе два
	# затемнения складываются в чёрный экран, а карту витрины закрывает окно.
	if _showcase.is_busy() or _hs_play.is_busy():
		_decision_dialog.visible = false
		_piles_window.visible = false


## "Look at the top N cards..." / "Reveal the top card": карты, которые эффект
## показал игроку, — окном (владелец, 2026-10-19: игрок должен их увидеть).
## Если следующий вопрос и так про эти же карты (Scry, "положи одну в руку"),
## окно не нужно. В реплее и у зрителя окна нет.
func _show_looks(events: Array, view: Dictionary) -> void:
	if replay_bar != null or watching:
		return
	var pd: Dictionary = view.get("pending_decision", {})
	var mine := String(pd.get("player_id", "")) == viewer_id
	var asked: Array = pd.get("legal_options", []) if mine else []
	var shown: Array = []
	var title := ""
	var owner := viewer_id
	for e in events:
		var evt: Dictionary = e
		var type := String(evt.get("type", ""))
		if String(evt.get("player_id", "")) != viewer_id:
			continue
		var cards: Array = []
		var what := "Top card of your deck"
		if type == "look_cards":
			cards = evt.get("cards", [])
			what = String(evt.get("what", "You look at"))
		elif type == "reveal_top":
			cards = [String(evt.get("card_id", ""))]
		if cards.is_empty():
			continue
		# окно Explore само показывает все просмотренные карты
		var covered := cards.all(func(c): return asked.has(c)) or (mine and String(pd.get("tag", "")) == "explore") \
			or (mine and cards.size() == 1 and String(pd.get("source_card", "")) == String(cards[0]))
		if not covered:
			shown = cards
			title = what
			owner = String(evt.get("owner", viewer_id))
	if not shown.is_empty():
		_pile_dialog.open_pile(title, shown, owner)


## Окно вопроса по виду (или скрыть его). Пока идёт витрина — скрыто, его
## покажет сигнал CardShowcase.finished. В реплее окна нет: оно закрывало бы
## доску, а ответ всё равно придёт следующим шагом.
func _show_decision(view: Dictionary) -> void:
	var source := String(view.get("pending_decision", {}).get("source_card", ""))
	if is_instance_valid(_played_flight) and source != _played_flight.card_id:
		if source != "":
			_played_flight.finish_immediately()
		elif _played_flight.is_docking():
			_played_flight.depart()
	_decision_dialog.update_from_view(view, viewer_id)
	var busy := _showcase.is_busy() or _hs_play.is_busy() or replay_bar != null or watching
	if busy:
		_decision_dialog.visible = false
	# Explore и Lamia — своим окном стопок (владелец, 2026-11-03); у
	# остальных за столом — обычная строка «ждём такого-то».
	var pd: Dictionary = view.get("pending_decision", {})
	if PilesWindow.handles(pd) and String(pd.get("player_id", "")) == viewer_id and not busy:
		_decision_dialog.visible = false
		_piles_window.show_decision(pd, viewer_id)
	elif busy and PilesWindow.handles(pd):
		_piles_window.visible = false
	else:
		_piles_window.close()
	_refresh_decision_dock()
	_sync_decision_intro()


# --- реплей ------------------------------------------------------------------

## Реплей сделал шаг: срез глазами нужного игрока; animate — с полётами фишек,
## витринами и сводкой, как в живой партии.
func show_replay(events: Array, animate: bool) -> void:
	server = replay_bar.server
	viewer_id = replay_bar.viewer()
	var view := StateView.for_player_with_pending(server.state, viewer_id, server.resolver.pending)
	if animate:
		_on_result(GameServer.Error.OK, events, view)
	else:
		refresh(view)
	if not server.state.game_over:
		_game_over_panel.visible = false
	elif _stats.is_empty():
		_set_stats(ReplayStats.collect(replay_bar.replay))


## Реплей перемотали: партия собрана заново, сводка — из recap (события
## последних ходов), без анимаций.
func replay_seeked(recap: Array) -> void:
	_hs_pending.clear()
	if is_instance_valid(_played_flight):
		_played_flight.hide()
		_played_flight.queue_free()
	_played_flight = null
	_feed.clear()
	show_replay([], false)
	_note_recap(recap)


## Экран статистики партии реплея (ReplayStats). Считается один раз — партия
## проигрывается целиком, это доли секунды. Щелчок по графику VP — перемотка.
func open_stats() -> void:
	if _stats.is_empty() and replay_bar != null:
		_set_stats(ReplayStats.collect(replay_bar.replay))
	if _stats.is_empty():
		return
	if stats_panel == null:
		stats_panel = ReplayStatsPanel.new(_stats, replay_bar != null)
		if replay_bar != null:
			stats_panel.turn_chosen.connect(func(p: int): replay_bar.seek(p))
		add_child(stats_panel)
	stats_panel.visible = true


## Статистика партии готова: график VP — на итоговом экране, GRAPHS — там же.
func _set_stats(stats: Dictionary) -> void:
	_stats = stats
	_game_over_panel.set_stats(stats, open_stats)


## Партия кончилась — статистика по её ходам (хотсит: ходы записаны здесь же,
## _replay_log). Сетевая партия ждёт реплей от сервера (_on_replay_received).
func _collect_hotseat_stats() -> void:
	if not _stats.is_empty() or _replay_ids.is_empty():
		return
	var header := ReplayBook.header_for(server.state, _replay_ids, _replay_seed, _replay_mode,
		server.with_mulligan, PlayerProfile.seats, "", "", _replay_log, board_data.get("schematic", {}))
	_set_stats(ReplayStats.collect({"header": header, "intents": _replay_log}))
	_save_bot_game()


## Партия против ботов — в user://bot_games/ (реплей ReplayBook): по ним
## разбираются ошибки ботов. Пишется в конце партии и при выходе из неё.
var bot_games_dir := "user://bot_games/"
var _bot_game_file := ""


func _save_bot_game() -> void:
	if bots.is_empty() or _replay_ids.is_empty() or _replay_log.is_empty() or server == null:
		return
	var header := ReplayBook.header_for(server.state, _replay_ids, _replay_seed, _replay_mode,
		server.with_mulligan, {}, viewer_id, "", _replay_log, board_data.get("schematic", {}))
	header["bots"] = bots.duplicate()
	header["bot_budget_ms"] = bot_budget_ms
	if _bot_game_file != "":
		ReplayBook.erase(_bot_game_file, bot_games_dir)
	_bot_game_file = ReplayBook.save(header, _replay_log, bot_games_dir)


## BUG REPORT из меню по Esc (этап Bug-1). Снимок — без самого меню. Запись
## прикладывается своя у хотсита и ботов, у реплея — сам реплей; онлайн её
## прикладывает сервер.
func _bug_extra() -> Dictionary:
	var extra := {"seat": viewer_id}
	if not _setup_evidence.is_empty() and server != null:
		extra["setup"] = _setup_evidence.duplicate(true)
		extra["current"] = BugReport.deck_summary(server.state)
	if server != null:
		extra["market"] = {"display": server.state.market.display.duplicate(),
			"deck": server.state.market.deck_size()}
		extra["supplies"] = server.state.supplies.counts.duplicate()
	if replay_bar != null:
		extra["replay_step"] = replay_bar.cursor
	return extra


func open_bug_report() -> BugReportWindow:
	var where := "hotseat"
	var record := {}
	if replay_bar != null:
		where = "replay"
		record = replay_bar.replay
	elif watching:
		where = "spectator"
	elif net != null:
		where = "online"
	else:
		where = "bots" if not bots.is_empty() else ("god" if god else "hotseat")
		if not _replay_ids.is_empty() and server != null:
			var header := ReplayBook.header_for(server.state, _replay_ids, _replay_seed, _replay_mode,
				server.with_mulligan, {}, viewer_id, "", _replay_log, board_data.get("schematic", {}))
			header["bots"] = bots.duplicate()
			record = {"header": header, "intents": _replay_log.duplicate()}
	return BugReportWindow.open(self, net, where, record, _bug_extra(), _pause_menu)


func _on_replay_received(replay: Dictionary) -> void:
	if _stats.is_empty():
		_set_stats(ReplayStats.collect(replay))


## Идёт показ (витрина карты): следующий шаг реплея подождёт.
func replay_busy() -> bool:
	return _showcase.is_busy() or _hs_play.is_busy()


## Чем громче событие на доске, тем сильнее её тряхнёт. Захват локации доска
## замечает сама (по смене владельца), а здесь — то, чего в расстановке войск
## не видно: убийство, вытеснение, возврат чужого войска или шпиона.
##
## Заодно здесь запускаются полёты фишек: из барака на доску (деплой,
## шпион), с места на место (move) и с доски обратно в барак (return).
## Фишки одного ответа сервера летят друг за другом (launched).
## Карта с эффектом Hearthstone, чьи действия сейчас идут: {cid, pid} или пусто.
var _hs_source: Dictionary = {}


## Действия карты с эффектом Hearthstone: если в сценарии карты есть эффекты действий
## (HsPlay SCRIPTS actions: supplant, return_spy, vp_site), они играют на месте цели;
## пока карта не отыграла все свои вопросы, по краям экрана висит её дымка. У Red Dragon
## действий нет — обычные анимации игры (владелец, 2026-10-21), только дымка.
func _hs_actions(events: Array) -> void:
	for e in events:
		var evt: Dictionary = e
		var kind := String(evt.get("type", ""))
		var pid := String(evt.get("player_id", ""))
		if kind == "play_card":
			var cid := String(evt.get("card_id", ""))
			if not _hs_source.is_empty():
				_hs_play.fog_off()
				_hs_source = {}
			if HsPlay.has(cid):
				_hs_source = {"cid": cid, "pid": pid}
			continue
		if _hs_source.is_empty() or pid != String(_hs_source["pid"]):
			continue
		var src := String(_hs_source["cid"])
		var quiet := pid != viewer_id
		var at: Variant = null
		match kind:
			"supplant":
				at = _board_panel.slot_global(String(evt.get("slot_id", "")))
			"return_spy":
				at = _board_panel.spy_departure_global(String(evt.get("site_id", "")))
			"gain_per_n":
				var control: Dictionary = _view.get("site_control", {})
				for site_id in _view.get("site_total_control", []):
					if String(control.get(site_id, "")) == pid:
						var p: Variant = _board_panel.site_global(String(site_id))
						if p != null:
							_hs_play.action(src, "vp_site", p, quiet)
		if at != null:
			_hs_play.action(src, kind, at, quiet)
	if _hs_source.is_empty():
		return
	# карта отыграла всё (вопросов больше нет) или ход ушёл — дымка уходит
	var pending: Dictionary = _view.get("pending_decision", {})
	if pending.is_empty() or String(_view.get("current_player", "")) != String(_hs_source["pid"]) \
			or bool(_view.get("game_over", false)):
		_hs_play.fog_off()
		_hs_source = {}


func _react_to_events(events: Array) -> void:
	_hs_actions(events)
	var power := 0.0
	var launched := 0
	var kills := 0
	# Изгои, выданные подряд одной картой: один показ на всех.
	var outcasts: Array[Dictionary] = []
	for e in events:
		var evt: Dictionary = e
		var pid := String(evt.get("player_id", ""))
		var started := false
		_sound_for(evt, pid)
		if String(evt.get("type", "")) != "give_insane_outcast" and not outcasts.is_empty():
			_showcase_outcasts(outcasts)
			outcasts = []
		match String(evt.get("type", "")):
			# "deploy" — действие за мечи (Power), "deploy_troop" — деплой картой.
			"deploy", "deploy_troop":
				# С "color" — войско взято из зала трофеев, а не из барака.
				started = not evt.has("color") \
					and _launch_troop(pid, String(evt.get("slot_id", "")), launched)
			"choose_starting_site":
				var slot_id := _board_panel.troop_slot_of(String(evt.get("site_id", "")), pid)
				started = _launch_troop(pid, slot_id, launched)
			"place_spy":
				started = _launch_spy(pid, String(evt.get("site_id", "")), launched)
			"move_troop":
				started = _move_troop(String(evt.get("owner", "")), String(evt.get("from", "")),
					String(evt.get("to", "")), launched)
			# Раскол (assassinate) или омут (supplant) прямо на месте — всё
			# рисует доска, см. BoardPanel.kill_at. Убийства — по очереди.
			"assassinate", "supplant":
				var supplant := String(evt.get("type", "")) == "supplant"
				if _board_panel.kill_at(String(evt.get("slot_id", "")), String(evt.get("victim", "")),
						pid, supplant, BoardPanel.KILL_STEP * kills):
					kills += 1
				else:
					power = maxf(power, SHAKE_KILL)
			"return_troop":
				power = maxf(power, SHAKE_NUDGE)
				started = _return_troop(String(evt.get("owner", "")), pid != viewer_id,
					String(evt.get("slot_id", "")), launched)
			"return_spy":
				power = maxf(power, SHAKE_NUDGE)
				started = _return_spy(String(evt.get("owner", "")), pid != viewer_id,
					String(evt.get("site_id", "")), launched)
			"return_own_spy":
				power = maxf(power, SHAKE_NUDGE)
				started = _return_spy(pid, pid != viewer_id, String(evt.get("site_id", "")), launched)
			# Свою покупку щелчком игрок и так видит (карта летит в сброс),
			# чужую — только витриной. Карта с альтернативным артом показывается
			# витриной всем, и покупателю тоже: оригинал на глазах превращается в арт.
			"recruit":
				var bought := String(evt.get("card_id", ""))
				var mine := pid == viewer_id
				if not mine or PlayerProfile.art_of(pid, bought) != "":
					_showcase_card(pid, bought, "RECRUITS",
						_market_rect(int(evt.get("market_index", -1))),
						"discard" if mine else "barracks", false, true)
			"recruit_supply":
				var cid := String(evt.get("card_id", ""))
				var mine := pid == viewer_id
				if not mine or PlayerProfile.art_of(pid, cid) != "":
					_showcase_card(pid, cid, "RECRUITS", _market_panel.supply_rect(cid),
						"discard" if mine else "barracks", false, true)
			"recruit_free":
				_showcase_card(pid, String(evt.get("card_id", "")), "RECRUITS",
					_market_rect(int(evt.get("market_index", -1))), "discard", false, true)
			# «... recruits an Insane Outcast»: изгоя навязали эффектом карты,
			# получатель сам его не брал — показываем всем, включая его самого.
			# Выдачи одной карты (идут подряд) собираются в один показ.
			"give_insane_outcast":
				outcasts.append(evt)
			"play_card":
				var played := String(evt.get("card_id", ""))
				# реплика карты (флейвор), если она озвучена; у карты с эффектом — свои звуки
				if not HsPlay.has(played):
					Sfx.voice(played, pid != viewer_id)
				# реплей (живая партия запускает эффект раньше, в _on_result)
				if HsPlay.has(played) and not evt.has("hs_started"):
					_hs_play.play(played, HsPlay.face_of(played, PlayerProfile.art_of(pid, played)), pid != viewer_id)
			"promote":
				_showcase_card(pid, String(evt.get("card_id", "")), "PROMOTES", null, "inner",
					String(evt.get("from", "")) == "top_of_deck")
			"devour":
				# Свою карту из руки или из игры игрок съел сам и знает об этом.
				if pid != viewer_id or String(evt.get("source", "")) == "market":
					_showcase_card(pid, String(evt.get("card_id", "")), "DEVOURS", null, "")
		if started:
			launched += 1
	if not outcasts.is_empty():
		_showcase_outcasts(outcasts)
	if power > 0.0:
		_board_panel.shake(power)
	_note_recap(events, true)


## Звук события: сыгранная карта — шлепок, покупка — монеты. Ходы соперника
## звучат тише своих.
const EVENT_SOUNDS := {
	"play_card": "card",
	"recruit": "coins", "recruit_supply": "coins", "recruit_free": "coins",
}


func _sound_for(evt: Dictionary, pid: String) -> void:
	var sound: String = "" if evt.has("hs_started") else EVENT_SOUNDS.get(String(evt.get("type", "")), "")
	if sound != "":
		Sfx.play(sound, pid != viewer_id)


## Один показ на все изгои одной карты (решение владельца, 2026-09-27:
## девять одинаковых показов подряд после Ghoul и Demogorgon — затянуто):
## ряд крупных изгоев, по одному на получателя, над каждым плашка его цвета
## «RED RECRUITS ×2», потом каждая копия улетает к своему получателю. Ряд
## идёт в порядке бараков слева направо, чтобы копии не летели крест-накрест.
func _showcase_outcasts(gives: Array[Dictionary]) -> void:
	var slots: Array[Dictionary] = []
	for evt in gives:
		var pid := String(evt.get("player_id", ""))
		var count := int(evt.get("count", 1))
		slots.append({
			"text": EventLogPanel.player_name(pid).to_upper() + " RECRUITS" \
				+ (" ×%d" % count if count > 1 else ""),
			"colour": BoardPanel.colour(pid, PixelTheme.GOLD),
			"to": _showcase_target(pid, "discard"),
			"shader": PlayerProfile.shader_of(pid),
		})
	slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["to"] as Vector2).x < (b["to"] as Vector2).x)
	_showcase.show_row(Supplies.INSANE_OUTCAST, slots)


## Подписи сводки хода для событий, которые в неё попадают.
const RECAP_TAGS := {
	"recruit": "BOUGHT", "recruit_supply": "BOUGHT", "recruit_free": "BOUGHT",
	"promote": "PROMOTED", "devour": "DEVOURED",
}


## Пополняет сводку ходов (колонку слева) сыгранными картами, покупками,
## промоутами и devour всех игроков; конец хода начинает в ней новый блок.
func _note_recap(events: Array, animate_plays: bool = false) -> void:
	for e in events:
		var evt: Dictionary = e
		var type := String(evt.get("type", ""))
		if RECAP_TAGS.has(type):
			var pid := String(evt.get("player_id", ""))
			var cid := String(evt.get("card_id", ""))
			if pid != "" and cid != "":
				_feed.add(pid, cid, RECAP_TAGS[type])
		elif type == "play_card":
			var pid := String(evt.get("player_id", ""))
			var cid := String(evt.get("card_id", ""))
			var slot := _feed.add_played(pid, cid)
			if animate_plays:
				var revealed := evt.has("hs_started")
				var face: Texture2D = evt.get("revealed_face") if revealed else CardView.mini_texture(cid, PlayerProfile.art_of(pid, cid))
				var flight := _launch_play(cid, evt.get("play_from", Rect2()), face, revealed)
				if is_instance_valid(flight):
					flight.park_at(slot, _feed)
					if _play_has_choice(cid):
						# Над затемнением, как и сама карта внутри окна.
						flight.z_index = 1002
						flight.docked.connect(func():
							if _played_flight == flight:
								_sync_decision_intro())
						flight.dock_to(_play_choice_card.bind(cid), pid)
						_sync_decision_intro()
					elif revealed:
						flight.depart()
					else:
						flight.hold_then_depart()
		elif type == "jarlaxle":
			# Карту соперника разыграли за него: она — его сыгранная карта.
			_feed.add_to_turn(String(evt.get("rival", "")), String(evt.get("card_id", "")), "PLAYED")
		elif RECAP_PLAYS.has(type):
			# Сыграна не из руки (Lamia, рынок, съеденные, отложенная) — тоже
			# сыгранная карта игрока (владелец, 2026-11-03).
			_feed.add_played(String(evt.get("player_id", "")), String(evt.get("card_id", "")))
		elif RECAP_CARDS.has(type):
			var who_c := String(evt.get("player_id", ""))
			var cards: Array = evt.get("cards", [evt.get("card_id", "")])
			for c in cards:
				if String(c) != "":
					_feed.add_to_turn(who_c, String(c), RECAP_CARDS[type])
			# Guardian Brute, Sylgar: открытая карта дала VP — строкой VP её хозяина.
			if type == "brute_reveal" or type == "sylgar":
				_feed.add_stat(who_c, "vp", int(evt.get("amount", 0)))
		elif type == "steal_vp":
			_feed.add_stat(String(evt.get("player_id", "")), "steal", int(evt.get("amount", 0)),
				String(evt.get("from", "")))
		elif type == "board_vp_claim":
			_feed.add_stat(String(evt.get("player_id", "")), "vp", 1, "", ["site:" + String(evt.get("site_id", ""))])
		elif type == "discard" or type == "force_discard":
			_feed.add_discard(String(evt.get("player_id", "")), String(evt.get("card_id", "")))
		elif type == "give_insane_outcast":
			# «... recruits an Insane Outcast»: карта изгоя столько раз,
			# сколько выдано, в блок ходящего; подпись цвета получившего.
			for i in range(int(evt.get("count", 1))):
				_feed.add_to_turn(String(evt.get("player_id", "")), Supplies.INSANE_OUTCAST, "OUTCAST")
		elif type == "removed_to_supply":
			# Изгой вместо devour/promote вернулся в запас — своя группа.
			_feed.add_to_turn(String(evt.get("player_id", "")), String(evt.get("card_id", "")), "TO SUPPLY")
		elif type == "market_mulligan" or type == "market_mulligan_skip":
			# Муллиган рынка — свой блок игрока в MOVES (владелец, 2026-10-15).
			_feed.add_mulligan(String(evt.get("player_id", "")), String(evt.get("card_id", "")),
				String(evt.get("new_card_id", "")))
		elif type == "turn_ended":
			_feed.end_turn()
		elif type == "turn_income":
			var who := String(evt.get("player_id", ""))
			_feed.add_stat(who, "mark_influence", int(evt.get("marker_influence", 0)), "",
				_site_places(evt.get("marker_site_ids", [])))
			_feed.add_stat(who, "a2_power", int(evt.get("a2_power", 0)), "", _a2_places())
			_feed.add_stat(who, "a2_influence", int(evt.get("a2_influence", 0)), "", _a2_places())
		elif type == "vp_income":
			# VP бонуса A2 и маркеров — своими строками. Банк VP мог выдать
			# меньше просимого: тогда сперва A2, потом маркеры.
			var who_vp := String(evt.get("player_id", ""))
			var granted := int(evt.get("granted", 0))
			var a2_vp := mini(int(evt.get("cluster_bonus", 0)), granted)
			var mark_vp := mini(int(evt.get("markers", 0)), granted - a2_vp)
			_feed.add_stat(who_vp, "a2_vp", a2_vp, "", _a2_places())
			_feed.add_stat(who_vp, "mark_vp", mark_vp, "", _site_places(evt.get("marker_site_ids", [])))
			_feed.add_stat(who_vp, "vp", granted - a2_vp - mark_vp)
		elif RECAP_STATS.has(type):
			var stat: Array = RECAP_STATS[type]
			var amount := 1
			if stat[0] == "vp":
				amount = int(evt.get("granted", evt.get("amount", 0)))
				if type == "gain_per_n" and String(evt.get("resource", "")) != "vp":
					continue
			# Возврат шпиона эффектом карты пишет хозяина в "owner".
			var mark := String(evt.get(stat[1], evt.get("owner", ""))) if stat[1] != "" else ""
			_feed.add_stat(String(evt.get("player_id", "")), stat[0], amount, mark,
				_event_places(evt))


## Три города бонуса A2 как места доски ("site:<id>") — строки A2 в сводке
## подсвечивают их. Пусто, если гекса A2 нет.
func _a2_places() -> Array:
	var places: Array = []
	var sites: Dictionary = board_data.get("sites", {})
	for site_id: String in sites:
		if ClusterBonus.SITE_NAMES.has(String((sites[site_id] as Dictionary).get("name", ""))):
			places.append("site:" + site_id)
	return places


## Локации по id как места доски ("site:<id>").
static func _site_places(site_ids: Array) -> Array:
	var places: Array = []
	for site_id in site_ids:
		places.append("site:" + String(site_id))
	return places


## Где на доске было действие evt — для подсветки при наведении на строку
## сводки (см. BoardPanel.show_places).
static func _event_places(evt: Dictionary) -> Array:
	var places: Array = []
	match String(evt.get("type", "")):
		"deploy", "deploy_troop", "return_troop":
			places.append("slot:" + String(evt.get("slot_id", "")))
		"assassinate":
			places.append("kill:" + String(evt.get("slot_id", "")))
		"supplant":
			places.append("supplant:" + String(evt.get("slot_id", "")))
		"move_troop":
			places.append("slot:" + String(evt.get("from", "")))
			places.append("slot:" + String(evt.get("to", "")))
		"place_spy", "return_spy", "return_own_spy":
			places.append("site:" + String(evt.get("site_id", "")))
	return places.filter(func(p: String) -> bool: return not p.ends_with(":"))


## Строки действий сводки: тип события -> [ключ TurnFeed.STATS, поле события
## с цветом квадратика ("" — без квадратика)].
const RECAP_STATS := {
	"deploy": ["deploy", ""], "deploy_troop": ["deploy", ""],
	"move_troop": ["move", ""],
	"assassinate": ["kill", "victim"], "supplant": ["supplant", "victim"],
	"return_troop": ["return", "owner"],
	"place_spy": ["spy", ""],
	"return_spy": ["spy_back", "spy_owner"], "return_own_spy": ["spy_back", "player_id"],
	"take_trophy": ["trophy", "hall"],
	"gain_vp": ["vp", ""], "gain_per_n": ["vp", ""],
	"bribe": ["bribe", "to"],
	# ключевые действия New Era (владелец, 2026-11-03: в MOVES — всё главное)
	"retain": ["retain", ""], "explore": ["explore", ""],
	"market_troop": ["market_troop", ""], "market_spy": ["market_spy", ""],
	"swap_troops": ["swap", ""], "steal_marker": ["steal_marker", ""],
	"frostbite": ["frostbite", ""], "extra_turn": ["extra_turn", ""],
}

## Карты, сыгранные не из руки: событие -> строка PLAYED в сводке.
const RECAP_PLAYS := ["rival_play", "play_free", "set_aside_play", "play_from_market", "play_from_devoured"]
## Открытые карты, что попали в руку или дали VP: событие -> группа сводки.
const RECAP_CARDS := {
	"brute_reveal": "REVEALED", "sylgar": "REVEALED",
	"explore_take": "TO HAND", "discard_to_hand": "TO HAND", "inner_to_hand": "TO HAND",
	"gain_card": "GAINED", "copy_card": "COPIED",
}


## Крупный показ карты cid, которую взял pid (см. CardShowcase).
##   from — прямоугольник, откуда карта прилетает (глобальный), или null;
##   dest — куда улетает: "barracks" (к игроку), "discard", "inner" (для
##          зрителя — в его стопку, для соперника — в его барак) или "" —
##          рассыпается (съедена).
func _showcase_card(pid: String, cid: String, verb: String, from: Variant, dest: String,
		face_down: bool = false, morph: bool = false) -> void:
	if cid == "":
		return
	var start: Variant = null
	if from != null and (from as Rect2).size.x >= 1.0:
		start = (from as Rect2).get_center() - get_global_position()
	var to: Variant = _showcase_target(pid, dest) if dest != "" else null
	var colour: Color = BoardPanel.colour(pid, PixelTheme.GOLD)
	_showcase.show_card(cid, "%s %s" % [EventLogPanel.player_name(pid).to_upper(), verb],
		colour, start, to, face_down, PlayerProfile.back_of(pid), PlayerProfile.art_of(pid, cid), morph,
		PlayerProfile.shader_of(pid))


## Куда улетает карта витрины, взятая pid: для зрителя — в его стопку
## ("discard" / "inner"), для соперника — в его барак.
func _showcase_target(pid: String, dest: String) -> Vector2:
	if pid == viewer_id and dest == "discard":
		return _deck_tracker.discard_rect().get_center() - get_global_position()
	if pid == viewer_id and dest == "inner" and _pile_inner.visible:
		return _pile_inner.get_global_rect().get_center() - get_global_position()
	var at: Variant = _barracks_at(pid)
	return at if at != null else Vector2(size.x * 0.5, -CardView.MINI_SIZE.y)


## Фишка войска owner — такая же, как на доске.
func _troop_token(owner: String) -> FlyingToken:
	var token := FlyingToken.new()
	token.texture = _board_panel.troop_token(owner)
	token.texture_zoom = _board_panel.token_zoom()
	token.colour = BoardPanel.troop_colour(owner)
	token.half = _board_panel.troop_radius()
	return token


func _spy_token(owner: String) -> FlyingToken:
	var token := FlyingToken.new()
	token.spy = true
	token.colour = BoardPanel.troop_colour(owner)
	token.half = _board_panel.spy_half()
	return token


## Середина прямоугольника барака pid в координатах экрана или null.
func _barracks_at(pid: String) -> Variant:
	var at: Variant = _barracks.box_global_centre(pid)
	return (at as Vector2) - get_global_position() if at != null else null


## Глобальная точка доски (или null) в координатах экрана.
func _board_at(global: Variant) -> Variant:
	return (global as Vector2) - get_global_position() if global != null else null


## Войско pid вылетает из его барака в место slot_id. Состояние уже
## применено — войско на доске стоит, доска лишь прячет его до конца полёта.
## Если к этому виду место уже занял кто-то другой (выставили и тут же
## убили), не летим. Возвращает true, если полёт начался.
func _launch_troop(pid: String, slot_id: String, order: int) -> bool:
	if slot_id == "" or String((_view.get("troops", {}) as Dictionary).get(slot_id, "")) != pid:
		return false
	var from: Variant = _barracks_at(pid)
	var to: Variant = _board_at(_board_panel.slot_global(slot_id))
	if from == null or to == null:
		return false
	_fly_to_board(_troop_token(pid), from, to, "troop|" + slot_id, order,
		func() -> void: _barracks.kick(pid))
	return true


## Удар по войску victim (см. BoardPanel.kill_at): стоп-кадр, цифра зала
## трофеев killer вспыхивает. Ничего не летит (решение владельца, 2026-09-28):
## трофей просто засчитывается.
func _on_kill_struck(_slot_id: String, victim: String, killer: String, _supplant: bool) -> void:
	_hitstop(KILL_HITSTOP)
	_players_panel.flash_trophy(killer, victim)


## Шпион pid вылетает из барака к локации site_id.
func _launch_spy(pid: String, site_id: String, order: int) -> bool:
	var from: Variant = _barracks_at(pid)
	var to: Variant = _board_at(_board_panel.spy_global(site_id, pid))
	if from == null or to == null:
		return false
	_fly_to_board(_spy_token(pid), from, to, "spy|%s|%s" % [site_id, pid], order,
		func() -> void: _barracks.kick(pid))
	return true


## Move: войско owner срывается с места from_slot (облачко пыли) и
## врезается в to_slot так же, как при деплое.
func _move_troop(owner: String, from_slot: String, to_slot: String, order: int) -> bool:
	if owner == "" or String((_view.get("troops", {}) as Dictionary).get(to_slot, "")) != owner:
		return false
	var from: Variant = _board_at(_board_panel.slot_global(from_slot))
	var to: Variant = _board_at(_board_panel.slot_global(to_slot))
	if from == null or to == null:
		return false
	var colour := BoardPanel.troop_colour(owner)
	_fly_to_board(_troop_token(owner), from, to, "troop|" + to_slot, order,
		func() -> void: _board_panel.dust_at_slot(from_slot, colour))
	return true


## Return: войско срывается с места и улетает в барак хозяина, барак
## вспыхивает, принимая его. У белых (нейтральных) войск барака нет — они
## взлетают и тают на месте. Отрыв от доски — звук «сняли фишку»; quiet —
## снимает соперник.
func _return_troop(owner: String, quiet: bool, slot_id: String, order: int) -> bool:
	var from: Variant = _board_at(_board_panel.slot_global(slot_id))
	if owner == "" or from == null:
		return false
	var colour := BoardPanel.troop_colour(owner)
	_fly_to_barracks(_troop_token(owner), owner, from, order,
		func() -> void:
			Sfx.play("lift", quiet)
			_board_panel.dust_at_slot(slot_id, colour))
	return true


## Шпион owner улетает от локации site_id обратно в барак.
func _return_spy(owner: String, quiet: bool, site_id: String, order: int) -> bool:
	var from: Variant = _board_at(_board_panel.spy_departure_global(site_id))
	if owner == "" or from == null:
		return false
	_fly_to_barracks(_spy_token(owner), owner, from, order,
		func() -> void: Sfx.play("lift", quiet))
	return true


## Полёт на доску: в конце доска ставит фишку key на место с ударом (land),
## войско — ещё и со стоп-кадром. До того доска её прячет.
func _fly_to_board(token: FlyingToken, from: Vector2, to: Vector2, key: String,
		order: int, on_start: Callable) -> void:
	# Запас на случай, если полёт оборвётся: доска поставит фишку сама.
	_board_panel.hold_arrival(key, _flight_duration(order) + 0.5)
	var heavy := not token.spy
	_fly(token, from, to, order, on_start,
		func(t: float) -> void: _board_panel.set_arrival_progress(key, t),
		func() -> void:
			_board_panel.land(key, heavy)
			if heavy:
				_hitstop(TOKEN_HITSTOP))


## Полёт в барак owner: фишка уменьшается к концу и «ныряет» в прямоугольник,
## тот вспыхивает. Барака нет (белое войско) — фишка взлетает и тает.
func _fly_to_barracks(token: FlyingToken, owner: String, from: Vector2, order: int,
		on_start: Callable) -> void:
	var to: Variant = _barracks_at(owner)
	if to == null:
		_fly(token, from, from + Vector2(0, -TOKEN_ARC * 0.5), order, on_start,
			func(t: float) -> void: token.modulate.a = 1.0 - t, Callable())
		return
	_fly(token, from, to, order, on_start, Callable(),
		func() -> void: _barracks.kick(owner))


func _flight_duration(order: int) -> float:
	return TOKEN_STAGGER * order + TOKEN_HOP_TIME + TOKEN_HANG_TIME + TOKEN_FLIGHT_TIME


## Общий полёт фишки из from в to (координаты экрана). Позиция и масштаб —
## только целые, как всё на пиксельном экране.
##
## Три фазы: выскочить в сторону цели (и сразу вырасти вдвое — «поднялась к
## камере»), коротко зависнуть, полететь по дуге с разгоном — фишка не
## тормозит у цели, а врезается в неё. on_start — в момент вылета, on_step(t)
## — на каждом шаге полёта, on_end — в момент прибытия.
func _fly(token: FlyingToken, from: Vector2, to: Vector2, order: int,
		on_start: Callable, on_step: Callable, on_end: Callable) -> void:
	var hop := from + (to - from).normalized() * TOKEN_HOP
	var delay := TOKEN_STAGGER * order

	token.position = from.round()
	token.visible = false
	token.z_index = 6
	add_child(token)

	var mid := hop.lerp(to, 0.5) + Vector2(0, -TOKEN_ARC)
	# Барак у самого верха экрана: выше него дуга ушла бы за край. Тогда
	# фишка летит почти горизонтально и потом падает на место.
	mid.y = maxf(mid.y, minf(hop.y, to.y) - TOKEN_HOP)
	var tween := token.create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_callback(func() -> void:
		token.visible = true
		token.set_magnify(2)
		if on_start.is_valid():
			on_start.call())
	tween.tween_method(func(t: float) -> void:
			token.move_to(from.lerp(hop, t)),
		0.0, 1.0, TOKEN_HOP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_interval(TOKEN_HANG_TIME)
	tween.tween_method(func(t: float) -> void:
			token.move_to(hop.lerp(mid, t).lerp(mid.lerp(to, t), t))
			token.set_magnify(2 if t < TOKEN_BIG_UNTIL else 1)
			if on_step.is_valid():
				on_step.call(t),
		0.0, 1.0, TOKEN_FLIGHT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		if on_end.is_valid():
			on_end.call()
		token.queue_free())


## Стоп-кадр: вся игра замирает на seconds секунд настоящего времени.
## Таймер идёт мимо Engine.time_scale, иначе он замер бы вместе со всеми.
## Сетевую логику не трогает: замирают только анимации и таймер хода. Потом
## время снова идёт со скоростью анимаций из настроек.
func _hitstop(seconds: float) -> void:
	Engine.time_scale = 0.0
	get_tree().create_timer(seconds, true, false, true).timeout.connect(
		func() -> void: Engine.time_scale = GameSettings.anim_speed())


func _exit_tree() -> void:
	_record_local_completion()
	# Экран закрыли посреди стоп-кадра — время не должно остаться стоящим.
	Engine.time_scale = 1.0
	# Бот ещё думает — дождаться (не дольше его бюджета), иначе поток
	# останется работать с партией, которой уже нет.
	if _bot_thread != null:
		_bot_thread.wait_to_finish()
		_bot_thread = null
	_save_bot_game()
	# Вышли из партии — музыка главного меню, без приглушения.
	Music.set_mood("menu")
	Music.set_muffled(false)


static func _error_name(err: int) -> String:
	match err:
		GameServer.Error.NOT_YOUR_TURN: return "it is not your turn"
		GameServer.Error.AWAITING_DECISION: return "answer the card's question first"
		GameServer.Error.NO_DECISION_PENDING: return "there is no question to answer"
		GameServer.Error.INVALID_ACTION: return "this action is not legal right now"
		GameServer.Error.GAME_OVER: return "the game is over"
		GameServer.Error.PAUSED: return "the game is paused"
		_: return "error %d" % err


## Таймер хода. Отсчёт начинается заново на каждой смене ходящего; когда время
## вышло, интерфейс сам жмёт End turn — тем же намерением, что и щелчок мышью.
## Пока на экране висит вопрос карты, завершить ход нельзя, поэтому таймер ждёт
## ответа и завершает ход сразу после него. Если же отвечает не ходящий, а
## другой игрок, таймер ходящего стоит на паузе.
func _process(delta: float) -> void:
	# Скорость анимаций из настроек — это Engine.time_scale (0 — стоп-кадр).
	# Таймеры хода и удержаний идут по настоящему времени: у всех игроков
	# сети одинаково, какая бы скорость у кого ни стояла.
	if Engine.time_scale > 0.0 and Engine.time_scale != GameSettings.anim_speed():
		Engine.time_scale = GameSettings.anim_speed()
	var real := delta / Engine.time_scale if Engine.time_scale > 0.0 else 0.0
	if _timer_label == null or _view.is_empty():
		return
	_pulse_end_turn(delta)
	_tick_space_hold(real)
	_tick_tab(real)
	_tick_pause(real)
	if replay_bar != null or watching:
		# В реплее времени хода нет — партия идёт сама; зритель отстаёт на ход.
		_timer_label.text = "--:--"
		return
	if not bots.is_empty() and not bool(_view["game_over"]):
		_tick_bots(delta)
	if bool(_view["game_over"]):
		_timer_label.text = "--:--"
		_timer_label.add_theme_color_override("font_color", Color(0.5, 0.49, 0.56))
		return
	if god:
		# Режим бога: ход без таймера, вопросы карт тоже ждут сколько угодно.
		_timer_label.text = "GOD"
		_timer_label.add_theme_color_override("font_color", PixelTheme.GOLD)
		return
	var current := acting_player(_view)
	# Рядом с кнопкой хода — предупреждение о последнем круге.
	var last_round := bool(_view["game_end_triggered"])
	if _last_round_label.visible != last_round:
		if last_round:
			Sfx.play("last_round")
		_last_round_label.visible = last_round
	if not bool((_view.get("clock", {}) as Dictionary).get("enabled", true)):
		_timer_label.text = "--:--"
		return
	var pending: Dictionary = _view.get("pending_decision", {})
	if current != _timed_player:
		_timed_player = current
		_time_left = TURN_SECONDS
		_timed_played = _played_count(current)
		_early_played = 0
		_bonus_request = ""
		_auto_answered = false
	_add_turn_bonus(current)
	# Пока на вопрос карты отвечает другой игрок (например, сбрасывает карту
	# по эффекту), время ходящего не тратится — идёт таймер ответа.
	if not pending.is_empty() and String(pending.get("player_id", "")) != current:
		_tick_decision_timer(pending, real)
		return
	_decision_key = ""
	# Пока открыто меню паузы или сетевая партия на паузе, таймер хода стоит.
	if not _clock_stopped():
		var before := _time_left
		_time_left = maxf(0.0, _time_left - real)
		# Своему ходу осталось TIME_LOW_SECONDS — звук (владелец, 2026-11-04).
		if current == viewer_id and before > TIME_LOW_SECONDS and _time_left <= TIME_LOW_SECONDS:
			Sfx.play("time_low")
	_show_time(_time_left)

	# Стартовая расстановка: End turn недоступна, по нулю локация выбирается сама.
	if _time_left <= 0.0 and _is_starting_pick(_view) and current == viewer_id \
			and not _auto_answered and not (pending.get("legal_options", []) as Array).is_empty():
		_auto_answered = true
		_note("Time is up — the market is kept." if String(pending.get("tag", "")) == "market"
			else "Time is up — a starting site was chosen automatically.")
		_on_decision_answer(auto_decision_answer(pending["legal_options"]))
	if _time_left <= 0.0 and not _auto_ending and current == viewer_id \
			and not _end_turn_button.disabled:
		_auto_ending = true
		_note("Time is up — the turn ends automatically.")
		send(Intent.end_turn(current))
		_auto_ending = false


## Удержание пробела: копится, пока пробел зажат и End turn доступна; через
## GameSettings.hold_seconds() ход заканчивается, как от щелчка. Чтобы закончить и
## следующий ход, пробел надо отпустить и зажать снова.
func _tick_space_hold(delta: float) -> void:
	if not is_equal_approx(_hold_hint_seconds, GameSettings.hold_seconds()):
		_refresh_end_tip(String(_view.get("current_player", "")))
	if _space_held and not _end_turn_button.disabled and not _pause_menu.visible:
		_space_hold += delta
	else:
		_space_hold = 0.0
	if _space_hold >= GameSettings.hold_seconds():
		_space_held = false
		_space_hold = 0.0
		_on_action_requested("end_turn")
	var part := _space_hold / GameSettings.hold_seconds()
	_space_fill.position = _end_turn_button.position
	_space_fill.size = Vector2(floorf(_end_turn_button.size.x * part), _end_turn_button.size.y)


## Стопка подтверждает добавки, выданные до анимации. Карты, сыгранные
## из других зон эффектом, по-прежнему получают свою добавку здесь.
func _add_turn_bonus(current: String) -> void:
	if _view.has("clock"):
		return
	var bonus := 0
	var played := _played_count(current)
	if played > _timed_played:
		bonus += played - _timed_played
	_timed_played = played
	var credited := mini(bonus, _early_played)
	_early_played -= credited
	bonus -= credited
	if bonus > 0:
		_time_left = minf(TURN_MAX_SECONDS, _time_left + TURN_BONUS_SECONDS * bonus)


func _advance_play_time() -> float:
	var before := _time_left
	_time_left = minf(TURN_MAX_SECONDS, _time_left + TURN_BONUS_SECONDS)
	_early_played += 1
	if _timer_label != null:
		_show_time(_time_left)
	return _time_left - before


## Ответ учитывается до очереди анимаций: соперник тоже видит добавку сразу.
func _credit_play_time(err: int, events: Array) -> void:
	if replay_bar != null or watching or god or _view.is_empty():
		return
	if err != GameServer.Error.OK:
		if _bonus_request != "":
			_time_left = maxf(0.0, _time_left - _bonus_request_seconds)
			_early_played = maxi(0, _early_played - 1)
			_bonus_request = ""
		return
	for evt: Dictionary in events:
		if evt.get("type") == "retain" and String(evt.get("player_id", "")) == _timed_player \
				and String(evt.get("card_id", "")) == _bonus_request and _bonus_request != "":
			_time_left = maxf(0.0, _time_left - _bonus_request_seconds)
			_early_played = maxi(0, _early_played - 1)
			_bonus_request = ""
		if evt.get("type") != "play_card" or String(evt.get("player_id", "")) != _timed_player:
			continue
		if _bonus_request != "" and String(evt.get("card_id", "")) == _bonus_request:
			_bonus_request = ""
		else:
			_advance_play_time()


func _played_count(player_id: String) -> int:
	var p: Dictionary = (_view.get("players", {}) as Dictionary).get(player_id, {})
	return (p.get("played_pile", []) as Array).size()


func _restore_room_clock(view: Dictionary) -> void:
	var clock: Dictionary = view.get("clock", {})
	if clock.is_empty():
		return
	_timed_player = String(clock["player"])
	_time_left = float(clock["left"])
	_timed_played = ((view.get("players", {}) as Dictionary).get(_timed_player, {}).get("played_pile", []) as Array).size()
	_early_played = 0
	var pd: Dictionary = view.get("pending_decision", {})
	_decision_key = "%s|%s|%s|%s|%s" % [pd.get("player_id", ""), pd.get("prompt", ""),
		pd.get("tag", ""), pd.get("source_card", ""), str(pd.get("legal_options", []))]
	_decision_left = float(clock["decision_left"])
	var elapsed := maxf(0.0, float(Time.get_ticks_msec() - int(view.get("clock_received_at", Time.get_ticks_msec()))) / 1000.0)
	if not is_paused():
		if not pd.is_empty() and String(pd.get("player_id", "")) != _timed_player:
			_decision_left = maxf(0.0, _decision_left - elapsed)
		else:
			_time_left = maxf(0.0, _time_left - elapsed)
	_auto_answered = false


func _show_time(seconds: float) -> void:
	var left := int(ceilf(seconds))
	_timer_label.text = "%d:%02d" % [left / 60, left % 60]
	_timer_label.add_theme_color_override("font_color",
		Color(0.95, 0.38, 0.32) if seconds <= 20.0 else Color(0.78, 0.76, 0.86))


## Таймер ответа на чужую карту: у всех на месте таймера хода идёт отсчёт
## отвечающего; по нулю его собственный клиент сам выбирает ответ.
func _tick_decision_timer(pending: Dictionary, delta: float) -> void:
	var key := "%s|%s|%s|%s|%s" % [pending.get("player_id", ""), pending.get("prompt", ""),
		pending.get("tag", ""), pending.get("source_card", ""), str(pending.get("legal_options", []))]
	if key != _decision_key:
		_decision_key = key
		_decision_left = DECISION_SECONDS
		_auto_answered = false
	if not _clock_stopped():
		_decision_left = maxf(0.0, _decision_left - delta)
	_show_time(_decision_left)
	if _decision_left > 0.0 or _auto_answered or String(pending["player_id"]) != viewer_id:
		return
	var options: Array = pending.get("legal_options", [])
	if options.is_empty():
		return
	_auto_answered = true
	_note("Time is up — an answer was chosen automatically.")
	_on_decision_answer(auto_decision_answer(options))


func _clock_stopped() -> bool:
	return _pause_menu.visible or is_paused() or _local_pause


## Ответ по истечении времени: отказ, если он разрешён ("" / -1 / false),
## иначе первый допустимый вариант.
static func auto_decision_answer(options: Array) -> Variant:
	for o in options:
		match typeof(o):
			TYPE_STRING, TYPE_STRING_NAME:
				if String(o) == "":
					return o
			TYPE_INT, TYPE_FLOAT:
				if o == -1:
					return o
			TYPE_BOOL:
				if not o:
					return o
	return options[0]


## Настроение музыки (см. Music.MOODS): итоги, последний круг, мой ход или
## ожидание соперника. В хотсите за экраном всегда тот, кто ходит.
static func music_mood(view: Dictionary, viewer: String, hotseat: bool) -> String:
	if bool(view.get("game_over", false)):
		return "end"
	if bool(view.get("game_end_triggered", false)):
		return "tension"
	return "turn" if hotseat or acting_player(view) == viewer else "wait"


## Конец партии звучит один раз: победная мелодия или грустная. В хотсите
## «проигравшего» за экраном нет — всегда победная.
func _record_local_completion() -> void:
	if _local_completion_recorded or net!=null or replay_bar!=null or server==null or not server.state.game_over:return
	_local_completion_recorded=true
	local_game_completed.emit()

func _sound_game_over(view: Dictionary) -> void:
	if _game_over_heard or not bool(view.get("game_over", false)):
		return
	_game_over_heard = true
	_record_local_completion()
	var won := net == null or (view.get("winners", []) as Array).has(viewer_id)
	Sfx.play("victory" if won else "defeat")


func refresh(view: Dictionary) -> void:
	# Initial/reconnect views enter here without a result event.
	_restore_room_clock(view)
	if _board_seed_label != null:
		_board_seed_label.text = "BOARD SEED: %s" % (str(int(board_data["seed"])) if board_data.has("seed") else "--")
	_view = view
	BoardPanel.team_of = view.get("teams", BoardPanel.team_of)
	# Живой текст карт: новые числа — и уже показанные живые карты перерисовываются.
	CardView.live_data = view.get("live", {})
	if is_inside_tree():
		get_tree().call_group("live_cards", "refresh_live")
	_refresh_turn(view)
	_barracks.update_from_view(view)
	_game_over_panel.update_from_view(view)
	_sound_game_over(view)
	Music.set_mood(music_mood(view, viewer_id, net == null))
	_refresh_hand(view)
	_market_panel.update_from_view(view)
	_board_panel.update_from_view(view, viewer_id, board_data)
	_show_decision(view)
	_refresh_played(view)
	_refresh_piles(view)
	_refresh_actions(view)
	if _god_panel != null:
		_god_panel.show_turn(String(view.get("current_player", "")))
	# Появился или ушёл ghost — рынок вырос или сжался на ряд, колонку
	# раскладываем заново.
	if not is_equal_approx(_market_panel.get_combined_minimum_size().y, _market_panel.size.y):
		_layout()


## Чей сейчас ход — на самой кнопке End turn (решение владельца, 2026-09-19).
func _refresh_turn(view: Dictionary) -> void:
	var current := acting_player(view)
	if bool(view["game_over"]):
		_turn_label.text = "GAME OVER"
		_turn_label.add_theme_color_override("font_color", PixelTheme.GOLD)
		_turn_emblem.visible = false
		_end_label.text = ""
		return
	_announce_turn(view)
	# Герб показывает, чей ход. Имя игрока — в подсказке.
	_turn_label.text = ""
	_turn_emblem.visible = true
	var emblem := PlayerProfile.emblem_of(current)
	var key := current + ":" + emblem
	if _turn_emblem_key != key:
		_turn_emblem_key = key
		_turn_emblem.texture = ImageTexture.create_from_image(
			SchematicPainter.token(EventLogPanel.player_color(current), emblem))
	_refresh_end_tip(current)
	# Сетевая партия, ход чужой: показываем герб игрока, сама кнопка серая
	# (решение владельца, 2026-09-27).
	if replay_bar != null or watching:
		_end_label.text = "REPLAY" if replay_bar != null else "WATCHING"
		_end_label.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
		return
	if net != null and current != viewer_id:
		_end_label.text = "WAITING"
		_end_label.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
		return
	_end_label.text = "END TURN"
	_end_label.remove_theme_color_override("font_color")


## Ход перешёл к другому игроку — баннер по центру доски: в хотсите
## «BLUE'S TURN» (за экран садится другой человек), в сети «YOUR TURN» только
## своему. Стартовая расстановка баннера не даёт: там вопрос и так написан
## под таблицей игроков.
##
## В сети, если окно игры не в фокусе, иконка в панели задач мигает — и на
## свой ход, и на вопрос чужой карты, на который надо ответить.
func _announce_turn(view: Dictionary) -> void:
	var current := String(view["current_player"])
	if not _is_starting_pick(view) and current != _banner_player:
		_banner_player = current
		Sfx.reset_combo()
		if net == null or watching or current == viewer_id:
			var message: Dictionary = {"l10n_key": "game.your_turn"} if net != null and not watching else {"l10n_key": "game.other_turn", "parameters": {"name": GameText.player_message(current, true)}}
			# Отложенно: в самом первом срезе экран ещё не разложен, и центра
			# доски пока нет.
			_show_banner_message.call_deferred(message, EventLogPanel.player_color(current))
			Sfx.play("turn")
			if not watching:
				_request_attention()
	var pending: Dictionary = view.get("pending_decision", {})
	var decider := String(pending.get("player_id", ""))
	# Без цифр: "(3 left)" -> "(2 left)" — тот же вопрос, баннер «FORCED BY»
	# не должен заново закрывать доску на каждом шаге (Faerie Pathlighter).
	var key := "%s|%s" % [decider, _DIGITS.sub(String(pending.get("prompt", "")), "", true)]
	if not pending.is_empty() and decider == viewer_id and not watching \
			and current != viewer_id and key != _attention_key:
		_request_attention()
	# Чужая карта заставляет отвечать (сброс, Ambassador...): звук, баннер
	# «FORCED BY RED» и рамка экрана цветом отвечающего, пока он не ответит
	# (владелец, 2026-10-11: это было незаметно). В сети — только ему самому,
	# в хотсите — всем: за экран садится он.
	var forced := is_forced(view) and (net == null or watching or decider == viewer_id)
	if forced and key != _attention_key:
		Sfx.play("forced")
		var message := {"l10n_key": "game.forced_by" if net != null and not watching else "game.forced_who", "parameters": {"by": GameText.player_message(current, true), "name": GameText.player_message(decider, true)}}
		_show_banner_message.call_deferred(message, EventLogPanel.player_color(decider))
	_forced_glow.set_active(forced, EventLogPanel.player_color(decider))
	_attention_key = key


## Вопрос задан не ходящему: его заставляет чужая карта (сброс, Ambassador,
## Green Hag...). Стартовая расстановка — не в счёт.
static func is_forced(view: Dictionary) -> bool:
	var pending: Dictionary = view.get("pending_decision", {})
	return not pending.is_empty() and not _is_starting_pick(view) \
		and String(pending.get("player_id", "")) != String(view.get("current_player", ""))


func _show_banner(text: String, colour: Color) -> void:
	_turn_banner.show_turn(text, colour, Rect2(_board_area.position, _board_area.size))


## Вне дерева окна ещё нет: при переподключении первый срез приходит прямо в
## _init, и ошибка здесь обрывала весь refresh — экран оставался пустым.
func _request_attention() -> void:
	if net != null and is_inside_tree() and not get_window().has_focus():
		get_window().request_attention()


## Таблица игроков. Power/Influence ходящего — на прозрачной плашке над рукой:
## тратит их тот, чей ход. Во время стартовой расстановки плашки нет, а вопрос
## «выбери стартовую локацию» — строкой над доской, мерцая (DecisionDialog).
func _refresh_played(view: Dictionary) -> void:
	_players_panel.update_from_view(view)
	var setup_pick := _is_starting_pick(view)
	_res_frame.visible = not setup_pick
	if setup_pick:
		return

	var current := String(view["current_player"])
	var p: Dictionary = (view["players"] as Dictionary).get(current, {})
	_res_title.text = "%s:" % GameText.player_name(current).to_upper()
	_res_title.add_theme_color_override("font_color", EventLogPanel.player_color(current))
	# Young White Dragon: POWER — то, что можно тратить на всё, ICE — остальное.
	var ice := int(p.get("power_locked", 0))
	_res_ice.visible = ice > 0
	L10n.bind(_res_ice, "game.ice", {"amount": ice})
	L10n.bind(_res_zone, "game.ice_tip" if ice > 0 else "game.resource_tip", {}, "tooltip_text")
	# Имя другой длины — плашка ужимается или растёт под него.
	_place_res_frame()
	var power := int(p.get("power", 0)) - ice
	var influence := int(p.get("influence", 0))
	# Накручиваем только в пределах одного хода: когда ход перешёл к другому,
	# цифры стали чужими, и накрутка от чужого значения врала бы.
	var same_player := current == _res_player
	_res_power.set_value(power, same_player)
	_res_influence.set_value(influence, same_player)
	_popup_resource_change(current, power, influence)


## Сейчас идёт подготовка партии: муллиган рынка или выбор первой локации.
## Метку ставит сам эффект (MulliganMarket, ChooseStartingSite), а не
## угадывает интерфейс по тексту вопроса.
static func _is_starting_pick(view: Dictionary) -> bool:
	var pd: Dictionary = view.get("pending_decision", {})
	return bool(pd.get("setup", false)) or String(pd.get("tag", "")) == "starting_site"


## Кто сейчас действует — ему принадлежат таймер, надпись над ним и «>» в
## таблице игроков. Обычно это ходящий; но на стартовой расстановке сервер
## держит ходящим первого игрока, пока остальные по очереди выбирают локации,
## — тогда действует выбирающий.
static func acting_player(view: Dictionary) -> String:
	if _is_starting_pick(view):
		return String((view["pending_decision"] as Dictionary).get("player_id", ""))
	return String(view["current_player"])


## Изменилось Power или Influence — над плашкой всплывает «+2» или «-1».
## Считаем только для того, чей ход: плашка показывает именно его ресурсы, а
## при переходе хода цифры меняются не от траты, и всплывать там нечему.
func _popup_resource_change(current: String, power: int, influence: int) -> void:
	# size.x < 10 — экран ещё не разложен (см. _layout), места плашки нет, и
	# цифра всплыла бы в углу за краем.
	if current == _res_player and _res_zone.is_visible_in_tree() and size.x >= 10.0:
		# Цифра всплывает над своим счётчиком, поверх низа доски.
		var up := Vector2(0, -PixelTheme.LINE_H) - global_position
		if power != _res_power_shown:
			FloatingText.spawn(self, _signed(power - _res_power_shown),
				POWER_COLOR, _res_power.global_position + up)
		if influence != _res_influence_shown:
			FloatingText.spawn(self, _signed(influence - _res_influence_shown),
				INFLUENCE_COLOR, _res_influence.global_position + up)
	_res_player = current
	_res_power_shown = power
	_res_influence_shown = influence


static func _signed(delta: int) -> String:
	return ("+%d" % delta) if delta > 0 else str(delta)


## Чья рука и дектрекер на экране: свои или, в 2 на 2 по клавише ally_hand,
## союзника (его карты открыты, но играть их нельзя).
func hand_owner() -> String:
	if not show_ally:
		return viewer_id
	var ally := ally_of(_view, viewer_id)
	return ally if ally != "" else viewer_id


## Союзник игрока pid в 2 на 2 ("" — не командная игра).
static func ally_of(view: Dictionary, pid: String) -> String:
	var teams: Dictionary = view.get("teams", {})
	for other in view.get("turn_order", []):
		if String(other) != pid and teams.has(pid) and teams.get(other) == teams[pid]:
			return String(other)
	return ""


func _refresh_hand(view: Dictionary) -> void:
	# Вопрос ко мне (сбросить карту и т.п.) — сразу своя рука, иначе не ответить.
	if show_ally and String((view.get("pending_decision", {}) as Dictionary).get("player_id", "")) == viewer_id:
		show_ally = false
	var shown := hand_owner()
	if shown == viewer_id:
		_hand_panel.update_from_view(view, viewer_id)
		return
	# Рука союзника: ни ходов, ни вопросов — всё тусклое и не кликается.
	var look := view.duplicate()
	look["legal"] = {}
	look["pending_decision"] = {}
	_hand_panel.update_from_view(look, shown)


## Клавиша ally_hand: рука и дектрекер союзника, повторно — свои.
func toggle_ally_hand() -> void:
	if watching or ally_of(_view, viewer_id) == "":
		return
	show_ally = not show_ally
	refresh(_view)
	if show_ally:
		_note("%s's hand. %s: your hand." % [EventLogPanel.player_name(hand_owner()),
			OS.get_keycode_string(GameSettings.key("ally_hand"))])


## Стопки зрителя. Сброс и состав колоды видны только своему игроку
## (StateView их прячет), Внутренний круг открыт всем — здесь показываем
## всё равно только свой.
func _refresh_piles(view: Dictionary) -> void:
	var me: Dictionary = (view["players"] as Dictionary)[viewer_id]
	_pile_inner.set_cards(me.get("inner_circle", []))
	# 2 на 2: по клавише ally_hand — колода и сброс союзника.
	var shown := hand_owner()
	var deck_of: Dictionary = (view["players"] as Dictionary).get(shown, me)
	_deck_tracker.set_cards(deck_of.get("deck_cards", []), deck_of.get("discard_pile", []), shown)
	# Сожранные карты — стопка общая для всех, не своя у зрителя.
	_pile_devour.set_cards(view.get("devoured_pile", []))
	# Ghost: верхнюю сожранную можно купить — стопка в золотой рамке, в её окне
	# карта золотая.
	var ghost_on := String(view.get("ghost_market_card", "")) != ""
	_pile_devour.set_hint(ghost_on)
	L10n.bind(_pile_devour, "game.pile_offer_tip" if ghost_on else "game.pile_devoured_tip", {}, "tooltip_text")


## Щелчок по стопке — весь её список поверх экрана.
func _open_pile(which: String) -> void:
	var view := _view
	var me: Dictionary = (view["players"] as Dictionary)[viewer_id]
	var who := EventLogPanel.player_name(viewer_id)
	match which:
		"inner":
			_pile_dialog.open_pile("%s — Inner Circle" % who, me.get("inner_circle", []), viewer_id, "", false, {"l10n_key": "game.pile_inner_title", "parameters": {"name": GameText.player_message(viewer_id)}})
		"devour":
			# Верхнюю сожранную можно купить (Ghost) — или ею ответить на
			# вопрос карты о рынке, если она среди вариантов.
			var pd: Dictionary = view.get("pending_decision", {})
			var options: Array = pd.get("legal_options", []) if String(pd.get("tag", "")) == "market" else []
			_ghost_choice = not options.is_empty()
			var can_buy: bool = options.has(Market.DEVOURED_TOP_INDEX) if _ghost_choice \
				else ((view.get("legal", {}) as Dictionary).get("recruit_market", []) as Array).has(Market.DEVOURED_TOP_INDEX)
			_pile_dialog.open_pile("Devoured cards", view.get("devoured_pile", []), "",
				String(view.get("ghost_market_card", "")), can_buy, {"l10n_key": "game.pile_devoured_title"})


func _refresh_actions(view: Dictionary) -> void:
	var legal: Dictionary = view.get("legal", {}) if replay_bar == null else {}
	_end_turn_button.disabled = not bool(legal.get("end_turn", false))
	_end_turn_colour = BoardPanel.colour(viewer_id, Color(0.6, 0.6, 0.6))
	_style_end_turn(_end_turn_colour)
	var show_deploy := bool(legal.get("deploy_for_vp", false))
	if _deploy_vp_button.visible != show_deploy:
		_deploy_vp_button.visible = show_deploy
		_layout()


# --- обработчики кликов ------------------------------------------------------

func _on_action_requested(kind: String) -> void:
	match kind:
		"end_turn":
			send(Intent.end_turn(viewer_id))
		"deploy_for_vp":
			# Барак пуст: Deploy в любой слот даёт 1 VP, слот не важен —
			# движок сам это распознаёт по пустому бараку (рулбук, стр. 12).
			send(Intent.deploy(viewer_id, ""))


func _on_hand_card_clicked(card_id: String) -> void:
	if hand_owner() != viewer_id:
		return  # рука союзника — только смотреть
	if _bonus_request != "":
		return  # ждём подтверждения, повторный щелчок не даёт времени
	var playable: Array = (_view.get("legal", {}) as Dictionary).get("play_card", [])
	if not god and replay_bar == null and not watching and playable.has(card_id):
		if _timed_player != acting_player(_view):
			_timed_player = acting_player(_view)
			_time_left = TURN_SECONDS
			_timed_played = _played_count(_timed_player)
			_early_played = 0
		_bonus_request = card_id
		_bonus_request_seconds = _advance_play_time()
	send(Intent.play_card(viewer_id, card_id))


func _on_market_clicked(index: int) -> void:
	var bought := _market_panel.card_id_at(index)
	if index == Market.DEVOURED_TOP_INDEX:
		bought = String(_view.get("ghost_market_card", ""))
	if PlayerProfile.art_of(viewer_id, bought) == "":
		_fly_to_discard(_market_rect(index), bought)
	send(Intent.recruit(viewer_id, index))


## Откуда летит купленная карта: слот рынка или стопка DEVOUR (Ghost).
func _market_rect(index: int) -> Rect2:
	return _pile_devour.get_global_rect() if index == Market.DEVOURED_TOP_INDEX else _market_panel.card_rect(index)


func _on_supply_clicked(card_id: String) -> void:
	if PlayerProfile.art_of(viewer_id, card_id) == "":
		_fly_to_discard(_market_panel.supply_rect(card_id), card_id)
	send(Intent.recruit_supply(viewer_id, card_id))


## Купленная карта улетает в стопку сброса: снимок слота маркета летит по дуге
## к зоне DISCARD и гаснет. Это только показ — саму карту сервер уже положил
## в сброс, и полёт ни на что не влияет.
##
## Летит отдельная копия карты, а не сама карта слота: та в это же мгновение
## уже показывает пришедшую ей на смену.
func _fly_to_discard(from: Rect2, cid: String) -> void:
	if cid == "" or from.size.x < 1.0 or not _deck_tracker.visible:
		return
	var to := _deck_tracker.discard_rect().get_center() - from.size * 0.5
	var start := from.position - get_global_position()
	var finish := to - get_global_position()
	if start.distance_to(finish) < 1.0:
		return

	var ghost := CardView.new(cid, int(from.size.x), int(from.size.y))
	ghost.hover_preview = false   # это картинка в полёте, а не карта под курсором
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.set_clickable(false, false)
	ghost.position = start.round()
	ghost.z_index = 6
	add_child(ghost)

	# Дуга: контрольная точка выше прямой, иначе полёт читается как рывок.
	var mid := start.lerp(finish, 0.5) + Vector2(0, -FLIGHT_ARC)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
			var p: Vector2 = start.lerp(mid, t).lerp(mid.lerp(finish, t), t)
			ghost.position = p.round()
			ghost.modulate.a = 1.0 - t * t,
		0.0, 1.0, FLIGHT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(ghost.queue_free)
	# Купленная карта стала своей: на лету она принимает образ покупателя
	# (SkinCollection) — в маркете образов нет, они есть только у купленных карт.
	var owned := CardView.skin_of(viewer_id, cid)
	if owned != "":
		get_tree().create_timer(FLIGHT_TIME * SKIN_ON_FLIGHT).timeout.connect(func():
			if is_instance_valid(ghost):
				ghost.set_skin(owned))


## Клик по троп-слоту двусмыслен: там может быть и Deploy в пустой слот, и
## Assassinate чужого войска. Решаем по тому, что сервер назвал допустимым;
## если допустимо и то и другое (так не бывает — слот либо занят, либо нет),
## приоритет у Assassinate как у более редкого намеренного действия.
func _on_slot_clicked(slot_id: String) -> void:
	if _god_board_click(slot_id, ""):
		return
	var pending: Dictionary = _view.get("pending_decision", {})
	if not pending.is_empty() and String(pending["player_id"]) == viewer_id:
		if _try_resolve_board_decision(pending, slot_id, _site_of_slot(slot_id)):
			return
		if _is_board_choice(String(pending["choice_type"])):
			_refuse("That is not a valid target — valid targets have gold rings.")
			return

	var view := _view
	var legal: Dictionary = view.get("legal", {})
	if (legal.get("assassinate_slots", []) as Array).has(slot_id):
		send(Intent.assassinate(viewer_id, slot_id))
	elif (legal.get("deploy_slots", []) as Array).has(slot_id):
		send(Intent.deploy(viewer_id, slot_id))
	else:
		_refuse(_explain_slot_refusal(slot_id, view, legal))


func _is_board_choice(choice_type: String) -> bool:
	return choice_type == "target_slot" or choice_type == "target_site" or choice_type == "target_return"


## Пытается ответить на pending-решение кликом по доске: slot_id — конкретное
## войско (если кликнули по нему), site_id — локация под ним, либо локация,
## если кликнули по её названию напрямую (slot_id тогда ""). target_return
## кодирует составные цели ("troop|<slot_id>" / "spy|<site_id>|<owner>") —
## те же префиксы, что и в decision_dialog.gd::_board_label. Возвращает true,
## если ответ отправлен на сервер.
func _try_resolve_board_decision(pending: Dictionary, slot_id: String, site_id: String) -> bool:
	var options: Array = pending.get("legal_options", [])
	match String(pending["choice_type"]):
		"target_slot":
			if slot_id != "" and options.has(slot_id):
				send(Intent.make_decision(viewer_id, slot_id))
				return true
		"target_site":
			if site_id != "" and options.has(site_id):
				send(Intent.make_decision(viewer_id, site_id))
				return true
		"target_return":
			if slot_id != "":
				var composite := "troop|" + slot_id
				if options.has(composite):
					send(Intent.make_decision(viewer_id, composite))
					return true
			# Шпиона-цель выбирают кликом по самому ромбику (_on_spy_clicked),
			# не по локации: на ней их может стоять несколько. Но если цель
			# там одна — клик по локации тоже её: ромбик мелкий, промах мимо
			# него давал "not a valid target" при видимой золотой рамке.
			elif site_id != "":
				var spies_here: Array = options.filter(func(o): return String(o).begins_with("spy|%s|" % site_id))
				if spies_here.size() == 1:
					send(Intent.make_decision(viewer_id, spies_here[0]))
					return true
	return false


func _site_of_slot(slot_id: String) -> String:
	var slots: Dictionary = board_data.get("slots", {})
	if not slots.has(slot_id):
		return ""
	return String((slots[slot_id] as Dictionary).get("site_id", ""))


## Игроку мало знать, что "туда нельзя" — он спрашивал, почему нельзя занять
## гекс на другом конце доски. Причины разные, и различить их можно по срезу:
## presence_slots — где Присутствие есть вообще, без учёта ресурсов.
func _explain_slot_refusal(slot_id: String, view: Dictionary, legal: Dictionary) -> String:
	var where := _slot_name(slot_id)
	var owner := String((view.get("troops", {}) as Dictionary).get(slot_id, ""))
	if owner == viewer_id:
		return "%s: your troop is already here" % where
	if legal.is_empty():
		return "%s: it is not your turn" % where

	var me: Dictionary = (view["players"] as Dictionary)[viewer_id]
	var has_presence: bool = (legal.get("presence_slots", []) as Array).has(slot_id)
	if owner == "":
		if not has_presence:
			return "%s: no Presence. You can only deploy next to your troops or at a site with your spy" % where
		if int(me["troops_in_barracks"]) <= 0:
			return "%s: your barracks are empty — use the \"Deploy for 1 VP\" button" % where
		return "%s: not enough Power (Deploy costs 1)" % where

	# слот занят чужим или белым войском — это цель для убийства
	if not has_presence:
		return "%s: you have no Presence at this troop" % where
	return "%s: not enough Power (Assassinate costs 3, you have %d)" % [where, int(me["power"])]


## Человеческое имя слота: "Caer Sidi, место 2" вместо "c_n1:C4_3_1".
func _slot_name(slot_id: String) -> String:
	var slots: Dictionary = board_data.get("slots", {})
	var sites: Dictionary = board_data.get("sites", {})
	if not slots.has(slot_id):
		return slot_id
	var site_id := String((slots[slot_id] as Dictionary).get("site_id", ""))
	if site_id == "" or not sites.has(site_id):
		return "Tunnel"
	var members: Array = (sites[site_id] as Dictionary)["slots"]
	return "%s, space %d" % [(sites[site_id] as Dictionary)["name"], members.find(slot_id) + 1]


## Клик по названию локации — ответ на решение с целью-локацией. Вражеского
## шпиона так не вернуть: только кликом по его ромбику (_on_spy_clicked).
func _on_site_clicked(site_id: String) -> void:
	if _god_board_click("", site_id):
		return
	var pending: Dictionary = _view.get("pending_decision", {})
	if not pending.is_empty() and String(pending["player_id"]) == viewer_id:
		if _try_resolve_board_decision(pending, "", site_id):
			return
		if _is_board_choice(String(pending["choice_type"])):
			_refuse("That is not a valid target — valid targets have gold rings.")
			return

	for target in ((_view.get("legal", {}) as Dictionary).get("return_spy", []) as Array):
		if String((target as Dictionary)["site_id"]) == site_id:
			_refuse("Click the spy itself to return it")
			return
	_refuse("%s: nothing to do here" % EventLogPanel.site_name(site_id, board_data))


## Клик прямо по ромбику шпиона: возвращаем именно его, без меню. Если этого
## шпиона вернуть нельзя (свой, нет Присутствия...), клик считается кликом по
## локации — там работают "вернуть своего шпиона" и прочие цели-локации.
func _on_spy_clicked(site_id: String, owner: String) -> void:
	if _god_board_click("", site_id, owner):
		return
	var pending: Dictionary = _view.get("pending_decision", {})
	if not pending.is_empty() and String(pending["player_id"]) == viewer_id:
		var composite := "spy|%s|%s" % [site_id, owner]
		if String(pending["choice_type"]) == "target_return" \
				and (pending.get("legal_options", []) as Array).has(composite):
			send(Intent.make_decision(viewer_id, composite))
			return
	else:
		for target in ((_view.get("legal", {}) as Dictionary).get("return_spy", []) as Array):
			var t: Dictionary = target
			if String(t["site_id"]) == site_id and String(t["spy_owner"]) == owner:
				send(Intent.return_spy(viewer_id, site_id, owner))
				return
	_on_site_clicked(site_id)


func _on_decision_answer(answer: Variant) -> void:
	send(Intent.make_decision(viewer_id, answer))


func _refresh_end_tip(current: String) -> void:
	_hold_hint_seconds = GameSettings.hold_seconds()
	var parameters := {"seconds": str(_hold_hint_seconds).trim_suffix(".0")}
	if current != "": parameters["name"] = GameText.player_message(current)
	L10n.bind(_end_turn_button, "game.end_tip" if current == "" else "game.turn_tip", parameters, "tooltip_text")


func _refresh_resource_language() -> void:
	if _res_frame == null or _view.is_empty():
		return
	_res_title.text = "%s:" % GameText.player_name(String(_view.get("current_player", ""))).to_upper()
	_place_res_frame()


func _show_banner_message(message: Dictionary, colour: Color) -> void:
	_turn_banner.show_message(message, colour, Rect2(_board_area.position, _board_area.size))
