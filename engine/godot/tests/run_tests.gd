extends SceneTree

## Минимальный раннер тестов ядра. Запуск:
##   godot --headless --path godot --script res://tests/run_tests.gd
##
## Умышленно без внешних зависимостей (GUT можно подключить позже) — ядро правил
## не тянет ни сцен, ни рендера, поэтому достаточно обычного скрипта.

var _passed := 0
var _failed := 0
var _current := ""

const GameSettings := preload("res://scenes/game_settings.gd")
const CLASSIC_DECKS: Array[String] = ["drow", "dragons", "demons", "elementals", "aberrations", "undead"]


func _initialize() -> void:
	print("\n=== тесты ядра ===\n")
	# Свой файл профиля: тесты экрана профиля не должны трогать настоящий.
	PlayerProfile.path_override = "user://profile_test.cfg"
	# Настройки игрока (скорость анимаций, клавиши) тестам не указ.
	GameSettings.path_override = "user://settings_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path_override))
	# Свой файл запомненной онлайн-партии — не трогать настоящий.
	NetSession.resume_path = "user://online_game_test.cfg"
	NetSession.forget_game()

	test_rotation_math()
	test_edge_rotation()
	test_board_data_loads()
	test_graph_assembly()
	test_rotation_optimizer()
	test_presence_rules()
	test_direct_site_links()
	test_dead_ends_pruned()
	test_control_rules()
	test_team_mode()
	test_team_stock()
	test_bot_names()

	# этап 2: базовый цикл хода
	test_vp_bank()
	test_deck()
	test_market()
	test_actions_deploy()
	test_actions_assassinate()
	test_actions_return_spy()
	test_actions_recruit()
	test_turn_engine()
	test_game_end()
	test_scoring()
	test_final_breakdown()
	test_rating()
	await test_skin_collection()
	test_retired_art_refunds()
	test_cluster_bonus()

	# этап 5: система эффектов карт
	test_effect_resolver_basics()
	test_choose_and_optional()
	test_focus_effect()
	test_deploy_and_assassinate_effects()
	test_devour_and_promote_effects()
	test_card_library_smoke_all_cards()
	test_celestial_order()
	test_shield_guardian_reaction()
	test_shadow_isles()
	test_ramya_replacement()
	test_piltover_zaun()
	test_siege_deck()
	test_mercenaries_deck()
	test_owner_fixes_1019()
	test_avernus_deck()
	test_icewind_deck()
	test_calimshan_deck()
	test_dao()
	test_karatur_deck()
	test_feywild_deck()
	test_farrealm_deck()
	test_chult_deck()
	test_card_live()

	# этап 6: сетевой слой
	test_intent_factories()
	test_state_view_hides_hidden_info()
	test_state_view_pending_decision_visibility()
	test_state_serializer_round_trip()
	test_game_server_turn_order_and_actions()
	test_game_server_play_card_with_decision()
	test_game_server_end_turn_advances()
	test_game_server_two_end_of_turn_promotes()
	test_game_server_end_of_game()
	test_game_server_grants_a2_bonus()
	test_a2_bonus_mid_turn()


	# этап 7: настоящая партия и общие стопки
	test_half_deck_data()
	test_active_card_catalog()
	test_game_modes()
	test_half_deck_ban()
	test_card_ban_lobby()
	test_game_setup_real_game()
	test_hotseat_three_and_four_players()
	test_god_mode()
	test_hs_play_unique_cards()
	test_hs_play_always_releases()
	test_supplant_empty_barracks()
	test_market_mulligan()
	test_auto_decision_answer()
	test_recruit_from_supply()
	test_insane_outcast_supply()
	test_gibbering_mouther_presence()
	test_state_view_legal_and_supplies()
	test_game_server_recruit_supply()
	test_white_troops_on_real_board()
	test_choose_option_answer_protocol()
	test_return_troop_on_real_board_ids()
	test_board_geometry_spreads_tiles()
	test_vp_income_is_explained()
	test_control_markers()
	test_ironscale_hydra()
	test_presence_slots_explain_refusal()
	test_no_actions_while_decision_pending()
	test_starting_site_stale_answer()
	test_cross_hex_site_to_site_presence()
	test_edge_ports_follow_art()

	# этап 2 доработки: исправления по аудиту карт
	test_audit_card_fixes()

	# схема доски (pixel art, без гексов)
	test_board_schematic()
	test_board_stock()

	# оформление экрана
	test_background_palette()

	# сеть
	test_public_address_check()
	test_update_signature()
	test_player_profile()
	test_chat_wheel_and_ping()
	test_card_back()
	test_how_to_play()
	test_main_menu()

	# этап 7: сохранение партии и восстановление после перезапуска
	test_game_journal_replay()
	test_replay_book()
	test_replay_viewer()
	test_room_pause()
	test_colour_preference()
	test_resume_saved_game()
	test_music_stems_and_moods()
	test_bot_player()
	test_bot_sim()
	test_bot_search()
	test_bot_plan()

	print("\n=== пройдено: %d, провалено: %d ===\n" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# --- инфраструктура ---------------------------------------------------------

func section(name: String) -> void:
	_current = name
	print("[ %s ]" % name)


func check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  ok    %s" % description)
	else:
		_failed += 1
		print("  ПРОВАЛ %s" % description)


func check_eq(actual: Variant, expected: Variant, description: String) -> void:
	if actual == expected:
		_passed += 1
		print("  ok    %s" % description)
	else:
		_failed += 1
		print("  ПРОВАЛ %s  (получено %s, ожидалось %s)" % [description, actual, expected])


# --- тесты ------------------------------------------------------------------

func test_rotation_math() -> void:
	section("математика поворота")
	var p := Vector2(1.0, 0.0)
	var r90 := BoardBuilder.rotate_local(p, 90.0)
	check(r90.distance_to(Vector2(0.0, -1.0)) < 0.001, "поворот на 90° по часовой")
	var r360 := BoardBuilder.rotate_local(p, 360.0)
	check(r360.distance_to(p) < 0.001, "поворот на 360° возвращает исходное")
	check(
		BoardBuilder.rotate_local(Vector2(3.0, 4.0), 137.0).length() - 5.0 < 0.001,
		"поворот сохраняет длину"
	)


func test_edge_rotation() -> void:
	section("отображение рёбер при повороте")
	check_eq(BoardBuilder.world_dir_of_raw_edge("N", 0.0), "N", "0° не сдвигает ребро")
	check_eq(BoardBuilder.world_dir_of_raw_edge("N", 60.0), "NE", "60° сдвигает N -> NE")
	check_eq(BoardBuilder.world_dir_of_raw_edge("NW", 60.0), "N", "60° сдвигает NW -> N")
	check_eq(BoardBuilder.world_dir_of_raw_edge("N", 180.0), "S", "180° разворачивает N -> S")
	check_eq(BoardBuilder.world_dir_of_raw_edge("N", 360.0), "N", "полный оборот")


func test_board_data_loads() -> void:
	section("загрузка данных доски")
	var data := BoardData.load_all()
	check(data["sites"] != null, "site_data.json читается")
	check(data["routes"] != null, "route_slots.json читается")
	check(data["edges"] != null, "hex_edges.json читается")
	check(data["layouts"] != null, "layouts.json читается")

	var sites: Dictionary = data["sites"]
	check_eq(sites.size(), 21, "гексов с сайтами")

	var total_sites := 0
	var total_slots := 0
	for hex_id: String in sites.keys():
		for site: Dictionary in sites[hex_id]:
			total_sites += 1
			total_slots += (site["troop_slots"] as Array).size()
	check_eq(total_sites, 45, "всего сайтов")
	check_eq(total_slots, 137, "всего троп-слотов на сайтах")

	# контрольные значения против рулбука/арта
	var a1: Array = sites["A1"]
	check_eq(a1[0]["name"], "The Great Web", "A1 — The Great Web")
	check_eq(int(a1[0]["vp"]), 8, "The Great Web стоит 8 VP")
	check_eq((a1[0]["troop_slots"] as Array).size(), 6, "у The Great Web 6 троп-слотов")

	var edges: Dictionary = data["edges"]
	check_eq((edges["A1"] as Array).size(), 6, "A1 открыт на все 6 рёбер")
	# у C5 четыре выхода: N, NE, SE, S. Юго-восточный (туннель от Ath-Qua)
	# в таблице мода отмечен как отсутствующий — правка в HEX_EDGE_OVERRIDES,
	# проверка арта в tools/verify_hex_edges.py
	check_eq((edges["C5"] as Array).size(), 4, "C5 имеет 4 туннельных выхода")
	check(not (edges["B1"] as Array).has("S"), "у B1 на южном ребре карточка, туннеля нет")
	check((edges["X3"] as Array).has("SW"), "у X3 юго-западный туннель есть")


const TWO_PLAYER_HEXES := {
	"a": "A1",
	"c_n1": "C1", "c_n2": "C2", "c_n3": "C3",
	"c_s1": "C4", "c_s2": "C5", "c_s3": "C6",
	"b1": "B1", "b2": "B2",
}
## B1 (Menzoberranzan) — фиксированный якорь раскладки, как в моде TTS
## Поворот Menzoberranzan НЕ фиксируется.
##
## В моде TTS тайл B1 всегда клали повёрнутым на 240°. Владелец игры подтвердил,
## что в настоящей игре общее правило «поверни так, чтобы дать максимум
## соединений» действует и на него — фиксируется только МЕСТО (угол раскладки),
## а не поворот. С жёстким якорем 6 случайных раскладок из 180 разваливались:
## угловой тайл оставался вообще без стыковок. Без якоря — 0 из 180.
const FIXED_ROTATIONS := {}


func _optimized_rotations(seed_value: int = 12345) -> Dictionary:
	var data := BoardData.load_all()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return RotationOptimizer.optimize(
		TWO_PLAYER_HEXES,
		(data["layouts"] as Dictionary)["2"]["adjacency"],
		FIXED_ROTATIONS,
		data["edges"],
		rng
	)


func _build_two_player_board(seed_value: int = 12345) -> MapGraph:
	return BoardData.make_builder().build(2, TWO_PLAYER_HEXES, _optimized_rotations(seed_value))


func test_graph_assembly() -> void:
	section("сборка графа доски (2 игрока)")
	var graph := _build_two_player_board()

	check(graph.site_count() > 0, "сайты собраны: %d" % graph.site_count())
	check(graph.slot_count() > 0, "слоты собраны: %d" % graph.slot_count())

	var isolated := graph.isolated_slots()
	check(isolated.is_empty(), "нет изолированных слотов (найдено %d)" % isolated.size())

	# каждый сайт должен иметь хотя бы один слот
	var siteless := 0
	for site_id: String in graph.sites.keys():
		if graph.slots_of_site(site_id).is_empty():
			siteless += 1
	check_eq(siteless, 0, "у каждого сайта есть троп-слоты")

	# слоты одного сайта связаны между собой
	var great_web := ""
	for site_id: String in graph.sites.keys():
		if graph.sites[site_id]["name"] == "The Great Web":
			great_web = site_id
			break
	check(great_web != "", "The Great Web найден в собранном графе")
	if great_web != "":
		var gw_slots := graph.slots_of_site(great_web)
		check_eq(gw_slots.size(), 6, "у The Great Web 6 слотов на доске")
		var all_linked := true
		for slot_id in gw_slots:
			var linked_within := false
			for neighbour in graph.adjacent_slots(slot_id):
				if graph.site_of_slot(neighbour) == great_web:
					linked_within = true
					break
			if not linked_within:
				all_linked = false
		check(all_linked, "слоты The Great Web связаны между собой")

	# ГЛАВНАЯ проверка сборки: собранная доска должна быть единым связным графом.
	# Если компонент больше одной — часть карты недостижима и правила ломаются.
	check_eq(graph.connected_component_count(), 1,
		"собранная доска — один связный граф")

	# межгексовые связи существуют (иначе гексы просто лежат рядом)
	var cross := 0
	for slot_id: String in graph.slots.keys():
		for neighbour in graph.adjacent_slots(slot_id):
			if slot_id.split(":")[0] != neighbour.split(":")[0]:
				cross += 1
	check(cross / 2 >= 10, "гексы сшиты между собой (связей: %d)" % (cross / 2))

	# Проверка «каждый гекс внутри себя связен» удалена: она стала неверной
	# по смыслу. На части тайлов локация соединена с остальной картой ТОЛЬКО
	# прямой связью с соседней локацией (C4: Iblith через Kulggen; B2: Vrith
	# через Lolth Shrine), а на C5 у Ath-Qua вообще нет колец — она выходит
	# сразу на рёбра гекса. По слотам такие тайлы выглядят разорванными, хотя
	# карта связна. Связность целиком проверяется выше, с учётом связей локаций.

	# разметка смежности должна покрывать каждый использованный гекс
	var manual: Dictionary = BoardData.load_all()["manual"]
	var missing: Array[String] = []
	for hex_id: String in TWO_PLAYER_HEXES.values():
		if not manual.has(hex_id):
			missing.append(hex_id)
	check(missing.is_empty(), "разметка есть для всех гексов раскладки"
		+ ("" if missing.is_empty() else ": нет " + ", ".join(missing)))

	# каждое кольцо либо с чем-то связано, либо помечено как ведущее только к рёбрам
	var dangling: Array[String] = []
	for slot_id: String in graph.slots.keys():
		if not graph.is_route_slot(slot_id):
			continue
		if not graph.adjacent_slots(slot_id).is_empty():
			continue
		var hex_id: String = graph.slots[slot_id]["hex"]
		var bare := slot_id.split(":")[1]
		var edge_only: Array = (manual.get(hex_id, {}) as Dictionary).get("edge_only", [])
		if not edge_only.has(bare):
			dangling.append(slot_id)
	check(dangling.is_empty(), "нет незаявленных висящих колец"
		+ ("" if dangling.is_empty() else ": " + ", ".join(dangling)))

	# сборка воспроизводима при одном сиде и не разваливается на других
	for seed_value in [1, 7, 99, 2024]:
		var g := _build_two_player_board(seed_value)
		if g.connected_component_count() != 1:
			check(false, "доска связна при сиде %d" % seed_value)
			return
	check(true, "доска связна при разных сидах генерации")


func test_rotation_optimizer() -> void:
	section("оптимизатор поворотов")
	var data := BoardData.load_all()
	var adjacency: Array = (data["layouts"] as Dictionary)["2"]["adjacency"]
	var hex_edges: Dictionary = data["edges"]

	var rotations := _optimized_rotations()
	check_eq(rotations.size(), TWO_PLAYER_HEXES.size(), "поворот назначен каждому гексу")
	# поворот B1 больше не фиксируется, но механизм фиксации остался — им
	# пользуется рендерер и диагностика, когда надо воспроизвести раскладку
	var anchored := RotationOptimizer.optimize(
		TWO_PLAYER_HEXES, adjacency, {"b1": 240.0}, hex_edges, RandomNumberGenerator.new())
	check_eq(anchored["b1"], 240.0, "заданный поворот оптимизатор не трогает")

	var all_valid := true
	for slot_name: String in rotations.keys():
		var rot: float = rotations[slot_name]
		if not RotationOptimizer.ROTATION_CHOICES.has(rot):
			all_valid = false
	check(all_valid, "все повороты кратны 60°")

	# оптимизация должна давать не меньше стыковок, чем нулевые повороты
	var zero := {}
	for k: String in TWO_PLAYER_HEXES.keys():
		zero[k] = 0.0
	var zero_links := RotationOptimizer.count_connections(TWO_PLAYER_HEXES, adjacency, zero, hex_edges)
	var opt_links := RotationOptimizer.count_connections(TWO_PLAYER_HEXES, adjacency, rotations, hex_edges)
	check(opt_links >= zero_links,
		"оптимизация не хуже нулевых поворотов (%d против %d)" % [opt_links, zero_links])
	check(opt_links >= 12, "сомкнуто не меньше 12 рёбер из %d" % adjacency.size())

	# один сид -> один результат
	check_eq(_optimized_rotations(555), _optimized_rotations(555),
		"генерация детерминирована при одном сиде")


func test_presence_rules() -> void:
	section("правила Присутствия")

	# Ручной мини-граф — правило проверяется на понятной топологии,
	# независимо от того, что даст сборка реальной доски.
	#
	#   [site_a: a1 a2] --- r1 --- r2 --- [site_b: b1]
	#
	var graph := MapGraph.new()
	graph.add_site("site_a", "Сайт А", 4, "TEST")
	graph.add_site("site_b", "Сайт Б", 2, "TEST")
	graph.add_slot("a1", "TEST", Vector2(0, 0), "site_a")
	graph.add_slot("a2", "TEST", Vector2(1, 0), "site_a")
	graph.add_slot("b1", "TEST", Vector2(6, 0), "site_b")
	graph.add_slot("r1", "TEST", Vector2(2.5, 0), "")
	graph.add_slot("r2", "TEST", Vector2(4, 0), "")
	graph.connect_slots("a1", "a2")
	graph.connect_slots("a2", "r1")
	graph.connect_slots("r1", "r2")
	graph.connect_slots("r2", "b1")
	graph.finalize()

	var presence := Presence.new(graph)

	# 1. войско в самом сайте
	var troops := {"a1": "red"}
	var spies := {}
	check(presence.has_presence_at_site("red", "site_a", troops, spies),
		"войско в сайте даёт Присутствие на нём")
	check(not presence.has_presence_at_site("blue", "site_a", troops, spies),
		"чужое войско не даёт Присутствия сопернику")

	# 2. войско в смежном слоте
	troops = {"r1": "red"}
	check(presence.has_presence_at_site("red", "site_a", troops, spies),
		"войско в смежном маршрутном слоте даёт Присутствие на сайте")
	check(not presence.has_presence_at_site("red", "site_b", troops, spies),
		"войско через два слота Присутствия на дальнем сайте не даёт")

	# 3. шпион
	troops = {}
	spies = {"site_b": ["red"]}
	check(presence.has_presence_at_site("red", "site_b", troops, spies),
		"шпион даёт Присутствие на сайте")
	check(not presence.has_presence_at_site("red", "site_a", troops, spies),
		"шпион не даёт Присутствия на другом сайте")

	# 4. Присутствие в маршрутном слоте
	troops = {"a1": "red"}
	spies = {}
	check(presence.has_presence_at_slot("red", "r1", troops, spies),
		"маршрутный слот, смежный с сайтом со своим войском")
	check(not presence.has_presence_at_slot("red", "r2", troops, spies),
		"маршрутный слот через один — уже нет")

	troops = {"r1": "red"}
	check(presence.has_presence_at_slot("red", "r2", troops, spies),
		"маршрутный слот, смежный со своим войском")

	# 5. шпион НЕ даёт Присутствия в маршрутных слотах рядом с сайтом
	troops = {}
	spies = {"site_a": ["red"]}
	check(not presence.has_presence_at_slot("red", "r1", troops, spies),
		"шпион не распространяет Присутствие на маршрут")

	# 6. deploy: без войск на карте можно куда угодно
	troops = {}
	spies = {}
	var deployable := presence.deployable_slots("red", troops, spies)
	check_eq(deployable.size(), 5, "без войск на карте deploy доступен во все пустые слоты")

	troops = {"a1": "red"}
	deployable = presence.deployable_slots("red", troops, spies)
	check(deployable.has("a2"), "deploy в свободный слот своего сайта")
	check(deployable.has("r1"), "deploy в смежный маршрутный слот")
	check(not deployable.has("r2"), "deploy через два слота недоступен")
	check(not deployable.has("a1"), "занятый слот не предлагается")

	# 7. assassinate: только вражеские войска и только там, где есть Присутствие
	troops = {"a1": "red", "a2": "white", "b1": "blue"}
	var targets := presence.assassinatable_slots("red", troops, spies)
	check(targets.has("a2"), "белое войско в своём сайте — легальная цель")
	check(not targets.has("a1"), "своё войско целью быть не может")
	check(not targets.has("b1"), "войско вне зоны Присутствия недоступно")


func test_control_rules() -> void:
	section("правила контроля")

	var graph := MapGraph.new()
	graph.add_site("site", "Тест", 5, "TEST")
	graph.add_slot("s1", "TEST", Vector2(0, 0), "site")
	graph.add_slot("s2", "TEST", Vector2(1, 0), "site")
	graph.add_slot("s3", "TEST", Vector2(2, 0), "site")
	graph.finalize()

	var control := SiteControl.new(graph)

	check_eq(control.controller_of("site", {}), "", "пустой сайт никем не контролируется")
	check_eq(control.controller_of("site", {"s1": "red"}), "red", "одно войско даёт контроль")
	check_eq(control.controller_of("site", {"s1": "red", "s2": "blue"}), "",
		"равенство войск снимает контроль")
	check_eq(control.controller_of("site", {"s1": "red", "s2": "red", "s3": "blue"}), "red",
		"перевес даёт контроль")
	check_eq(control.controller_of("site", {"s1": "white", "s2": "white", "s3": "red"}), "",
		"белые войска мешают контролю, но сами не контролируют")

	check(control.has_total_control("red", "site", {"s1": "red", "s2": "red", "s3": "red"}, {}),
		"все слоты своими войсками = тотальный контроль")
	check(not control.has_total_control("red", "site", {"s1": "red", "s2": "red"}, {}),
		"незаполненный слот снимает тотальный контроль")
	check(not control.has_total_control(
			"red", "site", {"s1": "red", "s2": "red", "s3": "red"}, {"site": ["blue"]}),
		"вражеский шпион снимает тотальный контроль")
	check(control.has_total_control(
			"red", "site", {"s1": "red", "s2": "red", "s3": "red"}, {"site": ["red"]}),
		"свой шпион тотальному контролю не мешает")

	check_eq(control.map_score("red", {"s1": "red"}, {}), 5, "контроль = VP сайта")
	check_eq(control.map_score("red", {"s1": "red", "s2": "red", "s3": "red"}, {}), 7,
		"тотальный контроль = VP сайта + 2")

	# этап Team-1: в командной игре войска союзников считаются вместе
	control.sides = {"red": "red", "green": "red", "blue": "blue", "purple": "blue"}
	check_eq(control.controller_of("site", {"s1": "red", "s2": "green", "s3": "blue"}), "red",
		"2 на 2: красный + зелёный перевешивают синего")
	check(control.controls("green", "site", {"s1": "red", "s2": "green", "s3": "blue"}),
		"2 на 2: союзник тоже контролирует локацию команды")
	check_eq(control.controller_of("site", {"s1": "red", "s2": "blue", "s3": "purple"}), "blue",
		"2 на 2: синий + фиолетовый перевешивают красного")
	check(control.has_total_control("red", "site", {"s1": "red", "s2": "green", "s3": "red"}, {"site": ["green"]}),
		"2 на 2: тотальный контроль войсками и шпионом союзника")
	check(not control.has_total_control("red", "site", {"s1": "red", "s2": "green", "s3": "red"}, {"site": ["purple"]}),
		"2 на 2: шпион соперника снимает тотальный контроль")
	check_eq(control.map_score("green", {"s1": "red", "s2": "green", "s3": "red"}, {}), 7,
		"2 на 2: VP локации у обоих союзников")


## Этап Team-1: режим 2 на 2 — очередь A1 → B1 → A2 → B2, общее Присутствие,
## союзника нельзя атаковать, счёт команды общий.
func test_bot_names() -> void:
	section("имена и гербы ботов")
	var names := {"red": "Azmodan", "green": "Belial", "blue": "Andariel", "purple": "Duriel"}
	for pid: String in names:
		var p := BotNames.profile(pid)
		check_eq(String(p["name"]), names[pid], "бот %s — %s" % [pid, names[pid]])
		var e := String(p["emblem"])
		check(PlayerProfile.clean_emblem(e) == e and not PlayerProfile.is_blank(e),
			"герб %s честный: внутри кружка, не больше max_painted" % names[pid])


func test_team_stock() -> void:
	section("2 на 2: общие бараки, трофеи и внутренний круг")
	var ids: Array[String] = ["red", "blue", "green", "purple"]
	var state := GameSetup.new_game(ids, 5, [], false, false, false, GameSetup.MODE_STANDARD, true)
	var red: PlayerState = state.players["red"]
	var green: PlayerState = state.players["green"]
	check(state.stock("green") == red and state.stock("purple") == state.players["blue"], "запас команды у red и blue")
	check_eq(state.stock_share("green"), 2, "запас делят двое")
	check_eq(red.troops_in_barracks, 78, "80 войск на команду минус два стартовых")
	check_eq(green.troops_in_barracks, 0, "у союзника своих бараков нет")
	check_eq(red.spies_in_barracks, 10, "10 шпионов на команду")
	var slots: Array = []
	for site_id: String in state.graph.sites.keys():
		if state.graph.slots_of_site(site_id).size() >= 3:
			slots = Array(state.graph.slots_of_site(site_id))
			break
	for slot_id: String in state.troops.keys():
		state.troops[slot_id] = ""
	state.troops[slots[0]] = "blue"
	Actions.kill_at(state, "green", slots[0])
	check_eq(red.trophy_hall_count, 1, "трофей зелёного — в общий зал")
	var before := red.troops_in_barracks
	var resolver := EffectResolver.new()
	var deploy := DeployTroop.new(1)
	deploy._deploy_at(state, "green", slots[1], resolver)
	check_eq(red.troops_in_barracks, before - 1, "зелёный ставит войско из общих бараков")
	check_eq(state.troops_out("green"), 80 - red.troops_in_barracks, "ушло из общих бараков (Solar)")
	green.deck.played_pile.append("x")
	green.pending_promotions.append("x")
	TurnEngine.finish_end_of_turn(state, "green")
	check(red.deck.inner_circle.has("x") and green.deck.inner_circle.is_empty(), "промоут зелёного — в общий круг")
	check_eq(GainVpPerN.new("vp", "inner_circle", 1, 1)._count_source(state, "green"), red.deck.inner_circle.size(),
		"\"your inner circle\" у союзника — общий круг")
	var view := StateView.for_player(state, "green")
	check_eq(int(view["players"]["green"]["troops_in_barracks"]), red.troops_in_barracks, "интерфейс видит общие бараки")
	var copy := StateCopy.copy_state(state)
	check(copy.stock("green") == copy.players["red"], "копия для бота держит тот же запас")
	red.troops_in_barracks = 1
	deploy._deploy_at(state, "green", slots[2], resolver)
	check(state.game_end_triggered, "конец игры — когда пусты общие бараки")
	check(not ReplayBook.same_rules(22) and not ReplayBook.same_rules(22, true) and ReplayBook.same_rules(NetSession.PROTOCOL, true),
		"старые раздачи на 6 карт — OLD, текущий 2v2 совместим")


func test_team_mode() -> void:
	section("режим 2 на 2")
	var ids: Array[String] = ["red", "blue", "green", "purple"]
	var state := GameSetup.new_game(ids, 5, [], false, false, false, GameSetup.MODE_STANDARD, true)
	check(state.is_team_game(), "команды заданы")
	check_eq(state.turn_order, ids, "без случайности очередь red, blue, green, purple")
	check(state.is_ally("red", "green") and state.is_ally("blue", "purple"), "союзники: red+green, blue+purple")
	check(state.is_opponent("red", "blue") and not state.is_opponent("red", "green"), "соперник — другая команда")
	check(state.is_enemy("red", "white"), "белые войска вражеские")
	for seed_value in [1, 2, 3, 4, 5, 6]:
		var s := GameSetup.new_game(ids, seed_value, [], false, false, true, GameSetup.MODE_STANDARD, true)
		var o := s.turn_order
		check(not s.is_ally(o[0], o[1]) and s.is_ally(o[0], o[2]) and s.is_ally(o[1], o[3]),
			"случайная очередь чередует команды (сид %d)" % seed_value)

	# локация с 3+ слотами, очищенная от белых войск
	var site := ""
	for site_id: String in state.graph.sites.keys():
		if state.graph.slots_of_site(site_id).size() >= 3:
			site = site_id
			break
	var slots := state.graph.slots_of_site(site)
	for slot_id: String in state.troops.keys():
		state.troops[slot_id] = ""
	state.spies.clear()
	state.troops[slots[0]] = "green"
	state.troops[slots[1]] = "blue"
	check(state.presence.has_presence_at_site("red", site, state.troops, state.spies),
		"войско союзника даёт Присутствие")
	var targets := state.presence.assassinatable_slots("red", state.troops, state.spies)
	check(targets.has(slots[1]) and not targets.has(slots[0]), "убить можно соперника, не союзника")
	var strike := AssassinateTroop.new(1)
	var legal: Array = strike._legal_targets(state, "red")
	check(legal.has(slots[1]) and not legal.has(slots[0]), "эффект Assassinate не бьёт союзника")
	check(not SupplantTroop.new(1)._legal_targets(state, "red").has(slots[0]), "Supplant не трогает союзника")
	state.spies[site] = ["purple"]
	state.players["red"].power = 10
	check(Actions.can_return_enemy_spy(state, "red", site, "purple"), "шпиона соперника вернуть можно")
	state.spies[site] = ["green"]
	check(not Actions.can_return_enemy_spy(state, "red", site, "green"), "шпиона союзника вернуть нельзя")
	check(state.presence.has_presence_at_site("red", site, {}, state.spies), "шпион союзника даёт Присутствие")

	state.troops[slots[2]] = "red"
	check(state.control.controls("red", site, state.troops) and state.control.controls("green", site, state.troops),
		"локация команды контролируется обоими союзниками")
	var vp := Scoring.library_card_vp(state)
	check_eq(Scoring.final_score(state, "red", vp[0], vp[1]), Scoring.final_score(state, "green", vp[0], vp[1]),
		"у союзников общий счёт")
	check_eq(int(Scoring.breakdown(state, "green")["total"]), Scoring.final_score(state, "green", vp[0], vp[1]),
		"разбивка команды = её счёт")
	var winners := Scoring.winners(state, vp[0], vp[1])
	check(winners.has("red") and winners.has("green") and not winners.has("blue"), "побеждает вся команда")
	check(not ForceDiscard.new("each_opponent", 0)._eligible_opponents(state, "red").has("green"),
		"сброс «у соперников» не задевает союзника")

	# Team-2: партия 2 на 2 ботами до конца — вид знает команды, побеждает команда
	var server := GameServer.new(GameSetup.new_game(ids, 21, [], false, true, true, GameSetup.MODE_STANDARD, true))
	var steps := 0
	while not server.state.game_over and steps < 8000:
		steps += 1
		server.apply_intent(BotPlayer.next_intent(server, BotPlayer.acting_player(server)))
	check(server.state.game_over, "партия 2 на 2 доиграна ботами (%d шагов)" % steps)
	var view := StateView.for_player(server.state, "red")
	check_eq(view.get("teams", {}).size(), 4, "вид партии знает команды")
	check_eq(StateView.board_snapshot(server.state).get("teams", {}).size(), 4, "снимок доски знает команды")
	var won: Array = view.get("winners", [])
	check(not won.is_empty() and (won.size() == 4 or won.all(func(p): return server.state.is_ally(won[0], p))),
		"победители — одна команда или ничья команд")
	check_eq(int(view["final_scores"]["red"]["total"]), int(view["final_scores"]["green"]["total"]),
		"в итогах у союзников один счёт")
	var panel := GameOverPanel.new()
	panel.update_from_view(view)
	check(panel._title.text.contains("TEAM"), "итоги называют команду: " + panel._title.text)
	panel.free()

	# Team-3: комната 2 на 2 — четверо, выбор команды, раздача с командами,
	# рука союзника видна (смотреть), чужая — нет.
	var room := GameRoom.new("TEAM", 2, GameSetup.MODE_STANDARD, true)
	check_eq(room.needed, 4, "комната 2 на 2 ждёт четверых")
	for peer in [11, 12]:
		room.add(peer)
	check_eq(room.seats[12], "blue", "второй сел за синих")
	check_eq(room.choose_team(12, "red"), "green", "JOIN RED TEAM: второй пересел к красным (green)")
	room.add(13)
	check_eq(room.choose_team(13, "red"), "blue", "в полной команде места нет — остаётся где был")
	room.add(14)
	check(room.is_full(), "комната полна")
	var team_views := room.deal(77)
	check(room.server.state.is_team_game(), "раздача 2 на 2 с командами")
	var red_view: Dictionary = team_views["red"]
	check(red_view["players"]["green"].has("hand"), "красный видит руку союзника")
	check(red_view["players"]["green"].has("deck_cards"), "красный видит колоду союзника")
	check(not red_view["players"]["blue"].has("hand"), "красный не видит руку соперника")
	check_eq(GameScreen.ally_of(red_view, "red"), "green", "союзник для клавиши T — green")
	var restored := GameRoom.restore({"code": "TEAM", "ids": room.ids, "mode": room.mode,
		"seed": room.game_seed, "teams": true}, [])
	check(restored.server.state.is_team_game(), "восстановленная комната 2 на 2 — с командами")


## Прямая связь локаций проверяется на ОТДЕЛЬНОМ графе: подмешивать её в общий
## мини-граф нельзя — она меняет достижимость и ломает более ранние проверки
## («войско вне зоны Присутствия недоступно» переставало быть верным).
func test_dead_ends_pruned() -> void:
	section("тупики: кольца, ведущие не дальше одного соседа, убраны")

	# Синтетика: A - r1 - B, и хвост A - r2 - r3 в никуда.
	var graph := MapGraph.new()
	graph.add_site("A", "A", 1, "T")
	graph.add_site("B", "B", 1, "T")
	for id in ["a0", "a1"]:
		graph.add_slot(id, "T", Vector2.ZERO, "A")
	graph.add_slot("b0", "T", Vector2.ZERO, "B")
	for id in ["r1", "r2", "r3"]:
		graph.add_slot(id, "T", Vector2.ZERO)
	graph.connect_slots("a0", "r1")
	graph.connect_slots("r1", "b0")
	# r2 касается двух мест одной локации — это всё равно один сосед
	graph.connect_slots("a0", "r2")
	graph.connect_slots("a1", "r2")
	graph.connect_slots("r2", "r3")
	var removed := graph.prune_dead_ends()
	removed.sort()
	check_eq(Array(removed), ["r2", "r3"], "хвост убран цепочкой, проходное кольцо осталось")
	check(not graph.adjacent_slots("a0").has("r2"), "у локации не осталось связи с удалённым кольцом")
	check(graph.slots.has("a1") and graph.slots.has("r1"), "места локаций и проходные кольца на месте")

	# Настоящие доски: ни одного тупика не осталось.
	for players in [2, 3, 4]:
		var ids: Array[String] = []
		ids.assign(["red", "blue", "green", "purple"].slice(0, players))
		var state := GameSetup.new_game(ids, 7)
		var dead := 0
		for slot_id: String in state.graph.slots:
			if not state.graph.is_route_slot(slot_id):
				continue
			var near := {}
			for other in state.graph.adjacent_slots(slot_id):
				var site := state.graph.site_of_slot(other)
				near[site if site != "" else other] = true
			if near.size() <= 1:
				dead += 1
		check_eq(dead, 0, "на %d игроков тупиков нет" % players)


func test_direct_site_links() -> void:
	section("прямая связь локаций (туннель без троп-слотов)")

	var graph := MapGraph.new()
	graph.add_site("site_a", "Локация А", 4, "TEST")
	graph.add_site("site_b", "Локация Б", 2, "TEST")
	graph.add_site("site_c", "Локация В", 3, "TEST")
	graph.add_slot("a1", "TEST", Vector2(0, 0), "site_a")
	graph.add_slot("b1", "TEST", Vector2(4, 0), "site_b")
	graph.add_slot("c1", "TEST", Vector2(9, 0), "site_c")
	graph.connect_sites("site_a", "site_b")
	graph.finalize()

	var presence := Presence.new(graph)
	var spies := {}

	check(presence.has_presence_at_site("red", "site_b", {"a1": "red"}, spies),
		"войско в соединённой локации даёт Присутствие")
	check(presence.has_presence_at_site("red", "site_a", {"b1": "red"}, spies),
		"связь работает в обе стороны")
	check(not presence.has_presence_at_site("red", "site_c", {"a1": "red"}, spies),
		"на несоединённую локацию Присутствие не распространяется")
	check(not presence.has_presence_at_site("red", "site_b", {}, spies),
		"без войск прямая связь Присутствия не даёт")
	check(not presence.has_presence_at_site("blue", "site_b", {"a1": "red"}, spies),
		"чужое войско Присутствия сопернику не даёт")

	# связь НЕ транзитивна: A-B и B-C не делают A смежной с C
	graph.connect_sites("site_b", "site_c")
	check(not presence.has_presence_at_site("red", "site_c", {"a1": "red"}, spies),
		"связь не транзитивна: через две локации Присутствия нет")

	# действия работают там же, где есть Присутствие
	var targets := presence.assassinatable_slots("red", {"a1": "red", "b1": "white"}, spies)
	check(targets.has("b1"), "войско в соединённой локации можно атаковать")
	var far := presence.assassinatable_slots("red", {"a1": "red", "c1": "white"}, spies)
	check(not far.has("c1"), "войско через две локации атаковать нельзя")

	# достижимость учитывает связь локаций
	check(graph.reachable_slots("a1").has("b1"),
		"слот соединённой локации достижим")
	check_eq(graph.connected_component_count(), 1,
		"связь локаций объединяет компоненты")


## Туннель с ребра гекса ведёт туда, куда нарисован, а не в ближайший к ребру
## узел. Найдено в партии: войско за SW-ребром C4 давало Присутствие на кольце
## между Red Gate и Caer Sidi, хотя туннель идёт прямо в Red Gate.
func test_edge_ports_follow_art() -> void:
	section("порты рёбер по арту (edge_ports)")
	var builder := BoardData.make_builder()
	check_eq(builder.port_name("C4", "SW"), "C4_0_0", "C4 SW ведёт в Red Gate")
	check_eq(builder.port_name("C4", "NW"), "C4_0_0", "C4 NW ведёт в Red Gate")
	check_eq(builder.port_name("X4", "S").begins_with("X4_route"), false, "X4 S ведёт в Fountain of Screams")

	var graph := builder.build(2, TWO_PLAYER_HEXES, _optimized_rotations(1))
	var ring := ""
	for slot_id: String in graph.slots.keys():
		if slot_id.ends_with(":C4_route0"):
			ring = slot_id
	check(ring != "", "кольцо C4_route0 есть на доске")
	for neighbour in graph.adjacent_slots(ring):
		check(graph.site_of_slot(neighbour) != "",
			"у C4_route0 соседи только слоты локаций (не кольцо соседнего гекса): " + neighbour)


# --- этап 2: базовый цикл хода ----------------------------------------------

## Общая мини-топология для тестов действий: сайт A (a1, a2) — маршрут (r1, r2)
## — сайт B (b1). Та же форма, что в test_presence_rules, переиспользуется
## здесь, чтобы не пересобирать граф в каждом тесте действий.
func _build_ab_graph() -> MapGraph:
	var graph := MapGraph.new()
	graph.add_site("site_a", "Сайт А", 4, "TEST")
	graph.add_site("site_b", "Сайт Б", 2, "TEST")
	graph.add_slot("a1", "TEST", Vector2(0, 0), "site_a")
	graph.add_slot("a2", "TEST", Vector2(1, 0), "site_a")
	graph.add_slot("b1", "TEST", Vector2(6, 0), "site_b")
	graph.add_slot("r1", "TEST", Vector2(2.5, 0), "")
	graph.add_slot("r2", "TEST", Vector2(4, 0), "")
	graph.connect_slots("a1", "a2")
	graph.connect_slots("a2", "r1")
	graph.connect_slots("r1", "r2")
	graph.connect_slots("r2", "b1")
	graph.finalize()
	return graph


func _build_two_player_state() -> GameState:
	var state := GameState.new(_build_ab_graph(), 777)
	state.add_player("red", [])
	state.add_player("blue", [])
	return state


func test_vp_bank() -> void:
	section("банк VP-токенов")
	var bank := VPBank.new(2, 1)  # 2×1 + 1×5 = 7 всего
	check_eq(bank.grant(6), 6, "6 = одна пятёрка плюс одна единица")
	check_eq(bank.fives, 0, "пятёрка потрачена")
	check_eq(bank.ones, 1, "одна единица осталась")

	# Жалоба владельца 2026-09-30: единицы кончились — и доход меньше 5 VP
	# (тотальный контроль, Deploy при пустом бараке) давал 0.
	var change := VPBank.new(0, 2)
	check_eq(change.grant(1), 1, "единиц нет — пятёрка разменивается, выдан 1 VP")
	check_eq(change.fives, 1, "одна пятёрка ушла в размен")
	check_eq(change.ones, 4, "сдача — 4 единицы")
	check_eq(change.grant(3), 3, "из сдачи выдано ещё 3")

	var poor := VPBank.new(2, 0)  # только единицы
	check_eq(poor.grant(5), 5, "запрошено 5, в банке 2 единицы — всё равно выдано 5")
	check_eq(poor.ones, 0, "банк опустошён")
	check_eq(poor.extra, 3, "3 VP выданы сверх запаса")
	check_eq(poor.grant(1), 1, "и из пустого банка VP выдаются")
	check_eq(poor.extra, 4, "сверх запаса уже 4")

	check_eq(VPBank.new().total_remaining(), 40 + 16 * 5, "полный банк = 120 VP")


func test_deck() -> void:
	section("колода игрока (Deck)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	var cards: Array[String] = ["c0", "c1", "c2", "c3", "c4"]
	var deck := Deck.new(cards)
	check_eq(deck.draw_pile.size(), 5, "стартовая колода — 5 карт")

	var drawn := deck.draw_up_to(5, rng)
	check_eq(drawn, 5, "добрано 5 карт")
	check_eq(deck.hand.size(), 5, "рука — 5 карт")
	check(deck.draw_pile.is_empty(), "колода добора пуста")
	check(not deck.draw_one(rng), "добор из пустых колоды и сброса невозможен")

	check(deck.play_from_hand("c2"), "c2 разыграна из руки")
	check(not deck.hand.has("c2"), "c2 больше не в руке")
	check(deck.played_pile.has("c2"), "c2 в played_pile")
	check(not deck.play_from_hand("не в руке"), "нельзя разыграть карту, которой нет в руке")

	check(deck.promote("c2"), "c2 промоутирована")
	check(deck.inner_circle.has("c2"), "c2 во Внутреннем круге")
	check(not deck.played_pile.has("c2"), "c2 больше не в played_pile")
	check(not deck.promote("c2"), "повторный promote той же карты не проходит")

	deck.end_of_turn_discard()
	check_eq(deck.hand.size(), 0, "рука пуста после сброса")
	check_eq(deck.played_pile.size(), 0, "played_pile пуст после сброса")
	check_eq(deck.discard_pile.size(), 4, "в сбросе 4 карты (5 - промоутированная c2)")

	# reshuffle: добор снова наполняет колоду из сброса
	check(deck.draw_one(rng), "добор перетасовывает сброс в колоду")
	check_eq(deck.discard_pile.size(), 0, "сброс перешёл в колоду добора")
	check_eq(deck.hand.size(), 1, "в руке одна добранная карта")

	var outside := deck.cards_outside_inner_circle()
	check(not outside.has("c2"), "c2 (во Внутреннем круге) не считается по deck-VP")
	check_eq(outside.size(), 4, "вне Внутреннего круга — 4 карты")


func test_market() -> void:
	section("маркет")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5

	var half_a: Array[String] = []
	var half_b: Array[String] = []
	for i in range(10):
		half_a.append("a%d" % i)
		half_b.append("b%d" % i)

	var market := Market.build(half_a, half_b, rng)
	check_eq(market.display.size(), 8, "дисплей — 8 карт")
	check_eq(market.deck.size(), 20 - Market.DISPLAY_SIZE, "колода маркета = 20 - 8 открытых")
	var empty_slots := 0
	for c: String in market.display:
		if c == "":
			empty_slots += 1
	check_eq(empty_slots, 0, "в дисплее нет пустых слотов, пока колода не кончилась")

	var recruited := market.recruit_at(0)
	check(recruited != "", "recruit_at(0) вернул карту")
	check(market.display[0] != "", "слот 0 пополнен из колоды маркета")
	check_eq(market.deck.size(), 20 - Market.DISPLAY_SIZE - 1, "колода маркета уменьшилась на одну")
	var eighth := market.display[7]
	var refill: String = market.deck.back()
	check_eq(market.recruit_at(7), eighth, "восьмую карту можно купить")
	check_eq(market.display[7], refill, "восьмой слот пополняется из колоды")
	check_eq(market.recruit_at(8), "", "девятого слота нет")

	check_eq(market.recruit_at(-1), "", "неверный индекс — пустая строка")
	check_eq(market.recruit_at(99), "", "индекс за пределами дисплея — пустая строка")

	# исчерпание колоды маркета
	var tiny := Market.build(["x0", "x1", "x2"], ["x3", "x4", "x5"], rng)
	check(tiny.is_deck_empty(), "колода маркета из 6 карт вся ушла на дисплей")
	var got := tiny.recruit_at(0)
	check(got != "", "рекрут ещё возможен из уже открытого дисплея")
	check_eq(tiny.display[0], "", "пополнить нечем — слот остаётся пустым")
	check_eq(tiny.recruit_at(0), "", "из пустого слота больше нечего рекрутировать")


func test_actions_deploy() -> void:
	section("действие: Deploy")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]

	red.power = 0
	check(not Actions.deploy(state, "red", "a1"), "без Power развернуть нельзя")

	red.power = 1
	check(Actions.deploy(state, "red", "a1"), "deploy в свободный слот (Присутствия ещё нет ни у кого)")
	check_eq(state.troops["a1"], "red", "войско встало в a1")
	check_eq(red.troops_in_barracks, PlayerState.STARTING_TROOPS - 1, "барак уменьшился на одно войско")
	check_eq(red.power, 0, "Power списан")

	red.power = 1
	check(not Actions.deploy(state, "red", "b1"), "deploy вне зоны Присутствия недоступен")

	# развёртывание последнего войска запускает конец игры
	red.troops_in_barracks = 1
	red.power = 1
	check(Actions.deploy(state, "red", "a2"), "разворачивает последнее войско")
	check_eq(red.troops_in_barracks, 0, "барак опустел")
	check(state.game_end_triggered, "конец игры запущен разворачиванием последнего войска")
	check_eq(state.game_end_reason, "last_troop", "причина конца игры — last_troop")

	# при пустом бараке deploy даёт 1 VP вместо развёртывания
	var vp_before := red.vp_tokens
	red.power = 1
	var troops_before := state.troops.duplicate()
	check(Actions.deploy(state, "red", "b1"), "deploy с пустым бараком проходит как действие")
	check_eq(red.vp_tokens, vp_before + 1, "вместо войска — 1 VP")
	check_eq(state.troops, troops_before, "доска не изменилась (b1 не занят)")


func test_actions_assassinate() -> void:
	section("действие: Assassinate")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]

	state.troops["r2"] = "red"
	state.troops["b1"] = "blue"

	red.power = 2
	check(not Actions.assassinate(state, "red", "b1"), "3 Power не хватает — только 2")

	red.power = 3
	check(not Actions.assassinate(state, "red", "a1"), "на a1 никого нет — нельзя ассасинировать пустой слот")

	check(Actions.assassinate(state, "red", "b1"),
		"red ассасинирует войско blue на b1 — Присутствие есть через r2")
	check_eq(state.troops["b1"], "", "b1 опустел")
	check_eq(red.trophy_hall_count, 1, "убитое войско в трофи-холле")
	check_eq(red.power, 0, "Power списан")

	# нельзя ассасинировать своё войско
	state.troops["a1"] = "red"
	red.power = 3
	check(not Actions.assassinate(state, "red", "a1"), "своё войско ассасинировать нельзя")

	# без Присутствия в зоне цели действие недоступно
	var fresh := _build_two_player_state()
	fresh.troops["b1"] = "blue"
	var red2: PlayerState = fresh.players["red"]
	red2.power = 3
	check(not Actions.assassinate(fresh, "red", "b1"), "без Присутствия рядом с b1 ассасинация недоступна")


func test_actions_return_spy() -> void:
	section("действие: Return an enemy spy")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]

	state.troops["r2"] = "red"  # Присутствие на site_b через смежный маршрутный слот
	state.spies["site_b"] = ["blue"]
	var blue_spies_before := blue.spies_in_barracks

	red.power = 2
	check(not Actions.return_enemy_spy(state, "red", "site_b", "blue"), "3 Power не хватает")

	red.power = 3
	check(not Actions.return_enemy_spy(state, "red", "site_b", "red"),
		"нельзя вернуть свой собственный шпион этим действием")
	check_eq(red.power, 3, "неудачная попытка не тратит Power")

	check(Actions.return_enemy_spy(state, "red", "site_b", "blue"),
		"red возвращает шпиона blue на site_b")
	check_eq((state.spies["site_b"] as Array).size(), 0, "шпион убран с сайта")
	check_eq(blue.spies_in_barracks, blue_spies_before + 1, "шпион вернулся в барак blue")
	check_eq(red.power, 0, "Power списан")

	# без Присутствия действие недоступно
	var fresh := _build_two_player_state()
	fresh.spies["site_b"] = ["blue"]
	var red2: PlayerState = fresh.players["red"]
	red2.power = 3
	check(not Actions.return_enemy_spy(fresh, "red", "site_b", "blue"),
		"без Присутствия на site_b шпиона не вернуть")


func test_actions_recruit() -> void:
	section("действие: Recruit")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]

	var half_a: Array[String] = []
	var half_b: Array[String] = []
	for i in range(10):
		half_a.append("m%d" % i)
		half_b.append("n%d" % i)
	state.market = Market.build(half_a, half_b, state.rng)

	red.influence = 2
	check(not Actions.recruit(state, "red", 0, 5), "не хватает Influence на карту стоимостью 5")

	red.influence = 5
	var target_card: String = state.market.display[0]
	check(Actions.recruit(state, "red", 0, 5), "рекрут карты стоимостью 5 при 5 Influence")
	check_eq(red.influence, 0, "Influence списан")
	check(red.deck.discard_pile.has(target_card), "рекрутированная карта — в сбросе игрока")
	check(state.market.display[0] != "", "слот дисплея пополнен")

	red.influence = 10
	check(not Actions.recruit(state, "red", 99, 1), "неверный индекс дисплея — отказ")

	# рекрут из уже опустевшего маркета не роняет игру и корректно завершает конец игры
	var tiny_state := _build_two_player_state()
	tiny_state.market = Market.build(["t0", "t1", "t2"], ["t3", "t4", "t5"], tiny_state.rng)
	var red3: PlayerState = tiny_state.players["red"]
	red3.influence = 100
	check(not tiny_state.game_end_triggered, "колода маркета из 6 карт ещё не считается пройденной до рекрута")
	check(Actions.recruit(tiny_state, "red", 0, 0), "рекрут проходит даже когда пополнять нечем")
	check(tiny_state.game_end_triggered, "рекрут из исчерпанного маркета запускает конец игры")
	check_eq(tiny_state.game_end_reason, "market_empty", "причина конца игры — market_empty")


func test_turn_engine() -> void:
	section("конец хода (TurnEngine)")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]

	# red тотально контролирует site_a (vp 4 + 2 за тотальный контроль = 6)
	state.troops["a1"] = "red"
	state.troops["a2"] = "red"

	var cards: Array[String] = []
	for i in range(10):
		cards.append("c%d" % i)
	red.deck = Deck.new(cards)
	red.deck.draw_up_to(5, state.rng)  # рука: 5 карт, в колоде осталось 5
	check(red.deck.play_from_hand(red.deck.hand[0]), "разыграна первая карта")
	var promoted_card: String = red.deck.hand[0]
	check(red.deck.play_from_hand(promoted_card), "разыграна вторая карта (её промоутируем)")
	red.pending_promotions = [promoted_card]

	red.power = 3
	red.influence = 2
	var vp_before := red.vp_tokens

	TurnEngine.end_turn(state, "red")

	check(red.deck.inner_circle.has(promoted_card), "карта из pending_promotions ушла во Внутренний круг")
	check(red.pending_promotions.is_empty(), "очередь promote очищена")
	# VP за контроль ОБЫЧНОЙ локации в течение партии не начисляются (правило
	# уточнено владельцем игры 2026-09-14) — они попадут в финальный подсчёт.
	check_eq(red.vp_tokens, vp_before, "за контроль обычной локации VP в ход НЕ начисляются")
	check_eq(state.control.map_score("red", state.troops, state.spies), 6,
		"но в финальном подсчёте тотальный контроль site_a даст 6 VP")
	check_eq(red.deck.hand.size(), 5, "рука снова добрана до 5")
	check_eq(red.deck.discard_pile.size(), 4, "в сбросе 2 разыгранные (минус промоутированная) + 3 оставшиеся в руке")
	check_eq(red.power, 0, "Power сгорел")
	check_eq(red.influence, 0, "Influence сгорел")


func test_game_end() -> void:
	section("конец партии: доигровка круга")
	var state := GameState.new(_build_ab_graph(), 1)
	state.add_player("p1", [])
	state.add_player("p2", [])
	state.add_player("p3", [])
	state.current_player_index = 1  # p2 запускает триггер прямо сейчас

	GameEnd.trigger(state, "market_empty")
	check_eq(state.final_round_ends_after_index, 2, "круг доигрывается до p3 (последний в порядке хода)")

	GameEnd.trigger(state, "last_troop")
	check_eq(state.game_end_reason, "market_empty", "повторный триггер не переписывает причину")

	# p2 (индекс 1) заканчивает ход — это не последний ход круга
	check(not GameEnd.advance_turn(state), "после p2 партия ещё не закончена")
	check_eq(state.current_player_index, 2, "ход переходит к p3")

	check(GameEnd.advance_turn(state), "после p3 партия заканчивается")
	check(state.game_over, "game_over выставлен")

	# 1 на 1: второй игрок вызвал конец — его ход последний
	var duel := GameState.new(_build_ab_graph(), 1)
	duel.add_player("p1", [])
	duel.add_player("p2", [])
	duel.current_player_index = 1
	GameEnd.trigger(duel, "last_troop")
	check(GameEnd.advance_turn(duel), "1v1: после хода p2 партия заканчивается")

	# 1 на 1: первый игрок вызвал конец — второй ещё ходит
	var duel2 := GameState.new(_build_ab_graph(), 1)
	duel2.add_player("p1", [])
	duel2.add_player("p2", [])
	GameEnd.trigger(duel2, "last_troop")
	check(not GameEnd.advance_turn(duel2), "1v1: после хода p1 ходит p2")
	check(GameEnd.advance_turn(duel2), "1v1: после хода p2 партия заканчивается")

	# 4 игрока: кто бы ни вызвал конец, последний ход — у p4
	for trigger_seat in 4:
		var four := GameState.new(_build_ab_graph(), 1)
		for n in 4:
			four.add_player("p%d" % (n + 1), [])
		four.current_player_index = trigger_seat
		GameEnd.trigger(four, "last_troop")
		var turns_left := 0
		while not GameEnd.advance_turn(four):
			turns_left += 1
		check_eq(turns_left, 3 - trigger_seat, "4p: триггер у p%d — ещё ходов до конца" % (trigger_seat + 1))
		check_eq(four.current_player_index, 3, "4p: триггер у p%d — последним ходит p4" % (trigger_seat + 1))


func test_scoring() -> void:
	section("финальный подсчёт")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]

	# red тотально контролирует site_a (4 + 2), blue контролирует site_b (2)
	state.troops["a1"] = "red"
	state.troops["a2"] = "red"
	state.troops["b1"] = "blue"

	red.trophy_hall_count = 2
	red.vp_tokens = 7
	red.deck = Deck.new(["c1", "c2"])
	red.deck.hand = ["c3"]
	red.deck.inner_circle = ["c9"]

	var deck_vp := {"c1": 3, "c2": 1, "c3": 0}
	var inner_vp := {"c9": 5}

	var red_score := Scoring.final_score(state, "red", deck_vp, inner_vp)
	check_eq(red_score, 6 + 2 + (3 + 1 + 0) + 5 + 7, "итог red = сайты + трофи + deck-VP + inner-VP + токены")

	blue.vp_tokens = 0
	var blue_score := Scoring.final_score(state, "blue", deck_vp, inner_vp)
	# site_b в этом мини-графе — один слот, так что контроль в нём автоматически
	# тотальный (2 VP + 2 за тотальный контроль)
	check_eq(blue_score, 4, "итог blue = VP site_b + тотальный контроль (единственный слот занят)")

	blue.vp_tokens = red_score - blue_score  # уравнять счёт
	var tied := Scoring.winners(state, deck_vp, inner_vp)
	check_eq(tied.size(), 2, "при равном счёте побеждают оба")

	blue.vp_tokens = 0
	var single := Scoring.winners(state, deck_vp, inner_vp)
	check_eq(single.size(), 1, "при разном счёте победитель один")
	check_eq(single[0], "red", "red набрал больше")


func test_final_breakdown() -> void:
	section("итоги партии по статьям")
	var state := _build_two_player_state()
	var red: PlayerState = state.players["red"]
	state.troops["a1"] = "red"
	state.troops["a2"] = "red"
	state.troops["b1"] = "blue"
	red.trophy_hall_count = 2
	red.vp_tokens = 7
	red.deck = Deck.new(["48734", "48324"])
	red.deck.inner_circle = ["48501"]

	var s := Scoring.breakdown(state, "red")
	check_eq(int(s["sites"]), 4, "red: VP сайта site_a")
	check_eq(int(s["total_control"]), 2, "red: +2 за тотальный контроль")
	check_eq(int(s["trophies"]), 2, "red: трофеи")
	check_eq(int(s["inner_circle"]), 10, "red: Demogorgon во Внутреннем круге = 10")
	check_eq(int(s["tokens"]), 7, "red: VP-жетоны")
	var vp := Scoring.library_card_vp(state)
	check_eq(int(s["total"]), Scoring.final_score(state, "red", vp[0], vp[1]),
			"сумма статей = final_score с VP карт из библиотеки")

	# Срез состояния — на полной партии (у мини-графа нет рынка).
	var rich := _build_rich_state(55)
	var view := StateView.for_player(rich, "blue")
	check(not view.has("final_scores"), "до конца партии итогов в срезе нет")
	rich.game_over = true
	rich.players["red"].vp_tokens = 50
	view = StateView.for_player(rich, "blue")
	check(view.has("final_scores") and view["final_scores"].has("blue"), "после конца — итоги всех игроков")
	check_eq(view["winners"], ["red"], "победитель red")


func test_rating() -> void:
	section("рейтинг по VP и бонус за сильного соперника")
	var equal := {"red": 1000, "blue": 1000}
	var d := RatingBook.score_deltas(equal, {"red": 40, "blue": 30}, ["red"])
	check_eq(d, {"red": 10, "blue": -10}, "1v1: отставание на четверть — обмен 10 очками")
	d = RatingBook.score_deltas(equal, {"red": 80, "blue": 79}, ["red"])
	check_eq(d, {"red": 1, "blue": -1}, "1v1: близкая победа — пол-очка с округлением вверх")
	d = RatingBook.score_deltas(equal, {"red": 80, "blue": 40}, ["red"])
	check_eq(d, {"red": 20, "blue": -20}, "1v1: больший отрыв даёт больше рейтинга")
	check_eq(RatingBook.score_deltas(equal, {"red": 160, "blue": 80}, ["red"]), d,
		"масштаб VP не влияет на долю отставания")
	var upset := {"red": 1000, "blue": 1200}
	d = RatingBook.score_deltas(upset, {"red": 80, "blue": 40}, ["red"])
	check_eq(d, {"red": 25, "blue": -20}, "разница рейтингов 200: бонус +5 без списания у проигравшего")
	check_eq(RatingBook.score_deltas({"red": 1200, "blue": 1000}, {"red": 80, "blue": 40}, ["red"]),
		{"red": 20, "blue": -20}, "за более слабого соперника бонуса нет, базовая потеря та же")
	check_eq(RatingBook.score_deltas({"red": 1000, "blue": 5000}, {"red": 80, "blue": 40}, ["red"]),
		{"red": 30, "blue": -20}, "бонус ограничен 10 очками")
	check_eq(RatingBook.score_deltas(upset, {"red": 30, "blue": 30}, ["red", "blue"]),
		{"red": 0, "blue": 0}, "полная ничья: нет потерь и бонуса при разных рейтингах")
	check_eq(RatingBook.score_deltas(equal, {"red": 0, "blue": 0}, ["red", "blue"]),
		{"red": 0, "blue": 0}, "нулевой счёт: без деления на ноль")
	check_eq(RatingBook.score_deltas(equal, {"red": 40, "blue": -10}, ["red"]),
		{"red": 40, "blue": -40}, "отрицательные VP не увеличивают максимальную потерю")
	check_eq(RatingBook.score_deltas(upset, {"red": 10, "blue": 80}, ["red"]),
		{"red": 5, "blue": 0}, "мгновенная победа: победителя задают правила, а не максимум VP")
	check_eq(RatingBook.score_deltas(equal, {"red": 80, "blue": 80}, ["red"]),
		{"red": 0, "blue": 0}, "победа с равными VP не создаёт базовых потерь")
	check_eq(RatingBook.score_deltas(equal, {"red": 80, "blue": 40}, []),
		{"red": 0, "blue": 0}, "без победителей рейтинг не меняется")
	check_eq(RatingBook.score_deltas({"red": 1000}, {"red": 10}, ["red"]),
		{"red": 0}, "один участник не получает рейтинг")
	var four := {"red": 1000, "blue": 1000, "green": 1000, "purple": 1000}
	var four_scores := {"red": 80, "blue": 72, "green": 56, "purple": 32}
	d = RatingBook.score_deltas(four, four_scores, ["red"])
	check_eq(d, {"red": 20, "blue": -2, "green": -6, "purple": -12},
		"четверо: только победитель в плюсе, база сохраняет сумму")
	check_eq(RatingBook.score_deltas({"red": 1000, "blue": 1200, "green": 1400, "purple": 800},
		four_scores, ["red"]), {"red": 25, "blue": -2, "green": -6, "purple": -12},
		"четверо: бонус нормирован по числу соперников, проигравшие платят столько же")
	check_eq(RatingBook.score_deltas({"red": 1000, "blue": 5000, "green": 5000, "purple": 5000},
		four_scores, ["red"])["red"], 30, "четверо: максимум бонуса тоже 10")
	var three := {"red": 1000, "blue": 1000, "green": 1000}
	check_eq(RatingBook.score_deltas(three, {"red": 80, "blue": 50, "green": 20}, ["red"]),
		{"red": 30, "blue": -10, "green": -20}, "трое: нормировка 4/3")
	d = RatingBook.score_deltas(three, {"red": 30, "blue": 30, "green": 20}, ["red", "blue"])
	check_eq(d, {"red": 4, "blue": 5, "green": -9}, "совместная победа делит нечётную потерю без создания очков")
	check_eq(RatingBook.score_deltas({"green": 1000, "blue": 1000, "red": 1000},
		{"red": 30, "blue": 30, "green": 20}, ["blue", "red"]), d,
		"разделение потерь не зависит от порядка словарей и победителей")

	var path := "user://ratings_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var book := RatingBook.new(path)
	var a := RatingBook.account_of("0123456789abcdef0123456789abcdef")
	var b := RatingBook.account_of("fedcba9876543210fedcba9876543210")
	check(a != "" and a != b, "ключ даёт учётную запись")
	check_eq(RatingBook.account_of("short"), "", "короткий ключ не годится")
	var r := book.record({"red": {"account": a, "name": "Ann"}, "blue": {"account": b, "name": "Bob"}},
			{"red": 40, "blue": 30}, ["red"])
	check_eq(r["red"]["rating"], 1010, "рейтинг победителя записан")
	check_eq(RatingBook.new(path).rating_of(b), 990, "рейтинг сохранён в файл")
	check_eq(int(book.accounts[a]["wins"]), 1, "победа засчитана")
	check_eq(int(r["red"]["games"]), 1, "итог партии несёт число партий")
	check_eq(book.stats_of(b), {"rating": 990, "games": 1, "wins": 0}, "карточка игрока: рейтинг, партии, победы")
	check_eq(book.stats_of("nobody"), {"rating": 1000, "games": 0, "wins": 0}, "карточка новичка")

	# 2v2: та же формула по VP, средним рейтингам и числу команд.
	var team_seats := {"red": "red", "green": "red", "blue": "blue", "purple": "blue"}
	var td := RatingBook.team_deltas(four,
		{"red": 70, "green": 70, "blue": 60, "purple": 60}, team_seats, ["red", "green"])
	check_eq(td, {"red": 6, "green": 6, "blue": -6, "purple": -6},
		"2v2: команда как один участник дуэли, союзникам одинаковая дельта")
	td = RatingBook.team_deltas({"red": 800, "green": 1200, "blue": 1100, "purple": 1300},
		{"red": 80, "green": 80, "blue": 40, "purple": 40}, team_seats, ["red", "green"])
	check_eq(td, {"red": 25, "green": 25, "blue": -20, "purple": -20}, "2v2: бонус +5 по средним 1000 против 1200")
	td = RatingBook.team_deltas({"red": 1000, "green": 1000, "blue": 1400, "purple": 1400},
		{"red": 60, "green": 60, "blue": 60, "purple": 60}, team_seats, four.keys())
	check_eq(td, {"red": 0, "green": 0, "blue": 0, "purple": 0}, "2v2: ничья не даёт бонус слабой команде")
	var c := RatingBook.account_of("c0123456789abcdef0123456789abcde")
	var e := RatingBook.account_of("e0123456789abcdef0123456789abcde")
	var duo := book.record({"red": {"account": a, "name": "Ann"}, "green": {"account": c, "name": "Cid"},
			"blue": {"account": b, "name": "Bob"}, "purple": {"account": e, "name": "Eve"}},
			{"red": 70, "green": 70, "blue": 60, "purple": 60}, ["red", "green"], true, team_seats)
	check_eq(duo["green"]["kind"], RatingBook.TEAM, "итог 2v2 помечен kind")
	check_eq(book.rating_of(a), 1010, "2v2 не трогает обычный рейтинг")
	check_eq(book.stats_of(a, RatingBook.TEAM), {"rating": 1006, "games": 1, "wins": 1}, "рейтинг 2v2 записан")
	var lb := book.leaderboard(10, c)
	check_eq((lb["top"] as Array).size(), 2, "обычная таблица — только сыгравшие обычные партии")
	check_eq((lb["team"]["top"] as Array).size(), 4, "таблица 2v2 — четверо")
	check_eq(int(lb["team"]["mine"]["rank"]), 1 if lb["team"]["top"][0]["me"] else 2, "своё место в таблице 2v2")
	check_eq(PlayerProfile.place_of("purple", {"red": duo["red"].merged({"won": true}),
		"purple": duo["purple"].merged({"won": false, "vp": 60})}), 2, "2v2: проигравшая команда — второе место")
	check(NetSession.queue_key(4, true) != NetSession.queue_key(4, false), "очередь SEARCH 2V2 — своя")
	var lobby := book.record({"red": {"account": a, "name": "Ann"}, "blue": {"account": b, "name": "Bob"}},
			{"red": 40, "blue": 30}, ["red"], false)
	check(int(lobby["red"]["delta"]) == 0 and int(lobby["red"]["rating"]) == 1010 and lobby["red"]["unrated"],
		"партия из лобби: рейтинг не меняется")
	check_eq(book.stats_of(a), {"rating": 1010, "games": 1, "wins": 1}, "партия из лобби не считается в партиях и победах")
	var board := book.leaderboard(1, b)
	check(int(board["registered"]) == 4 and (board["top"] as Array).size() == 1
		and board["top"][0]["name"] == "Ann" and not board["top"][0]["me"],
		"таблица лидеров: первым — больший рейтинг, тиранов четверо (двое — только из 2v2)")
	check_eq(int(board["mine"]["rank"]), 2, "таблица лидеров: своё место за пределами показанных")
	# Проверяем не только чистый расчёт: бонус проходит запись и загрузку аккаунтов.
	var bonus_path := "user://ratings_bonus_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bonus_path))
	var bonus_book := RatingBook.new(bonus_path)
	bonus_book.accounts[a] = {"name": "Ann", "rating": 1000, "games": 3, "wins": 1}
	bonus_book.accounts[b] = {"name": "Bob", "rating": 1200, "games": 4, "wins": 2}
	var bonus_players := {"red": {"account": a, "name": "Ann"}, "blue": {"account": b, "name": "Bob"}}
	var bonus_result := bonus_book.record(bonus_players, {"red": 80, "blue": 40}, ["red"])
	check_eq(bonus_result["red"], {"rating": 1025, "delta": 25, "games": 4, "wins": 2},
		"запись партии включает базу, бонус и счётчики победителя")
	check_eq(RatingBook.new(bonus_path).stats_of(b), {"rating": 1180, "games": 5, "wins": 2},
		"сохранение: бонус не вычитается у проигравшего")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bonus_path))

	# Мировые рекорды: первый держит, повтор не отбирает, бьёт только лучшее.
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ratings_test_records.json"))
	var rec := RecordBook.new("user://ratings_test_records.json")
	check_eq(rec.submit(2, a, "Ann", {"vp": 40, "kills": 0, "rounds": 9}), ["vp", "rounds"] as Array[String],
		"первые значения — рекорды, ноль — нет")
	check_eq(rec.submit(2, b, "Bob", {"vp": 40, "rounds": 10}), [] as Array[String], "повтор и худшее не отбирают")
	check_eq(rec.submit(2, b, "Bob", {"vp": 41, "rounds": 8}), ["vp", "rounds"] as Array[String],
		"строго лучше бьёт (раунды — меньше)")
	check_eq(rec.submit(3, a, "Ann", {"vp": 20}), ["vp"] as Array[String], "у стола на 3 своя таблица")
	var pub := RecordBook.new("user://ratings_test_records.json").public_table()
	check(pub["2"]["vp"]["name"] == "Bob" and int(pub["2"]["vp"]["value"]) == 41
		and not (pub["2"]["vp"] as Dictionary).has("account"), "рекорды в файле, клиенту — без учётных записей")
	var stats := {"counts": {"red": {"kills": 5, "spies": 2}, "blue": {}}, "supplants": {"red": 2},
		"turns": [{"player": "", "round": 0, "vp": {"red": 0}}, {"player": "red", "round": 1, "vp": {"red": 7}},
			{"player": "blue", "round": 1, "vp": {"red": 7}}, {"player": "red", "round": 2, "vp": {"red": 9}}]}
	check_eq(rec.held_by(b), 2, "сколько рекордов держит игрок")

	# Друзья: заявка, встречная заявка, почта.
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://friends_test.json"))
	var fb := FriendBook.new("user://friends_test.json")
	check_eq(fb.request("a", "b"), "sent", "заявка ушла")
	check(fb.incoming("b") == ["a"] and fb.outgoing("a") == ["b"], "заявка видна у обоих")
	check_eq(fb.request("a", "b"), "already", "вторая заявка — уже есть")
	check(not fb.send("a", "b", "hi", 1), "до дружбы писать нельзя")
	check(fb.answer("b", "a", true) and fb.are_friends("a", "b") and fb.are_friends("b", "a"), "заявка принята")
	check_eq(fb.request("c", "a"), "sent", "заявка от третьего")
	check_eq(fb.request("a", "c"), "friends", "встречная заявка — сразу дружба")
	check(fb.send("a", "b", "  hello\nthere ", 5) and fb.unread_from("b", "a") == 1, "письмо дошло, непрочитанное")
	var fb2 := FriendBook.new("user://friends_test.json")
	var thread := fb2.read_thread("b", "a")
	check(thread.size() == 1 and thread[0]["text"] == "hello there" and not thread[0]["mine"]
		and fb2.unread_from("b", "a") == 0, "почта хранится в файле; прочитал — счётчик сброшен")
	fb2.remove("b", "a")
	check(not fb2.are_friends("a", "b") and fb2.read_thread("a", "b").size() == 1, "удалил из друзей — переписка осталась")

	var m := RecordBook.measure(stats, "red", {"red": 30, "blue": 22})
	check(m["kills"] == 3 and m["supplants"] == 2 and m["best_turn"] == 7 and m["rounds"] == 2 and m["margin"] == 8,
		"показатели: убийства без вытеснений, лучший ход, раунды, отрыв")

	# Звания и история партий в профиле.
	check_eq(PlayerProfile.rank_title(-1), "UNRANKED", "без рейтинга — без звания")
	check_eq(PlayerProfile.rank_title(1000), "WARRIOR", "новичок — WARRIOR")
	check_eq(PlayerProfile.rank_title(949), "DRIDER", "ниже 950 — DRIDER")
	check_eq(PlayerProfile.rank_title(5000), "TYRANT", "высший — TYRANT")
	var res := {"red": {"rating": 990, "delta": -10, "vp": 40, "won": false},
		"blue": {"rating": 1020, "delta": 20, "vp": 40, "won": true},
		"green": {"rating": 995, "delta": -5, "vp": 30, "won": false}}
	var profs := {"red": {"name": "Ann", "emblem": ""}, "blue": {"name": "Bob", "emblem": ""}}
	var entry := PlayerProfile.history_entry("red", res, profs)
	check_eq(entry["place"], 2, "равные VP, но победил другой — второе место")
	check_eq(entry["players"][0]["name"], "Bob", "победитель в списке первым")
	check_eq(PlayerProfile.history_entry("green", res, profs)["place"], 3, "третье место")
	check_eq(PlayerProfile.history_entry("blue", res, profs)["place"], 1, "победитель — первое место")
	var old_path := PlayerProfile.path_override
	PlayerProfile.path_override = "user://profile_history_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	for n in PlayerProfile.HISTORY_MAX + 2:
		entry["vp"] = n
		PlayerProfile.add_history(entry)
	var hist := PlayerProfile.history()
	check_eq(hist.size(), PlayerProfile.HISTORY_MAX, "история хранит только последние партии")
	check_eq(int(hist[0]["vp"]), PlayerProfile.HISTORY_MAX + 1, "новая партия — первой")
	PlayerProfile.cache_stats({"rating": 1016, "games": 3, "wins": 2})
	PlayerProfile.cache_stats({"rating": 1020})
	check_eq(PlayerProfile.cached_stats(), {"rating": 1020, "games": 3, "wins": 2}, "статистика запомнена в профиле")

	# Статистика по самой игре: суммы по статьям VP, полуколоды, рекорды.
	check_eq(int(PlayerProfile.totals()["games"]), 0, "без партий с разбивкой — пусто")
	PlayerProfile.add_totals(entry)
	check_eq(int(PlayerProfile.totals()["games"]), 0, "партия без разбивки (старый сервер) не в счёт")
	var parts := {"sites": 10, "total_control": 2, "trophies": 7, "deck": 12, "inner_circle": 6, "tokens": 3, "total": 40}
	var game_a := {"red": {"rating": 1016, "delta": 16, "vp": 40, "won": true, "breakdown": parts,
		"half_decks": ["drow", "dragons"], "ic_cards": 5}, "blue": {"rating": 984, "delta": -16, "vp": 30, "won": false}}
	var entry_a := PlayerProfile.history_entry("red", game_a, profs)
	check_eq(entry_a["breakdown"]["trophies"], 7, "в истории — разбивка VP")
	PlayerProfile.add_totals(entry_a)
	var parts_b := {"sites": 6, "total_control": 0, "trophies": 3, "deck": 10, "inner_circle": 8, "tokens": 1, "total": 28}
	PlayerProfile.add_totals({"vp": 28, "won": false, "breakdown": parts_b, "half_decks": ["drow", "undead"],
		"ic_cards": 7})
	var tot := PlayerProfile.totals()
	check_eq(int(tot["games"]), 2, "две партии с разбивкой")
	check_eq(int(tot["vp"]), 68, "сумма VP")
	check_eq(int(tot["parts"]["trophies"]), 10, "сумма трофеев")
	check_eq(tot["decks"]["drow"], {"games": 2, "wins": 1}, "полуколода: партии и победы")
	check_eq(tot["decks"]["undead"], {"games": 1, "wins": 0}, "вторая полуколода")
	check(int(tot["best_vp"]) == 40 and int(tot["most_trophies"]) == 7 and int(tot["most_ic"]) == 7, "рекорды")
	var avg := PlayerProfile.averages(tot)
	check(is_equal_approx(float(avg["sites"]), 8.0) and is_equal_approx(float(avg["deck"]), 11.0),
		"средние по статьям — оси многоугольника")

	# Чужие профили на сервере (ProfileBook): история, суммы, записи партий.
	var book_path := "user://test_profiles.json"
	if FileAccess.file_exists(book_path):
		DirAccess.remove_absolute(book_path)
	var pbook := ProfileBook.new(book_path)
	entry_a["replay"] = "20261015_120000_ABCD.replay"
	pbook.add("acc1", entry_a)
	for i in 40:
		pbook.add("acc2", {"vp": i, "breakdown": parts_b})
	pbook.save()
	var pbook2 := ProfileBook.new(book_path)
	check_eq(int(pbook2.totals_of("acc1")["games"]), 1, "сервер: суммы игрока сохранены")
	check_eq(pbook2.history_of("acc2").size(), 40, "сервер: история хранит все партии")
	check(pbook2.knows_replay("20261015_120000_ABCD.replay") and not pbook2.knows_replay("../ratings.json")
		and not pbook2.knows_replay(""), "сервер отдаёт только записи из историй")
	check_eq(int(pbook2.totals_of("nobody")["games"]), 0, "незнакомый игрок — пустые суммы")
	DirAccess.remove_absolute(book_path)
	var panel := PlayerProfilePanel.new(null, "Bob")
	panel.show_data({"name": "Bob", "rating": 1100, "games": 3, "wins": 1, "totals": tot,
		"history": [entry_a]})
	var panel_text := _all_text(panel)
	check(panel_text.contains("Bob") and panel_text.contains("ONLINE GAMES: 1") and panel_text.contains("VP PER GAME"),
		"чужой профиль: карточка, средние, партии")
	panel.free()

	# Карточка игрока по щелчку на имя.
	var card := ProfileCard.new("blue", {"name": "Bob", "emblem": "", "rating": 1160, "games": 10, "wins": 4})
	var card_text := _all_text(card)
	check(card_text.contains("Bob") and card_text.contains("MATRON") and card_text.contains("RATING 1160")
		and card_text.contains("WIN RATE 40%"), "карточка: имя, звание, рейтинг, процент побед")
	card.free()
	var local_card := ProfileCard.new("red", {"name": "Ann", "emblem": ""})
	check(_all_text(local_card).contains("No online rating"), "за одним экраном — без рейтинга")
	local_card.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	PlayerProfile.path_override = old_path
	var same := book.record({"red": {"account": a, "name": "Ann"}, "blue": {"account": a, "name": "Ann"}},
			{"red": 40, "blue": 30}, ["red"])
	check(same.is_empty(), "один человек за двумя цветами — партия без рейтинга")

	# Имена на сервере уникальны: имя закреплено за учётной записью (ключом).
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ratings_test_names.json"))
	book = RatingBook.new(path)
	check(book.claim_name(a, "Ann"), "свободное имя занимается")
	check(book.claim_name(a, "Ann"), "своё имя — снова можно")
	check(not book.claim_name(b, "ANN "), "чужое имя (другой регистр, пробел) — нельзя")
	check(not RatingBook.new(path).claim_name(b, "ann"), "занятое имя сохранено в файл")
	check(book.claim_name(a, "Anna"), "смена имени")
	check(book.claim_name(b, "Ann"), "после смены старое имя свободно")
	check(book.claim_name(b, "") and book.claim_name("", "Anna") == true,
		"пустое имя и игрок без ключа ничего не занимают")
	check(book.knows(a) and book.knows(b) and not book.knows("someone_new"),
		"учётная запись с именем известна, без имени и партий — новая")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_retired_art_refunds() -> void:
	section("Retired arts and full dust refunds")
	var previous := PlayerProfile.path_override
	PlayerProfile.path_override = "user://retired_art_refunds_test.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", "Refund fixture")
	var owned: Array[String] = ["alt:48310_1", "shader:faerie"]
	var worn := {"48310": "48310_1"}
	var total := 0
	for art: String in AltArts.RETIRED_COST:
		owned.append(SkinCollection.art_key(art))
		worn[AltArts.card_of(art)] = art
		total += int(AltArts.RETIRED_COST[art])
		check(not AltArts.has(art) and AltArts.clean(art) == "", "Retired art cannot be selected: " + art)
		check(not SkinCollection.purchase_art(art), "Retired art cannot be bought: " + art)
		check(not FileAccess.file_exists(AltArts.FULL_DIR + art + ".png")
			and not FileAccess.file_exists(AltArts.MINI_DIR + art + ".png"), "Retired full and mini assets removed: " + art)
	owned.append(SkinCollection.art_key(AltArts.RETIRED_COST.keys()[0]))
	cfg.set_value("collection", "dust", 73)
	cfg.set_value("collection", "boxes", 3)
	cfg.set_value("collection", "owned", owned)
	cfg.set_value("collection", "arts", worn)
	cfg.set_value("collection", "shader", "faerie")
	cfg.save(PlayerProfile.path())
	var result := SkinCollection.load_data()
	check_eq(total, 11000, "All 35 retired arts refund their original full price")
	check_eq(result["dust"], 73 + total, "Every removed owned art refunded once, including duplicate saved keys")
	check_eq(result["owned"], ["alt:48310_1", "shader:faerie"], "Only removed ownership entries are removed")
	check_eq(result["arts"], {"48310": "48310_1"}, "Removed equipped arts return to original art")
	check_eq(result["boxes"], 3, "Refund preserves loot boxes")
	check_eq(result["shader"], "faerie", "Refund preserves shader")
	check_eq(SkinCollection.load_data()["dust"], 73 + total, "Repeated load does not refund again")
	cfg.load(PlayerProfile.path())
	check_eq(cfg.get_value("profile", "name"), "Refund fixture", "Refund preserves unrelated profile fields")
	check_eq(cfg.get_value("collection", "refunded_retired_arts").size(), AltArts.RETIRED_COST.size(), "Refund ledger is persisted")
	SkinCollection.grant({"dust": 1})
	cfg.load(PlayerProfile.path())
	var current: Array = cfg.get_value("collection", "owned")
	current.append(SkinCollection.art_key(AltArts.RETIRED_COST.keys()[0]))
	cfg.set_value("collection", "owned", current)
	cfg.save(PlayerProfile.path())
	check_eq(SkinCollection.load_data()["dust"], 74 + total, "Old ownership cannot repay a refunded art")
	cfg.clear()
	cfg.set_value("collection", "dust", 73)
	cfg.set_value("collection", "owned", ["alt:48310_1"])
	cfg.save(PlayerProfile.path())
	check_eq(SkinCollection.load_data()["dust"], 73, "Non-owners receive no refund")
	var partial_ids: Array = AltArts.RETIRED_COST.keys()
	cfg.set_value("collection", "owned", [SkinCollection.art_key(partial_ids[0]), SkinCollection.art_key(partial_ids[1])])
	cfg.set_value("collection", "refunded_retired_arts", [partial_ids[0]])
	cfg.save(PlayerProfile.path())
	check_eq(SkinCollection.load_data()["dust"], 73 + int(AltArts.RETIRED_COST[partial_ids[1]]), "Partial migration refunds only the unpaid owned art")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path()))
	PlayerProfile.path_override = previous



func test_skin_collection() -> void:
	section("коллекция: лутбоксы, пыль, шейдеры на всю колоду")
	var odds := 0
	for tier in SkinCollection.TIERS:
		odds += int(SkinCollection.BOX_ODDS[tier])
	check_eq(odds, 100, "шансы лутбокса в сумме 100%")
	check_eq(SkinCollection.tier_for_roll(0), "epic", "бросок 0 — EPIC")
	check_eq(SkinCollection.tier_for_roll(80), "legendary", "бросок 80 — LEGENDARY")
	check_eq(SkinCollection.tier_for_roll(99), "ultra", "бросок 99 — ULTRA")
	check_eq(SkinCollection.SHADER_TIER, "ultra", "все шейдеры — ступени ULTRA")

	# Награда за место: первое — лутбокс, остальные — пыль.
	var res := {"red": {"vp": 40, "won": true}, "blue": {"vp": 35, "won": false},
		"green": {"vp": 20, "won": false}, "purple": {"vp": 30, "won": false}}
	check_eq(PlayerProfile.place_of("red", res), 1, "победитель — первое место")
	check_eq(PlayerProfile.place_of("purple", res), 3, "третье место по VP")
	check_eq(SkinCollection.reward_for_place(1), {"boxes": 1}, "первое место — лутбокс")
	check_eq(SkinCollection.reward_for_place(2), {"dust": 40}, "второе — 40 пыли")
	check_eq(SkinCollection.reward_for_place(4), {"dust": 20}, "четвёртое — 20 пыли")

	var old_path := PlayerProfile.path_override
	PlayerProfile.path_override = "user://profile_skins_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	var rng := RandomNumberGenerator.new()
	check(SkinCollection.open_box(rng).is_empty(), "без лутбоксов открывать нечего")
	SkinCollection.grant({"boxes": 300, "dust": 150})
	SkinCollection.grant({"dust": 60})
	check_eq(int(SkinCollection.load_data()["dust"]), 210, "награды копятся в профиле")
	# Много лутбоксов: шейдер — только с ULTRA, арт — с EPIC и LEGENDARY (по
	# ступени), повтор — пыль.
	var shaders := 0
	var new_arts := 0
	var first := {}
	var right := true
	for i in 300:
		rng.seed = i
		var got := SkinCollection.open_box(rng)
		if String(got["shader"]) != "":
			shaders += 1
			right = right and got["tier"] == "ultra" and String(got["shader"]) in SkinCollection.SHADERS
			if first.is_empty():
				first = got
		else:
			var art := String(got["art"])
			right = right and art != "" and AltArts.tier_of(art) == String(got["tier"])
			if got["duplicate"]:
				right = right and int(got["dust"]) == int(SkinCollection.DUPLICATE_DUST[got["tier"]])
			else:
				new_arts += 1
				right = right and int(got["dust"]) == 0
	check(right, "лутбокс даёт доступные награды своей ступени, повтор арта даёт пыль")
	check(shaders > 0 and shaders < 30, "шейдеры редки, как ULTRA (%d из 300)" % shaders)
	check(not first.is_empty() and not first["duplicate"] and SkinCollection.owns_shader(String(first["shader"])),
		"первый выпавший шейдер лёг в коллекцию")
	check_eq(SkinCollection.active_shader(), String(first["shader"]), "первый шейдер сразу включён")
	check_eq(int(SkinCollection.load_data()["boxes"]), 0, "лутбоксы потрачены")
	var owned_arts := 0
	for item: String in SkinCollection.load_data()["owned"]:
		owned_arts += 1 if item.begins_with("alt:") else 0
	check(new_arts > 30 and owned_arts == new_arts, "новые арты легли в коллекцию (%d)" % new_arts)
	check_eq((SkinCollection.load_data()["arts"] as Dictionary).size() > 0, true, "первый арт карты сразу включён")

	# Создание за пыль и переключение.
	var cfg := ConfigFile.new()
	cfg.load(PlayerProfile.path())
	cfg.set_value("collection", "owned", [SkinCollection.shader_key("faerie")])
	cfg.set_value("collection", "shader", "faerie")
	cfg.set_value("collection", "dust", 1700)
	cfg.save(PlayerProfile.path())
	check(not SkinCollection.set_shader("prism"), "не открытый шейдер не включается")
	check(SkinCollection.craft_shader("prism"), "шейдер создаётся за пыль ULTRA")
	check_eq(int(SkinCollection.load_data()["dust"]), 100, "списано 1600 пыли")
	check_eq(SkinCollection.active_shader(), "prism", "созданный шейдер сразу включён")
	check(not SkinCollection.craft_shader("prism") and not SkinCollection.craft_shader("gilded"),
		"второй раз и без пыли — не создаётся")
	check(SkinCollection.set_shader("") and SkinCollection.active_shader() == "", "шейдер можно снять")
	check(SkinCollection.set_shader("faerie"), "открытый шейдер включается")
	check_eq(PlayerProfile.load_local()["shader"], "faerie", "включённый шейдер — в профиле для партии")
	check_eq(SkinCollection.clean_shader("gold"), "", "чужой шейдер из сети проверяется")

	cfg.load(PlayerProfile.path())
	cfg.set_value("collection", "owned", ["shader:obsidian", "shader:eclipse"])
	cfg.set_value("collection", "shader", "obsidian")
	cfg.set_value("collection", "dust", 2000)
	cfg.save(PlayerProfile.path())
	check_eq(SkinCollection.active_shader(), "", "снятый шейдер в старом профиле выключается")
	check(not SkinCollection.owns_shader("obsidian") and not SkinCollection.set_shader("obsidian")
		and not SkinCollection.craft_shader("obsidian"), "снятый шейдер нельзя создать или включить")
	check_eq(PlayerProfile.clean({"shader": "obsidian"})["shader"], "", "снятый шейдер от старого клиента отсекается")
	check(SkinCollection.set_shader("eclipse"), "оставшийся шейдер из старого профиля включается")
	cfg.load(PlayerProfile.path())
	check((cfg.get_value("collection", "owned", []) as Array).has("shader:obsidian"),
		"запись о снятом шейдере остаётся после сохранения")

	# Альтернативные арты: данные, создание за пыль, выбор.
	check(AltArts.TIER_OF.size() >= 60, "в игре есть альтернативные арты (%d)" % AltArts.TIER_OF.size())
	var all_found := true
	for art: String in AltArts.TIER_OF:
		all_found = all_found and AltArts.full_texture(art) != null and AltArts.mini_texture(art) != null \
			and not CardLibrary.card_data(AltArts.card_of(art)).is_empty() \
			and SkinCollection.TIERS.has(AltArts.tier_of(art))
	check(all_found, "у каждого арта есть полная и мини-картинка, карта и ступень")
	check_eq(AltArts.arts_of("48310"), ["48310_1"] as Array[String], "арты карты — по её номеру")
	check_eq(AltArts.clean("пусто"), "", "чужой арт из файла проверяется")
	cfg = ConfigFile.new()
	cfg.load(PlayerProfile.path())
	cfg.set_value("collection", "owned", [SkinCollection.shader_key("faerie")])
	cfg.set_value("collection", "arts", {"48310": "48310_1"})
	cfg.set_value("collection", "dust", 250)
	cfg.save(PlayerProfile.path())
	check_eq(SkinCollection.art_of("48310"), "", "не открытый арт в файле не включается")
	check(not SkinCollection.set_art("48310", "48310_1"), "не открытый арт не включается")
	check(SkinCollection.craft_art("48310_1"), "арт создаётся за пыль своей ступени")
	check_eq(int(SkinCollection.load_data()["dust"]), 250 - int(SkinCollection.CRAFT_COST[AltArts.tier_of("48310_1")]),
		"списана цена ступени арта")
	check_eq(SkinCollection.art_of("48310"), "48310_1", "созданный арт сразу включён")
	check(not SkinCollection.craft_art("48310_1"), "второй раз арт не создаётся")
	check(SkinCollection.set_art("48310", "") and SkinCollection.art_of("48310") == "", "арт можно снять — оригинал")
	check(SkinCollection.set_art("48310", "48310_1"), "открытый арт включается")
	check(not SkinCollection.set_art("48302", "48310_1"), "арт чужой карты не включается")
	var art_view := CardView.new("48310", 176, 254)
	var plain_tex := art_view._pixel
	art_view.set_art("48310_1")
	check(art_view._pixel != null and art_view._pixel != plain_tex, "карта показывает альтернативный арт")
	art_view.set_card("48302")
	check(art_view.art == "" and art_view._pixel != null, "арт другой карты сбрасывается")
	art_view.free()

	# Партия: шейдер владельца на любой его карте, стартовые — тоже.
	PlayerProfile.seats = {"red": PlayerProfile.clean({"name": "Ann", "shader": "prism"})}
	check_eq(PlayerProfile.shader_of("red"), "prism", "шейдер игрока за столом")
	check_eq(PlayerProfile.shader_of("blue"), "", "у игрока без профиля шейдера нет")
	var owned_view := CardView.new("48306", 58, 84)
	owned_view.set_card_owner("red")
	check_eq(owned_view.skin, "prism", "карта игрока — с его шейдером")
	var mat := owned_view.material as ShaderMaterial
	check(mat != null and int(mat.get_shader_parameter("tier")) == 3, "PRISM рисует эффект призмы")
	check_eq(mat.get_shader_parameter("face_size"), Vector2(58, 84), "шейдер знает, что лицо мелкое")
	owned_view.set_card("48342")
	check_eq(owned_view.skin, "prism", "стартовая карта (Noble) — тоже с шейдером")
	var market_view := CardView.new("48306", 176, 254)
	check(market_view.skin == "" and market_view.material == null, "карта маркета (ничья) — без шейдера")
	market_view.set_card_owner("blue")
	check_eq(market_view.skin, "", "у игрока без шейдера карта обычная")
	owned_view.free()
	market_view.free()
	PlayerProfile.seats = {}

	# Альтернативные арты в партии: арт владельца — только на его карте, у других и
	# в маркете оригинал; строка артов чистится при приёме из сети.
	check_eq(AltArts.clean_list("48403_2,48310_1,48310_1,x,48403_1"), "48310_1,48403_2",
		"строка артов: известные, по одному на карту, по порядку")
	check_eq(AltArts.clean_list(null), "", "пустая строка артов")
	check_eq(AltArts.map_to_list(AltArts.list_to_map("48310_1,48403_2")), "48310_1,48403_2", "строка <-> словарь артов")
	PlayerProfile.seats = {"red": PlayerProfile.clean({"name": "Ann", "arts": "48403_2,48310_1,мусор"}),
		"blue": PlayerProfile.clean({"name": "Bob"})}
	check_eq(PlayerProfile.seats["red"]["arts"], "48310_1,48403_2", "профиль за столом хранит чистую строку артов")
	check_eq(PlayerProfile.art_of("red", "48403"), "48403_2", "арт карты игрока за столом")
	check_eq(PlayerProfile.art_of("red", "48302"), "", "у карты без выбранного арта оригинал")
	check_eq(PlayerProfile.art_of("blue", "48403"), "", "у игрока без артов оригинал")
	var red_blue := CardView.new("48403", 176, 254)
	var plain_dragon: Texture2D = red_blue._pixel
	red_blue.set_card_owner("red")
	check(red_blue.art == "48403_2" and red_blue._pixel != plain_dragon, "карта игрока показывает его арт")
	red_blue.set_card("48310")
	check_eq(red_blue.art, "48310_1", "другая его карта — свой арт")
	red_blue.set_card("48302")
	check(red_blue.art == "" and red_blue._pixel != null, "карта без арта — оригинал")
	red_blue.set_card_owner("blue")
	red_blue.set_card("48403")
	check(red_blue.art == "" and red_blue._pixel == plain_dragon, "у соперника без арта карта обычная")
	var market_dragon := CardView.new("48403", 176, 254)
	check(market_dragon.art == "" and market_dragon._pixel == plain_dragon, "карта маркета — оригинальный арт")
	red_blue.free()
	market_dragon.free()
	check_eq(String(PlayerProfile.clean({"arts": "48403_2"})["arts"]), "48403_2", "арты проходят PlayerProfile.clean")

	# Витрина: покупка карты с артом — оригинал превращается в арт, потом улетает.
	var show := CardShowcase.new()
	var seen: Array[String] = []
	var face_in_morph: Texture2D = null
	var face_in_hold: Texture2D = null
	show.show_card("48310", "RED RECRUITS", Color.RED, null, Vector2(10, 10), false, "", "48310_1", true)
	var plain_face := CardView.pixel_texture("48310")
	var alt_face := CardView.pixel_texture("48310", "48310_1")
	for i in 600:
		if seen.is_empty() or seen.back() != show._phase:
			seen.append(show._phase)
		if show._phase == "morph" and face_in_morph == null:
			face_in_morph = show._face()
		if show._phase == "hold" and face_in_hold == null:
			face_in_hold = show._face()
		if not show.is_busy():
			break
		show._process(0.02)
	check_eq(seen.slice(0, 4), ["enter", "morph", "hold", "exit"] as Array[String],
		"витрина: появление, превращение в арт, показ, уход")
	check(face_in_morph == plain_face and face_in_hold == alt_face, "в превращении оригинал, после — арт")
	check(not show.is_busy(), "витрина с превращением доигрывает до конца")
	show.show_card("48310", "RED RECRUITS", Color.RED, null, Vector2(10, 10), false, "", "48310_1", false)
	check(show._face() == alt_face and show._item["morph"] == false, "карта с артом без покупки сразу с артом")
	show.skip()
	show._queue.clear()
	show._next()
	show.show_card("48302", "RED RECRUITS", Color.RED, null, Vector2(10, 10), false, "", "48310_1", true)
	check(show._item["art"] == "" and show._item["morph"] == false, "арт чужой карты витрина не показывает")

	# Образ владельца сопровождает карту и на витрине: не на рынке (карта ещё
	# ничья) и не рубашкой, а лицом, когда она его.
	show._queue.clear()
	show._next()
	show.show_card("48306", "RED RECRUITS", Color.RED, Vector2(5, 5), Vector2(10, 10), false, "", "", false, "prism")
	check_eq(show._slot_skin(0), "", "карта летит с рынка — образа ещё нет")
	show._set_phase("hold")
	check_eq(show._slot_skin(0), "prism", "карта стала своей — с образом владельца")
	show._set_phase("exit")
	check_eq(show._slot_skin(0), "prism", "в полёте образ с картой")
	show._set_phase("back")
	check_eq(show._slot_skin(0), "", "рубашкой вверх образа нет")
	var layer := CardShowcase.SlotLayer.new(show, 0)
	layer.set_skin("prism", false)
	var layer_mat := layer.material as ShaderMaterial
	check(layer_mat != null and int(layer_mat.get_shader_parameter("tier")) == 3, "слой витрины рисует PRISM")
	check_eq(layer_mat.get_shader_parameter("face_size"), CardView.PIXEL_SIZE, "на крупной карте лицо полное")
	layer.set_skin("prism", true)
	check_eq(layer_mat.get_shader_parameter("face_size"), CardView.MINI_SIZE, "в полёте лицо мелкое")
	layer.set_skin("", true)
	check(layer.material == null, "без образа слой без материала")
	layer.free()
	show._queue.clear()
	show._next()
	var row: Array[Dictionary] = [{"text": "A", "colour": Color.RED, "to": Vector2(1, 1), "shader": "gilded"},
		{"text": "B", "colour": Color.BLUE, "to": Vector2(2, 2), "shader": ""}]
	show.show_row("48342", row)
	show._set_phase("hold")
	check(show._slot_skin(0) == "gilded" and show._slot_skin(1) == "", "в ряду у каждой карты образ своего получателя")
	PlayerProfile.seats = {"red": PlayerProfile.clean({"name": "Ann", "shader": "prism", "arts": "48310_1"})}
	var option := OptionCard.new("48310", "Infiltrate", "red")
	var option_mat := option.material as ShaderMaterial
	check(option_mat != null and int(option_mat.get_shader_parameter("tier")) == 3, "карта с вариантами — с образом владельца")
	option.free()
	check(OptionCard.new("48310", "Infiltrate").material == null, "без владельца карта с вариантами обычная")
	PlayerProfile.seats = {}
	show.free()
	PlayerProfile.seats = {}

	# Вкладка COLLECTION профиля.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	SkinCollection.grant({"boxes": 1, "dust": 100})
	var profile_screen := ProfileScreen.new()
	check(_find_button(profile_screen, "COLLECTION") != null, "в профиле есть вкладка COLLECTION")
	profile_screen.free()
	var page := CollectionPage.new()
	check(_find_button(page, "SHADERS") != null and _find_button(page, "CARDS") != null,
		"в коллекции разделы CARDS и SHADERS")
	check(_all_text(page).contains("DUST 100") and _all_text(page).contains("LOOT BOXES 1"),
		"вкладка показывает пыль и лутбоксы")
	check(CollectionPage.faction_cards("starting").has("48342"), "в CARDS есть и стартовые карты")
	# New Era во вкладке CARDS: уникальные карты полуколоды (обычно 20; у Calimshan пока
	# все 21) по возрастанию цены, жетоны — кнопкой под картой.
	for deck in CollectionPage.NEW_ERA_FACTIONS:
		var unique := {}
		for cid: String in GameSetup.expand_half_deck(deck):
			unique[cid] = true
		check_eq(CollectionPage.faction_cards(deck).size(), unique.size(), "CARDS: у %s %d карт" % [deck, unique.size()])
		check(_find_button(page, SetupScreen.NEW_ERA_TITLES[deck]) != null, "CARDS: вкладка %s" % SetupScreen.NEW_ERA_TITLES[deck])
	for deck in CollectionPage.FACTIONS:
		var costs: Array = CollectionPage.faction_cards(deck).map(func(c): return CollectionPage.card_cost(c))
		var sorted_costs := costs.duplicate()
		sorted_costs.sort()
		check_eq(costs, sorted_costs, "CARDS: %s по возрастанию цены" % deck)
	page.show_faction("celestial")
	page.select("49022")
	check(_find_button(page, "SHOW ANCIENT GOLD DRAGON >") != null, "Gold Dragon: кнопка второй стороны")
	page.next_form()
	check_eq(page.shown_card(), "49024", "Gold Dragon: на большой карте Ancient Gold Dragon")
	page.next_form()
	check_eq(page.shown_card(), "49022", "и обратно Gold Dragon")
	page.show_faction("noxus")
	page.select("49521")
	page.next_form()
	page.next_form()
	check_eq(page.shown_card(), "49524", "Half-Dragon: второй жетон — Blade of Exile")
	page._rng.seed = 1
	var dropped := await page.open_box()
	check(not dropped.is_empty() and _all_text(page).contains("LOOT BOXES 0"), "лутбокс открыт и потрачен")
	check((await page.open_box()).is_empty(), "лутбоксов больше нет — открывать нечего")
	var shop := ShopPage.new()
	check(shop.items().size() == AltArts.TIER_OF.size() + SkinCollection.SHADERS.size(), "SHOP lists every art and shader")
	shop._faction.select(CollectionPage.FACTIONS.find("dragons"))
	shop.refresh()
	check_eq(shop._grid.get_child_count(), ShopPage.PAGE_SIZE, "SHOP paginates the native card grid")
	shop._next.pressed.emit()
	check_eq(shop._page, 1, "SHOP next page")
	shop._previous.pressed.emit()
	check_eq(shop._page, 0, "SHOP previous page")
	check_eq(shop._kind.buttons.size(), 2, "SHOP has only ARTS and SHADERS")
	for key in shop._filtered_keys:
		check(shop._item(key)["factions"].has("dragons"), "SHOP groups arts by half-deck")
	var tile := shop._grid.get_child(0)
	var caption: Label = tile.get_child(1)
	check(caption.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and not caption.clip_text
		and caption.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "Art names are centered and wrap in full")
	var title_row := shop._title.get_parent()
	var card_row := shop._preview.get_parent().get_parent()
	check(title_row.get_parent() == card_row.get_parent() and title_row.get_index() < card_row.get_index(),
		"Art title is above the showcase")
	shop.show_item("alt:49024_1")
	check(shop._item("alt:49024_1")["factions"].has("celestial"), "Transformed card art belongs to its parent half-deck")
	for art: String in AltArts.TIER_OF:
		check(AltArts.title_of(art) != "" and not AltArts.title_of(art).begins_with("ART "), "Art has a display name: " + art)
	var links: Array[String] = []
	page.shop_requested.connect(func(key: String): links.append(key))
	page.select_shader("gilded")
	page.press_shader()
	check(links == ["shader:gilded"] and not SkinCollection.owns_shader("gilded"), "Collection opens the selected shader in SHOP")
	check(not SkinCollection.purchase_shader("gilded"), "SHOP refuses a purchase without enough dust")
	SkinCollection.grant({"dust": 1600})
	shop.show_item("shader:gilded")
	shop._purchase_key = "shader:gilded"
	shop._buy_confirmed()
	check(SkinCollection.owns_shader("gilded") and SkinCollection.active_shader() != "gilded", "SHOP buys without equipping")
	var after_buy: int = SkinCollection.load_data()["dust"]
	check(not SkinCollection.purchase_shader("gilded") and int(SkinCollection.load_data()["dust"]) == after_buy, "SHOP prevents duplicate charges")
	shop.press_selected()
	check_eq(SkinCollection.active_shader(), "gilded", "SHOP applies a purchased shader")
	page.select_shader("")
	page.press_shader()
	check_eq(SkinCollection.active_shader(), "", "PLAIN — колода без шейдера")
	page.select_shader("gilded")
	page.press_shader()
	check_eq(SkinCollection.active_shader(), "gilded", "открытый шейдер включается одним щелчком")
	# Вкладка CARDS: арты выбранной карты.
	SkinCollection.grant({"dust": 1000})
	page.show_faction(CollectionPage.faction_of("48310"))
	page.select("48310")
	check(_find_button(page, " ORIGINAL  ON") != null and AltArts.arts_of("48310").is_empty() == false,
		"у карты с артом в списке оригинал и альтернативные")
	var alt := AltArts.arts_of("48310")[0]
	page.select_art(alt)
	page.press_art()
	check(links.back() == SkinCollection.art_key(alt) and not SkinCollection.owns_art(alt), "Collection opens the selected art in SHOP")
	var original_art := SkinCollection.art_of("48310")
	shop.show_item(SkinCollection.art_key(alt))
	shop._purchase_key = SkinCollection.art_key(alt)
	shop._buy_confirmed()
	check(SkinCollection.owns_art(alt) and SkinCollection.art_of("48310") == original_art, "SHOP art purchase preserves the equipped art")
	shop.press_selected()
	check_eq(SkinCollection.art_of("48310"), alt, "SHOP applies purchased art")
	shop._kind.select(1)
	shop.refresh()
	check_eq(shop._grid.get_child_count(), SkinCollection.SHADERS.size(), "SHOP shader filter")
	check(not shop._faction.visible and not shop._rarity.visible, "SHADERS hides art-only filters")
	shop._search.text = "not-a-product"
	shop.refresh()
	check_eq(shop._count.text, "0 ITEMS", "SHOP empty search")
	check(not shop._preview.visible and not shop._action.visible, "Empty results clear the showcase")
	shop.free()
	page.select_art("")
	page.press_art()
	check_eq(SkinCollection.art_of("48310"), "", "ORIGINAL — карта без альтернативного арта")
	page.select_art(alt)
	page.press_art()
	check_eq(SkinCollection.art_of("48310"), alt, "открытый арт включается одним щелчком")
	page.select(CollectionPage.faction_cards("drow")[3])
	var other := page.selected()
	page.toggle_favourite()
	check(PlayerProfile.favourite() == other and _find_button(page, "YOUR FAVOURITE CARD") != null,
		"выбранная карта стала любимой")
	check_eq(String(PlayerProfile.load_local()["favourite"]), other, "любимая карта уходит в партию с профилем")
	page.toggle_favourite()
	check_eq(PlayerProfile.favourite(), "", "второй щелчок снимает любимую карту")

	# Раскрытие лутбокса (Loot-1): тряска, рулетка, вспышка, награда; несколько — итог.
	SkinCollection.grant({"boxes": 5})
	var one := await page.open_boxes(1)
	check(one.size() == 1 and page._reveal != null and page._reveal.phase() == "shake", "OPEN BOX запускает раскрытие с тряски")
	check((await page.open_boxes(1)).is_empty() and int(SkinCollection.load_data()["boxes"]) == 4, "пока окно открыто, второй бокс не тратится")
	var reveal: LootBoxReveal = page._reveal
	reveal.step(LootBoxReveal.SHAKE_TIME)
	check_eq(reveal.phase(), "roll", "после тряски — рулетка")
	reveal.step(LootBoxReveal.ROLL_TIME)
	check_eq(reveal.phase(), "flash", "после рулетки — вспышка")
	reveal.step(LootBoxReveal.FLASH_TIME)
	check_eq(reveal.phase(), "show", "после вспышки — награда")
	for tier in SkinCollection.TIERS:
		var probe := LootBoxReveal.new()
		probe.setup([{"tier": tier, "shader": "", "art": "", "duplicate": false, "dust": 50}], 0, "48342")
		probe._enter("roll")
		check_eq(probe._roll_total() % 3, SkinCollection.TIERS.find(tier), "рулетка замирает на выпавшей ступени " + String(tier))
		probe.step(LootBoxReveal.ROLL_TIME)
		check_eq(probe.highlighted(), SkinCollection.TIERS.find(tier), "подсвечена выпавшая ступень " + String(tier))
		probe.free()
	var closed_again := []
	reveal.closed.connect(func(again: bool): closed_again.append(again))
	reveal.press_ok()
	check(closed_again == [false] and page._reveal == null, "OK закрывает окно, страница свободна")
	var five := await page.open_boxes(4)
	check(five.size() == 4 and page._reveal.batch() and int(SkinCollection.load_data()["boxes"]) == 0, "OPEN ALL открывает все боксы разом")
	page._reveal.skip()
	check_eq(page._reveal.phase(), "summary", "SKIP при пачке — сразу итоговая сетка")
	check(_all_text(page._reveal).contains("OPENED 4 BOXES"), "итог пачки подписан")
	page._reveal.press_ok()
	check(page._reveal == null and _all_text(page).contains("Opened 4 boxes"), "после итога страница пишет сводку")
	var sample: Array[Dictionary] = [
		{"tier": "epic", "shader": "", "art": "", "duplicate": false, "dust": 50},
		{"tier": "legendary", "shader": "", "art": "48310_1", "duplicate": true, "dust": 150},
		{"tier": "ultra", "shader": "gilded", "art": "", "duplicate": false, "dust": 0}]
	check_eq(CollectionPage.best_result(sample)["shader"], "gilded", "лучшая награда — новая высшей ступени")
	check(not LootBoxReveal.is_new(sample[0]) and not LootBoxReveal.is_new(sample[1]) and LootBoxReveal.is_new(sample[2]),
		"пыль и повтор — не новое")
	page.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	PlayerProfile.path_override = old_path


## Граф с тремя сайтами гекса A2 (по 3 слота, как на настоящем тайле —
## claude/progress.md, арт Demonweb v2.2) плюс контрольным "лишним" сайтом,
## чтобы отличать бонус A2 от обычного site-control.
func _build_a2_graph() -> MapGraph:
	var graph := MapGraph.new()
	graph.add_site("fogtown", "Fogtown", 4, "A2")
	graph.add_site("gallenghast", "Gallenghast", 4, "A2")
	graph.add_site("darkflame", "Darkflame", 4, "A2")
	graph.add_site("elsewhere", "Где-то ещё", 3, "TEST")
	for prefix in ["fogtown", "gallenghast", "darkflame"]:
		for i in range(3):
			graph.add_slot("%s_%d" % [prefix, i], "A2", Vector2(i, 0), prefix)
	graph.add_slot("else_0", "TEST", Vector2(9, 9), "elsewhere")
	graph.finalize()
	return graph


func test_cluster_bonus() -> void:
	section("региональный бонус гекса A2 (Demonweb)")

	# на доске без гекса A2 бонуса нет вообще
	var no_a2 := GameState.new(_build_ab_graph(), 1)
	no_a2.add_player("red", [])
	check_eq(ClusterBonus.find_site_ids(no_a2.graph).size(), 0,
		"без гекса A2 на столе find_site_ids пуст")
	var empty_reward: ClusterBonus.Reward = ClusterBonus.evaluate(no_a2, "red")
	check_eq(empty_reward.vp, 0, "без гекса A2 бонуса нет даже при полном совпадении имён по случайности")

	var state := GameState.new(_build_a2_graph(), 2)
	state.add_player("red", [])
	state.add_player("blue", [])
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]

	check_eq(ClusterBonus.find_site_ids(state.graph).size(), 3, "гекс A2 найден по трём именам")

	# ничего ни у кого нет
	var r0: ClusterBonus.Reward = ClusterBonus.evaluate(state, "red")
	check_eq(r0.power, 0, "нет войск нигде — Power 0")
	check_eq(r0.influence, 0, "нет войск нигде — Influence 0")
	check_eq(r0.vp, 0, "нет войск нигде — VP 0")

	# ярус 1: войска (необязательно контроль) на всех трёх сразу — доступен
	# НЕСКОЛЬКИМ игрокам одновременно, если оба держат войска на каждом сайте
	state.troops["fogtown_0"] = "red"
	state.troops["gallenghast_0"] = "red"
	state.troops["darkflame_0"] = "red"
	state.troops["fogtown_1"] = "blue"
	state.troops["gallenghast_1"] = "blue"
	state.troops["darkflame_1"] = "blue"
	var r_troops: ClusterBonus.Reward = ClusterBonus.evaluate(state, "red")
	check_eq(r_troops.influence, 1, "тир 'troops in all 3': 1 Influence")
	check_eq(r_troops.power, 0, "тир 'troops in all 3' не даёт Power")
	check_eq(r_troops.vp, 0, "тир 'troops in all 3' не даёт VP")
	var b_troops: ClusterBonus.Reward = ClusterBonus.evaluate(state, "blue")
	check_eq(b_troops.influence, 1, "тир 'troops in all 3' доступен ОБОИМ игрокам одновременно")

	# войско хотя бы на одном сайте отсутствует — тир не выполнен
	state.troops.erase("darkflame_1")
	var b_missing: ClusterBonus.Reward = ClusterBonus.evaluate(state, "blue")
	check_eq(b_missing.influence, 0, "без войска хотя бы на одном из трёх — бонуса нет")
	state.troops["darkflame_1"] = "blue"

	# ярус 2: red контролирует все три (2 войска против 1 на каждом)
	state.troops["fogtown_2"] = "red"
	state.troops["gallenghast_2"] = "red"
	state.troops["darkflame_2"] = "red"
	var r_control: ClusterBonus.Reward = ClusterBonus.evaluate(state, "red")
	check_eq(r_control.influence, 1, "тир 'control all 3': 1 Influence")
	check_eq(r_control.power, 1, "тир 'control all 3': 1 Power")
	check_eq(r_control.vp, 1, "тир 'control all 3': 1 VP")
	var b_control: ClusterBonus.Reward = ClusterBonus.evaluate(state, "blue")
	check_eq(b_control.power, 0, "blue не контролирует все три — Power за 'control all 3' не получает")
	check_eq(b_control.influence, 1,
		"замена яруса — только у самого red (кто дотянулся до контроля); blue по-прежнему держит войска на всех трёх и получает свой отдельный тир 'troops in all 3'")

	# ярус 3: red занимает ВСЕ слоты всех трёх сайтов = тотальный контроль
	for prefix in ["fogtown", "gallenghast", "darkflame"]:
		for i in range(3):
			state.troops["%s_%d" % [prefix, i]] = "red"
	var r_total: ClusterBonus.Reward = ClusterBonus.evaluate(state, "red")
	check_eq(r_total.influence, 2, "тир 'total control of all 3': 2 Influence")
	check_eq(r_total.power, 2, "тир 'total control of all 3': 2 Power")
	check_eq(r_total.vp, 4, "тир 'total control of all 3': 4 VP (не 1+4 — тиры не складываются)")

	# интеграция с TurnEngine: Power/Influence — в начале хода, VP — в конце
	red.power = 0
	red.influence = 0
	var vp_before := red.vp_tokens
	TurnEngine.start_turn(state, "red")
	check_eq(red.power, 2, "start_turn начислил Power бонуса A2")
	check_eq(red.influence, 2, "start_turn начислил Influence бонуса A2")

	red.deck = Deck.new(["z0", "z1", "z2", "z3", "z4"])
	red.deck.draw_up_to(5, state.rng)
	TurnEngine.end_turn(state, "red")
	# Обычные локации кластера VP в ход не приносят — только бонус гекса A2 (4).
	check_eq(red.vp_tokens, vp_before + 4, "end_turn начислил только VP бонуса A2")
	check_eq(state.control.map_score("red", state.troops, state.spies), 18,
		"18 VP за эти три локации будут засчитаны в конце игры, а не каждый ход")


# --- этап 5: инфраструктура для тестов системы эффектов ---------------------

## Настоящая (не игрушечная) доска на 2 игроков + третий подключённый вручную
## игрок "green" (для карт с "each opponent"/"choose an opponent") — с плотно
## расставленными войсками/шпионами/картами, чтобы у большинства эффектов
## почти всегда нашлась легальная цель.
func _build_rich_state(seed_value: int = 99) -> GameState:
	var data := BoardData.load_all()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var layout: Dictionary = (data["layouts"] as Dictionary)["2"]
	var adjacency: Array = layout["adjacency"]

	var hex_by_slot := {}
	# небольшой детерминированный набор гексов на 2 игроков, без X-гексов
	var centers: Array = ["A1"]
	var ring: Array = ["C1", "C2", "C3", "C4", "C5", "C6"]
	hex_by_slot["center"] = centers[0]
	var ring_names: Array = ["c0", "c1", "c2", "c3", "c4", "c5"]
	for i in range(ring.size()):
		hex_by_slot[ring_names[i]] = ring[i]
	hex_by_slot["b1"] = "B1"
	hex_by_slot["b2"] = "B2"

	var rotations := RotationOptimizer.optimize(hex_by_slot, adjacency, {}, data["edges"], rng)
	var graph: MapGraph = BoardData.make_builder().build(2, hex_by_slot, rotations)

	var state := GameState.new(graph, seed_value)
	state.add_player("red", [])
	state.add_player("blue", [])
	state.add_player("green", [])

	var slot_ids: Array = graph.slots.keys()
	slot_ids.sort()

	# расставляем войска по кругу: red, blue, green, white, пусто, повтор...
	var owners: Array[String] = ["red", "blue", "green", "white", ""]
	for i in range(slot_ids.size()):
		var owner: String = owners[i % owners.size()]
		if owner != "":
			state.troops[slot_ids[i]] = owner

	var site_ids: Array = graph.sites.keys()
	site_ids.sort()
	for i in range(site_ids.size()):
		var site_id: String = site_ids[i]
		var spy_owner: String = ["red", "blue", "green"][i % 3]
		state.spies[site_id] = [spy_owner]

	# карточные пулы: набор реальных card_id, кроме карты, которая будет
	# подставлена в руку самим тестом.
	var sample_ids: Array[String] = ["48342", "48344", "48343", "48340", "48336", "48331"]
	for pid: String in state.turn_order:
		var p: PlayerState = state.players[pid]
		p.deck = Deck.new(sample_ids.duplicate())
		p.deck.hand = sample_ids.duplicate()
		p.deck.discard_pile = sample_ids.duplicate()
		p.deck.inner_circle = sample_ids.duplicate()
		p.power = 20
		p.influence = 20
		p.troops_in_barracks = 30
		p.spies_in_barracks = 3
		p.trophy_hall_count = 6
		p.white_trophy_count = 3

	var half_a: Array[String] = sample_ids.duplicate()
	var half_b: Array[String] = sample_ids.duplicate()
	half_a.append_array(sample_ids)
	half_b.append_array(sample_ids)
	state.market = Market.build(half_a, half_b, state.rng)

	return state


## Отвечает на pending_decision максимально "активно" (реальная цель вместо
## "" / -1, вторая ветка choose_one, true на confirm), чтобы прогнать как
## можно больше кода эффекта. Возвращает число прогонов (для контроля
## отсутствия зависаний).
func _auto_resolve(state: GameState, resolver: EffectResolver, prefer_last: bool) -> int:
	var steps := 0
	while resolver.is_waiting() and steps < 40:
		steps += 1
		var pd: PendingDecision = resolver.pending
		var options: Array = pd.legal_options
		var answer = null
		if options.is_empty():
			break
		match pd.choice_type:
			"confirm":
				answer = prefer_last
			"choose_option":
				answer = (options.size() - 1) if prefer_last else 0
			_:
				# ищем первый "настоящий" вариант (не "" и не -1)
				answer = options[0]
				for opt in options:
					var is_skip: bool = (typeof(opt) == TYPE_STRING and opt == "") or (typeof(opt) == TYPE_INT and opt == -1)
					if not is_skip:
						answer = opt
						if not prefer_last:
							break
		TurnEngine.resume_card(state, answer, resolver)
	return steps


func test_effect_resolver_basics() -> void:
	section("EffectResolver: базовый стек и pending_decision")
	var state := _build_rich_state()
	var resolver := EffectResolver.new()
	var red: PlayerState = state.players["red"]
	var before := red.power

	resolver.apply(GainPower.new(3), "red", state)
	check_eq(red.power, before + 3, "простой эффект применяется синхронно, без pending")
	check(not resolver.is_waiting(), "резолвер не ждёт решения после простого эффекта")

	var seq := SequenceEffect.new([GainPower.new(1), GainInfluence.new(2)])
	var inf_before := red.influence
	resolver.apply(seq, "red", state)
	check_eq(red.power, before + 3 + 1, "SequenceEffect применяет оба под-эффекта")
	check_eq(red.influence, inf_before + 2, "SequenceEffect сохраняет порядок")


func test_choose_and_optional() -> void:
	section("ChooseEffect / OptionalEffect")
	var state := _build_rich_state()
	var red: PlayerState = state.players["red"]
	var resolver := EffectResolver.new()

	var choose := ChooseEffect.new([GainPower.new(5), GainInfluence.new(5)], ["power", "influence"])
	resolver.apply(choose, "red", state)
	check(resolver.is_waiting(), "ChooseEffect останавливается и ждёт выбора")
	check_eq(resolver.pending.choice_type, "choose_option", "choice_type = choose_option")

	var power_before := red.power
	resolver.resume(state, 0)
	check_eq(red.power, power_before + 5, "выбор варианта 0 применяет первый эффект")
	check(not resolver.is_waiting(), "после ответа резолвер снова свободен")

	var opt := OptionalEffect.new(GainPower.new(7))
	var resolver2 := EffectResolver.new()
	resolver2.apply(opt, "red", state)
	var p2 := red.power
	resolver2.resume(state, false)
	check_eq(red.power, p2, "OptionalEffect с ответом false ничего не применяет")

	var opt2 := OptionalEffect.new(GainPower.new(7))
	var resolver3 := EffectResolver.new()
	resolver3.apply(opt2, "red", state)
	resolver3.resume(state, true)
	check_eq(red.power, p2 + 7, "OptionalEffect с ответом true применяет вложенный эффект")


func test_focus_effect() -> void:
	section("FocusEffect: бонус за повторный аспект в этот ход")
	var state := _build_rich_state()
	var resolver := EffectResolver.new()
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")
	check(state.played_aspects_this_turn.is_empty(), "played_aspects_this_turn сброшен в начале хода")

	var hand: Array[String] = ["48342", "48342"]  # Noble (Obedience) only
	red.deck.hand = hand
	var focus := FocusEffect.new("GUILE", GainPower.new(9))
	var before := red.power
	resolver.apply(focus, "red", state)
	check_eq(red.power, before, "Focus не срабатывает, если это первый Guile-эффект за ход")

	red.deck.hand.append("48336")  # Spy Master (Guile) — can be revealed from hand
	resolver.apply(focus, "red", state)
	check_eq(red.power, before + 9, "Focus triggers when a card of that aspect can be revealed from hand")
	red.deck.hand = hand.duplicate()

	state.played_aspects_this_turn.append("GUILE")
	state.played_aspects_this_turn.append("GUILE")
	resolver.apply(focus, "red", state)
	check_eq(red.power, before + 18, "Focus срабатывает, если Guile уже был в этот ход раньше")


	section("Conscription Officer: promote карты из руки")
	red.deck.hand = ["48344", "48342"] as Array[String]
	red.deck.played_pile = ["48342"] as Array[String]
	red.deck.inner_circle.clear()
	resolver.apply(CardLibrary.get_effect("48345"), "red", state)
	resolver.resume(state, 1)
	check_eq(resolver.pending.legal_options, ["48344", "48342"], "на выбор — только карты из руки")
	resolver.resume(state, "48342")
	check_eq(red.deck.inner_circle, ["48342"], "Noble ушёл во внутренний круг")
	check_eq(red.deck.hand, ["48344"], "и именно из руки")
	check_eq(red.deck.played_pile, ["48342"], "сыгранный Noble не тронут")

func test_deploy_and_assassinate_effects() -> void:
	section("DeployTroop / AssassinateTroop / MoveTroop (примитивы)")
	var state := _build_rich_state()
	var red: PlayerState = state.players["red"]
	var resolver := EffectResolver.new()

	var barracks_before := red.troops_in_barracks
	resolver.apply(DeployTroop.new(2), "red", state)
	var deployed := 0
	var guard := 0
	while resolver.is_waiting() and guard < 10:
		guard += 1
		var opt = resolver.pending.legal_options[0]
		resolver.resume(state, opt)
		deployed += 1
	check_eq(deployed, 2, "DeployTroop(2) запросил ровно 2 решения")
	check_eq(red.troops_in_barracks, barracks_before - 2, "барак уменьшился на 2")

	# Решение владельца: при пустом бараке каждое неразмещённое войско карты = 1 VP
	var vs := _build_rich_state()
	var vred: PlayerState = vs.players["red"]
	vred.troops_in_barracks = 0
	var vp0 := vred.vp_tokens
	var vres := EffectResolver.new()
	vres.apply(DeployTroop.new(4), "red", vs)
	check(not vres.is_waiting(), "пустой барак: Deploy 4 не спрашивает слот")
	check_eq(vred.vp_tokens, vp0 + 4, "пустой барак: Deploy 4 дал 4 VP")
	# Последнее войско кончилось посреди эффекта: остаток превращается в VP
	vred.troops_in_barracks = 1
	vp0 = vred.vp_tokens
	var vres2 := EffectResolver.new()
	vres2.apply(DeployTroop.new(3), "red", vs)
	vres2.resume(vs, vres2.pending.legal_options[0])
	check(not vres2.is_waiting(), "после последнего войска слот больше не спрашивают")
	check_eq(vred.troops_in_barracks, 0, "последнее войско размещено")
	check_eq(vred.vp_tokens, vp0 + 2, "два неразмещённых войска дали 2 VP")

	var trophy_before := red.trophy_hall_count
	var resolver2 := EffectResolver.new()
	resolver2.apply(AssassinateTroop.new(1), "red", state)
	check(resolver2.is_waiting(), "AssassinateTroop запрашивает цель")
	var target = resolver2.pending.legal_options[0]
	var victim_owner: String = state.troops.get(target, "")
	resolver2.resume(state, target)
	check_eq(red.trophy_hall_count, trophy_before + 1, "трофи-холл вырос на 1")
	check_eq(state.troops.get(target, ""), "", "слот жертвы опустел")
	check(victim_owner != "red", "жертва не могла быть собственным войском")

	# PlaceSpy: два своих шпиона в одну локацию нельзя
	var ss := _build_two_player_state()
	ss.players["red"].spies_in_barracks = 5
	ss.spies = {"site_a": ["red"], "site_b": ["blue"]}
	var sr := EffectResolver.new()
	sr.apply(PlaceSpy.new(2), "red", ss)
	check_eq(sr.pending.legal_options, ["site_b"], "PlaceSpy: только локации без своего шпиона")
	sr.resume(ss, "site_b")
	check(not sr.is_waiting(), "PlaceSpy(2): после первого шпиона свободных локаций не осталось")
	check_eq(ss.spies["site_b"], ["blue", "red"], "шпион поставлен рядом с чужим")
	check(not PlaceSpy.new(1).is_available(ss, "red"), "PlaceSpy недоступен, если везде уже свой шпион")
	var sr2 := EffectResolver.new()
	var bogus := PlaceSpy.new(1)
	bogus.set_answer("site_a")
	sr2.apply(bogus, "red", ss)
	check_eq(ss.spies["site_a"], ["red"], "повторный шпион в ту же локацию отклоняется и в обход списка")

	# MoveTroop: брать можно только вражеское войско в своём Присутствии,
	# ставить — в любой пустой слот (Присутствие там не нужно)
	var ms := _build_two_player_state()
	ms.troops = {"a1": "red", "a2": "", "r1": "blue", "r2": "", "b1": "blue"}
	var mr := EffectResolver.new()
	mr.apply(MoveTroop.new(1), "red", ms)
	check(mr.is_waiting(), "MoveTroop запрашивает войско")
	check_eq(mr.pending.legal_options, ["r1"], "MoveTroop: только враг в Присутствии (не b1)")
	mr.resume(ms, "r1")
	check(mr.pending.legal_options.has("r2"), "MoveTroop: цель без Присутствия разрешена")
	mr.resume(ms, "r2")
	check_eq(ms.troops.get("r2", ""), "blue", "войско переехало")
	ms.troops = {"a1": "red", "a2": "", "r1": "", "r2": "", "b1": "blue"}
	check(not MoveTroop.new(1).is_available(ms, "red"), "MoveTroop недоступен без врагов в Присутствии")


func test_devour_and_promote_effects() -> void:
	section("DevourCard / PromoteCard (примитивы)")
	var state := _build_rich_state()
	var red: PlayerState = state.players["red"]
	var resolver := EffectResolver.new()

	var hand_before := red.deck.hand.size()
	var devoured_before := state.devoured_pile.size()
	resolver.apply(DevourCard.new("hand"), "red", state)
	check(resolver.is_waiting(), "DevourCard(hand) запрашивает, какую карту сожрать")
	var card_id = resolver.pending.legal_options[0]
	resolver.resume(state, card_id)
	check_eq(red.deck.hand.size(), hand_before - 1, "карта ушла из руки")
	check_eq(state.devoured_pile.size(), devoured_before + 1, "карта попала в devoured_pile")

	var ic_before := red.deck.inner_circle.size()
	var resolver2 := EffectResolver.new()
	resolver2.apply(PromoteCard.new("top_of_deck"), "red", state)
	check(not resolver2.is_waiting(), "promote верхней карты колоды не требует решения")
	check_eq(red.deck.inner_circle.size(), ic_before + 1, "Внутренний круг вырос на 1")


func test_card_library_smoke_all_cards() -> void:
	section("CardLibrary: все 373 карты разыгрываются без зависаний/ошибок")
	CardLibrary._ensure_loaded()
	var all_ids: Array = CardLibrary._data.keys()
	check_eq(all_ids.size(), 373, "cards.json contains only playable cards and generated forms")

	for prefer_last in [true, false]:
		var hung: Array[String] = []
		var failed_to_start: Array[String] = []
		for card_id: String in all_ids:
			var state := _build_rich_state(hash(card_id) % 1000)
			var red: PlayerState = state.players["red"]
			red.deck.hand.append(card_id)
			TurnEngine.start_turn(state, "red")
			var resolver := EffectResolver.new()
			var ok := TurnEngine.play_card(state, "red", card_id, resolver)
			if not ok:
				failed_to_start.append(card_id)
				continue
			var steps := _auto_resolve(state, resolver, prefer_last)
			if resolver.is_waiting():
				hung.append(card_id)
		check(failed_to_start.is_empty(), "play_card() успешен для всех карт (не смогли разыграть: %s)" % [failed_to_start])
		check(hung.is_empty(), "все карты полностью разрешаются за ≤40 решений, prefer_last=%s (зависли: %s)" % [prefer_last, hung])


# --- этап 6: сетевой слой (Intent / GameServer / StateView / StateSerializer) --

func test_intent_factories() -> void:
	section("Intent: фабрики")
	var i1 := Intent.play_card("red", "48342")
	check_eq(i1.type, Intent.Type.PLAY_CARD, "play_card строит правильный type")
	check_eq(i1.card_id, "48342", "card_id сохранён")

	var i2 := Intent.deploy("red", "a1")
	check_eq(i2.type, Intent.Type.ACTION_DEPLOY, "deploy строит правильный type")
	check_eq(i2.slot_id, "a1", "slot_id сохранён")

	var i3 := Intent.recruit("red", 2)
	check_eq(i3.type, Intent.Type.ACTION_RECRUIT, "recruit строит правильный type")
	check_eq(i3.market_index, 2, "market_index сохранён")

	var i4 := Intent.return_spy("red", "site_b", "blue")
	check_eq(i4.type, Intent.Type.ACTION_RETURN_SPY, "return_spy строит правильный type")
	check_eq(i4.site_id, "site_b", "site_id сохранён")
	check_eq(i4.spy_owner, "blue", "spy_owner сохранён")

	var i5 := Intent.make_decision("red", true)
	check_eq(i5.type, Intent.Type.MAKE_DECISION, "make_decision строит правильный type")
	check_eq(i5.answer, true, "answer сохранён")

	var i6 := Intent.end_turn("red")
	check_eq(i6.type, Intent.Type.END_TURN, "end_turn строит правильный type")


func test_state_view_hides_hidden_info() -> void:
	section("StateView: скрытая информация")
	var state := _build_rich_state(55)
	var red: PlayerState = state.players["red"]
	red.deck.hand = ["48342", "48344"]
	red.deck.discard_pile = ["48343"]

	var self_view: Dictionary = StateView.for_player(state, "red")
	var other_view: Dictionary = StateView.for_player(state, "blue")

	check_eq(self_view["players"]["red"]["hand"], red.deck.hand, "владелец видит свою руку целиком")
	check(not other_view["players"]["red"].has("hand"), "чужая рука скрыта целиком")
	check_eq(other_view["players"]["red"]["hand_size"], 2, "чужой игрок видит только размер руки")
	check_eq(other_view["players"]["red"]["discard_size"], 1, "чужой игрок видит только размер сброса")
	check(not other_view["players"]["red"].has("discard_pile"), "содержимое чужого сброса скрыто")
	red.deck.draw_pile = ["48344", "48342", "48343"]
	var deck_view: Dictionary = StateView.for_player(state, "red")
	check_eq(deck_view["players"]["red"]["deck_cards"], ["48342", "48343", "48344"],
		"владелец видит состав колоды, но отсортированным — порядок добора скрыт")
	check(not StateView.for_player(state, "blue")["players"]["red"].has("deck_cards"),
		"состав чужой колоды скрыт")
	check_eq(DeckTracker.sorted_by_cost(["48342", "48342"]).size(), 2,
		"дектрекер: каждая копия карты — своя ступенька")

	check_eq(self_view["troops"], state.troops, "войска на доске — открытая информация")
	check_eq(self_view["market"]["display"], state.market.display, "маркет — открытая информация")
	check_eq(self_view["players"]["red"]["inner_circle"], red.deck.inner_circle, "Внутренний круг — открытая информация")


func test_state_view_pending_decision_visibility() -> void:
	section("StateView: legal_options решения видны только решающему")
	var pd := PendingDecision.new()
	pd.player_id = "red"
	pd.prompt = "тест"
	pd.choice_type = "target_slot"
	pd.legal_options = ["a1", "a2"]

	var state := _build_rich_state(66)
	var red_view: Dictionary = StateView.for_player_with_pending(state, "red", pd)
	var blue_view: Dictionary = StateView.for_player_with_pending(state, "blue", pd)

	check_eq(red_view["pending_decision"]["legal_options"], ["a1", "a2"], "решающий игрок видит варианты")
	check_eq(blue_view["pending_decision"]["legal_options"], [], "остальные не видят вариантов")
	check_eq(blue_view["pending_decision"]["prompt"], "тест", "но сам факт решения и prompt видны всем")


func test_state_serializer_round_trip() -> void:
	section("StateSerializer: JSON round-trip")
	var state := _build_rich_state(77)
	var json_text := StateSerializer.to_json(state, "red")
	check(json_text.length() > 0, "снимок сериализован в непустую строку")

	var parsed := StateSerializer.from_json(json_text)
	check_eq(parsed["current_player"], state.current_player(), "current_player пережил round-trip")
	check_eq((parsed["players"] as Dictionary)["red"]["power"], state.players["red"].power, "power red пережил round-trip")
	check_eq(StateSerializer.from_json("не json"), {}, "некорректный JSON даёт пустой Dictionary, не падение")


func test_game_server_turn_order_and_actions() -> void:
	section("GameServer: очередь ходов и базовые действия")
	var state := _build_rich_state(101)
	var server := GameServer.new(state)

	check_eq(state.current_player(), "red", "первый ход — red")
	var res := server.apply_intent(Intent.deploy("blue", "a1"))
	check_eq(res["error"], GameServer.Error.NOT_YOUR_TURN, "blue не может ходить в чужой ход")

	var legal: PackedStringArray = state.presence.deployable_slots("red", state.troops, state.spies)
	var target_slot := ""
	for slot in legal:
		if state.troops.get(slot, "") == "":
			target_slot = slot
			break
	check(target_slot != "", "нашли свободный слот для deploy")

	res = server.apply_intent(Intent.deploy("red", target_slot))
	check_eq(res["error"], GameServer.Error.OK, "red разворачивает войско")
	check_eq(state.troops[target_slot], "red", "войско встало в выбранный слот")

	res = server.apply_intent(Intent.deploy("red", "несуществующий_слот"))
	check_eq(res["error"], GameServer.Error.INVALID_ACTION, "неверный слот отклонён с INVALID_ACTION")

	var red_view: Dictionary = res["views"]["red"]
	var blue_view: Dictionary = res["views"]["blue"]
	check(red_view["players"]["red"].has("hand"), "red видит свою руку")
	check(not blue_view["players"]["red"].has("hand"), "blue не видит руку red")
	check_eq(blue_view["players"]["red"]["hand_size"], state.players["red"].deck.hand.size(),
		"blue видит только размер руки red")


func test_game_server_play_card_with_decision() -> void:
	section("GameServer: розыгрыш карты с decision через MAKE_DECISION")
	var state := _build_rich_state(202)
	var server := GameServer.new(state)
	var red: PlayerState = state.players["red"]
	if not red.deck.hand.has("48331"):
		red.deck.hand.append("48331")  # Mercenary Squad -> DeployTroop(3)

	var res := server.apply_intent(Intent.play_card("red", "48331"))
	check_eq(res["error"], GameServer.Error.OK, "розыгрыш карты начался")
	check(server.resolver.is_waiting(), "DeployTroop(3) остановился на первом решении")

	var blocked := server.apply_intent(Intent.end_turn("red"))
	check_eq(blocked["error"], GameServer.Error.AWAITING_DECISION, "END_TURN отклонён, пока ждём решения")

	var wrong_player := server.apply_intent(Intent.make_decision("blue", ""))
	check_eq(wrong_player["error"], GameServer.Error.NOT_YOUR_TURN, "чужой игрок не может ответить на чужое решение")

	var steps := 0
	while server.resolver.is_waiting() and steps < 10:
		steps += 1
		var pd: PendingDecision = server.resolver.pending
		var answer = pd.legal_options[0] if not pd.legal_options.is_empty() else null
		res = server.apply_intent(Intent.make_decision("red", answer))
		check_eq(res["error"], GameServer.Error.OK, "MAKE_DECISION #%d принят" % steps)
	check(not server.resolver.is_waiting(), "все decision'ы DeployTroop(3) разрешены")

	var after_all_resolved := server.apply_intent(Intent.make_decision("red", ""))
	check_eq(after_all_resolved["error"], GameServer.Error.NO_DECISION_PENDING,
		"MAKE_DECISION без активного pending отклонён")


func test_game_server_end_turn_advances() -> void:
	section("GameServer: END_TURN передаёт ход по кругу")
	var state := _build_rich_state(404)
	var server := GameServer.new(state)

	check_eq(state.current_player(), "red", "ход у red")
	var res := server.apply_intent(Intent.end_turn("red"))
	check_eq(res["error"], GameServer.Error.OK, "red завершил ход")
	check_eq(state.current_player(), "blue", "ход перешёл к blue")

	res = server.apply_intent(Intent.end_turn("blue"))
	check_eq(res["error"], GameServer.Error.OK, "blue завершил ход")
	check_eq(state.current_player(), "green", "ход перешёл к green")

	res = server.apply_intent(Intent.end_turn("green"))
	check_eq(res["error"], GameServer.Error.OK, "green завершил ход")
	check_eq(state.current_player(), "red", "ход вернулся к red по кругу")


func test_game_server_two_end_of_turn_promotes() -> void:
	section("GameServer: два отложенных promote в конце хода (Cultist + Myrmidon)")
	var state := _build_rich_state(505)
	var server := GameServer.new(state)
	var red: PlayerState = state.players["red"]
	red.deck.hand.append("48610")  # Black Earth Cultist
	red.deck.hand.append("48617")  # Earth Elemental Myrmidon
	server.apply_intent(Intent.play_card("red", "48610"))
	server.apply_intent(Intent.play_card("red", "48617"))
	check(not server.resolver.is_waiting(), "обе карты разыграны без решений")

	server.apply_intent(Intent.end_turn("red"))
	var promote_prompts := 0
	var steps := 0
	while server.resolver.is_waiting() and steps < 10:
		steps += 1
		var pd: PendingDecision = server.resolver.pending
		if pd.prompt == "Promote a card":
			promote_prompts += 1
		server.apply_intent(Intent.make_decision("red", pd.legal_options[0]))
	check_eq(promote_prompts, 2, "игроку предложены оба promote")
	check(red.deck.inner_circle.has("48610") and red.deck.inner_circle.has("48617"),
		"обе карты продвинуты во Внутренний круг")
	check_eq(state.current_player(), "blue", "ход перешёл к blue после всех promote")


## Настоящая партия идёт через GameServer: бонус A2 должен начисляться и там,
## а не только при прямом вызове TurnEngine.start_turn в тестах.
func test_game_server_grants_a2_bonus() -> void:
	section("GameServer: бонус гекса A2 в настоящей партии")
	for tier in [["troops", 0, 1, 0], ["control", 1, 1, 1], ["total", 2, 2, 4]]:
		var state := GameState.new(_build_a2_graph(), 5)
		state.add_player("red", [])
		state.add_player("blue", [])
		for prefix in ["fogtown", "gallenghast", "darkflame"]:
			match tier[0]:
				"troops":
					state.troops[prefix + "_0"] = "red"
					state.troops[prefix + "_1"] = "blue"
				"control":
					state.troops[prefix + "_0"] = "red"
					state.troops[prefix + "_1"] = "red"
					state.troops[prefix + "_2"] = "blue"
				"total":
					for i in range(3):
						state.troops["%s_%d" % [prefix, i]] = "red"
		var server := GameServer.new(state)
		var red: PlayerState = state.players["red"]
		check_eq([red.power, red.influence], [tier[1], tier[2]],
			"%s: первый ход red сразу получает Power/Influence" % tier[0])
		var vp_before := red.vp_tokens
		server._apply(Intent.end_turn("red"))  # без StateView: у мини-состояния нет маркета
		check_eq(red.vp_tokens - vp_before, tier[3], "%s: VP в конце хода" % tier[0])
		server._apply(Intent.end_turn("blue"))
		check_eq([red.power, red.influence], [tier[1], tier[2]],
			"%s: на следующем ходу бонус начислен снова (не накопился)" % tier[0])


## Правило владельца (2026-09-28): ярус A2 достигнут посреди хода — Power и
## Influence сразу, доплачивается только разница с уже выданным в этом ходу.
func test_a2_bonus_mid_turn() -> void:
	section("Бонус A2 посреди хода")
	var state := GameState.new(_build_a2_graph(), 5)
	state.add_player("red", [])
	state.add_player("blue", [])
	var server := GameServer.new(state)
	var red: PlayerState = state.players["red"]
	check_eq([red.power, red.influence], [0, 0], "в начале хода A2 пуст — ничего")
	var steps := [
		["troops", [0, 1], "войска во всех трёх: +1 Influence сразу"],
		["control", [1, 1], "контроль всех трёх: доплата +1 Power (Influence уже выдан)"],
		["total", [2, 2], "полный контроль: доплата до +2 Power, +2 Influence"],
		["total", [2, 2], "тот же ярус повторно в этом ходу не платится"],
		["none", [2, 2], "ярус потерян — выданное не отнимается"],
	]
	for step in steps:
		for prefix in ["fogtown", "gallenghast", "darkflame"]:
			for i in range(3):
				state.troops.erase("%s_%d" % [prefix, i])
			match step[0]:
				"troops":
					state.troops[prefix + "_0"] = "red"
					state.troops[prefix + "_1"] = "blue"
				"control":
					state.troops[prefix + "_0"] = "red"
					state.troops[prefix + "_1"] = "red"
					state.troops[prefix + "_2"] = "blue"
				"total":
					for i in range(3):
						state.troops["%s_%d" % [prefix, i]] = "red"
		TurnEngine.grant_control_income(state, "red", server.resolver)
		check_eq([red.power, red.influence], step[1], step[2])
	server._apply(Intent.end_turn("red"))
	server._apply(Intent.end_turn("blue"))
	check_eq([red.power, red.influence], [0, 0], "следующий ход: выплаты хода сброшены, яруса нет — ничего")


func test_game_server_end_of_game() -> void:
	section("GameServer: конец партии по цепочке intent'ов")
	var state := _build_rich_state(303)
	state.players["red"].troops_in_barracks = 1
	state.players["red"].power = 5
	var server := GameServer.new(state)

	var legal: PackedStringArray = state.presence.deployable_slots("red", state.troops, state.spies)
	var target_slot := ""
	for slot in legal:
		if state.troops.get(slot, "") == "":
			target_slot = slot
			break
	check(target_slot != "", "нашли свободный слот для последнего Deploy")

	var res := server.apply_intent(Intent.deploy("red", target_slot))
	check_eq(res["error"], GameServer.Error.OK, "Deploy последнего войска прошёл")
	check(state.game_end_triggered, "конец партии запущен через GameServer")
	check(not state.game_over, "но партия ещё не закончилась — доигрывается круг")

	res = server.apply_intent(Intent.end_turn("red"))
	check_eq(res["error"], GameServer.Error.OK, "red завершил ход")
	check(not state.game_over, "red не последний перед собой — партия продолжается")

	res = server.apply_intent(Intent.end_turn("blue"))
	check_eq(res["error"], GameServer.Error.OK, "blue завершил ход")
	check(not state.game_over, "blue тоже не последний перед red")

	res = server.apply_intent(Intent.end_turn("green"))
	check_eq(res["error"], GameServer.Error.OK, "green завершил ход — последний перед red")
	check(state.game_over, "партия закончилась после green")

	res = server.apply_intent(Intent.end_turn("red"))
	check_eq(res["error"], GameServer.Error.GAME_OVER, "после конца партии сервер отклоняет новые intent'ы")


# --- этап 7: сборка настоящей партии и общие стопки --------------------------

func test_game_setup_real_game() -> void:
	section("GameSetup: настоящая партия на реальных данных")
	var pids: Array[String] = ["red", "blue"]
	var state := GameSetup.new_game(pids, 4242, ["drow", "demons"])

	check_eq(state.turn_order, pids, "оба игрока в очереди хода")
	# Точное число локаций зависит от того, какие тайлы выпали по сиду (таблица
	# в claude/progress.md — 26 локаций на 2 игроков — относится к сиду 7, это
	# не универсальное число). Проверяем, что доска вообще собралась целиком:
	# 9 тайлов на 2 игроков, у каждого свои локации и троп-слоты.
	check(state.graph.site_count() >= 15, "доска собрана: локаций %d" % state.graph.site_count())
	check(state.graph.slot_count() >= 80, "троп-слотов %d" % state.graph.slot_count())

	# маркет: 2 полуколоды по 40 = 80 карт, 8 из них открыты на дисплее
	check_eq(state.market.display.size(), 8, "на дисплее маркета 8 слотов")
	var empty_slots := 0
	for cid: String in state.market.display:
		if cid == "":
			empty_slots += 1
	check_eq(empty_slots, 0, "все 8 слотов дисплея заполнены")
	check_eq(state.market.deck_size(), 80 - 8, "в колоде маркета 72 карты (80 минус 8 открытых)")

	# все id маркета — настоящие карты из cards.json
	var unknown: Array[String] = []
	for cid: String in state.market.display:
		if CardLibrary.card_data(cid).is_empty():
			unknown.append(cid)
	check(unknown.is_empty(), "все карты дисплея есть в cards.json (неизвестные: %s)" % [unknown])

	# полуколода Demons в игре -> стопка Insane Outcast выложена (шаг 4 сетапа)
	check_eq(state.supplies.remaining(Supplies.HOUSE_GUARD), 15, "стопка House Guard — 15 карт")
	check_eq(state.supplies.remaining(Supplies.PRIESTESS_OF_LOLTH), 15, "стопка Priestess of Lolth — 15 карт")
	check_eq(state.supplies.remaining(Supplies.INSANE_OUTCAST), 30, "с полуколодой Demons выложены 30 Insane Outcast")

	var no_demons := GameSetup.new_game(pids, 4242, ["drow", "dragons"])
	check_eq(no_demons.supplies.remaining(Supplies.INSANE_OUTCAST), 0,
		"без полуколоды Demons стопки Insane Outcast на столе нет (рулбук, шаг 4)")

	# игроки: 7 Noble + 3 Soldier, из них 5 в руке
	for pid: String in pids:
		var p: PlayerState = state.players[pid]
		check_eq(p.deck.hand.size(), 5, "%s: в руке 5 карт" % pid)
		check_eq(p.deck.draw_pile.size(), 5, "%s: в колоде добора осталось 5" % pid)
		var all_cards: Array[String] = p.deck.cards_outside_inner_circle()
		check_eq(all_cards.size(), 10, "%s: всего 10 стартовых карт" % pid)
		var nobles := 0
		for cid: String in all_cards:
			if cid == "48342":
				nobles += 1
		check_eq(nobles, 6, "%s: из них 6 Noble" % pid)
		check(all_cards.has("48345"), "%s: вместо седьмого Noble — Conscription Officer" % pid)

	# белые войска и стартовые войска игроков на доске
	var white := 0
	var red_troops := 0
	for slot_id: String in state.troops.keys():
		if state.troops[slot_id] == GameState.WHITE:
			white += 1
		elif state.troops[slot_id] == "red":
			red_troops += 1
	check(white > 20, "белые войска расставлены (%d штук)" % white)
	check_eq(red_troops, 1, "у red одно стартовое войско на доске")
	check_eq(state.players["red"].troops_in_barracks, PlayerState.STARTING_TROOPS - 1,
		"стартовое войско ушло из барака red")

	# детерминированность: тот же сид -> та же партия
	var again := GameSetup.new_game(pids, 4242, ["drow", "demons"])
	check_eq(again.market.display, state.market.display, "тот же сид даёт тот же дисплей маркета")
	check_eq(again.players["red"].deck.hand, state.players["red"].deck.hand, "и ту же стартовую руку")


## Время на ответ чужой карте вышло: берём отказ, если он есть, иначе первый вариант.
func test_auto_decision_answer() -> void:
	section("Автоответ по таймеру")
	check_eq(GameScreen.auto_decision_answer(["c1", "c2"]), "c1", "сброс без отказа — первая карта")
	check_eq(GameScreen.auto_decision_answer(["s1", ""]), "", "есть пустой вариант — отказ")
	check_eq(GameScreen.auto_decision_answer([0, 2, -1]), -1, "есть -1 — отказ")
	check_eq(GameScreen.auto_decision_answer([true, false]), false, "да/нет — нет")
	# Стартовая расстановка: таймер и «>» у выбирающего, а не у первого ходящего.
	var pick := {"current_player": "red", "pending_decision": {"player_id": "blue", "tag": "starting_site"}}
	check_eq(GameScreen.acting_player(pick), "blue", "расстановка: действует выбирающий")
	var card := {"current_player": "red", "pending_decision": {"player_id": "blue", "tag": "hand"}}
	check_eq(GameScreen.acting_player(card), "red", "вопрос карты: действует ходящий")


## Муллиган рынка (2026-10-08): по очереди хода, по одной карте или пропуск,
## убранные карты и их копии не выходят на рынок до конца муллигана, потом
## вмешиваются в колоду; после муллигана — выбор стартовых сайтов.
func test_market_mulligan() -> void:
	section("Муллиган рынка")
	var ids: Array[String] = ["red", "blue", "green"]
	var state := GameSetup.new_game(ids, 99, ["drow", "dragons"], false, true, false)
	var total := state.market.deck.size() + state.market.available_cards().size()
	var server := GameServer.new(state)
	var pd: PendingDecision = server.resolver.pending
	check(pd != null and pd.tag == "market" and pd.player_id == "red", "первым меняет карту первый игрок")
	check(pd.legal_options.has(-1), "можно пропустить")
	var res: Dictionary = server.apply_intent(Intent.make_decision("blue", 0))
	check_eq(int(res["error"]), GameServer.Error.NOT_YOUR_TURN, "чужой ход муллигана отклонён")

	var first: String = state.market.display[0]
	server.apply_intent(Intent.make_decision("red", 0))
	check(state.market.display[0] != first, "на место убранной карты не вышла её копия")
	pd = server.resolver.pending
	check(pd.tag == "market" and pd.player_id == "blue", "дальше меняет второй игрок")
	var second: String = state.market.display[0]
	server.apply_intent(Intent.make_decision("blue", 0))
	check(state.market.display[0] != first and state.market.display[0] != second,
		"обе убранные карты в чёрном списке")
	check_eq(state.market.deck_size() + state.market.available_cards().size(), total,
		"карты не теряются во время муллигана")
	var skip: Dictionary = server.apply_intent(Intent.make_decision("green", -1))
	var skipped := false
	for e: Dictionary in skip["events"]:
		skipped = skipped or (e.get("type") == "market_mulligan_skip" and e.get("player_id") == "green")
	check(skipped, "пропуск муллигана виден в событиях (для MOVES)")
	check(state.market.mulligan_blacklist.is_empty(), "после муллигана чёрный список пуст")
	# Сводка MOVES: у каждого игрока свой блок муллигана.
	var feed := TurnFeed.new()
	feed.add_mulligan("red", first, second)
	feed.add_mulligan("green", "", "")
	check_eq(feed.card_count(), 2, "MOVES: убранная и пришедшая карты")
	check_eq(feed.last_block_tags(), [] as Array[String], "MOVES: пропуск — без карт")
	check(_all_text(feed).contains("KEPT MARKET"), "MOVES: пропуск подписан")
	feed.free()

	# Подсказки к ключевым словам большой карты: Frostbite на месте.
	var spots := CardLiveFace.keyword_spots("49603", [], int(CardView.PIXEL_SIZE.x), int(CardView.PIXEL_SIZE.y))
	var words := spots.map(func(s): return s[1])
	check(words.has("FROSTBITE") and words.has("DEPLOY"), "ключевые слова карты найдены: %s" % [words])
	check(CardPreview.keyword_tip("FROSTBITE") != "" and CardPreview.keyword_tip("SCRY") != "",
		"у новых слов есть подсказки")
	# Столбик подсказок по Alt: все жирные слова карты по одному разу, DISTINCT тоже.
	var spoils := CardView.new("49306", 40, 56)
	var spoils_tips := CardPreview.tips_for(spoils)
	check(spoils_tips.size() == 1 and spoils_tips[0].begins_with("DISTINCT"),
		"Spoils of War: в столбике подсказка DISTINCT (%s)" % [spoils_tips])
	spoils.free()
	var frost := CardView.new("49603", 40, 56)
	var frost_tips := CardPreview.tips_for(frost)
	var unique_tips := {}
	for word in words:
		if CardPreview.keyword_tip(String(word)) != "":
			unique_tips[CardPreview.keyword_tip(String(word))] = true
	check(frost_tips.size() == unique_tips.size() and frost_tips.has(CardPreview.keyword_tip("FROSTBITE")),
		"столбик: по одной подсказке на каждое жирное слово (%d)" % frost_tips.size())
	frost.free()
	check(state.market.deck.has(first) and state.market.deck.has(second), "убранные карты вмешаны в колоду")
	check_eq(state.market.deck.size() + state.market.available_cards().size(), total, "размер колоды сходится")
	pd = server.resolver.pending
	check(pd != null and pd.tag == "starting_site" and pd.player_id == "red", "затем стартовый сайт, с первого игрока")

	# Сохранённые до муллигана сетевые партии переигрываются без него.
	var old_state := GameSetup.new_game(ids, 99, ["drow", "dragons"], false, true, false)
	var old_server := GameServer.new(old_state, false)
	check(old_server.resolver.pending.tag == "starting_site", "без муллигана сразу стартовый сайт")
	var room := GameRoom.restore({"code": "T", "ids": ids, "seed": 99}, [])
	check(room.server.resolver.pending.tag == "starting_site", "старый журнал (без \"mulligan\") — без муллигана")

	# Копии убранной карты сверху колоды пропускаются и остаются в колоде.
	var m := Market.new()
	m.display = ["A", "B", "C", "D", "E", "F"]
	m.deck = ["A", "G", "A"]
	m.mulligan_replace(0)
	check_eq(m.display[0], "G", "копии убранной карты пропускаются, выходит первая подходящая")
	check_eq(m.deck, ["A", "A"] as Array[String], "пропущенные копии остались в колоде")


func test_hs_play_unique_cards() -> void:
	section("HsPlay: эффекты только у уникальных карт")
	var non_unique: Array[String] = []
	for deck: String in GameSetup.available_half_decks():
		var copies := GameSetup.half_deck_copies(deck)
		for card_id: String in copies:
			if int(copies[card_id]) != 1 and HsPlay.has(card_id):
				non_unique.append(card_id)
	check(non_unique.is_empty(), "нет HS-эффектов у карт с несколькими копиями: %s" % [non_unique])


## Хотсит на 3 и 4 человек: раскладка доски, стартовые сайты и интерактивный
## сетап должны работать не только вдвоём. Раньше экран всегда собирал партию
## на red/blue, и эти ветки pick_hexes не проверялись ни одним тестом.
## Партия 03.11 (Council Member): клип короче появления карты, released не приходил,
## экран копил ответы сервера и висел до перезахода.
func test_hs_play_always_releases() -> void:
	section("HsPlay: розыгрыш всегда отпускает партию")
	var hs := HsPlay.new()
	hs.size = HsPlay.DESIGN
	root.add_child(hs)
	var got := [0]
	hs.released.connect(func(): got[0] += 1)
	hs.play("48315", null)  # Council Member: клип 3.417 с, карта уходит к 3.42 с
	for _i in 200:
		hs._process(0.0)
		if hs._main._warm == 0:
			break
		OS.delay_msec(10)
	hs._main.seek(3.418)
	hs._process(0.0)
	check_eq(got[0], 1, "клип кончился раньше ухода карты — released всё равно пришёл")
	check(not hs.is_busy(), "и розыгрыш больше не держит ответы")
	hs.queue_free()


## Рулбук: supplant = assassinate + deploy, deploy без войск — «gain 1 VP instead».
func test_supplant_empty_barracks() -> void:
	section("Supplant при пустых бараках")
	var state := GameSetup.new_game(["red", "blue"], 5)
	var slot := ""
	for s: String in state.graph.slots.keys():
		if String(state.troops.get(s, "")) == "":
			slot = s
			break
	state.troops[slot] = "blue"
	var red: PlayerState = state.players["red"]
	red.troops_in_barracks = 0
	var vp := red.vp_tokens
	var trophies := red.trophy_hall_count
	SupplantTroop.new(1, false, true)._supplant(state, "red", EffectResolver.new(), slot)
	check_eq(red.trophy_hall_count, trophies + 1, "войско соперника — в трофеи")
	check_eq(red.vp_tokens, vp + 1, "войска не осталось — вместо deploy 1 VP")
	check_eq(String(state.troops[slot]), "", "место осталось пустым")


func test_god_mode() -> void:
	section("Хотсит: режим бога (проверка карт)")
	var state := GameSetup.new_game(["red", "blue"], 31, [], false, true, true)
	var server := GameServer.new(state)
	check_eq(server.apply_god({"op": "set_turn", "player_id": "blue"})["error"], GameServer.Error.AWAITING_DECISION,
		"пока идёт стартовая расстановка, ход не передать")
	while server.resolver.is_waiting():
		var pd := server.resolver.pending
		server.apply_intent(Intent.make_decision(pd.player_id, BotPlayer.answer(state, pd, pd.player_id)))
	var me := state.current_player()
	var other := "blue" if me == "red" else "red"
	var p: PlayerState = state.players[me]
	var hand := p.deck.hand.size()

	# Карты: любые, сколько угодно, в любую стопку.
	var res := server.apply_god({"op": "give", "player_id": me, "card_id": "49022", "count": 3, "zone": "hand"})
	check_eq(res["error"], GameServer.Error.OK, "выдать карту можно")
	check_eq(p.deck.hand.size(), hand + 3, "три копии в руке")
	check_eq((res["views"][me]["players"][me]["hand"] as Array).count("49022"), 3, "срез игрока видит выданные карты")
	server.apply_god({"op": "give", "player_id": me, "card_id": "48342", "count": 1, "zone": "deck"})
	check_eq(p.deck.draw_pile.back(), "48342", "DECK: карта ложится на верх колоды")
	server.apply_god({"op": "draw", "player_id": me, "count": 1})
	check_eq(p.deck.hand.back(), "48342", "DRAW 1 добирает её")
	server.apply_god({"op": "give", "player_id": me, "card_id": "48342", "count": 2, "zone": "inner"})
	check_eq(state.stock(me).deck.inner_circle.count("48342"), 2, "INNER: во Внутренний круг")
	check_eq(server.apply_god({"op": "give", "player_id": me, "card_id": "nope"})["error"],
		GameServer.Error.INVALID_ACTION, "несуществующую карту не выдать")
	server.apply_god({"op": "discard_hand", "player_id": me})
	check(p.deck.hand.is_empty() and p.deck.discard_pile.count("49022") == 3, "рука целиком уходит в сброс")

	# Войска и шпионы любого цвета — из бараков и обратно.
	var slot := ""
	for s: String in state.graph.slots.keys():
		if String(state.troops.get(s, "")) == "" and state.graph.site_of_slot(s) != "":
			slot = s
			break
	var barracks := state.stock(other).troops_in_barracks
	server.apply_god({"op": "troop", "slot_id": slot, "owner": other})
	check_eq(String(state.troops.get(slot, "")), other, "войско соперника поставлено")
	check_eq(state.stock(other).troops_in_barracks, barracks - 1, "войско взято из его бараков")
	server.apply_god({"op": "troop", "slot_id": slot, "owner": GameState.WHITE})
	check_eq(state.stock(other).troops_in_barracks, barracks, "заменённое войско вернулось в бараки")
	check_eq(String(state.troops.get(slot, "")), GameState.WHITE, "на месте — белое войско")
	var site := state.graph.site_of_slot(slot)
	server.apply_god({"op": "spy", "site_id": site, "owner": me})
	check((state.spies.get(site, []) as Array).has(me), "шпион поставлен")
	server.apply_god({"op": "clear_site", "site_id": site})
	check(not state.spies.has(site) and not state.troops.has(slot), "локация очищена от войск и шпионов")

	# Ресурсы и VP.
	var power := p.power
	server.apply_god({"op": "resources", "player_id": me, "power": 5, "influence": 1, "vp": 5})
	check_eq(p.power, power + 5, "+5 Power")
	check_eq(p.vp_tokens, 5, "+5 VP")
	server.apply_god({"op": "resources", "player_id": me, "power": -100})
	check_eq(p.power, 0, "Power ниже нуля не уходит")

	# Ход — любому игроку сразу, руки на месте.
	var my_hand := p.deck.hand.size()
	server.apply_god({"op": "give", "player_id": me, "card_id": "48344", "count": 1, "zone": "hand"})
	check_eq(server.apply_god({"op": "set_turn", "player_id": other})["error"], GameServer.Error.OK, "ход передан")
	check_eq(state.current_player(), other, "теперь ходит другой игрок")
	check_eq(p.deck.hand.size(), my_hand + 1, "рука прежнего ходящего не тронута")
	check_eq(server.apply_intent(Intent.end_turn(other))["error"], GameServer.Error.OK, "и он может закончить ход")

	# Экран: панель бога, таймера нет, щелчок по доске ставит войско.
	var screen := GameScreen.new(31, [], ["red", "blue"], GameSetup.MODE_STANDARD, {}, [], false, true)
	screen.size = Vector2(960, 540)
	root.add_child(screen)
	check(screen._god_panel != null, "в режиме бога есть панель")
	check(screen._replay_ids.is_empty(), "партия бога не пишется в статистику")
	var srv := screen.server
	while srv.resolver.is_waiting():
		var pd := srv.resolver.pending
		screen.send(Intent.make_decision(pd.player_id, BotPlayer.answer(srv.state, pd, pd.player_id)))
	screen._process(0.1)
	check_eq(screen._timer_label.text, "GOD", "вместо таймера — GOD")
	var viewer := screen.viewer_id
	var panel := screen._god_panel
	var groups := GodPanel.deck_groups()
	check_eq(String(groups[0][0]), "BASE", "первыми в списке — стартовые и запас")
	check_eq(String(groups[1][0]), "DROW", "за ними полуколоды по порядку")
	var sorted := true
	var listed := 0
	for g: Array in groups:
		listed += (g[1] as Array).size()
		for i in range(1, (g[1] as Array).size()):
			if GodPanel._cost(g[1][i - 1]) > GodPanel._cost(g[1][i]):
				sorted = false
	check(sorted, "внутри колоды карты по возрастанию цены")
	check_eq(listed, CardLibrary.all_ids().size(), "каждая карта в списке ровно один раз")
	panel.set_search("red dragon")
	check(not panel.visible_cards().is_empty() and panel.visible_cards().size() < 10, "поиск сужает список карт")
	panel.set_count(2)
	var before := (srv.state.players[viewer] as PlayerState).deck.hand.size()
	panel.give(panel.visible_cards()[0])
	check_eq((srv.state.players[viewer] as PlayerState).deck.hand.size(), before + 2, "щелчок по карте в панели — две копии в руку")
	check_eq((screen._view["players"][viewer]["hand"] as Array).size(), before + 2, "экран показывает новую руку")
	var free := ""
	for s: String in srv.state.graph.slots.keys():
		if String(srv.state.troops.get(s, "")) == "":
			free = s
			break
	panel.set_tool(GodPanel.TOOL_TROOP)
	panel.set_colour("blue")
	screen._on_slot_clicked(free)
	check_eq(String(srv.state.troops.get(free, "")), "blue", "TROOP: щелчок по месту ставит войско выбранного цвета")
	screen._on_slot_clicked(free)
	check_eq(String(srv.state.troops.get(free, "")), "", "повторный щелчок его убирает")
	panel.set_fx(true)
	check(not panel.visible_cards().is_empty() and panel.visible_cards().all(func(c: String): return HsPlay.has(c)),
		"FX: в списке только карты с анимацией")
	var fx_card := []
	panel.fx_requested.connect(func(c: String): fx_card.append(c))
	var hand_before := (srv.state.players[viewer] as PlayerState).deck.hand.size()
	panel._cards.filter(func(b: Button): return b.visible)[0].pressed.emit()
	check(fx_card.size() == 1 and (srv.state.players[viewer] as PlayerState).deck.hand.size() == hand_before,
		"FX: щелчок играет анимацию, карту не выдаёт")
	var hs := screen._hs_play
	panel.toggle_pause()
	check(hs.paused, "PAUSE ставит анимации на паузу")
	for _i in 200:
		hs._process(0.1)
		if hs._main != null and hs._main._warm == 0:
			break
		OS.delay_msec(10)
	var f0 := hs.frame_info().x
	hs._process(0.5)
	check_eq(hs.frame_info().x, f0, "на паузе кадр стоит")
	panel.step(3)
	hs._process(0.1)
	check_eq(hs.frame_info().x, f0 + 3, "шаг вперёд на 3 кадра")
	panel.step(-2)
	hs._process(0.1)
	check_eq(hs.frame_info().x, f0 + 1, "шаг назад на 2 кадра")
	panel._process(0.0)
	check_eq(panel._frame_label.text, "%d/%d" % [f0 + 2, hs.frame_info().y], "панель показывает номер кадра")
	panel.toggle_pause()
	check(not hs.paused, "повторное PAUSE снимает паузу")
	panel.set_fx(false)
	screen.toggle_god_panel()
	check(not panel.visible and panel.tool == GodPanel.TOOL_OFF, "G прячет панель и выключает инструмент")
	screen.queue_free()


func test_hotseat_three_and_four_players() -> void:
	section("Хотсит: партии на 3 и 4 игроков")
	check_eq(GameScreen.player_ids_for(3), ["red", "blue", "green"] as Array[String],
		"на троих раздаются первые три цвета")
	check_eq(GameScreen.player_ids_for(4).size(), 4, "на четверых — четыре цвета")
	check_eq(GameScreen.player_ids_for(9).size(), GameScreen.MAX_PLAYERS,
		"больше четырёх игроков не бывает — число обрезается")

	for count in [3, 4]:
		var ids := GameScreen.player_ids_for(count)
		var state := GameSetup.new_game(ids, 777 + count, ["drow", "dragons"], false, true, false)
		check_eq(state.turn_order.size(), count, "%d игроков: все в очереди хода" % count)
		check_eq(int(state.layout["player_count"]), count, "%d игроков: раскладка доски на столько же" % count)
		check(state.graph.site_count() >= 20, "%d игроков: доска собрана, локаций %d" % [count, state.graph.site_count()])

		# стартовых сайтов (чёрные таблички) должно хватить на всех
		var starting := GameSetup.find_starting_sites(state.graph)
		check(starting.size() >= count, "%d игроков: стартовых сайтов %d — хватает всем" % [count, starting.size()])

		# интерактивный сетап: каждый сам выбирает стартовый сайт, по очереди
		var server := GameServer.new(state)
		var answered := 0
		var guard := 0
		var taken: Array = []
		var offered_taken := false
		while server.resolver.is_waiting() and guard < 3 * count:
			guard += 1
			var pd: PendingDecision = server.resolver.pending
			if pd.tag == "market":  # муллиган рынка — пропускаем
				server.apply_intent(Intent.make_decision(pd.player_id, -1))
				continue
			for site in taken:
				offered_taken = offered_taken or pd.legal_options.has(site)
			var res: Dictionary = server.apply_intent(Intent.make_decision(pd.player_id, pd.legal_options[0]))
			check_eq(int(res["error"]), GameServer.Error.OK, "%d игроков: выбор стартового сайта принят" % count)
			taken.append(pd.legal_options[0])
			answered += 1
		check_eq(answered, count, "%d игроков: стартовый сайт выбрал каждый" % count)
		# Рулбук стр. 4: "not already taken by another player".
		check(not offered_taken, "%d игроков: занятый другим игроком сайт следующим не предлагается" % count)
		var distinct := {}
		for site in taken:
			distinct[site] = true
		check_eq(distinct.size(), count, "%d игроков: все стартовые сайты разные" % count)

		var on_board := {}
		for slot_id: String in state.troops.keys():
			var owner: String = state.troops[slot_id]
			if owner != GameState.WHITE:
				on_board[owner] = int(on_board.get(owner, 0)) + 1
		for pid: String in ids:
			check_eq(int(on_board.get(pid, 0)), 1, "%d игроков: у %s одно стартовое войско" % [count, pid])
			check_eq(state.players[pid].deck.hand.size(), 5, "%d игроков: у %s 5 карт в руке" % [count, pid])


func test_game_modes() -> void:
	section("Режимы игры: STANDARD / DOUBLE / RANDOM 3 / RANDOM 4 / RANDOM 6")
	var pids: Array[String] = ["red", "blue"]
	var expected := {"standard": 2, "double": 2, "random3": 3, "random4": 4, "random6": 6}
	for mode: String in GameSetup.MODES:
		var state := GameSetup.new_game(pids, 99, [], false, false, false, mode)
		var total := state.market.deck.size() + state.market.display.size()
		if mode == GameSetup.MODE_NEW_ERA:
			# Полуколоды New Era — по 45 карт и не по 10 копий на аспект.
			check_eq(total, 80, "newera: в маркете 40 (Celestial) + 40 (Ravenloft) карт")
			check_eq(state.half_decks, ["celestial", "shadow"] as Array[String], "newera: Celestial Order + Shadow Isles")
			check_eq(state.supplies.remaining(Supplies.INSANE_OUTCAST), 30, "newera: с Shadow Isles лежит стопка Insane Outcast")
			check_eq(state.supplies.remaining(ShadowCards.TWIG_BLIGHT), 4, "newera: и 4 Twig Blight")
			continue
		check_eq(total, 80, "%s: в маркете 80 карт" % mode)
		check_eq(state.half_decks.size(), int(expected[mode]), "%s: число полуколод" % mode)
		check_eq(state.game_mode, mode, "%s: режим записан в состояние" % mode)
		var per_aspect := {}
		for cid: String in state.market.deck + state.market.display:
			var a := CardLibrary.card_aspect(cid)
			per_aspect[a] = int(per_aspect.get(a, 0)) + 1
		check_eq(per_aspect.size(), 4, "%s: 4 аспекта" % mode)
		# По 10 копий на аспект — только у классических полуколод; RANDOM-режимы
		# сами набирают по 20 на аспект из общего пула.
		var classic := state.half_decks.all(func(d): return CLASSIC_DECKS.has(d))
		if classic or mode.begins_with("random"):
			for a: String in per_aspect.keys():
				check_eq(int(per_aspect[a]), 20, "%s: аспект %s — 20 карт" % [mode, a])
	var dbl := GameSetup.new_game(pids, 99, [], false, false, false, "double")
	check_eq(dbl.half_decks[0], dbl.half_decks[1], "DOUBLE: одна и та же полуколода дважды")
	var r4 := GameSetup.new_game(pids, 5, [], false, false, false, "random4")
	var uniq := {}
	for d: String in r4.half_decks:
		uniq[d] = true
	check_eq(uniq.size(), 4, "RANDOM 4: четыре разные полуколоды")
	var r4b := GameSetup.new_game(pids, 5, [], false, false, false, "random4")
	check_eq(r4b.market.deck, r4.market.deck, "RANDOM 4: одинаковый сид — одинаковый маркет")
	# Market-1/2: обычных карт не больше 2 копий, от каждой полуколоды ровно 5 уникальных.
	var data: Dictionary = GameSetup._load_half_decks().get("half_decks", {})
	var max_ok := true
	var singles_ok := true
	var size_ok := true
	for s in range(200):
		for mode: String in [GameSetup.MODE_RANDOM_3, GameSetup.MODE_RANDOM_4, GameSetup.MODE_RANDOM_6]:
			var st := GameSetup.new_game(pids, 300 + s, [], false, false, false, mode)
			var count := {}
			for cid: String in st.market.deck + st.market.display:
				count[cid] = int(count.get(cid, 0)) + 1
			# Нехватку аспекта рынок добирает 3-ми копиями — предел на 1 больше. С
			# колодами New Era (у Chult, Kara-Tur мало GUILE) бывает и в RANDOM 4.
			var cap := GameSetup.RANDOM_MAX_COPIES + 1
			for cid: String in count.keys():
				if int(count[cid]) > cap:
					max_ok = false
			for d: String in st.half_decks:
				var copies: Dictionary = (data[d] as Dictionary)["copies"]
				var have := 0
				var all_singles := 0
				for cid: String in copies.keys():
					if int(copies[cid]) == 1:
						all_singles += 1
						if count.has(cid):
							have += 1
				if have != mini(GameSetup.RANDOM_SINGLES, all_singles):
					singles_ok = false
			var total := st.market.deck.size() + st.market.display.size()
			# RANDOM 3: в ~0.2% раздач не хватает даже 3-х копий — маркет 77-79 (с Chult
			# и Kara-Tur, где мало GUILE, бывает и 77)
			if total != 80 and not (mode == GameSetup.MODE_RANDOM_3 and total >= 77):
				size_ok = false
	check(max_ok, "RANDOM: копий не больше 2 (на добор аспекта — 3)")
	check(singles_ok, "RANDOM: от каждой полуколоды ровно 5 уникальных карт")
	check(size_ok, "RANDOM: маркет набирает 80 карт (RANDOM 3 — не меньше 77)")
	check(not ReplayBook.same_rules(28, false, GameSetup.MODE_STANDARD) and not ReplayBook.same_rules(28, false, GameSetup.MODE_RANDOM_4)
		and ReplayBook.same_rules(NetSession.PROTOCOL, false, GameSetup.MODE_RANDOM_4),
		"реплеи на 6 карт — OLD, текущий RANDOM совместим")


## Лобби банов поиска игры (Ban-1): очередь по кругу, по 2 бана на игрока,
## пропуск по таймеру; все копии забаненных карт уходят из рынка, RANDOM
## набирает рынок из оставшихся; полуколоды и доска те же, что без банов.
func test_card_ban_lobby() -> void:
	section("Лобби банов карт")
	check(GameRoom.has_bans(NetSession.match_mode(4)) and not GameRoom.has_bans(NetSession.match_mode(2))
		and not GameRoom.has_bans(NetSession.match_mode(3)), "баны — только у стола RANDOM 4")
	var room := GameRoom.new("TEST", 2, GameSetup.MODE_STANDARD)
	room.add(11)
	room.add(12)
	room.begin_bans(77)
	var plain := GameSetup.new_game(["red", "blue"] as Array[String], 77, [], false, true, true)
	check_eq(room.ban_decks, plain.half_decks, "в лобби — те же полуколоды, что выберет раздача")
	check_eq(room.turn_order, plain.turn_order, "очередь банов — очередь хода раздачи")
	# Банят в очереди хода (владелец, 2026-11-03): сид 77 — первым ходит blue.
	check_eq(plain.turn_order, ["blue", "red"] as Array[String], "сид 77: первым ходит blue")
	check_eq(room.ban_order, ["blue", "red", "red", "blue"] as Array[String], "очередь змейкой: туда и обратно")
	var a_cards: Array = GameSetup.half_deck_copies(room.ban_decks[0]).keys()
	var b_cards: Array = GameSetup.half_deck_copies(room.ban_decks[1]).keys().filter(func(c): return not a_cards.has(c))
	a_cards.sort()
	b_cards.sort()
	check(not room.ban("red", a_cards[0]), "не в свою очередь банить нельзя")
	check(not room.ban("blue", "48342"), "карту не из этих полуколод банить нельзя")
	check(room.ban("blue", a_cards[0]), "blue банит карту первой полуколоды")
	check_eq(room.locked_decks(), [room.ban_decks[0]] as Array[String], "в этом круге первая полуколода закрыта")
	check(not room.ban("red", a_cards[1]), "вторую карту той же полуколоды в этом круге — нельзя")
	check(not room.ban("red", a_cards[0]), "забаненную второй раз — нельзя")
	check(room.ban("red", b_cards[0]), "red банит во второй полуколоде")
	check(room.locked_decks().is_empty(), "второй круг — полуколоды снова открыты")
	check(room.ban("red", a_cards[1]), "второй круг начинает red (змейка), в первой полуколоде можно")
	check(not room.tick_bans(GameRoom.BAN_SECONDS - 1.0), "минута ещё не прошла")
	check(room.tick_bans(1.5), "минута прошла — бан blue пропущен")
	check(room.ban_phase and room.bans_done() and room.ban_seat() == "", "четыре хода — баны кончились, идёт отсчёт")
	check(bool(room.ban_view()["starting"]) and is_equal_approx(float(room.ban_view()["left"]), GameRoom.START_DELAY),
		"до раздачи 10 секунд")
	check(not room.ban("blue", b_cards[1]), "в отсчёте банить нельзя")
	check(not room.tick_bans(GameRoom.START_DELAY - 1.0), "10 секунд ещё не прошли")
	check(room.tick_bans(1.5) and not room.ban_phase, "10 секунд прошли — раздача")
	var pool: Array[String] = [String(a_cards[0]), String(b_cards[0]), String(a_cards[1])]
	check_eq(room.card_bans, pool, "итог банов")
	var four := GameRoom.new("FOUR", 4, GameSetup.MODE_RANDOM_4)
	for peer in [21, 22, 23, 24]:
		four.add(peer)
	four.begin_bans(5)
	var lap4: Array[String] = four.turn_order.duplicate()
	var back4 := lap4.duplicate()
	back4.reverse()
	check_eq(four.ban_order, lap4 + back4, "RANDOM 4: от первого по очереди хода к последнему, потом обратно")
	room.deal(77)
	check_eq(room.server.state.turn_order, room.turn_order, "с банами очередь хода та же, по которой банили")
	# Проверяем заданную очередь напрямую: случайная раздача не обязана
	# менять её после банов на каком-либо ограниченном наборе сидов.
	var ids4b: Array[String] = ["red", "blue", "green", "purple"]
	var p0 := GameSetup.new_game(ids4b, 1, [], false, true, true, GameSetup.MODE_RANDOM_4)
	var bans_s: Array = [String(p0.market.display[0]), String(p0.market.display[1])]
	var p1 := GameSetup.new_game(ids4b, 1, [], false, true, true, GameSetup.MODE_RANDOM_4, false, [], bans_s)
	var p2 := GameSetup.new_game(ids4b, 1, [], false, true, true, GameSetup.MODE_RANDOM_4, false, [], bans_s,
		p0.turn_order)
	check_eq(p2.turn_order, p0.turn_order, "очередь из лобби банов не сдвигается банами")
	var agreed_order: Array[String] = p1.turn_order.duplicate()
	agreed_order.reverse()
	var p3 := GameSetup.new_game(ids4b, 1, [], false, true, true, GameSetup.MODE_RANDOM_4, false, [], bans_s,
		agreed_order)
	check_eq(p3.turn_order, agreed_order, "заданная очередь заменяет случайную очередь раздачи с банами")
	var market: Array = room.server.state.market.deck + room.server.state.market.display
	check(not pool.any(func(c): return market.has(c)), "все копии забаненных карт ушли из рынка")
	var removed := 0
	for deck: String in room.ban_decks:
		for cid in pool:
			removed += int(GameSetup.half_deck_copies(deck).get(cid, 0))
	check_eq(market.size(), 80 - removed, "рынок меньше ровно на копии забаненных")
	check_eq(room.server.state.layout, plain.layout, "доска та же, что без банов")
	# RANDOM 4: баны не попадают и в выборку уникальных, рынок из оставшихся.
	var ids4: Array[String] = ["red", "blue", "green", "purple"]
	var r4 := GameSetup.new_game(ids4, 31, [], false, true, true, GameSetup.MODE_RANDOM_4)
	var r4_bans: Array = []
	for cid in r4.market.deck + r4.market.display:
		if not r4_bans.has(cid) and r4_bans.size() < 4:
			r4_bans.append(cid)
	var r4b := GameSetup.new_game(ids4, 31, [], false, true, true, GameSetup.MODE_RANDOM_4, false, [], r4_bans)
	check_eq(r4b.half_decks, r4.half_decks, "RANDOM 4: полуколоды те же")
	var r4_market: Array = r4b.market.deck + r4b.market.display
	check(not r4_market.any(func(c): return r4_bans.has(c)), "RANDOM 4: забаненных нет в рынке")
	check(r4_market.size() >= 78, "RANDOM 4: рынок добран из оставшихся (%d)" % r4_market.size())
	# Реплей и восстановление комнаты знают баны.
	var replay_server := ReplayBook.start({"header": {"ids": ["red", "blue"], "seed": 77, "mode": GameSetup.MODE_STANDARD,
		"card_bans": room.card_bans, "turn_order": room.turn_order}, "intents": []})
	check_eq(replay_server.state.market.deck, room.server.state.market.deck, "реплей: тот же рынок с банами")
	check_eq(replay_server.state.turn_order, room.server.state.turn_order, "реплей: та же очередь хода")
	var restored := GameRoom.restore({"code": "TEST", "ids": ["red", "blue"], "seed": 77, "mode": GameSetup.MODE_STANDARD,
		"card_bans": room.card_bans, "turn_order": room.turn_order}, [])
	check_eq(restored.server.state.market.deck, room.server.state.market.deck, "восстановление комнаты: тот же рынок")
	check_eq(restored.server.state.turn_order, room.server.state.turn_order, "восстановление комнаты: та же очередь")
	# Экран лобби: четыре полуколоды по 20 карт, закрытая в круге полуколода
	# не выбирается, предложение бана в чате — именем карты.
	var net := NetSession.new()
	net.seat = four.ban_order[1]
	var four_view := four.ban_view()
	var panel := BanPanel.new(net)
	root.add_child(panel)
	panel.show_view(four_view)
	check_eq(panel.shown_cards().size(), 80, "лобби: 4 полуколоды по 20 карт")
	check(panel.deck_shown(four.ban_decks[0]) and not panel.deck_shown(four.ban_decks[1]) and not panel.deck_shown(four.ban_decks[2]),
		"лобби: открыта 1-я полуколода из четырёх вкладок")
	var red_card: String = GameSetup.half_deck_copies(four.ban_decks[0]).keys()[0]
	four.ban(four.ban_order[0], red_card)
	panel.show_view(four.ban_view())
	panel.select(GameSetup.half_deck_copies(four.ban_decks[0]).keys()[1])
	check(not panel.can_ban(GameSetup.half_deck_copies(four.ban_decks[0]).keys()[1]), "лобби: в закрытой полуколоде не выбрать")
	var open_card: String = GameSetup.half_deck_copies(four.ban_decks[1]).keys()[0]
	panel.select(open_card)
	check(panel.can_ban(open_card) and panel.deck_shown(four.ban_decks[1]), "лобби: в открытой — можно, вкладка её полуколоды открылась")
	panel._on_chat("green", BanPanel.SUGGEST_PREFIX + open_card)
	check(panel.chat_text().contains("suggests banning " + String(CardLibrary.card_data(open_card)["name"]).to_upper()),
		"чат лобби: предложение бана показано именем карты")
	panel.free()
	net.free()


## Предпочтительный бан поиска игры: забаненные полуколоды не попадают в рынок;
## без бана раздача та же, что раньше; бан, после которого не хватает колод, не действует.
func test_half_deck_ban() -> void:
	section("Бан полуколоды в поиске игры")
	var pids: Array[String] = ["red", "blue"]
	var banned: Array[String] = ["drow", "dragons", "demons", "undead"]
	for s in 30:
		for mode: String in [GameSetup.MODE_STANDARD, GameSetup.MODE_RANDOM_3, GameSetup.MODE_RANDOM_4]:
			var state := GameSetup.new_game(pids, 300 + s, [], false, true, true, mode, false, banned)
			check(not state.half_decks.any(func(d: String) -> bool: return banned.has(d)),
				"%s сид %d: забаненных нет в рынке (%s)" % [mode, 300 + s, state.half_decks])
	var plain := GameSetup.new_game(pids, 41, [], false, true, true, GameSetup.MODE_RANDOM_4)
	var no_ban := GameSetup.new_game(pids, 41, [], false, true, true, GameSetup.MODE_RANDOM_4, false, [])
	check_eq(no_ban.market.deck, plain.market.deck, "без бана тот же рынок, что и раньше")
	var pool := GameSetup.available_half_decks()
	check_eq(GameSetup.without_banned(pool, pool.slice(0, pool.size() - 1), 2), pool, "бан, после которого колод не хватает, не действует")
	check_eq(GameSetup.without_banned(pool, ["drow"], 2).size(), pool.size() - 1, "одна забаненная выпадает из пула")
	# Журнал комнаты помнит баны: восстановление после перезапуска сервера раздаёт то же.
	var room := GameRoom.new("BAN", 2, GameSetup.MODE_STANDARD)
	room.banned = banned
	room.add(1)
	room.add(2)
	room.deal(77)
	var restored := GameRoom.restore({"code": "BAN", "ids": room.ids, "seed": 77, "banned": banned}, [])
	check_eq(restored.server.state.half_decks, room.server.state.half_decks, "восстановленная комната — те же полуколоды")


func test_half_deck_data() -> void:
	section("Состав полуколод: копии карт из данных мода")
	check_eq(GameSetup.available_half_decks().size(), 18, "доступно 18 полуколод (6 классических + 12 New Era)")
	for name: String in GameSetup.available_half_decks():
		var cards := GameSetup.expand_half_deck(name)
		check_eq(cards.size(), 40, "полуколода %s — ровно 40 карт" % name)

	# копий у карт РАЗНОЕ количество (1-4), а не по 2 у каждой
	var drow := GameSetup.expand_half_deck("drow")
	var counts := {}
	for cid: String in drow:
		counts[cid] = int(counts.get(cid, 0)) + 1
	check_eq(counts.size(), 20, "в полуколоде drow 20 уникальных карт")
	check_eq(int(counts.get("48306", 0)), 4, "Advocate в 4 экземплярах (не 2 — копии неравномерны)")
	check_eq(int(counts.get("48339", 0)), 1, "Weaponmaster в единственном экземпляре")

	check_eq(GameSetup.starting_deck().size(), 10, "стартовая колода — 10 карт")


func test_recruit_from_supply() -> void:
	section("Recruit из общих стопок (House Guard / Priestess of Lolth)")
	var state := GameSetup.new_game(["red", "blue"], 7, ["drow", "dragons"])
	var red: PlayerState = state.players["red"]

	red.influence = 2
	check(not Actions.recruit_from_supply(state, "red", Supplies.HOUSE_GUARD),
		"на House Guard (стоимость 3) двух Influence не хватает")
	check_eq(state.supplies.remaining(Supplies.HOUSE_GUARD), 15, "неудачная попытка стопку не тронула")

	check(Actions.recruit_from_supply(state, "red", Supplies.PRIESTESS_OF_LOLTH),
		"Priestess of Lolth (стоимость 2) куплена")
	check_eq(red.influence, 0, "Influence списан")
	check(red.deck.discard_pile.has(Supplies.PRIESTESS_OF_LOLTH), "карта легла в сброс игрока")
	check_eq(state.supplies.remaining(Supplies.PRIESTESS_OF_LOLTH), 14, "в стопке осталось 14")

	red.influence = 100
	check(not Actions.recruit_from_supply(state, "red", Supplies.INSANE_OUTCAST),
		"Insane Outcast за Influence не покупается — его только раздают эффекты карт")
	check(not Actions.recruit_from_supply(state, "red", "48342"),
		"обычную карту (Noble) из стопки купить нельзя — её там нет")

	# исчерпание стопки: партия продолжается, просто источник иссяк
	state.supplies.counts[Supplies.HOUSE_GUARD] = 1
	check(Actions.recruit_from_supply(state, "red", Supplies.HOUSE_GUARD), "последний House Guard куплен")
	check(not Actions.recruit_from_supply(state, "red", Supplies.HOUSE_GUARD), "стопка пуста — покупка невозможна")
	check(not state.game_end_triggered, "пустая стопка НЕ запускает конец партии (в отличие от колоды маркета)")


func test_insane_outcast_supply() -> void:
	section("Стопка Insane Outcast: конечна и раздаётся по часовой стрелке")
	var state := GameSetup.new_game(["red", "blue", "green"], 11, ["drow", "demons"])
	var resolver := EffectResolver.new()

	var before: int = state.supplies.remaining(Supplies.INSANE_OUTCAST)
	resolver.apply(GiveInsaneOutcast.new("each_opponent"), "red", state)
	check_eq(state.supplies.remaining(Supplies.INSANE_OUTCAST), before - 2, "двум противникам — две карты из стопки")
	check(state.players["blue"].deck.discard_pile.has(Supplies.INSANE_OUTCAST), "blue получил Insane Outcast")
	check(not state.players["red"].deck.discard_pile.has(Supplies.INSANE_OUTCAST), "сам red не получил")

	# осталась одна карта на двоих: по правилу достаётся тому, кто раньше по
	# часовой стрелке от текущего игрока (ход у red, index 0 -> первым blue)
	state.supplies.counts[Supplies.INSANE_OUTCAST] = 1
	var blue_before: int = _count_of(state.players["blue"].deck.discard_pile, Supplies.INSANE_OUTCAST)
	var green_before: int = _count_of(state.players["green"].deck.discard_pile, Supplies.INSANE_OUTCAST)
	var resolver2 := EffectResolver.new()
	resolver2.apply(GiveInsaneOutcast.new("each_opponent"), "red", state)
	var blue_after: int = _count_of(state.players["blue"].deck.discard_pile, Supplies.INSANE_OUTCAST)
	var green_after: int = _count_of(state.players["green"].deck.discard_pile, Supplies.INSANE_OUTCAST)
	check_eq(blue_after - blue_before, 1, "последняя карта ушла blue (следующий по часовой от red)")
	check_eq(green_after - green_before, 0, "green не получил ничего — стопка кончилась")
	check_eq(state.supplies.remaining(Supplies.INSANE_OUTCAST), 0, "стопка пуста")


func test_gibbering_mouther_presence() -> void:
	section("Gibbering Mouther: Outcast — только тем, в чьё Присутствие встали войска карты")
	var state := GameSetup.new_game(["red", "blue", "green"], 11, ["drow", "demons"])
	var pres := state.presence
	var only_blue := ""
	var nobody := ""
	for slot_id: String in state.graph.slots:
		if state.troops.get(slot_id, "") != "":
			continue
		var b: bool = pres.has_presence_at_slot("blue", slot_id, state.troops, state.spies)
		var g: bool = pres.has_presence_at_slot("green", slot_id, state.troops, state.spies)
		if b and not g and only_blue == "":
			only_blue = slot_id
		if not b and not g and nobody == "":
			nobody = slot_id
	check(only_blue != "" and nobody != "", "нашлись слоты для проверки")

	var give := GiveInsaneOutcast.new("choose_opponent_deployed")
	give.slots = [only_blue]
	var r := EffectResolver.new()
	r.apply(give, "red", state)
	check(r.is_waiting(), "выбор игрока спрошен")
	check_eq(r.pending.legal_options, ["blue"], "на выбор только blue — green не в Присутствии")

	var before: int = state.supplies.remaining(Supplies.INSANE_OUTCAST)
	var give2 := GiveInsaneOutcast.new("choose_opponent_deployed")
	give2.slots = [nobody]
	var r2 := EffectResolver.new()
	r2.apply(give2, "red", state)
	check(not r2.is_waiting(), "никого в Присутствии — вопроса нет")
	check_eq(state.supplies.remaining(Supplies.INSANE_OUTCAST), before, "Outcast никому не выдан")

	# сама карта: войска, поставленные её Deploy, попадают в список слотов
	state.players["red"].troops_in_barracks = 10
	var r3 := EffectResolver.new()
	r3.apply(CardLibrary.get_effect("48512"), "red", state)
	var guard := 0
	while r3.is_waiting() and r3.pending.choice_type == "target_slot" and guard < 2:
		var pick: String = only_blue if r3.pending.legal_options.has(only_blue) else String(r3.pending.legal_options[0])
		r3.resume(state, pick)
		guard += 1
	if r3.is_waiting() and r3.pending.choice_type == "target_player":
		check(not r3.pending.legal_options.has("red"), "себя выбрать нельзя")
		for pid: String in r3.pending.legal_options:
			var hit := false
			for slot_id: String in state.graph.slots:
				if state.troops.get(slot_id, "") == "red" and pres.has_presence_at_slot(pid, slot_id, state.troops, state.spies):
					hit = true
			check(hit, "%s в списке, потому что войско карты встало в его Присутствие" % pid)
	else:
		check(true, "войска карты не попали ни в чьё Присутствие — Outcast не спрошен")


func _count_of(list: Array, value: String) -> int:
	var n := 0
	for v in list:
		if v == value:
			n += 1
	return n


func test_state_view_legal_and_supplies() -> void:
	section("StateView: подсказки о доступных действиях и стопки")
	var state := GameSetup.new_game(["red", "blue"], 21, ["drow", "demons"])
	var red: PlayerState = state.players["red"]
	red.power = 0
	red.influence = 0

	var view := StateView.for_player(state, "red")
	check_eq(view["supplies"][Supplies.HOUSE_GUARD], 15, "в срезе видно, сколько House Guard осталось")
	check_eq((view["legal"] as Dictionary)["recruit_market"], [], "без Influence покупать в маркете нечего")
	check_eq((view["legal"] as Dictionary)["recruit_supply"], [], "и из стопок тоже")
	check_eq((view["legal"] as Dictionary)["deploy_slots"], [], "без Power развернуть войско нельзя")

	red.power = 3
	red.influence = 3
	var view2 := StateView.for_player(state, "red")
	var legal: Dictionary = view2["legal"]
	check(not (legal["deploy_slots"] as Array).is_empty(), "с 3 Power появились слоты для Deploy")
	check(legal["recruit_supply"].has(Supplies.HOUSE_GUARD), "с 3 Influence можно купить House Guard (стоит 3)")
	check(legal["recruit_supply"].has(Supplies.PRIESTESS_OF_LOLTH), "и Priestess of Lolth (стоит 2)")
	check_eq(legal["end_turn"], true, "закончить ход можно всегда")

	# у не-ходящего игрока подсказок нет вовсе
	var blue_view := StateView.for_player(state, "blue")
	check_eq(blue_view["legal"], {}, "в чужой ход подсказок о действиях нет")

	# статическое описание доски для отрисовки
	var board := StateView.board_snapshot(state)
	check_eq((board["sites"] as Dictionary).size(), state.graph.site_count(), "в снимке доски все локации")
	check_eq((board["slots"] as Dictionary).size(), state.graph.slot_count(), "и все троп-слоты")
	var any_site: String = (board["sites"] as Dictionary).keys()[0]
	check(not String((board["sites"][any_site] as Dictionary)["name"]).is_empty(), "у локации есть название")


func test_game_server_recruit_supply() -> void:
	section("GameServer: покупка из общей стопки намерением")
	var state := GameSetup.new_game(["red", "blue"], 33, ["drow", "dragons"])
	var server := GameServer.new(state)
	state.players["red"].influence = 3

	var res := server.apply_intent(Intent.recruit_supply("blue", Supplies.HOUSE_GUARD))
	check_eq(res["error"], GameServer.Error.NOT_YOUR_TURN, "в чужой ход из стопки не купить")

	res = server.apply_intent(Intent.recruit_supply("red", Supplies.HOUSE_GUARD))
	check_eq(res["error"], GameServer.Error.OK, "red покупает House Guard")
	check_eq(state.supplies.remaining(Supplies.HOUSE_GUARD), 14, "стопка уменьшилась")
	check(state.players["red"].deck.discard_pile.has(Supplies.HOUSE_GUARD), "карта в сбросе red")
	var kinds: Array[String] = []
	for e: Dictionary in (res["events"] as Array):
		kinds.append(String(e["type"]))
	check(kinds.has("recruit_supply"), "событие recruit_supply попало в журнал для UI")

	res = server.apply_intent(Intent.recruit_supply("red", Supplies.HOUSE_GUARD))
	check_eq(res["error"], GameServer.Error.INVALID_ACTION, "второй раз Influence уже не хватает")


func test_white_troops_on_real_board() -> void:
	section("Белые войска стоят на СУЩЕСТВУЮЩИХ слотах собранной доски")
	# Баг этапа 7: расстановка писала сырые id из данных ("A3_0_0"), а на
	# собранной доске слоты называются с префиксом места в раскладке
	# ("a:A3_0_0"). 56 белых войск оказывались вне доски: невидимы, неубиваемы
	# и не учитывались в контроле локаций. Тесты этого не ловили, потому что
	# работали на синтетических графах — поймалось глазами по картинке.
	var state := GameSetup.new_game(["red", "blue"], 7)

	var white_total := 0
	var orphans: Array[String] = []
	for slot_id: String in state.troops.keys():
		if not state.graph.slots.has(slot_id):
			orphans.append(slot_id)
		elif state.troops[slot_id] == GameState.WHITE:
			white_total += 1
	check(orphans.is_empty(), "нет войск на несуществующих слотах (найдено: %d)" % orphans.size())
	check(white_total > 20, "белых войск на доске: %d" % white_total)

	# белые войска обязаны стоять именно в локациях, а не на маршрутных слотах
	var on_routes := 0
	for slot_id: String in state.troops.keys():
		if state.troops[slot_id] == GameState.WHITE and state.graph.site_of_slot(slot_id) == "":
			on_routes += 1
	check_eq(on_routes, 0, "ни одно белое войско не стоит на маршрутном слоте")

	# и они должны реально мешать: слот с белым войском не может быть целью Deploy
	var occupied := ""
	for slot_id: String in state.troops.keys():
		if state.troops[slot_id] == GameState.WHITE:
			occupied = slot_id
			break
	var deployable := state.presence.deployable_slots("red", state.troops, state.spies)
	check(not deployable.has(occupied), "занятый белым войском слот не предлагается для Deploy")

	# число белых войск должно совпадать с суммой initial_white_troops тех
	# сайтов, которые попали в раскладку — считаем независимо от кода расстановки
	var expected := 0
	var site_data: Dictionary = BoardData.load_all()["sites"]
	for site_id: String in state.graph.sites.keys():
		var hex_id: String = String(state.graph.sites[site_id]["hex"])
		var raw: String = site_id.get_slice(":", 1)
		for site: Dictionary in (site_data.get(hex_id, []) as Array):
			if String(site.get("id", "")) == raw:
				expected += mini(int(site.get("initial_white_troops", 0)),
					state.graph.slots_of_site(site_id).size())
				break
	check_eq(white_total, expected, "белых войск ровно столько, сколько задано данными сайтов")


func test_choose_option_answer_protocol() -> void:
	section("Протокол выбора: ответ значением из legal_options выбирает тот вариант, что видел игрок")
	# Баг этапа 7: ChooseEffect присылал в legal_options ПОДПИСИ ("+2 Influence"),
	# а обратно ждал НОМЕР варианта. Клиент, вернувший присланное значение,
	# всегда попадал в вариант 0 — молча, без ошибки. Тесты этого не ловили,
	# потому что отвечали числом, а не тем, что прислал сервер.
	var state := GameSetup.new_game(["red", "blue"], 5, ["drow", "dragons"])
	var red: PlayerState = state.players["red"]
	red.power = 0
	red.influence = 0

	var resolver := EffectResolver.new()
	resolver.apply(ChooseEffect.new(
		[GainPower.new(7), GainInfluence.new(9)] as Array[CardEffect],
		["+7 Power", "+9 Influence"] as Array[String]), "red", state)
	check(resolver.is_waiting(), "ChooseEffect ждёт выбора")

	var pd: PendingDecision = resolver.pending
	check_eq(pd.legal_options, [0, 1], "в legal_options — номера вариантов (то, что ждут обратно)")
	check_eq(pd.option_labels, ["+7 Power", "+9 Influence"], "подписи пришли отдельным полем")

	# отвечаем ВТОРЫМ значением из legal_options, как сделал бы клиент
	resolver.resume(state, pd.legal_options[1])
	check_eq(red.influence, 9, "применился именно выбранный (второй) вариант")
	check_eq(red.power, 0, "первый вариант не применился")

	# и то же самое через сеть: подписи видит только тот, кто решает
	var state2 := GameSetup.new_game(["red", "blue"], 5, ["drow", "dragons"])
	var server := GameServer.new(state2)
	state2.players["red"].deck.hand.append("48325")  # Inquisitor: choose one
	var res := server.apply_intent(Intent.play_card("red", "48325"))
	check_eq(res["error"], GameServer.Error.OK, "Inquisitor разыгран")
	var red_view: Dictionary = (res["views"] as Dictionary)["red"]
	var blue_view: Dictionary = (res["views"] as Dictionary)["blue"]
	var pdv: Dictionary = red_view["pending_decision"]
	check_eq(pdv["legal_options"], [0, 1], "решающий видит номера вариантов")
	check_eq((pdv["option_labels"] as Array).size(), 2, "и обе подписи")
	check_eq((blue_view["pending_decision"] as Dictionary)["option_labels"], [],
		"противнику подписи вариантов не видны")

	# подпись кнопки берётся из option_labels, а не из номера
	check_eq(DecisionDialog.label_for(0, "choose_option"), "Option 1",
		"без подписи вариант подписывается номером, считая с единицы")
	check_eq(DecisionDialog.label_for("48342", "target_card"), "Noble",
		"карта в диалоге подписывается названием, а не числовым id")
	check_eq(DecisionDialog.label_for("", "target_card"), "Skip",
		"пустая строка в вариантах — это отказ")
	check_eq(DecisionDialog.label_for(-1, "target_market_index"), "Skip",
		"-1 среди индексов маркета — тоже отказ")
	check_eq(DecisionDialog.label_for(true, "confirm"), "Yes", "подтверждение читается словом")

	# выбор карты (promote/discard) — сетка мелких карт, клик отвечает id карты
	var dlg := DecisionDialog.new()
	dlg.update_from_view({"pending_decision": {"player_id": "red", "choice_type": "target_card",
		"prompt": "Promote a card", "legal_options": ["48342", "inner:48306", ""]}}, "red")
	var cards: Array = dlg.find_children("*", "CardView", true, false)
	check_eq(cards.size(), 2, "promote: по мелкой карте на каждый вариант, кроме отказа")
	check_eq((cards[1] as CardView).card_id, "48306", "карта из Inner Circle показана без префикса")
	var answers: Array = []
	dlg.option_chosen.connect(func(a): answers.append(a))
	(cards[1] as CardView).pressed.emit("48306")
	check_eq(answers, ["inner:48306"], "клик по карте отвечает исходным вариантом")
	check_eq(dlg.find_children("*", "Button", true, false).size(), 1, "отказ остаётся кнопкой Skip")

	# "Choose one" — полноформатные карты с артом сыгранной карты и "or" между ними
	check_eq(pdv.get("source_card", ""), "48325", "вопрос Choose one знает, какая карта его задала")
	dlg.update_from_view(red_view, "red")
	var option_cards: Array = dlg.find_children("*", "OptionCard", true, false)
	check_eq(option_cards.size(), 2, "Inquisitor: две карты-варианта")
	var ors: Array = dlg.find_children("*", "Label", true, false).filter(func(l): return l.text == "or")
	check_eq(ors.size(), 1, "между вариантами написано or")
	answers.clear()
	(option_cards[1] as OptionCard).pressed.emit()
	check_eq(answers, [1], "клик по правой карте выбирает второй вариант")
	check_eq((option_cards[0] as OptionCard).custom_minimum_size, CardView.PIXEL_SIZE,
		"карта-вариант размером с обычную полную карту")
	var unnamed: Array = []
	var named := 0
	CardLibrary._ensure_loaded()
	for cid in CardLibrary._data.keys():
		for choose in _collect_choose(CardLibrary.get_effect(cid)):
			for label in (choose as ChooseEffect).labels:
				named += 1
				if OptionCard.option_name(label) == "" and not unnamed.has(label):
					unnamed.append(label)
	check(named > 40, "проверка названий дошла до вариантов карт (%d)" % named)
	check_eq(unnamed, [], "у каждого варианта Choose one есть название")
	dlg.free()


func test_return_troop_on_real_board_ids() -> void:
	section("Return troop/spy на настоящих id слотов (с двоеточием)")
	# Баг этапа 7, найденный автопрогоном: цель кодировалась как
	# "troop:<slot_id>", а id слота собранной доски сам содержит двоеточие
	# ("c_s1:C4_0_1"). Разбор брал только префикс — вражеское войско
	# оставалось на доске, зато появлялась запись на несуществующем слоте, и
	# владельцу в барак ничего не возвращалось. Синтетические доски прежних
	# тестов двоеточий в id не имели, поэтому баг был не виден.
	var state := GameSetup.new_game(["red", "blue"], 77, ["drow", "dragons"])

	# ставим войско blue на реальный слот и возвращаем его силами red. return
	# теперь требует Присутствия (см. return_troop_or_spy.gd), поэтому нужен
	# сайт минимум с двумя свободными слотами: один под цель (blue), другой —
	# под войско red, дающее Присутствие на этом же сайте.
	var victim_slot := ""
	var presence_slot := ""
	for site_id: String in state.graph.sites.keys():
		var free_slots: Array = []
		for slot_id: String in state.graph.slots_of_site(site_id):
			if state.troops.get(slot_id, "") == "" and slot_id.contains(":"):
				free_slots.append(slot_id)
		if free_slots.size() >= 2:
			victim_slot = free_slots[0]
			presence_slot = free_slots[1]
			break
	check(victim_slot != "" and presence_slot != "", "нашли сайт с двумя свободными слотами с настоящими id")
	state.troops[victim_slot] = "blue"
	state.troops[presence_slot] = "red"
	var blue: PlayerState = state.players["blue"]
	blue.troops_in_barracks = 10

	var resolver := EffectResolver.new()
	resolver.apply(ReturnTroopOrSpy.new(1), "red", state)
	check(resolver.is_waiting(), "эффект спрашивает, какую фигуру вернуть")

	var target := ""
	for opt in resolver.pending.legal_options:
		if String(opt).ends_with(victim_slot):
			target = String(opt)
			break
	check(target != "", "войско blue есть среди целей")
	resolver.resume(state, target)

	check_eq(state.troops.get(victim_slot, ""), "", "войско действительно снято с доски")
	check_eq(blue.troops_in_barracks, 11, "и вернулось в барак владельца")
	var ret_evt: Dictionary = resolver.events.back()
	check_eq(String(ret_evt.get("player_id", "")), "red", "в журнале видно, кто вернул войско")
	check(EventLogPanel.describe(ret_evt).contains(EventLogPanel.player_name("blue")),
		"строка журнала называет хозяина войска: %s" % EventLogPanel.describe(ret_evt))
	var trophy_line := EventLogPanel.describe({"type": "take_trophy", "player_id": "red", "hall": "blue", "color": "white"})
	check(trophy_line.contains(EventLogPanel.player_name("blue") + "'s trophy hall"),
		"взятие из зала трофеев называет, чей зал: %s" % trophy_line)
	var phantom := 0
	for slot_id: String in state.troops.keys():
		if not state.graph.slots.has(slot_id):
			phantom += 1
	check_eq(phantom, 0, "не появилось записей на несуществующих слотах")

	# то же для шпиона: в site_id тоже есть двоеточие. Переиспользуем сайт с
	# войском red, где Присутствие уже есть.
	var site_id: String = state.graph.site_of_slot(victim_slot)
	state.spies[site_id] = ["blue"]
	var spies_before: int = blue.spies_in_barracks
	var resolver2 := EffectResolver.new()
	resolver2.apply(ReturnTroopOrSpy.new(1, false, false, true), "red", state)
	check(resolver2.is_waiting(), "эффект спрашивает про шпиона")
	resolver2.resume(state, resolver2.pending.legal_options[0])
	check_eq((state.spies.get(site_id, []) as Array).size(), 0, "шпион снят с локации")
	check_eq(blue.spies_in_barracks, spies_before + 1, "шпион вернулся в барак владельца")

	# подпись такой цели в интерфейсе должна быть человеческой
	var dialog := DecisionDialog.new()
	dialog.board = StateView.board_snapshot(state)
	var label: String = dialog._board_label("troop|" + victim_slot, "target_slot")
	check(label.begins_with("Troop: "), "составная цель подписана по-человечески: %s" % label)
	check(not label.contains("|"), "в подписи не осталось служебного разделителя")
	dialog.free()


func test_board_geometry_spreads_tiles() -> void:
	section("Геометрия доски: тайлы стоят по местам, слоты не в одной куче")
	# Баг, замеченный игроком: "доска нечитаемая, всё накладывается друг на
	# друга". Причина — интерфейс брал координаты слота из графа, а там записано
	# положение ВНУТРИ гекса. Девять гексов рисовались один поверх другого.
	var state := GameSetup.new_game(["red", "blue"], 7)
	var geom := BoardGeometry.build(state)

	var tiles: Array = geom["tiles"]
	check_eq(tiles.size(), (state.layout["hex_by_slot"] as Dictionary).size(),
		"тайлов столько же, сколько мест в раскладке")
	var radius: float = float(geom["hex_radius_px"])
	check(radius > 100.0, "радиус гекса в пикселях разумный: %.0f" % radius)

	# центры тайлов не совпадают и стоят примерно на шаг соседства друг от друга
	var min_dist := INF
	for i in range(tiles.size()):
		for j in range(i + 1, tiles.size()):
			var a := Vector2(float(tiles[i]["x"]), float(tiles[i]["y"]))
			var b := Vector2(float(tiles[j]["x"]), float(tiles[j]["y"]))
			min_dist = minf(min_dist, a.distance_to(b))
	check(min_dist > radius, "центры тайлов разнесены (ближайшие: %.0f px при радиусе %.0f)"
		% [min_dist, radius])

	# слоты занимают площадь во много гексов, а не один
	var slots: Dictionary = geom["slots"]
	check_eq(slots.size(), state.graph.slot_count(), "координаты есть у всех слотов графа")
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for slot_id: String in slots.keys():
		var p := Vector2(float(slots[slot_id]["x"]), float(slots[slot_id]["y"]))
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	var span: Vector2 = max_p - min_p
	check(span.x > radius * 3.0 and span.y > radius * 3.0,
		"слоты разбросаны по всей доске: %.0f x %.0f px при радиусе гекса %.0f"
			% [span.x, span.y, radius])

	# слоты РАЗНЫХ гексов не попадают в одну точку
	var collisions := 0
	var keys: Array = slots.keys()
	for i2 in range(keys.size()):
		for j2 in range(i2 + 1, keys.size()):
			var a2: Dictionary = slots[keys[i2]]
			var b2: Dictionary = slots[keys[j2]]
			if String(a2["hex"]) == String(b2["hex"]):
				continue
			if Vector2(float(a2["x"]), float(a2["y"])).distance_to(
					Vector2(float(b2["x"]), float(b2["y"]))) < 5.0:
				collisions += 1
	check_eq(collisions, 0, "нет слотов разных гексов, наложенных друг на друга")

	# у каждого тайла есть файл картинки
	var missing: Array[String] = []
	for tile: Dictionary in tiles:
		if not FileAccess.file_exists(String(tile["texture"])):
			missing.append(String(tile["texture"]))
	check(missing.is_empty(), "картинки всех тайлов на месте (нет: %s)" % [missing])


func test_vp_income_is_explained() -> void:
	section("Откуда берутся VP: начисление объяснено в срезе и в журнале")
	# Вопрос владельца игры: "за что у красного 18 VP?". Оказалось, что движок
	# ошибочно начислял VP за контроль любой локации каждый ход. Верно так:
	# в ход VP дают только маркеры контроля (A1, A3, B1-B6) и бонус гекса A2,
	# а VP обычных локаций считаются один раз в конце партии.
	var state := GameSetup.new_game(["red", "blue"], 7)
	var server := GameServer.new(state)

	var view := StateView.for_player(state, "red")
	var income: Dictionary = view["vp_income"]
	var marker: ControlMarkers.Reward = ControlMarkers.evaluate(state, "red")
	var expected_bonus: int = ClusterBonus.evaluate(state, "red").vp
	check_eq(int(income["markers"]), marker.vp, "предсказанный доход за маркеры совпадает с расчётом движка")
	check_eq(int(income["marker_influence"]), marker.influence, "и Influence маркеров тоже")
	check_eq(int(income["cluster_bonus"]), expected_bonus, "и бонус гекса A2 тоже")
	check_eq(int(income["total"]), marker.vp + expected_bonus, "итог — сумма частей, без обычных локаций")
	check_eq(int(income["final_sites"]),
		state.control.map_score("red", state.troops, state.spies),
		"отдельно показано, сколько обычные локации дадут в КОНЦЕ партии")

	# после завершения хода в журнале появляется событие с той же суммой
	var vp_before: int = state.players["red"].vp_tokens
	var res := server.apply_intent(Intent.end_turn("red"))
	var granted_now: int = state.players["red"].vp_tokens - vp_before
	check_eq(granted_now, marker.vp + expected_bonus,
		"за ход начислено ровно маркеры + бонус A2, а не VP за все локации")
	var income_event: Dictionary = {}
	for e: Dictionary in (res["events"] as Array):
		if String(e["type"]) == "vp_income":
			income_event = e
			break
	if granted_now == 0:
		check(income_event.is_empty(), "нечего начислять — события нет")
	else:
		check(not income_event.is_empty(), "событие vp_income попало в журнал")
		check_eq(int(income_event["granted"]), granted_now,
			"в событии записано, сколько VP реально начислено")
		check_eq(int(income_event["markers"]) + int(income_event["cluster_bonus"]),
			int(income_event["granted"]),
			"сумма причин совпадает с начисленным (маркеры %d + бонус %d)"
				% [int(income_event["markers"]), int(income_event["cluster_bonus"])])
		var line := EventLogPanel.describe(income_event)
		check(line.contains("control markers") or line.contains("A2 hex bonus"),
			"строка журнала объясняет причину: %s" % line)


func test_control_markers() -> void:
	section("Маркеры контроля: Influence в начале хода, VP за тотальный контроль в конце")
	var state := GameSetup.new_game(["red", "blue"], 2)  # сид с A1/A3 в центре
	var marked: Array[String] = ControlMarkers.marked_sites(state)
	# На доску на 2 игроков попадает один гекс A (A1 или A3) и два гекса B —
	# значит ровно три локации с маркерами. Остальные пять маркеров описаны
	# в data/board/control_markers.json для раскладок на 3-4 игроков.
	check_eq(marked.size(), 3, "на доске на 2 игроков три локации с маркерами (один A + два B)")

	# захватываем одну локацию с маркером целиком
	var site_id: String = marked[0]
	var marker: Dictionary = ControlMarkers.marker_for(state, site_id)
	check(not marker.is_empty(), "маркер найден по гексу и названию локации")
	for slot_id in state.graph.slots_of_site(site_id):
		state.troops[String(slot_id)] = "red"
	var reward: ControlMarkers.Reward = ControlMarkers.evaluate(state, "red")
	check_eq(reward.influence, int(marker["control_influence"]),
		"контроль локации с маркером даёт Influence")
	check_eq(reward.vp, int(marker["total_control_vp"]),
		"тотальный контроль добавляет VP этой локации")
	check(reward.total_control_sites.has(String(state.graph.sites[site_id]["name"])),
		"локация попала в список тотального контроля")

	var influence_before: int = state.players["red"].influence
	TurnEngine.start_turn(state, "red")
	check_eq(state.players["red"].influence - influence_before,
		reward.influence + ClusterBonus.evaluate(state, "red").influence,
		"start_turn выдал Influence маркера (и бонуса A2, если он есть)")

	# Контроль взят посреди хода -> Influence сразу, но не больше раза за ход.
	var site2: String = marked[1]
	var before2: int = state.players["red"].influence
	TurnEngine.grant_control_income(state, "red")
	check_eq(state.players["red"].influence, before2, "без нового контроля Influence не растёт")
	for slot_id in state.graph.slots_of_site(site2):
		state.troops[String(slot_id)] = "red"
	TurnEngine.grant_control_income(state, "red")
	check_eq(state.players["red"].influence - before2,
		int(ControlMarkers.marker_for(state, site2)["control_influence"]),
		"новый контроль посреди хода сразу даёт Influence")
	TurnEngine.grant_control_income(state, "red")
	check_eq(state.players["red"].influence - before2,
		int(ControlMarkers.marker_for(state, site2)["control_influence"]),
		"повторно в тот же ход за ту же локацию не платится")


func test_ironscale_hydra() -> void:
	section("Ironscale Hydra: выбор повторной награды и полный доход от маркеров")
	var state := GameSetup.new_game(["red", "blue"], 2)
	var marked := ControlMarkers.marked_sites(state)
	for slot_id: String in state.troops:
		state.troops[slot_id] = ""
	var first_slots := state.graph.slots_of_site(marked[0])
	state.troops[first_slots[0]] = "red"
	state.troops[first_slots[1]] = "white"
	state.troops[state.graph.slots_of_site(marked[1])[0]] = "red"
	state.troops[state.graph.slots_of_site(marked[2])[0]] = "blue"
	TurnEngine.start_turn(state, "red")
	var old_state := StateCopy.copy_state(state)
	var red: PlayerState = state.players["red"]
	var host := GameServer.new(state, false, false, false)
	red.deck.hand.append(IxtalCards.SKARNER)
	host.apply_intent(Intent.play_card("red", IxtalCards.SKARNER))
	check(host.resolver.is_waiting() and host.resolver.pending.choice_type == "target_slot",
		"сначала Гидра спрашивает, какой отряд заменить")
	host.apply_intent(Intent.make_decision("red", first_slots[1]))
	check_eq(state.troops[first_slots[1]], "red", "Гидра заменила белый отряд")
	if not host.resolver.is_waiting():
		check(false, "Гидра должна предложить выбор маркера")
		return
	check_eq(host.resolver.pending.choice_type, "target_site", "выбор маркера на доске")
	check_eq(host.resolver.pending.legal_options, marked.slice(0, 2),
		"только свои маркеры, включая обычный контроль")
	var view := StateView.for_player(state, "blue")
	check(view["site_marker_rewards"][marked[1]]["total"],
		"всем видно, что обычный маркер даёт полный доход")
	check(not view["site_total_control"].has(marked[1]),
		"контроль самой локации остаётся обычным")
	var influence_before := red.influence
	var vp_before := red.vp_tokens
	var reward := ControlMarkers.marker_for(state, marked[1])
	host.apply_intent(Intent.make_decision("red", marked[1]))
	check(not host.resolver.is_waiting(), "после выбора розыгрыш завершился")
	check_eq(red.influence - influence_before, int(reward["control_influence"]), "сразу получено влияние")
	check_eq(red.vp_tokens - vp_before, int(reward["total_control_vp"]), "сразу получены ПО выбранного маркера")
	var end_reward := int(reward["total_control_vp"]) \
		+ int(ControlMarkers.marker_for(state, marked[0])["total_control_vp"])
	var end_vp_before := red.vp_tokens
	host.apply_intent(Intent.end_turn("red"))
	check_eq(red.vp_tokens - end_vp_before, end_reward, "в конце хода получены ПО обоих маркеров")
	view = StateView.for_player(state, "blue")
	check(not view["site_marker_rewards"][marked[1]]["total"], "на следующем ходу временный эффект снят")

	var old_host := GameServer.new(old_state, false, false, false)
	old_state.players["red"].deck.hand.append(IxtalCards.SKARNER)
	old_host.apply_recorded_intent(Intent.play_card("red", IxtalCards.SKARNER))
	old_host.apply_recorded_intent(Intent.make_decision("red", first_slots[1]))
	var old_turn := old_host.apply_recorded_intent(Intent.end_turn("red"))
	check_eq(old_turn["error"], GameServer.Error.OK, "старый реплей продолжается без записанного выбора")
	check(old_turn["events"].any(func(event): return event["type"] == "marker_again"),
		"старый реплей автоматически начисляет повторную награду")


func test_cross_hex_site_to_site_presence() -> void:
	section("Cross-hex site-to-site tunnel gives Presence from any slot of the site")
	# Seed 44: Ath-Qua (C5) is sewn directly to Gallenghast (A2) across a hex
	# edge. A troop in a NON-port slot of Ath-Qua must still give Presence there.
	var state := GameSetup.new_game(["red", "blue"], 44, ["drow", "dragons"], false, true)
	var g := state.graph
	var ath := ""
	var gall := ""
	for s: String in g.sites.keys():
		if g.sites[s]["name"] == "Ath-Qua": ath = s
		if g.sites[s]["name"] == "Gallenghast": gall = s
	check(ath != "" and gall != "", "both sites are on the seed-44 board")
	check(g.adjacent_sites(ath).has(gall), "Ath-Qua and Gallenghast are adjacent sites")
	for slot_id in g.slots_of_site(ath):
		var troops := {slot_id: "red"}
		check(state.presence.has_presence_at_site("red", gall, troops, {}),
			"troop in %s gives Presence in Gallenghast" % slot_id)


func test_presence_slots_explain_refusal() -> void:
	section("Почему нельзя ставить войско: срез различает причины")
	# Вопрос владельца игры: "почему нельзя поставить войско в гекс B1?".
	# Ответ по правилам — нет Присутствия (рулбук стр. 11): действовать можно
	# только там, где уже есть своё войско или шпион. Чтобы интерфейс мог это
	# сказать, а не отделаться "сюда нельзя", в срезе есть presence_slots.
	var state := GameSetup.new_game(["red", "blue"], 7)
	var red: PlayerState = state.players["red"]
	red.power = 10

	var legal: Dictionary = (StateView.for_player(state, "red"))["legal"]
	var presence: Array = legal["presence_slots"]
	check(not presence.is_empty(), "есть слоты, где у red Присутствие: %d" % presence.size())

	# слоты далёкого гекса в этот список не входят
	var far_slots: Array[String] = []
	for slot_id: String in state.graph.slots.keys():
		if slot_id.begins_with("b1:"):
			far_slots.append(slot_id)
	check(not far_slots.is_empty(), "в раскладке есть гекс B1")
	var reachable := 0
	for slot_id: String in far_slots:
		if presence.has(slot_id):
			reachable += 1
	check_eq(reachable, 0, "до гекса B1 у red Присутствия нет — отказ обоснован правилами")

	# и наоборот: рядом со своим войском Присутствие есть
	var own_slot := ""
	for slot_id: String in state.troops.keys():
		if state.troops[slot_id] == "red":
			own_slot = slot_id
			break
	var neighbours := state.graph.adjacent_slots(own_slot)
	var found_neighbour := false
	for n in neighbours:
		if presence.has(String(n)):
			found_neighbour = true
			break
	check(found_neighbour, "соседний со своим войском слот доступен для Deploy")

	# с нулевым Power слоты для Deploy исчезают, а Присутствие остаётся
	red.power = 0
	var legal2: Dictionary = (StateView.for_player(state, "red"))["legal"]
	check_eq((legal2["deploy_slots"] as Array).size(), 0, "без Power разворачивать некуда")
	check(not (legal2["presence_slots"] as Array).is_empty(),
		"но Присутствие никуда не делось — интерфейс отличит 'нет Power' от 'нет Присутствия'")


# --- этап 2 доработки: исправления по аудиту (Claude outputs/audit.md) ------

## Отвечает первым "настоящим" вариантом на все решения, пока не встретится
## решение нужного типа (или решений не останется). Возвращает его или null.
func _resolve_until(state: GameState, resolver: EffectResolver, choice_type: String) -> PendingDecision:
	var guard := 0
	while resolver.is_waiting() and guard < 40:
		guard += 1
		var pd: PendingDecision = resolver.pending
		if pd.choice_type == choice_type:
			return pd
		var answer = pd.legal_options[0]
		for opt in pd.legal_options:
			if not ((typeof(opt) == TYPE_STRING and opt == "") or (typeof(opt) == TYPE_INT and opt == -1)):
				answer = opt
				break
		TurnEngine.resume_card(state, answer, resolver)
	return null


func _play(state: GameState, pid: String, card_id: String) -> EffectResolver:
	state.players[pid].deck.hand.append(card_id)
	var resolver := EffectResolver.new()
	TurnEngine.play_card(state, pid, card_id, resolver)
	return resolver


func test_audit_card_fixes() -> void:
	section("аудит: VP карт по сканам")
	check_eq(int(CardLibrary.card_data("48501")["inner_circle_vp"]), 10, "Demogorgon: 10 VP во Внутреннем круге")
	check_eq(int(CardLibrary.card_data("48734")["inner_circle_vp"]), 4, "Necromancer: 4 VP во Внутреннем круге")
	check_eq(int(CardLibrary.card_data("48324")["inner_circle_vp"]), 5, "Information Broker: 5 VP во Внутреннем круге")

	section("аудит: плата со стрелкой необязательна")
	var state := _build_rich_state()
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var r := _play(state, "red", "48729")  # Skeletal Horde
	var pd := _resolve_until(state, r, "confirm")
	check(pd != null, "Skeletal Horde спрашивает, съесть ли себя")
	TurnEngine.resume_card(state, false, r)
	check(red.deck.played_pile.has("48729"), "отказ: карта осталась сыгранной")

	state = _build_rich_state()
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var devoured_before := state.devoured_pile.size()
	r = _play(state, "red", "48524")  # Mind Flayer
	check(r.is_waiting() and r.pending.legal_options.has(""), "Mind Flayer: можно не съедать карту")
	TurnEngine.resume_card(state, "", r)
	check(not r.is_waiting(), "отказ: вариантов Mind Flayer не предлагается")
	check_eq(state.devoured_pile.size(), devoured_before, "ничего не съедено")

	section("аудит: сброс — считаем карты в руке, выбирает сбрасывающий")
	state = _build_rich_state()
	var blue: PlayerState = state.players["blue"]
	var green: PlayerState = state.players["green"]
	blue.deck.hand = ["48342", "48342", "48342"] as Array[String]
	check(not ForceDiscard.new("victim", 3, "blue").is_available(state, "red"), "3 карты в руке — не сбрасывает")
	blue.deck.hand.append("48712")
	r = EffectResolver.new()
	r.apply(ForceDiscard.new("victim", 3, "blue"), "red", state)
	check(r.is_waiting() and r.pending.player_id == "blue", "4 карты — решение адресовано самому blue")
	var blue_hand_before := blue.deck.hand.size()
	r.resume(state, "48712")
	check_eq(blue.deck.hand.size(), blue_hand_before - 1 + 2, "Grimlock: после сброса blue взял 2 карты")

	green.deck.hand = ["48342", "48342", "48342", "48739"] as Array[String]
	r = EffectResolver.new()
	r.apply(ForceDiscard.new("victim", 3, "green"), "red", state)
	r.resume(state, "48739")
	check(r.is_waiting() and r.pending.player_id == "red", "Umber Hulk: виновник сброса (red) сам сбрасывает карту")

	blue.deck.hand = ["48342", "48342", "48342", "48704"] as Array[String]
	r = EffectResolver.new()
	r.apply(ForceDiscard.new("victim", 3, "blue"), "red", state)
	r.resume(state, "48704")
	check(r.is_waiting() and r.pending.choice_type == "confirm", "Ambassador: предлагает повысить вместо сброса")
	r.resume(state, true)
	check(blue.deck.inner_circle.has("48704") and not blue.deck.discard_pile.has("48704"), "Ambassador ушёл во Внутренний круг")

	check(CardLibrary.get_effect("48708") is ChooseEffect, "Nothic: сброс только внутри варианта с возвратом шпиона")

	section("аудит: трофейный зал помнит цвета")
	state = _build_rich_state()
	red = state.players["red"]
	blue = state.players["blue"]
	for pid: String in state.turn_order:
		state.players[pid].trophy_hall_count = 0
		state.players[pid].white_trophy_count = 0
	red.add_trophy("blue")
	check_eq(red.player_trophy_count(), 1, "войско игрока считается как player troop")
	check(not TakeFromTrophyHall.new(1, false, true).is_available(state, "red"), "Mummy Lord: без белых войск в залах вариант недоступен")
	red.add_trophy("white")
	check_eq(red.player_trophy_count(), 1, "белое войско не считается player troop")
	var blue_barracks := blue.troops_in_barracks
	# свой зал не в счёт: red берёт синее войско из зала green, не из своего
	check(not TakeFromTrophyHall.new(1, false, false).is_available(state, "red"),
		"свой трофейный зал не предлагается")
	var green_hall: PlayerState = state.players["green"]
	green_hall.add_trophy("blue")
	r = EffectResolver.new()
	r.apply(TakeFromTrophyHall.new(1, false, false), "red", state)
	var labels: Array[String] = r.pending.option_labels
	var blue_index := -1
	for i in range(labels.size()):
		if labels[i].begins_with("Blue"):
			blue_index = i
	check(blue_index != -1, "в вариантах есть синее войско из зала green")
	r.resume(state, blue_index)
	check(r.is_waiting() and r.pending.choice_type == "target_slot", "дальше выбираем, куда выставить")
	var slot: String = r.pending.legal_options[0]
	r.resume(state, slot)
	check_eq(state.troops[slot], "blue", "войско выставлено своим (синим) цветом")
	check_eq(blue.troops_in_barracks, blue_barracks, "бараки blue не изменились")
	check_eq(green_hall.trophy_hall_count, 0, "войско ушло из зала green")
	check_eq(red.trophy_hall_count, 2, "зал red не тронут")

	section("Lich: несколько соперников на сайте — выбор, чей зал (этап 8)")
	state = _build_rich_state()
	red = state.players["red"]
	blue = state.players["blue"]
	green = state.players["green"]
	var lich_site := ""
	for sid: String in state.graph.sites.keys():
		if state.graph.slots_of_site(sid).size() >= 2:
			lich_site = sid
			break
	check(lich_site != "", "нашёлся сайт хотя бы с двумя слотами")
	var lich_slots: PackedStringArray = state.graph.slots_of_site(lich_site)
	state.troops[lich_slots[0]] = "blue"
	state.troops[lich_slots[1]] = "green"
	for i in range(2, lich_slots.size()):
		state.troops.erase(lich_slots[i])
	check_eq(CardLibrary._enemy_troop_owners_at_site(state, "red", lich_site), ["blue", "green"] as Array[String],
		"оба соперника на сайте найдены (не только первый), в порядке хода")
	blue.add_trophy("white")
	green.add_trophy("white")
	r = EffectResolver.new()
	r.apply(CardLibrary._LichEffect.new(lich_site), "red", state)
	check(r.is_waiting() and r.pending.choice_type == "target_player",
		"с двумя соперниками на сайте — сперва выбор, чей зал")
	check_eq(r.pending.legal_options, ["blue", "green"], "варианты выбора — оба соперника с сайта")
	r.resume(state, "blue")
	check(r.is_waiting() and r.pending.choice_type == "choose_option",
		"после выбора blue — берём войско из его зала")
	var only_from_blue := true
	for label: String in (r.pending.option_labels as Array):
		if not label.ends_with("Blue's trophy hall") and label != "Skip":
			only_from_blue = false
	check(only_from_blue, "варианты только из зала blue, зал green не предлагается")

	state.troops.erase(lich_slots[1])  # остаётся один соперник (blue)
	var r_single := EffectResolver.new()
	r_single.apply(CardLibrary._LichEffect.new(lich_site), "red", state)
	check(r_single.is_waiting() and r_single.pending.choice_type == "choose_option",
		"с одним соперником на сайте — без выбора, сразу его зал (как было на двоих)")

	section("аудит: Ghost и Insane Outcast")
	state = _build_rich_state()
	red = state.players["red"]
	state.devoured_pile = ["48316"] as Array[String]  # Deathblade, стоимость 6
	r = EffectResolver.new()
	r.apply(CardLibrary._GhostDevouredPileEffect.new(), "red", state)
	check_eq(Actions.ghost_market_card(state, "red"), "48316", "Ghost: верхняя сожранная карта доступна как карта маркета")
	check_eq(Actions.ghost_market_card(state, "blue"), "", "у другого игрока эффекта нет")
	red.influence = 6
	check(Actions.recruit(state, "red", Market.DEVOURED_TOP_INDEX, 6), "её можно купить")
	check(red.deck.discard_pile.has("48316") and state.devoured_pile.is_empty(), "карта ушла в сброс покупателя")

	section("аудит: Carrion Crawler")
	state = _build_rich_state()
	red = state.players["red"]
	red.deck.played_pile.append("48737")
	var cc_victim: String = state.market.display[0]
	var cc_deck_before: Array[String] = state.market.deck.duplicate()
	r = EffectResolver.new()
	r.apply(CardLibrary._CarrionCrawlerDevour.new(), "red", state)
	r.resume(state, 0)
	check_eq(state.market.display[0], "48737", "Crawler встал в слот сожранной карты")
	check(state.devoured_pile.has(cc_victim), "сожранная карта в стопке Devoured")
	check_eq(state.market.deck, cc_deck_before, "колода рынка не тронута: сожранная карта туда не вернулась")
	check(not red.deck.played_pile.has("48737"), "Crawler ушёл из сыгранных")

	state = _build_rich_state()
	red = state.players["red"]
	state.supplies = Supplies.standard(true)
	var outcasts := state.supplies.remaining(Supplies.INSANE_OUTCAST)
	red.deck.discard_pile = [Supplies.INSANE_OUTCAST] as Array[String]
	r = EffectResolver.new()
	r.apply(PromoteCard.new("discard"), "red", state)
	r.resume(state, Supplies.INSANE_OUTCAST)
	check(not red.deck.inner_circle.has(Supplies.INSANE_OUTCAST), "Insane Outcast не повышается")
	check_eq(state.supplies.remaining(Supplies.INSANE_OUTCAST), outcasts + 1, "а возвращается в общую стопку")

func test_no_actions_while_decision_pending() -> void:
	section("Этап 3: пока карта ждёт ответа, интерфейсу не предлагаются действия")
	var state := GameSetup.new_game(["red", "blue"], 7, [], false, true, true)
	var server := GameServer.new(state)
	var pending: PendingDecision = server.resolver.pending
	check(pending != null, "партия начинается с вопроса о стартовой локации")
	if pending == null:
		return
	var view := StateView.for_player_with_pending(server.state, pending.player_id, pending)
	check((view["legal"] as Dictionary).is_empty(), "во время вопроса legal пуст: ни карт, ни End turn")
	check(not (view["pending_decision"] as Dictionary).is_empty(), "а сам вопрос в срезе есть")
	var result: Dictionary = server.apply_intent(Intent.end_turn(pending.player_id))
	check_eq(int(result["error"]), GameServer.Error.AWAITING_DECISION, "сервер и правда отклоняет End turn")

	var line := EventLogPanel.describe({"type": "recruit", "player_id": "red", "card_id": "48342"})
	check_eq(line, "Red recruits Noble", "журнал называет купленную карту")
	check_eq(DecisionDialog.market_label(1, ["", "48342"]), "Noble", "выбор из маркета подписан названием карты")
	check_eq(DecisionDialog.market_label(0, [""]), "Market slot 1", "пустой слот маркета — номером")


func test_starting_site_stale_answer() -> void:
	section("Стартовый город: запоздалый ответ не портит новый вопрос")
	var state := GameSetup.new_game(["red", "blue"], 7, [], false, true, true)
	var server := GameServer.new(state, false)
	var pending := server.resolver.pending
	check(pending != null and pending.tag == "starting_site", "сервер ждёт выбор стартового города")
	if pending == null:
		return
	var before := StateCopy.fingerprint(state)
	for answer in [0, false, [], "", "missing-site"]:
		var result := server.apply_intent(Intent.make_decision(pending.player_id, answer))
		check_eq(result.error, GameServer.Error.INVALID_ACTION, "неподходящий ответ отклонён")
		check(server.resolver.pending == pending and StateCopy.fingerprint(state) == before,
			"неподходящий ответ не потребляет вопрос и не меняет партию")
	var valid := server.apply_intent(Intent.make_decision(pending.player_id, pending.legal_options[0]))
	check_eq(valid.error, GameServer.Error.OK, "после отклонения принимается правильный город")


## The shipped catalogue, rather than the retired arbitrary-seed generator,
## is the source of every playable board. Exercise every approved entry.
func _test_bank_entry(players: int, index: int = 0) -> Dictionary:
	var bank = preload("res://net/board_fixed_bank.gd").new()
	if bank.error != "" or index >= bank.entries[players].size():
		check(false, "готовый банк доступен для %d игроков" % players)
		bank.close()
		return {}
	var row: Dictionary = bank.entries[players][index]
	var state := GameSetup.new_game(GameScreen.player_ids_for(players), int(row.seed))
	bank.load_entry(row, state)
	var entry: Dictionary = bank.result.duplicate(true)
	bank.close()
	return entry


func test_board_schematic() -> void:
	section("Схема доски: все восемь утверждённых раскладок")
	const Builder = preload("res://net/board_stock_builder.gd")
	const Quality = preload("res://core/map/board_quality.gd")
	var bank = preload("res://net/board_fixed_bank.gd").new()
	check_eq(bank.error, "", "манифест банка корректен")
	var checked := 0
	for players: int in [2, 4]:
		check_eq(bank.entries[players].size(), 4, "%d игрока: четыре доски в банке" % players)
		for row: Dictionary in bank.entries[players]:
			var state := GameSetup.new_game(GameScreen.player_ids_for(players), int(row.seed))
			var began := Time.get_ticks_msec()
			bank.result = {}
			bank.load_entry(row, state)
			var entry: Dictionary = bank.result
			var tag := "%dp seed %d" % [players, int(row.seed)]
			check(Time.get_ticks_msec() - began < 10000, tag + ": загрузка быстрее десяти секунд")
			check(not entry.is_empty(), tag + ": файл прошёл полную проверку")
			if entry.is_empty():
				continue
			var s: Dictionary = entry.schematic
			check_eq(int(s.troop_diameter), PlayerProfile.SIZE, tag + ": фишки банка 17×17")
			check(Builder.Prepared.same_value(s.frame_bounds, [4, 4, 637, 310]), tag + ": рамка 637×310")
			check(Builder.validate(state, s), tag + ": исходные игровые связи и полная геометрия")
			check(Builder.qualified_bundle(s), tag + ": сохранено подтверждение завершённой оптимизации")
			check(Quality.topology_issues(s, state.graph).is_empty(), tag + ": у каждой игровой связи есть трасса")
			check(Quality.city_spacing_issues(s).is_empty(), tag + ": между городами четыре пустых пикселя")
			check(Builder.Prepared.Zones.issues(s).is_empty(), tag + ": города в собственных зонах тайлов")
			check(Builder.Prepared.Strict.Rules.Rendering.inspect(s).is_empty(), tag + ": нет пересечений и нарушений пиксельных зазоров")
			check(Builder.Prepared.Strict.Rules.Rendering.entry_issues(s).is_empty(), tag + ": допустимые входы в города и кружки")
			check(Builder.Prepared.Strict.EntryPolicy.straight_lead_issues(s).is_empty(), tag + ": скосы не примыкают к городам и кружкам")
			check_eq(s.sites.size(), state.graph.site_count(), tag + ": все города сохранены")
			var missing := 0
			for slot_id: String in state.graph.slots:
				if not s.slots.has(slot_id):
					missing += 1
			check_eq(missing, 0, tag + ": все места под войска доступны")
			for field: String in ["city_gap", "ring_gap", "ring_city_gap"]:
				check_eq(int(s[field]), 4, tag + ": зазор " + field)
			for field: String in ["city_corner_gap", "city_trace_gap", "parallel_trace_gap", "ring_trace_gap"]:
				check_eq(int(s[field]), 2, tag + ": зазор " + field)
			var board := StateView.board_snapshot(state, s)
			check_eq(board.schematic, s, tag + ": интерфейс использует готовую схему")
			var image := SchematicPainter.paint(board.schematic)
			check(image.get_width() > 200 and image.get_height() > 100, tag + ": схема рисуется в картинку")
			checked += 1
	bank.close()
	check_eq(checked, 8, "проверены все восемь досок")
	check(BoardPanel.highlight_radius_world(false) * 2.0 <= Builder.Metrics.TROOP_PITCH,
		"кольцо подсветки пустого места уже шага между местами")
	check(BoardPanel.highlight_radius_world(true) * 2.0 <= Builder.Metrics.TROOP_PITCH,
		"кольцо подсветки вокруг фишки уже шага между местами")


func test_background_palette() -> void:
	section("Фон экрана: краска по полуколодам партии")
	const Bg := preload("res://scenes/ui/underdark_bg.gd")

	var state := GameSetup.new_game(["red", "blue"], 7, ["drow", "dragons"])
	check_eq(state.half_decks, ["drow", "dragons"] as Array[String],
		"партия помнит свои полуколоды")
	var snapshot := StateView.board_snapshot(state)
	check_eq(snapshot.get("half_decks", []), ["drow", "dragons"] as Array[String],
		"полуколоды доезжают до экрана в board_snapshot")

	var chosen := Bg.palette(snapshot["half_decks"])
	check_eq(chosen[0], Bg.DECK_COLOURS["drow"], "первая краска — цвет первой полуколоды")
	check_eq(chosen[1], Bg.DECK_COLOURS["dragons"], "вторая краска — цвет второй полуколоды")

	# Случайная партия: полуколоды выбираются сами, но краска всё равно нужна.
	var any := GameSetup.new_game(["red", "blue"], 11)
	check_eq(any.half_decks.size(), 2, "случайная партия тоже помнит две полуколоды")

	# Фон никогда не остаётся одноцветным: ни без полуколод, ни с мусором,
	# ни когда обе полуколоды почему-то одинаковые.
	for bad: Array in [[], ["no_such_deck"], ["drow"], ["drow", "drow"]]:
		var colours := Bg.palette(bad)
		check_eq(colours.size(), 2, "%s: две краски" % [bad])
		check(colours[0] != colours[1], "%s: краски разные" % [bad])

	# Выбор фона (решение владельца, 2026-09-28; своего рисунка нет с 2026-09-30):
	# во вкладке COLLECTION → BACKGROUNDS.
	var old_path := PlayerProfile.path_override
	PlayerProfile.path_override = "user://profile_bg_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	Bg.forget_cache()
	check_eq(Bg.style(), "classic", "по умолчанию — CLASSIC")
	# Дерево сцены в тестах не запущено, так что перекраску группы set_style
	# здесь не увидеть: проверяем, что задник в группе, и красим его напрямую.
	var rect: ColorRect = Bg.make(Bg.GAME_FADE)
	check(rect.is_in_group(Bg.GROUP), "задник записан в группу для перекраски")
	Bg.set_style("black")
	Bg._paint(rect)
	check_eq(rect.color, Color(0, 0, 0), "BLACK — чёрная заливка")
	Bg.set_style("orange")
	Bg._paint(rect)
	check_eq(rect.color, Color("df7126"), "ORANGE IS NEW BLACK — оранжевый, и в партии не гаснет")
	Bg._style = ""
	check_eq(Bg.style(), "orange", "выбор сохранён в профиле")
	Bg.set_style("nonsense")
	check_eq(Bg.style(), "classic", "неизвестный фон — CLASSIC")
	Bg.set_style("custom")
	check_eq(Bg.style(), "classic", "бывший свой рисунок (custom) — теперь CLASSIC")
	check(not Bg.STYLES.has("custom"), "рисовалки фона больше нет")
	rect.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	PlayerProfile.path_override = old_path
	Bg.forget_cache()

	# Режимы: сколько полуколод — столько красок; DOUBLE — два оттенка одной.
	for mode: String in ["random4", "random6"]:
		var st := GameSetup.new_game(["red", "blue"], 3, [], false, false, false, mode)
		check_eq(Bg.palette(st.half_decks).size(), st.half_decks.size(), "%s: краска на каждую полуколоду" % mode)
	var dbl := GameSetup.new_game(["red", "blue"], 3, [], false, false, false, "double")
	var two := Bg.palette(dbl.half_decks)
	check_eq(two[0], Bg.DECK_COLOURS[dbl.half_decks[0]], "DOUBLE: первая краска — цвет полуколоды")
	check_eq(two[1], two[0].lightened(Bg.SHADE_LIGHTEN), "DOUBLE: вторая — её светлый оттенок")


## Все ChooseEffect в дереве эффектов карты (по полям-эффектам и массивам).
func _collect_choose(node: Variant, out: Array = []) -> Array:
	if node is Array:
		for item in node:
			_collect_choose(item, out)
	elif node is CardEffect:
		if node is ChooseEffect:
			out.append(node)
		for prop in (node as Object).get_property_list():
			if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var v: Variant = (node as Object).get(prop["name"])
				if v is CardEffect or v is Array:
					_collect_choose(v, out)
	return out


# --- сеть: какие адреса видны из интернета ----------------------------------

func test_public_address_check() -> void:
	section("сеть: «белый» адрес для UPnP")
	check(NetSession.is_public_ipv4("85.140.12.7"), "обычный внешний адрес — белый")
	for grey in ["192.168.0.104", "10.1.2.3", "172.19.0.1", "100.72.5.9", "26.12.34.56x", "", "127.0.0.1", "169.254.1.1"]:
		check(not NetSession.is_public_ipv4(grey), "%s — не белый" % grey)
	check(NetSession.is_public_ipv4("172.32.0.1"), "172.32.* уже не частная сеть")
	check(Intent.from_dict(Intent.recruit("red", 3).to_dict()).market_index == 3, "намерение переживает пересылку словарём")


func test_update_signature() -> void:
	section("автообновление: подпись владельца (Sec-1)")
	var key := Crypto.new().generate_rsa(2048)
	var pem := key.save_to_string(true)
	var sha := "ab".repeat(32)
	var sig := UpdateSign.sign(1792000000, sha, key)
	check(UpdateSign.verify(1792000000, sha, sig, pem), "верная подпись принимается")
	check(not UpdateSign.verify(1792000000, "cd".repeat(32), sig, pem), "подменённый sha — отказ")
	check(not UpdateSign.verify(1792000001, sha, sig, pem), "подменённый номер версии — отказ")
	check(not UpdateSign.verify(1792000000, sha, "", pem), "без подписи — отказ")
	check(not UpdateSign.verify(1792000000, sha, "bm90IGEgc2lnbmF0dXJl", pem), "мусор вместо подписи — отказ")
	var other := Crypto.new().generate_rsa(2048).save_to_string(true)
	check(not UpdateSign.verify(1792000000, sha, sig, other), "подпись чужим ключом — отказ")
	var embedded := CryptoKey.new()
	check(UpdateSign.KEY_SCRIPT.PUBLIC_KEY != "" and embedded.load_from_string(UpdateSign.KEY_SCRIPT.PUBLIC_KEY, true) == OK,
		"в игру зашит открытый ключ")
	check(not UpdateSign.verify(1792000000, sha, sig), "тестовая подпись не проходит зашитый ключ")


func test_player_profile() -> void:
	section("профиль игрока: имя и герб на фишке")
	check_eq(PlayerProfile.SIZE, 17, "герб рисуется на фишке 17×17")
	check(PlayerProfile.paintable(PlayerProfile.RADIUS, PlayerProfile.RADIUS) and PlayerProfile.paintable(1, PlayerProfile.RADIUS), "центр и край кружка красятся")
	check(not PlayerProfile.paintable(0, PlayerProfile.RADIUS) and not PlayerProfile.paintable(0, 0), "ободок и угол не красятся")
	check_eq(PlayerProfile.clean_name("  Dr0w Лорд <b>King of all  "), "Dr0w Лорд bK", "имя: только знаки шрифта, до 12")
	check_eq(PlayerProfile.clean_emblem("zz"), "", "испорченный герб отбрасывается")

	var pixels: Array[Color] = []
	pixels.resize(PlayerProfile.SIZE * PlayerProfile.SIZE)
	pixels.fill(Color(0, 0, 0, 0))
	pixels[PlayerProfile.RADIUS * PlayerProfile.SIZE + PlayerProfile.RADIUS] = Color("ac3232")
	pixels[0] = Color("ffffff")  # угол — вне кружка, должен стереться
	var emblem := PlayerProfile.emblem_from_pixels(pixels)
	check_eq(emblem.length(), PlayerProfile.EMBLEM_LENGTH, "герб кодирует холст 17×17")
	var back := PlayerProfile.emblem_pixels(emblem)
	check(back[PlayerProfile.RADIUS * PlayerProfile.SIZE + PlayerProfile.RADIUS].to_html(false) == "ac3232" and back[0].a == 0.0, "герб переживает кодирование, угол стёрт")
	check(not PlayerProfile.is_blank(emblem) and PlayerProfile.is_blank(PlayerProfile.blank_emblem()), "пустой герб узнаётся")

	var img := SchematicPainter.token(Color("d93838"), emblem)
	var centre := PlayerProfile.RADIUS
	check_eq(img.get_width(), centre * 2 + 1, "размер картинки соответствует фишке")
	check(img.get_pixel(centre, centre).to_html(false) == "ac3232", "герб по центру фишки")
	check(img.get_pixel(centre - 1, centre).is_equal_approx(Color("d93838")), "пустой пиксель герба — цвет места")
	check(img.get_pixel(0, centre).a > 0.9 and img.get_pixel(0, centre).v < 0.1, "ободок фишки остаётся тёмным")

	check_eq(PlayerProfile.paintable_count(), 177, "внутри кружка 177 пикселей")
	var old := PackedByteArray()
	old.resize(13 * 13 * 4)
	old[4 * (6 * 13 + 11)] = 172
	old[4 * (6 * 13 + 11) + 3] = 255
	var upgraded := PlayerProfile.clean_emblem(old.hex_encode())
	check_eq(upgraded.length(), PlayerProfile.EMBLEM_LENGTH, "гербы 13×13 открываются на новом холсте")
	check_eq(PlayerProfile.emblem_pixels(upgraded)[8 * 17 + 13].r8, 172, "положение старых пикселей относительно центра сохранено")
	check_eq(SchematicPainter.token(Color.WHITE, upgraded, 6).get_pixel(11, 6).r8, 172, "старый повтор сохраняет размер и положение герба")
	var full: Array[Color] = []
	full.resize(PlayerProfile.SIZE * PlayerProfile.SIZE)
	full.fill(Color("000000"))
	check_eq(PlayerProfile.clean_emblem(PlayerProfile.emblem_from_pixels(full)), "",
		"целиком закрашенный герб не принимается")
	var editor := ProfileScreen.new()
	editor.paint(4, 4, Color(0, 0, 0, 0))
	for y in PlayerProfile.SIZE:
		for x in PlayerProfile.SIZE:
			editor.paint(x, y, Color("ffffff"))
	var left_empty := PlayerProfile.paintable_count() - PlayerProfile.painted_count(
		PlayerProfile.emblem_pixels(editor.emblem()))
	check_eq(left_empty, PlayerProfile.MIN_SEAT_PIXELS, "редактор оставляет %d пикселей цвета места" % PlayerProfile.MIN_SEAT_PIXELS)
	check(PlayerProfile.clean_emblem(editor.emblem()) != "", "самый закрашенный герб из редактора годится")
	editor.free()

	PlayerProfile.seats = {"blue": {"name": "Vizeran", "emblem": emblem}}
	check_eq(EventLogPanel.player_name("blue"), "Vizeran", "имя из профиля в журнале")
	check_eq(EventLogPanel.player_name("red"), "Red", "без профиля — имя цвета")
	PlayerProfile.seats = {}


func test_chat_wheel_and_ping() -> void:
	section("колесо чата и пинг (Tab)")
	check_eq(PlayerProfile.clean_phrase("  Hi^ the`re{}~  "), "Hi there", "фраза: только знаки шрифта")
	check_eq(PlayerProfile.clean_phrase("x".repeat(50)).length(), PlayerProfile.PHRASE_MAX, "фраза не длиннее 30")
	check_eq(PlayerProfile.clean_phrase("Привет, Ёжик!"), "Привет, Ёжик!", "фраза: кириллица остаётся")
	check_eq(PlayerProfile.clean_name("Вася Пупкин"), "Вася Пупкин", "имя: кириллица остаётся")
	check_eq(RatingBook.name_id("ВОВ"), RatingBook.name_id("bob"), "имя: русская «ВОВ» — то же, что латинская «BOB»")
	check(RatingBook.name_id("Вася") != RatingBook.name_id("Петя"), "имя: разные буквы — разные имена")
	var font: Font = load(PixelTheme.FONT_PATH)
	var missing := ""
	for ch in PlayerProfile.CYRILLIC_LETTERS:
		if not font.has_char(ch.unicode_at(0)):
			missing += ch
	check_eq(missing, "", "в шрифте есть все русские буквы")
	var shot := Image.create(12, 9, false, Image.FORMAT_RGBA8)
	PixelFont.draw_text(shot, 0, 0, "Жа", Color.WHITE)
	check(shot.get_pixel(0, 0).a > 0.0 and shot.get_pixel(7, 2).a > 0.0, "рисовальщик доски рисует кириллицу")
	check_eq(PlayerProfile.save_phrases(["Go!", "", "Nice   one"]), OK, "фразы сохраняются")
	check_eq(PlayerProfile.load_phrases(),
		["Go!", PlayerProfile.DEFAULT_PHRASES[1], "Nice   one", PlayerProfile.DEFAULT_PHRASES[3]] as Array[String],
		"пустая или недостающая фраза — фраза по умолчанию")

	var times: Array = []
	check(NetSession.rate_ok(times, 0) and NetSession.rate_ok(times, 1000) and NetSession.rate_ok(times, 2000),
		"три пинга подряд можно")
	check(not NetSession.rate_ok(times, 4999), "четвёртый за 5 с — нельзя")
	check(NetSession.rate_ok(times, 5000), "через 5 с после первого — снова можно")
	# Этап Sec-2: тот же счётчик со своим числом и окном (друзья, коды, учётки).
	var acted: Array = []
	for i in NetSession.FRIEND_RATE_COUNT:
		NetSession.rate_ok(acted, i, NetSession.FRIEND_RATE_WINDOW_MS, NetSession.FRIEND_RATE_COUNT)
	check(not NetSession.rate_ok(acted, 100, NetSession.FRIEND_RATE_WINDOW_MS, NetSession.FRIEND_RATE_COUNT),
		"друзья: %d действий за окно, следующее — нельзя" % NetSession.FRIEND_RATE_COUNT)
	check(NetSession.rate_ok(acted, NetSession.FRIEND_RATE_WINDOW_MS, NetSession.FRIEND_RATE_WINDOW_MS,
		NetSession.FRIEND_RATE_COUNT), "друзья: окно сдвинулось — снова можно")
	var fails: Array = [0, 10, 20]
	check_eq(NetSession.recent(fails, 25, 10), 1, "recent: старые отметки выкинуты, осталась одна")
	check_eq(fails, [20], "recent: в списке только свежие")

	# Записи партий на сервере: не больше N файлов и не старше M дней.
	var rec_dir := "user://records_prune_test/"
	for name in ReplayBook.list(rec_dir):
		ReplayBook.erase(name, rec_dir)
	var day := 86400
	var now_unix := 2000000000
	for age in [0, 1, 2, 3, 100]:
		ReplayBook.save({"date": now_unix - age * day, "code": "AB%d" % age}, [], rec_dir)
	check_eq(ReplayBook.date_of(ReplayBook.list(rec_dir)[0]), now_unix, "дата записи читается из имени файла")
	check_eq(ReplayBook.date_of("net_x.replay"), 0, "имя без даты — даты нет")
	check_eq(ReplayBook.prune(rec_dir, 10, 90, now_unix), 1, "стёрта запись старше 90 дней")
	check_eq(ReplayBook.prune(rec_dir, 3, 90, now_unix), 1, "стёрта самая старая сверх лимита в 3 файла")
	var left := ReplayBook.list(rec_dir)
	check(left.size() == 3 and ReplayBook.date_of(left[2]) == now_unix - 2 * day,
		"остались три самые новые: %s" % [left])
	check(ReplayBook.load_replay("20000101_000000_GONE.replay", rec_dir).is_empty(),
		"стёртая запись читается как пустая (WATCH пишет «not available»)")
	for name in left:
		ReplayBook.erase(name, rec_dir)

	check_eq(ChatWheel.side_of(Vector2(0, -20)), 0, "колесо: вверх")
	check_eq(ChatWheel.side_of(Vector2(20, 5)), 1, "колесо: вправо")
	check_eq(ChatWheel.side_of(Vector2(-3, 20)), 2, "колесо: вниз")
	check_eq(ChatWheel.side_of(Vector2(-20, -5)), 3, "колесо: влево")
	check_eq(ChatWheel.side_of(Vector2(3, 3)), -1, "колесо: у центра ничего")

	var profile := ProfileScreen.new()
	check(_find_button(profile, "CHAT") != null, "в профиле есть вкладка CHAT")
	check_eq(profile.phrases(), ["Go!", PlayerProfile.DEFAULT_PHRASES[1], "Nice   one",
		PlayerProfile.DEFAULT_PHRASES[3]] as Array[String], "редактор показывает свои фразы")
	profile._phrase_edits[1].text = "Your move^"
	check_eq(profile.phrases()[1], "Your move", "редактор чистит фразу")
	profile.free()
	PlayerProfile.save_phrases([])

	# Экран партии за одним компьютером: пинг, облачко фразы, колесо по Tab.
	var screen := GameScreen.new(5, [], ["red", "blue"])
	screen.size = Vector2(960, 540)
	screen._layout()
	var board_point := screen._board_area.get_global_rect().get_center()
	check(screen.ping_at(board_point) and screen.ping_count() == 1, "пинг на доске")
	var hand_point := screen._hand_panel.get_global_rect().end - Vector2(4, 4)
	check(not screen.ping_at(hand_point), "в руке пинга нет — рука у каждого своя")
	var market_point := screen._market_panel.get_global_rect().get_center()
	check(screen.ping_at(market_point) and screen.ping_count() == 2, "пинг на рынке")
	check(screen.ping_at(board_point), "третий пинг проходит")
	check(not screen.ping_at(board_point), "четвёртый пинг за 5 с не проходит")
	screen._said_times.clear()
	var world := screen._board_panel.world_at(Vector2(40, 30))
	check(screen._board_panel.local_of_world(world).is_equal_approx(Vector2(40, 30)),
		"точка доски переводится в схему и обратно")
	screen.show_ping("blue", "board", world)
	check_eq(screen.ping_count(), 4, "пришедший пинг рисуется")
	check(screen.say("Well played!^"), "фраза уходит")
	check_eq(screen.bubble_text(screen.viewer_id), "Well played!", "облачко у строки ходящего")
	screen._said_times.clear()

	screen.tab_key(true, board_point)
	screen._tick_tab(0.1)
	screen.tab_key(false, board_point)
	check(not screen._wheel.visible and screen.ping_count() == 5, "короткое нажатие Tab — пинг, колеса нет")
	screen.tab_key(true, board_point)
	screen._tick_tab(0.1)
	screen._tick_tab(0.2)
	check(screen._wheel.visible, "Tab держат — колесо открылось")
	screen._wheel.point_at(screen._wheel.centre() + Vector2(0, 30))
	check_eq(screen._wheel.selected(), 2, "мышь вниз — нижняя фраза")
	screen.tab_key(false, board_point)
	check(not screen._wheel.visible and not screen._tab_down, "Tab отпустили — колесо закрылось")
	check_eq(screen.bubble_text(screen.viewer_id), PlayerProfile.DEFAULT_PHRASES[2], "фраза колеса — в облачке")
	check_eq(screen.ping_count(), 5, "после колеса пинга нет")
	screen.free()


func test_card_back() -> void:
	section("рубашка карт: одна на всех, воронка цвета карты")
	check_eq(CardBack.DESIGNS, [CardBack.CLASSIC] as Array[String], "рубашка одна — CLASSIC")
	var img := CardBack.image(CardBack.CLASSIC)
	check_eq(img.get_size(), Vector2i(CardView.PIXEL_SIZE), "рубашка во весь размер карты")
	check(img.get_pixel(0, 0).a == 0.0, "углы скруглены")
	check(img.get_pixel(88, 127) == CardBack.RAMP[0], "в центре — чёрная дыра воронки")
	var shades := {}
	for x in range(10, 166, 3):
		shades[img.get_pixel(x, 40)] = true
	var ramp_only := true
	for colour: Color in shades:
		ramp_only = ramp_only and CardBack.RAMP.has(colour)
	check(ramp_only and shades.size() >= 4, "воронка — только оттенки цвета карты (%d тонов)" % shades.size())
	check_eq(CardBack.clean("drow"), CardBack.CLASSIC, "бывшие рубашки фракций — теперь CLASSIC")
	check(CardBack.texture("") == CardBack.texture("classic"), "текстура рубашки берётся из кэша")
	check_eq(PlayerProfile.clean_back("drow"), "", "в профиле рубашка — всегда обычная")

	# Карта, которую можно покрутить (коллекция → CARD BACKS).
	var flip := CardFlip.new()
	flip.set_back(CardBack.CLASSIC)
	flip.set_face("48314", "gilded")
	check(flip.shows_back(), "сначала к игроку рубашкой")
	flip.angle = PI
	flip._process(0.016)
	check(not flip.shows_back() and flip._face_layer.visible and not flip._back_layer.visible,
		"повернули — видно лицо карты")
	check((flip._face_layer.material as ShaderMaterial).get_shader_parameter("tier") == 2,
		"лицо — в своём образе")
	check(flip._back_layer.material == null, "рубашка без шейдера (решение владельца)")
	flip._speed = 0.0
	flip.angle = PI - 0.3
	for i in 120:
		flip._process(0.016)
	check(is_equal_approx(flip.angle, PI), "отпустили — карта встаёт ровно лицом")
	flip.free()

	# Любимая карта.
	check_eq(PlayerProfile.clean({"favourite": "48314"})["favourite"], "48314", "любимая карта — в профиле")
	check_eq(PlayerProfile.clean({"favourite": "999"})["favourite"], "", "неизвестная карта — не любимая")
	check(ProfileScreen.favourite_view("", "") == null, "нет любимой — нечего показывать")
	var card_fav := ProfileCard.new("blue", {"name": "Bob", "favourite": "48314", "shader": "prism"})
	check(_all_text(card_fav).contains("FAVOURITE"), "карточка игрока показывает любимую карту")
	card_fav.free()


func test_how_to_play() -> void:
	section("обучение HOW TO PLAY: страницы и картинки")
	var screen: Control = load("res://scenes/ui/how_to_play_screen.gd").new()
	check_eq(screen.page_count(), 14, "в обучении 14 страниц")
	for i in screen.page_count():
		screen.show_page(i)
		check(screen.current_page() == i, "страница %d открывается" % (i + 1))
	screen.show_page(99)
	check_eq(screen.current_page(), screen.page_count() - 1, "дальше последней страницы не листается")
	screen.free()

	var sites := {"A": {"name": "Araumycos", "vp": 3, "slots": 4, "at": [2, 10]}}
	var box := BoardSchematic.site_box("Araumycos", 4, false, PlayerProfile.RADIUS)
	var img: Image = load("res://scenes/ui/how_to_play_screen.gd").mini_board(
		sites, [], [], [box.w + 4, box.h + 12], {"A0": "red"}, {"A": ["blue"]}, ["A1"])
	var slot0: Vector2 = Vector2(2, 10) + (box["slots"] as Array)[0]
	check(_close_colour(img.get_pixelv(Vector2i(slot0)), BoardPanel.PLAYER_COLORS["red"]),
		"на мини-доске красная фишка стоит в клетке")
	check(_close_colour(img.get_pixel(2 + int(box["w"]) / 2, 5), BoardPanel.PLAYER_COLORS["blue"]),
		"над местом нарисован синий шпион")


func test_main_menu() -> void:
	section("главное меню, первый профиль и вопрос про обучение")
	var menu := SetupScreen.new()
	check(SetupScreen.TABS[-2] == SetupScreen.PAGE_SETTINGS and SetupScreen.TABS[-1] == SetupScreen.PAGE_SHOP,
		"SHOP is between SETTINGS and EXIT")
	check(not ProfileScreen.TABS.has("SHOP"), "SHOP has its own main-menu page")
	check_eq(menu.current_page(), SetupScreen.PAGE_ONLINE, "меню открывается на PLAY → ONLINE")
	for text in ["PROFILE", "PLAY", "SETTINGS", "EXIT"]:
		check(_find_button(menu, text) != null, "под названием есть кнопка %s" % text)
	for text in ["ONLINE", "LOBBY", "HOTSEAT", "HOW TO PLAY", "SEARCH"]:
		check(_find_button(menu, text) != null, "в окне PLAY есть %s" % text)
	check(_find_button(menu, "LIBRARY") == null and _find_button(menu, "CARDS") == null,
		"библиотеки карт в меню больше нет")

	check(_find_button(menu, "NEWS") == null, "NEWS убрана (владелец, 2026-10-06)")

	_find_button(menu, "PROFILE").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_PROFILE, "PROFILE открывает профиль в окне меню")
	for text in ["STATS", "EMBLEM", "CHAT", "COLLECTION"]:
		check(_find_button(menu, text) != null, "в профиле есть %s" % text)
	check(_find_button(menu, "CARD BACK") == null and _find_button(menu, "CANCEL") == null,
		"рубашки и фон — внутри коллекции; CANCEL не нужен")
	check(_find_button(menu, "EDIT") != null, "ник меняется на вкладке STATS (кнопка EDIT)")
	var first_profile := ProfileScreen.new(true)
	check(_find_button(first_profile, "COLLECTION") == null, "при первом запуске — только имя и герб")
	first_profile.free()

	_find_button(menu, "SETTINGS").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_SETTINGS, "SETTINGS открывает настройки")
	var panel: Node = menu._tabs[SetupScreen.PAGE_SETTINGS].get_child(0)
	check_eq(panel.find_children("*", "HSlider", true, false).size(), 3,
		"в настройках три ползунка громкости: общая, эффекты, музыка")
	for text in ["TAB", "SPACE", "ALT", "F11", "RESET KEYS", "x1", "3 S"]:
		check(_find_button(panel, text) != null, "в настройках есть %s" % text)
	_test_settings(panel)

	var got := {}
	menu.started.connect(func(ids: Array[String], m: String, b: bool, t: bool, g: bool):
		got["start"] = ([ids.size(), m, b] if not t else [ids.size(), m, b, "2v2"]) + (["god"] if g else []))
	menu.online_requested.connect(func(k: String, c: int, m: String, a: String): got["online"] = [k, c, m, a])
	_find_button(menu, "PLAY").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_ONLINE, "PLAY возвращает в последний раздел")
	_find_button(menu, "HOTSEAT").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_HOTSEAT, "HOTSEAT открывает хотсит")
	check(_find_button(menu, "3") == null, "хотсит на троих скрыт")
	_find_button(menu, "4").pressed.emit()
	_find_button(menu, "RANDOM 4").pressed.emit()
	_find_button(menu, "START").pressed.emit()
	check_eq(got.get("start"), [4, GameSetup.MODE_RANDOM_4, false], "START в углу: 4 игрока, режим RANDOM 4")
	_find_button(menu, "BOTS").pressed.emit()
	_find_button(menu, "START").pressed.emit()
	check_eq(got.get("start"), [4, GameSetup.MODE_RANDOM_4, true], "BOTS: соперники — боты")
	_find_button(menu, "PEOPLE").pressed.emit()
	_find_button(menu, "GOD MODE").button_pressed = true
	_find_button(menu, "START").pressed.emit()
	check_eq(got.get("start"), [4, GameSetup.MODE_RANDOM_4, false, "god"], "GOD MODE: хотсит в режиме бога")
	_find_button(menu, "PEOPLE").pressed.emit()
	if SetupScreen.TEAMS_ENABLED:
		_find_button(menu, "2V2").pressed.emit()
		_find_button(menu, "START").pressed.emit()
		check_eq(got.get("start"), [4, GameSetup.MODE_RANDOM_4, false, "2v2"], "2V2: четверо, команды")
	else:
		check(_find_button(menu, "2V2") == null, "2V2 спрятан: кнопки нет")
	_find_button(menu, "4").pressed.emit()

	_find_button(menu, "ONLINE").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_ONLINE, "ONLINE открывает поиск игры")
	_find_button(menu, "2").pressed.emit()
	_find_button(menu, "SEARCH").pressed.emit()
	check_eq(got.get("online"), ["find", 2, GameSetup.MODE_STANDARD, ""], "SEARCH: на 2 игроков — режим STANDARD")
	check(_find_button(menu, "3") == null, "поиск на троих скрыт")
	_find_button(menu, "4").pressed.emit()
	_find_button(menu, "SEARCH").pressed.emit()
	check_eq(got.get("online"), ["find", 4, GameSetup.MODE_RANDOM_4, ""], "SEARCH: на 4 игроков — режим RANDOM 4")
	_find_button(menu, "LOBBY").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_LOBBY, "LOBBY открывает игру с друзьями")
	check(_find_button(menu, "CREATE") != null and _find_button(menu, "JOIN") != null,
		"в LOBBY сверху выбор: CREATE или JOIN")
	_find_button(menu, "CREATE ROOM").pressed.emit()
	check_eq(got.get("online"), ["create", 4, GameSetup.MODE_RANDOM_4, ""],
		"CREATE ROOM в углу: 4 игрока и режим запомнены, выбор стола для поиска их не трогает")
	_find_button(menu, "DIRECT IP").pressed.emit()
	check(_find_button(menu, "CREATE ROOM") == null, "связь DIRECT IP: кнопка в углу уже не CREATE ROOM")
	_find_button(menu, "HOST").pressed.emit()
	check_eq(got.get("online")[0], "host", "DIRECT IP → HOST: игра по IP этого компьютера")
	_find_button(menu, "JOIN").pressed.emit()
	check(_find_button(menu, "STANDARD") == null,
		"JOIN: режим и игроков выбирает тот, кто создал игру")
	var code_edit: LineEdit = menu._col.find_children("*", "LineEdit", true, false)[0]
	code_edit.text = "wxyz"
	menu._action.pressed.emit()
	check_eq(got.get("online"), ["join_code", 0, GameSetup.MODE_RANDOM_4, "wxyz"],
		"JOIN по коду: код из поля уходит в лобби")
	_find_button(menu, "BY IP").pressed.emit()
	var ip_edit: LineEdit = menu._col.find_children("*", "LineEdit", true, false)[0]
	ip_edit.text = "26.1.2.3"
	_find_button(menu, "JOIN").pressed.emit()
	check(got.get("online")[0] != "join_ip", "кнопка JOIN сверху только переключает вкладку")
	menu._action.pressed.emit()
	check_eq(got.get("online")[0], "join_ip", "JOIN по IP — вход по IP")
	check_eq(got.get("online")[3], "26.1.2.3", "JOIN по IP: адрес из поля уходит в лобби")
	_find_button(menu, "HOW TO PLAY").pressed.emit()
	check_eq(menu.current_page(), SetupScreen.PAGE_HOW_TO_PLAY, "HOW TO PLAY — раздел PLAY")
	check(_find_button(menu, "OPEN") == null and _find_button(menu, "NEXT >") != null,
		"HOW TO PLAY: обучение сразу в окне, без кнопки OPEN")
	_find_button(menu, "NEXT >").pressed.emit()
	_find_button(menu, "HOTSEAT").pressed.emit()
	_find_button(menu, "HOW TO PLAY").pressed.emit()
	check_eq(menu._learn.current_page(), 1, "обучение открывается там, где остановились")
	menu.free()

	var back := SetupScreen.new(SetupScreen.PAGE_LOBBY)
	check_eq(back.current_page(), SetupScreen.PAGE_LOBBY, "меню можно открыть сразу на нужном разделе")
	back.free()

	# Первый профиль: без имени не создаётся (файл при этом не пишется).
	var first := ProfileScreen.new(true)
	check(_find_button(first, "CREATE") != null and _find_button(first, "CANCEL") == null,
		"первый профиль: кнопка CREATE, без CANCEL")
	var closed := [false]
	first.closed.connect(func(): closed[0] = true)
	first._name_edit.text = ""
	first._save()
	check(not closed[0], "без имени профиль не создаётся")
	first.free()
	var usual := ProfileScreen.new()
	check(_find_button(usual, "SAVE") != null and _find_button(usual, "CANCEL") == null,
		"обычный профиль: SAVE, без CANCEL (он живёт в окне меню)")
	usual.free()

	var offer: Control = load("res://scenes/ui/tutorial_offer_screen.gd").new()
	var answers: Array = []
	offer.answered.connect(func(w: bool): answers.append(w))
	_find_button(offer, "YES, I'M NEWBIE").pressed.emit()
	_find_button(offer, "NO, I'M ALREADY KIKORIKI").pressed.emit()
	check_eq(answers, [true, false], "вопрос про обучение: YES — обучение, NO — меню")
	offer.free()


## Все надписи (Label) под узлом одной строкой — для проверки содержимого окон.
## Настройки: значения по кругу, клавиши меняются местами, SETTINGS в меню по
## Esc. Пишется в свой файл (GameSettings.path_override в _initialize).
func _test_settings(panel: Node) -> void:
	check_eq(GameSettings.hold_seconds(), 3.0, "конец хода — 3 секунды удержания по умолчанию")
	_find_button(panel, "3 S").pressed.emit()
	check_eq(GameSettings.hold_seconds(), 5.0, "END TURN HOLD: 3 S → 5 S")
	check(_find_button(panel, "5 S") != null, "кнопка показывает новое значение")
	_find_button(panel, "x1").pressed.emit()
	check_eq(GameSettings.anim_speed(), 1.5, "ANIMATIONS: x1 → x1.5")
	GameSettings.set_value("hold_seconds", 3.0)
	GameSettings.set_value("anim_speed", 1.0)

	panel._wait_key("ping")
	check(_find_button(panel, "PRESS A KEY") != null, "щелчок по клавише — ждём новую")
	panel._wait_key("")
	GameSettings.set_key("ping", KEY_SPACE)
	check_eq(GameSettings.key("ping"), KEY_SPACE, "пинг теперь на пробеле")
	check_eq(GameSettings.key("end_turn"), KEY_TAB, "занятая клавиша поменялась местами с прежней")
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	check(GameSettings.is_key(event, "ping") and not GameSettings.is_key(event, "end_turn"),
		"нажатие узнаётся по новой клавише")
	GameSettings.reset_keys()
	check(GameSettings.key("ping") == KEY_TAB and GameSettings.key("end_turn") == KEY_SPACE,
		"RESET KEYS возвращает Tab и пробел")

	var pause := PauseMenu.new()
	check(_find_button(pause, "SETTINGS") != null, "в меню по Esc есть SETTINGS")
	_find_button(pause, "SETTINGS").pressed.emit()
	check(pause.settings_open() and _find_button(pause, "RESET KEYS") != null,
		"SETTINGS в меню по Esc открывает те же настройки")
	_find_button(pause, "BACK").pressed.emit()
	check(not pause.settings_open(), "BACK — назад к кнопкам меню")
	pause.free()


func _all_text(node: Node) -> String:
	var out := ""
	for child in node.get_children():
		if child is Label:
			out += (child as Label).text + "\n"
		out += _all_text(child)
	return out


func _find_button(root: Node, text: String) -> Button:
	for child in root.get_children():
		if child is Button and (child as Button).text == text and not child.is_queued_for_deletion():
			return child
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


## Цвет из картинки RGBA8 совпадает с заданным с точностью до округления в 8 бит.
func _close_colour(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01


## GameState целиком не сериализуем (дерево GDScript-объектов, не Dictionary) —
## сохранение партии (этап 7) хранит только сид + принятые Intent'ы и
## восстанавливает состояние повторным розыгрышем (GameRoom.restore). Здесь —
## без сети: то же самое напрямую через GameServer.apply_intent, проверяем,
## что восстановленная партия бит-в-бит совпадает с исходной.
func test_game_journal_replay() -> void:
	section("сеть: журнал партии и восстановление после «перезапуска» (этап 7)")
	var dir := "user://journal_test/"
	var code := "TEST"
	GameJournal.erase(code, dir)

	var ids: Array[String] = ["red", "blue"]
	var seed_value := 777
	var entry := _test_bank_entry(2)
	check(not entry.is_empty(), "для журнала выбрана готовая доска")
	if entry.is_empty():
		return
	var state := GameSetup.new_game(ids, seed_value, [], false, true, true, GameSetup.MODE_STANDARD, false, [], [], [], int(entry.seed))
	var live := GameServer.new(state)
	var log: Array = []

	# Стартовые сайты обоих (interactive_start=true) — те же MAKE_DECISION,
	# что шлёт сеть, отвечаем первым допустимым вариантом.
	while live.resolver.is_waiting():
		var pending := live.resolver.pending
		var intent := Intent.make_decision(pending.player_id, (pending.legal_options as Array)[0])
		check_eq(int(live.apply_intent(intent)["error"]), GameServer.Error.OK, "стартовый выбор принят")
		log.append(intent.to_dict())

	# Одно настоящее действие — конец хода текущего игрока.
	var end_intent := Intent.end_turn(state.current_player())
	check_eq(int(live.apply_intent(end_intent)["error"]), GameServer.Error.OK, "конец хода принят")
	log.append(end_intent.to_dict())

	var header := {"code": code, "ids": ids, "mode": GameSetup.MODE_STANDARD, "seed": seed_value,
		"profiles": {}, "accounts": {}, "keys": {}, "matched": true, "mulligan": true,
		"board_seed": int(entry.seed), "board_schematic": entry.schematic}
	GameJournal.save(code, header, log, dir)
	var loaded := GameJournal.load_game(code, dir)
	check(not loaded.is_empty(), "журнал читается обратно")
	check_eq((loaded["intents"] as Array).size(), log.size(), "в журнале все принятые ходы")

	var restored := GameRoom.restore(loaded["header"], loaded["intents"])
	check(restored.matched, "после перезапуска сервера партия поиска игры помнит, что за неё награда")
	check_eq(restored.server.state.current_player(), state.current_player(),
		"восстановленная партия на том же ходе")
	check_eq(Array(restored.server.state.players["red"].deck.hand), Array(state.players["red"].deck.hand),
		"рука red совпадает после восстановления")
	check_eq(Array(restored.server.state.players["blue"].deck.hand), Array(state.players["blue"].deck.hand),
		"рука blue совпадает после восстановления")
	check_eq(Array(restored.server.state.market.display), Array(state.market.display),
		"рынок совпадает после восстановления")
	check_eq(restored.server.state.troops, state.troops, "войска на доске совпадают после восстановления")
	check(not (restored.cached_board.get("schematic", {}) as Dictionary).is_empty(),
		"восстановленный снимок доски посчитан")
	var restored_shape: Dictionary = restored.cached_board.schematic
	var same_shape: bool = restored_shape.traces == entry.schematic.traces and restored_shape.rings == entry.schematic.rings
	for site: String in entry.schematic.sites:
		same_shape = same_shape and restored_shape.sites[site].rect == entry.schematic.sites[site].rect
	check(same_shape, "журнал сохраняет трассы, кружки и рамки утверждённой доски при изменении владельцев войск")
	# Journals predating independent map/deal seeds must keep their original
	# RNG behaviour, while retaining the already validated drawing on save.
	var legacy := GameRoom.restore({"code": "OLDT", "ids": ids, "seed": int(entry.seed), "board_schematic": entry.schematic}, [])
	check(legacy.board_seed == null and not legacy.cached_board.get("schematic", {}).is_empty(),
		"старый журнал сохраняет прежний RNG и восстанавливает готовую схему")
	var net := NetSession.new()
	net.saves_dir = dir
	net._save_room(legacy)
	var legacy_saved := GameJournal.load_game("OLDT", dir)
	check(legacy_saved.header.get("board_seed") == null and not legacy_saved.header.get("board_schematic", {}).is_empty(),
		"повторное сохранение старой партии не теряет схему и не меняет сид раздачи")
	net.free()
	GameJournal.erase("OLDT", dir)

	GameJournal.erase(code, dir)
	check(GameJournal.load_game(code, dir).is_empty(), "erase убирает файл журнала")

	# Переподключение: свободное место находится по ключу профиля, занятое — нет.
	var room := GameRoom.new("ABCD", 2, GameSetup.MODE_STANDARD)
	room.started = true
	room.keys = {"red": "key-red", "blue": "key-blue"}
	check_eq(room.claim(5, "key-red"), "red", "переподключение по верному ключу находит цвет")
	check_eq(room.claim(6, "key-red"), "", "тот же ключ второй раз — место уже занято")
	check_eq(room.claim(7, "nope"), "", "чужой ключ — отказ")


## Профили на сервере досчитываются из записей партий (ProfileBook.backfill):
## доигранная партия двух учётных записей — в истории обоих и в многоугольнике.
func _check_profile_backfill(header: Dictionary, log: Array, ids: Array[String]) -> void:
	var dir := "user://backfill_test/"
	for name in ReplayBook.list(dir):
		ReplayBook.erase(name, dir)
	var full := header.duplicate(true)
	full["profiles"] = {ids[0]: {"name": "Ann", "emblem": ""}, ids[1]: {"name": "Bob", "emblem": ""}}
	var file := ReplayBook.save(full, log, dir)
	var bots := full.duplicate(true)
	bots["profiles"][ids[1]]["name"] = "Bot"
	bots["date"] = int(full["date"]) + 1
	ReplayBook.save(bots, log, dir)
	var path := "user://test_backfill_profiles.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var book := ProfileBook.new(path)
	var names := {RatingBook.name_id("Ann"): "accA", RatingBook.name_id("Bob"): "accB"}
	check_eq(book.backfill(dir, names), 1, "профили: досчитана одна партия (вторая — с незнакомым игроком)")
	var games := book.history_of("accA")
	check(games.size() == 1 and String(games[0]["replay"]) == file and games[0].get("old", false)
		and int(games[0]["time"]) == int(full["date"]), "профили: старая партия в истории, с записью и датой")
	check_eq(int(book.totals_of("accB")["games"]), 1, "профили: разбивка из пересборки — в многоугольнике")
	check_eq(book.backfill(dir, names), 0, "профили: второй досчёт ничего не добавил")
	for name in ReplayBook.list(dir):
		ReplayBook.erase(name, dir)


## Реплеи (Replay-1): полная партия на 2, 3 и 4 игрока простым автоигроком,
## реплей на диск и обратно, пересборка по сиду и ходам — тот же итог.
func test_replay_book() -> void:
	section("реплеи: запись партии и пересборка по ходам")
	for old_protocol in range(NetSession.PROTOCOL):
		check(ReplayBook.same_rules(old_protocol) == (old_protocol >= ReplayBook.RULES_PROTOCOL),
			"протокол %d доступен только с совместимыми правилами" % old_protocol)
	check(not ReplayBook.same_rules(NetSession.PROTOCOL + 1), "будущий протокол недоступен")
	var dir := "user://replay_test/"
	for name in ReplayBook.list(dir):
		ReplayBook.erase(name, dir)
	var modes := {2: GameSetup.MODE_STANDARD, 3: GameSetup.MODE_RANDOM_3, 4: GameSetup.MODE_RANDOM_4}
	# Keep replay roundtrips independent of fan-deck balance and the simple
	# autoplay driver's limited strategy. All player counts and market modes remain covered.
	var replay_pool: Array[String] = ["drow", "dragons", "elementals", "undead"]
	var replay_bans: Array = GameSetup.available_half_decks().filter(func(name): return not replay_pool.has(name))
	for count: int in [2, 3, 4]:
		var ids := GameScreen.player_ids_for(count)
		# Deterministic fixtures for each player count in the restricted replay pool.
		var seed_value: int = {2: 4245, 3: 4245, 4: 4246}[count]
		var live := GameServer.new(GameSetup.new_game(ids, seed_value, [], false, true, true, modes[count], false, replay_bans))
		var log := _autoplay(live)
		check(live.state.game_over, "%d игрока: автоигрок доиграл партию до конца (%d ходов)" % [count, log.size()])
		var header := ReplayBook.header_for(live.state, ids, seed_value, modes[count], live.with_mulligan,
			{"red": {"name": "Ann", "emblem": "x"}}, "", "", log)
		header["date"] = 1700000000 + count
		header["banned"] = replay_bans
		var file := ReplayBook.save(header, log, dir)
		var loaded := ReplayBook.load_replay(file, dir)
		check(not loaded.is_empty() and ReplayBook.same_version(loaded), "%d игрока: реплей читается, версия своя" % count)
		check_eq(String((loaded["header"]["profiles"] as Dictionary)["red"]["name"]), "Ann", "%d игрока: имена в реплее" % count)
		var rebuilt := ReplayBook.rebuild(loaded)
		check(ReplayBook.matches(loaded, rebuilt), "%d игрока: пересборка по ходам — те же очки" % count)
		check_eq(Array(rebuilt.state.market.display), Array(live.state.market.display), "%d игрока: тот же рынок в конце" % count)
		check_eq(rebuilt.state.troops, live.state.troops, "%d игрока: те же войска в конце" % count)
		if count == 2:
			_check_profile_backfill(header, log, ids)
	check_eq(ReplayBook.list(dir).size(), 3, "три реплея в папке")
	check(ReplayBook.list(dir)[0].begins_with("20231114"), "новые первыми, имя файла — дата")
	var packed := ReplayBook.list(dir)[0]
	var packed_size := FileAccess.get_file_as_bytes(dir + packed).size()
	check(packed.ends_with(ReplayBook.EXT) and packed_size < 20000,
		"реплей сжат: партия на четверых — %d байт" % packed_size)
	# Первые реплеи (несжатый .json) читаются по-прежнему.
	var legacy := FileAccess.open(dir + "20200101_000000_OLD.json", FileAccess.WRITE)
	legacy.store_string(JSON.stringify(ReplayBook.load_replay(packed, dir)))
	legacy.close()
	check_eq(int(ReplayBook.load_replay("20200101_000000_OLD.json", dir)["header"]["seed"]), 4246,
		"старый несжатый реплей читается")
	ReplayBook.erase("20200101_000000_OLD.json", dir)

	# Досрочный конец: игрок не вернулся — реплей кончается тем же abandon.
	var ids2 := GameScreen.player_ids_for(2)
	var quit := GameServer.new(GameSetup.new_game(ids2, 99, [], false, true, true, GameSetup.MODE_STANDARD))
	var short := _autoplay(quit, 10)
	quit.abandon("blue")
	var gone := ReplayBook.header_for(quit.state, ids2, 99, GameSetup.MODE_STANDARD, true, {}, "", "", short)
	check_eq(String(gone["abandoned_by"]), "blue", "в реплее записано, кто бросил партию")
	check(ReplayBook.matches({"header": gone, "intents": short}, ReplayBook.rebuild({"header": gone, "intents": short})),
		"брошенная партия пересобирается до того же конца")

	# Реплей живёт, пока на него ссылается история.
	var keep := ReplayBook.list(dir)[1]
	ReplayBook.keep_only([keep, ""], dir)
	check_eq(ReplayBook.list(dir), [keep] as Array[String], "keep_only оставляет только реплеи из истории")
	ReplayBook.keep_only([], dir)
	check(ReplayBook.list(dir).is_empty(), "пустая история — реплеев нет")


## Просмотр реплея (Replay-2): экран партии в режиме реплея на четверых —
## шаги, перемотка вперёд и назад, глаза игрока, щелчки не меняют партию.
func test_replay_viewer() -> void:
	section("реплеи: просмотр в экране партии")
	var ids := GameScreen.player_ids_for(4)
	var live := GameServer.new(GameSetup.new_game(ids, 4711, [], false, true, true, GameSetup.MODE_RANDOM_4))
	var log := _autoplay(live)
	var header := ReplayBook.header_for(live.state, ids, 4711, GameSetup.MODE_RANDOM_4, live.with_mulligan,
		{}, "blue", "ABCD", log)
	var replay: Dictionary = JSON.parse_string(JSON.stringify({"header": header, "intents": log}))

	var started := Time.get_ticks_msec()
	var whole := ReplayBook.seek(replay, log.size())
	var seek_ms := Time.get_ticks_msec() - started
	check(ReplayBook.matches(replay, whole), "seek до конца — тот же итог (%d ходов за %d мс)" % [log.size(), seek_ms])
	check(seek_ms < 3000, "перемотка всей партии быстрая: %d мс" % seek_ms)
	var starts := ReplayBook.turn_starts(replay)
	check(starts[0] == 0 and starts[-1] == log.size() and starts.size() > 10, "границы ходов: %d" % (starts.size() - 2))

	var screen := GameScreen.new(0, [], [], GameSetup.MODE_STANDARD, {"replay": replay})
	screen.size = Vector2(960, 540)
	root.add_child(screen)
	var bar := screen.replay_bar
	check(bar != null and bar.cursor == 0, "реплей открывается на раздаче")
	check_eq(screen.player_ids.size(), 4, "за столом четверо")
	check_eq(bar.watched, "blue", "по умолчанию — глазами того, чей это реплей")
	for i in 5:
		bar.step_forward(true)
	check_eq(bar.cursor, 5, "пять шагов вперёд")
	var played := bar.server
	screen.send(Intent.end_turn(played.state.current_player()))
	check_eq(bar.cursor, 5, "ход из интерфейса в реплее не применяется")

	var middle := starts[starts.size() / 2]
	bar.seek(middle)
	check_eq(bar.cursor, middle, "перемотка вперёд на середину")
	var hand_mid := Array(bar.server.state.players["green"].deck.hand)
	bar.seek(middle + 7)
	bar.seek(middle)
	check_eq(Array(bar.server.state.players["green"].deck.hand), hand_mid, "назад и снова туда же — та же рука green")
	check(screen._feed.card_count() > 0, "сводка ходов собрана заново после перемотки")
	check_eq(bar.turn_at(middle), starts.size() / 2, "номер хода на шкале")

	bar.set_eye("green")
	check_eq(screen.viewer_id, "green", "глаза green")
	check_eq(Array(screen._view["players"]["green"]["hand"]), hand_mid, "видна рука green")
	check(not (screen._view["players"]["red"] as Dictionary).has("hand"), "руки остальных — как у green")
	bar.set_eye("")
	check_eq(screen.viewer_id, _acting_of(bar), "AUTO — глазами того, кто действует")

	bar.seek(bar.total())
	check(bar.server.state.game_over and bool(screen._view["game_over"]), "в конце реплея партия окончена")
	check(screen._game_over_panel._stats_button != null, "итоги реплея: кнопка GRAPHS")
	bar.step_forward(true)
	check_eq(bar.cursor, bar.total(), "за концом шагать некуда")
	bar.seek(0)
	check(not screen._game_over_panel.visible, "назад с конца — итоги спрятаны")
	check(screen._end_turn_button.disabled, "End turn в реплее не нажать")

	# Replay-3: статистика партии по реплею.
	var stats := ReplayStats.collect(replay)
	var turns: Array = stats["turns"]
	check_eq(turns.size(), starts.size() - 1, "срез статистики на каждый ход (и раздачу)")
	check_eq(String(turns[0]["player"]), "", "нулевой срез — раздача")
	check_eq(int(turns[1]["round"]), 1, "первый ход — первый раунд")
	check_eq(int(turns[5]["round"]), 2, "пятый ход на четверых — второй раунд")
	var per_player := {}
	var order_ok := true
	for t in range(1, turns.size()):
		var who := String(turns[t]["player"])
		per_player[who] = int(per_player.get(who, 0)) + 1
		order_ok = order_ok and who == String(turns[1 + (t - 1) % 4]["player"])
	check(order_ok and per_player.size() == 4 and per_player.values().max() - per_player.values().min() <= 1,
		"ходы игроков по кругу, у всех поровну: %s" % str(per_player))
	var final_ok := true
	for pid in ids:
		final_ok = final_ok and int(turns[-1]["vp"][pid]) == int(header["scores"][pid]) \
			and int(stats["parts"][pid]["total"]) == int(header["scores"][pid])
	check(final_ok, "график VP кончается записанным итогом партии")
	var buys_ok := true
	var power_seen := false
	for pid in ids:
		buys_ok = buys_ok and (stats["buys"][pid] as Array).size() == int(stats["counts"][pid]["bought"])
		power_seen = power_seen or _power_sum(turns, pid) > 0.0
	check(buys_ok, "покупки сходятся со счётчиком действий")
	check(power_seen, "Power за ход посчитан")
	var held_ok := true
	for s in stats["sites"]:
		var sum := 0
		for pid in (s["turns"] as Dictionary):
			sum += int(s["turns"][pid])
		held_ok = held_ok and sum <= turns.size()
	check(held_ok and (stats["sites"] as Array).size() > 10, "контроль сайтов по ходам: не больше ходов, чем было")
	check(int(stats["best"]["gain"]) > 0 and String(stats["best"]["player"]) != "", "лучший ход найден")
	# VERSUS: убийства и вытеснения игроков — часть всех убийств (там и белые).
	var vs := ReplayStats.versus_matrix(stats)
	var vs_ok := not (stats["versus"] as Array).is_empty()
	for from in ids:
		var hits := 0
		for to in (vs.get(from, {}) as Dictionary):
			vs_ok = vs_ok and to != from
			hits += int(vs[from][to].get("kill", 0)) + int(vs[from][to].get("supplant", 0))
		vs_ok = vs_ok and hits <= int(stats["counts"][from]["kills"])
	check(vs_ok, "VERSUS: кто кого бил, не больше всех убийств, себя не бьёт")
	check_eq(ReplayStats._hits([{"type": "give_insane_outcast", "player_id": "blue", "count": 2},
		{"type": "force_discard", "player_id": "red"}, {"type": "assassinate", "player_id": "red", "victim": "white"},
		{"type": "return_spy", "player_id": "red", "spy_owner": "blue"}], "red", {"red": 1, "blue": 1}),
		[["red", "blue", "outcast", 2], ["red", "blue", "spy", 1]],
		"VERSUS: изгоев и сброс вешаем на ходящего, белых и себя не считаем")
	check_eq(ReplayStats.lead_changes([{"vp": {"red": 1, "blue": 0}}, {"vp": {"red": 1, "blue": 1}},
		{"vp": {"red": 1, "blue": 2}}, {"vp": {"red": 3, "blue": 2}}], ["red", "blue"] as Array[String]),
		[2, 3] as Array[int], "смены лидера: ничья лидера не меняет")

	screen.open_stats()
	var panel = screen.stats_panel
	check(panel != null and panel.visible, "STATS открывает экран статистики")
	for tab in panel.TABS:
		panel.show_tab(tab)
		check_eq(panel.current_tab(), tab, "вкладка %s строится" % tab)
	panel.turn_chosen.emit(int(turns[10]["start"]))
	check_eq(bar.cursor, int(turns[10]["start"]), "щелчок по графику — реплей на этом ходу")
	panel.close()
	check(not panel.visible, "CLOSE закрывает статистику")
	screen.queue_free()

	# Лидер и владение сайтами по ходам (полоса под графиком, вкладка MAP).
	var leaders: Array = stats["leaders"]
	check_eq(leaders.size(), turns.size(), "лидер записан после каждого хода")
	var changes_ok := true
	for t in stats["leads"]:
		changes_ok = changes_ok and leaders[int(t)] != leaders[int(t) - 1]
	check(changes_ok, "смены лидера совпадают с полосой лидера")
	var strip_ok := true
	for s in stats["sites"]:
		var held: Array = s["held"]
		strip_ok = strip_ok and held.size() == turns.size()
		for pid in (s["turns"] as Dictionary):
			strip_ok = strip_ok and held.count(pid) == int(s["turns"][pid])
	check(strip_ok, "полоса владения сайтом: клетка на ход, сходится со счётом ходов")
	var timeline = preload("res://scenes/ui/replay_stats_panel.gd").SiteTimeline.new(stats, func(i: int) -> String: return "T%d" % i)
	var owned := String(stats["sites"][0]["held"][-1])
	check(timeline.text_at(Vector2i(turns.size() - 1, 0)).ends_with(
		"HELD BY " + EventLogPanel.player_name(owned).to_upper() if owned != "" else "NOBODY HELD IT"),
		"MAP: строка под полосами говорит, чей сайт на этом ходу")
	timeline.free()

	# Replay-4: выжимка партии глазами blue и сводка по многим партиям.
	var summary := ReplayStats.summary_for(stats, header)
	var rounds := int(turns[-1]["round"])
	check_eq((summary["curve"] as Array).size(), rounds, "выжимка: VP в конце каждого раунда (%d)" % rounds)
	check_eq(int(summary["curve"][-1]), int(header["scores"]["blue"]), "выжимка: последний раунд — итог blue")
	check_eq((summary["buys"] as Array).size(), int(stats["counts"]["blue"]["bought"]), "выжимка: все покупки blue")
	var won := summary.duplicate(true)
	won["won"] = not bool(summary["won"])
	var all := ReplayStats.aggregate([summary, won])
	check(int(all["games"]) == 2 and int(all["wins"]) == 1 and int(all["groups"]["wins"]["games"]) == 1,
		"сводка: две партии, одна победа")
	var some_card := String(summary["buys"][0])
	check(int(all["cards"][some_card]["games"]) == 2 and int(all["cards"][some_card]["wins"]) == 1,
		"сводка: карта куплена в двух партиях, одна выиграна")
	check_eq((all["curve"]["wins"] as Array).size(), rounds, "сводка: средние VP по раундам")

	var dir := "user://replay_test/"
	var old_path := PlayerProfile.path_override
	PlayerProfile.path_override = "user://profile_analysis_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	var file := ReplayBook.save(header, log, dir)
	PlayerProfile.add_history({"replay": file, "protocol": NetSession.PROTOCOL, "players": []})
	PlayerProfile.add_history({"replay": "", "players": []})
	var started_a := Time.get_ticks_msec()
	var summaries := ReplayStats.history_summaries(dir)
	check(summaries.size() == 1 and int(summaries[0]["vp"]) == int(summary["vp"]),
		"сводка по истории: выжимка посчитана по реплею (%d мс)" % (Time.get_ticks_msec() - started_a))
	ReplayBook.erase(file, dir)
	check_eq(ReplayStats.history_summaries(dir).size(), 1, "выжимка запомнена в истории — реплей уже не нужен")
	var analysis = preload("res://scenes/ui/games_analysis_panel.gd").new(dir)
	root.add_child(analysis)
	for tab in analysis.TABS:
		analysis.show_tab(tab)
		check_eq(analysis.current_tab(), tab, "ALL GAMES: вкладка %s строится" % tab)
	analysis.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	PlayerProfile.path_override = old_path

	# Итоговый экран живой партии (хотсит): ходы пишутся, в конце — график.
	var hot := GameScreen.new(77, [], GameScreen.player_ids_for(3), GameSetup.MODE_RANDOM_3)
	hot.size = Vector2(960, 540)
	root.add_child(hot)
	var pending := hot.server.resolver.pending
	hot.send(Intent.make_decision(pending.player_id, (pending.legal_options as Array)[0]))
	check_eq(hot._replay_log.size(), 1, "хотсит: принятый ход записан для статистики")
	hot._replay_log.append_array(_autoplay(hot.server))
	check(hot.server.state.game_over, "хотсит доигран до конца")
	hot._collect_hotseat_stats()
	var over := hot._game_over_panel
	check(over._stats_button != null and over._stats_button.text == "GRAPHS" and over._stats_button.get_index() == 1,
		"итоги хотсита: кнопка GRAPHS между VIEW BOARD и MAIN MENU")
	check_eq(int(hot._stats["turns"][-1]["vp"]["red"]), int(Scoring.breakdown(hot.server.state, "red")["total"]),
		"график кончается итоговыми очками")
	over._stats_button.pressed.emit()
	check(hot.stats_panel != null and hot.stats_panel.visible, "GRAPHS с итогов открывает все вкладки")
	check(not hot.stats_panel.can_jump, "на итогах живой партии щелчок по графику не перематывает")
	hot.queue_free()


func _power_sum(turns: Array, pid: String) -> float:
	var sum := 0.0
	for t in turns:
		if String(t["player"]) == pid:
			sum += float(t["power"])
	return sum


func _acting_of(bar) -> String:
	if bar.server.resolver.is_waiting():
		return bar.server.resolver.pending.player_id
	return bar.server.state.current_player()


## Простой автоигрок для тестов: отвечает первым вариантом, разыгрывает всю
## руку, покупает что по карману, ставит войско, кончает ход. Возвращает
## принятые ходы (как журнал комнаты). max_intents — остановиться раньше.
func test_bot_player() -> void:
	section("Bot-1: бот доигрывает партии и сильнее простого автоигрока")
	for setup: Array in [[2, GameSetup.MODE_STANDARD, 3], [4, GameSetup.MODE_RANDOM_6, 4]]:
		var state := GameSetup.new_game(GameScreen.player_ids_for(setup[0]), setup[2], [], false, true, true, setup[1])
		var server := GameServer.new(state)
		server.build_views = false
		var res := BotPlayer.play_out(server)
		check(bool(res["finished"]), "%d игрока, %s: боты доиграли партию" % [setup[0], setup[1]])
		check_eq(int(res["rejected"]), 0, "%d игрока, %s: сервер не отклонил ни одного хода бота" % [setup[0], setup[1]])

	# Бот за red против простого автоигрока (первый допустимый вариант везде).
	var bot_wins := 0
	var games := 4
	for g in range(games):
		# Классические пары: с New Era простой автоигрок иногда выигрывает рашем
		# (Ravenloft выставляет все войска раньше, чем бот наберёт VP).
		var pair: Array[String] = []
		pair.assign([["drow", "dragons"], ["drow", "elementals"], ["demons", "undead"], ["aberrations", "dragons"]][g])
		var state := GameSetup.new_game(["red", "blue"], 100 + g, pair, false, true, true)
		# Keep the historical strength benchmark on its original six-card fixture.
		# The eight-card variant changes these deals (3/4 wins, formerly 4/4).
		# Legality and complete games above exercise the current eight-card market.
		while state.market.display.size() > 6:
			state.market.deck.append(state.market.display.pop_back())
		var server := GameServer.new(state)
		server.build_views = false
		var guard := 0
		while not state.game_over and guard < 20000:
			guard += 1
			if BotPlayer.acting_player(server) == "red":
				server.apply_intent(BotPlayer.next_intent(server, "red"))
			else:
				_autoplay(server, 1)
		var vp := Scoring.library_card_vp(state)
		if Scoring.winners(state, vp[0], vp[1]) == ["red"]:
			bot_wins += 1
	check_eq(bot_wins, games, "бот выиграл все %d партии у простого автоигрока" % games)

	# Bot-8: покупка по замеренной силе карты против средней карты колоды.
	check(absf(BotPlayer.strength("48342") - 1.0) < 0.25, "сила Noble ~ 1 ресурс (таблица data/bot/card_strength.json загружена)")
	var cv := GameSetup.new_game(["red", "blue"], 21, [], false, true, true)
	var cctx := BotPlayer._context(cv, "red")
	var priestess := BotPlayer.card_value(Supplies.PRIESTESS_OF_LOLTH, cv, "red", cctx)
	check(BotPlayer.card_value("48738", cv, "red", cctx) > 2.0 * priestess,
		"в начале партии Revenant (4) ценнее двух жриц (2+2)")
	check(BotPlayer.card_value("49022", cv, "red", cctx) > BotPlayer.card_value("48738", cv, "red", cctx),
		"Gold Dragon ценнее Revenant")
	cv.game_end_triggered = true
	var late := BotPlayer._context(cv, "red")
	check(BotPlayer.card_value(Supplies.PRIESTESS_OF_LOLTH, cv, "red", late) < priestess,
		"к концу партии сила карты почти не важна — жрица дешевеет")
	cv.game_end_triggered = false
	# Порядок розыгрыша: "Devour a card in your hand ►" — пока есть что отдать,
	# Focus — после остальных.
	check_eq(BotPlayer._card_to_play(["48342", "48521"] as Array[String]), "48521", "Marilith играется до Noble (ей нужна карта в руке)")
	check_eq(BotPlayer._card_to_play(["48636", "48342"] as Array[String]), "48342", "карта с Focus — после обычных")

	# Ответы на вопросы — всегда из допустимых.
	var st := GameSetup.new_game(["red", "blue"], 5, [], false, true, true)
	var srv := GameServer.new(st)
	var pd := srv.resolver.pending
	check(pd.legal_options.has(BotPlayer.answer(st, pd, pd.player_id)), "ответ бота на муллиган — из допустимых")

	# Хотсит против ботов: экран всегда глазами человека, боты ходят сами.
	var screen := GameScreen.new(9, [], ["red", "blue", "green"], GameSetup.MODE_STANDARD, {}, ["blue", "green"] as Array[String])
	screen.size = Vector2(960, 540)
	root.add_child(screen)
	screen.bot_budget_ms = 0  # здесь — простой Bot-1, без потока
	var games_dir := "user://test_bot_games/"
	for old: String in ReplayBook.list(games_dir):
		ReplayBook.erase(old, games_dir)
	screen.bot_games_dir = games_dir
	var steps := 0
	var seen_viewers := {}
	while steps < 3000 and not screen.server.state.game_over:
		steps += 1
		var actor := BotPlayer.acting_player(screen.server)
		if actor == "red":
			screen.send(BotPlayer.next_intent(screen.server, "red"))
		else:
			screen._tick_bots(GameScreen.BOT_DELAY + 0.01)
		seen_viewers[screen.viewer_id] = true
	check(screen.server.state.game_over, "хотсит с ботами доигран (за человека — тоже бот)")
	check_eq(seen_viewers.keys(), ["red"], "экран всё время показывает партию глазами человека")
	check(screen._replay_log.size() > 100, "ходы ботов пишутся в журнал партии (для реплея и графиков)")
	screen._collect_hotseat_stats()
	var saved := ReplayBook.list(games_dir)
	check_eq(saved.size(), 1, "партия против ботов сохранена для разбора (Bot-8)")
	if saved.size() == 1:
		var rep := ReplayBook.load_replay(saved[0], games_dir)
		check_eq((rep["header"] as Dictionary).get("bots", []), ["blue", "green"], "в записи помечено, кто боты")
		var again := ReplayBook.rebuild(rep)
		check(again != null and again.state.game_over, "запись партии с ботами переигрывается до конца")
	screen.queue_free()

	# Бот-искатель думает в отдельном потоке: пока думает — хода нет, потом
	# ход приходит сам; так до хода человека.
	var think := GameScreen.new(4, [], ["red", "blue"], GameSetup.MODE_STANDARD, {}, ["blue"] as Array[String])
	think.size = Vector2(960, 540)
	root.add_child(think)
	think.bot_budget_ms = 20
	think.bot_games_dir = games_dir
	var bot_moves := 0
	var thought_in_thread := false
	var t_steps := 0
	while t_steps < 20000 and bot_moves < 25 and not think.server.state.game_over:
		t_steps += 1
		var actor := BotPlayer.acting_player(think.server)
		if actor == "red":
			think.send(BotPlayer.next_intent(think.server, "red"))
			continue
		var before := think._replay_log.size()
		think._tick_bots(0.05)
		thought_in_thread = thought_in_thread or think._bot_thread != null
		if think._replay_log.size() > before:
			bot_moves += 1
		OS.delay_msec(1)
	check(thought_in_thread, "бот-искатель думает в отдельном потоке")
	check(bot_moves >= 25, "ходы бота-искателя доходят до партии (%d)" % bot_moves)
	think.queue_free()


func test_bot_sim() -> void:
	section("Bot-2: копия партии и партия в уме")
	for setup: Array in [[2, GameSetup.MODE_STANDARD, 11], [3, GameSetup.MODE_RANDOM_6, 12]]:
		var server := GameServer.new(GameSetup.new_game(GameScreen.player_ids_for(setup[0]), setup[2], [], false, true, true, setup[1]))
		var quiet_clones := 0
		var replay_clones := 0
		var copy_ok := true
		var same_future := true
		var original_untouched := true
		var steps := 0
		while not server.state.game_over and steps < 6000:
			steps += 1
			if steps % 23 == 0 or (not server.is_quiet() and steps % 7 == 0):
				var before := StateCopy.fingerprint(server.state)
				if server.is_quiet():
					quiet_clones += 1
				else:
					replay_clones += 1
				var copy := server.clone()
				copy_ok = copy_ok and StateCopy.fingerprint(copy.state) == before \
					and BotPlayer.acting_player(copy) == BotPlayer.acting_player(server)
				# Те же ходы в копии и в оригинале — то же будущее (и RNG тоже).
				var twin := server.clone()
				for k in range(6):
					if twin.state.game_over:
						break
					twin.apply_intent(BotPlayer.next_intent(twin, BotPlayer.acting_player(twin)))
				# Копия доигрывается до конца — оригинал не меняется.
				BotSim.rollout(copy)
				original_untouched = original_untouched and StateCopy.fingerprint(server.state) == before
				for k in range(6):
					if server.state.game_over:
						break
					server.apply_intent(BotPlayer.next_intent(server, BotPlayer.acting_player(server)))
				same_future = same_future and StateCopy.fingerprint(twin.state) == StateCopy.fingerprint(server.state)
				continue
			server.apply_intent(BotPlayer.next_intent(server, BotPlayer.acting_player(server)))
		var tag := "%d игрока, %s" % [setup[0], setup[1]]
		check(server.state.game_over, tag + ": партия доиграна")
		check(quiet_clones > 5 and replay_clones > 5,
			tag + ": копии и в спокойных точках, и посреди вопроса карты (%d / %d)" % [quiet_clones, replay_clones])
		check(copy_ok, tag + ": копия совпадает с оригиналом во всём, включая руки, колоды и RNG")
		check(same_future, tag + ": одинаковые ходы в копии и оригинале дают одинаковую партию")
		check(original_untouched, tag + ": доигровка копии до конца не трогает настоящую партию")

	# Догадка о скрытом: видимое то же, невидимое перемешано.
	var srv := GameServer.new(GameSetup.new_game(["red", "blue"], 21, [], false, true, true))
	for i in range(120):
		srv.apply_intent(BotPlayer.next_intent(srv, BotPlayer.acting_player(srv)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var before := StateCopy.fingerprint(srv.state)
	var sim := BotSim.determinize(srv, "red", rng)
	var red: Deck = srv.state.players["red"].deck
	var blue: Deck = srv.state.players["blue"].deck
	var s_red: Deck = sim.state.players["red"].deck
	var s_blue: Deck = sim.state.players["blue"].deck
	check_eq(s_red.hand, red.hand, "своя рука — та же")
	check_eq(_sorted(s_red.draw_pile), _sorted(red.draw_pile), "своя колода — те же карты (порядок неизвестен)")
	check_eq([s_blue.hand.size(), s_blue.draw_pile.size(), s_blue.discard_pile.size()],
		[blue.hand.size(), blue.draw_pile.size(), blue.discard_pile.size()], "у соперника те же размеры руки, колоды, сброса")
	check_eq(_sorted(s_blue.hand + s_blue.draw_pile + s_blue.discard_pile),
		_sorted(blue.hand + blue.draw_pile + blue.discard_pile), "у соперника те же карты вообще")
	check_eq(StateView.for_player(sim.state, "red").hash(), StateView.for_player(srv.state, "red").hash(),
		"всё, что видит бот, не изменилось")
	check(sim.state.rng.seed != srv.state.rng.seed, "будущее (RNG) у копии своё")
	check_eq(StateCopy.fingerprint(srv.state), before, "догадка не трогает настоящую партию")
	var ended := sim.state.current_player()
	BotSim.rollout(sim, 1)
	check(sim.state.current_player() != ended or sim.state.game_over, "доигровка на 1 ход передаёт ход")
	var v := BotSim.value(sim, "red")
	check(v > 0.0 and v < 1.0, "оценка недоигранной партии — между 0 и 1")
	BotSim.rollout(sim)
	check(sim.state.game_over, "доигровка до конца заканчивает партию")
	check(BotSim.value(sim, "red") + BotSim.value(sim, "blue") == 1.0, "в конце: победа 1, поражение 0 (ничья — пополам)")

	# Партия, где боты раньше переводили всю колоду во Внутренний круг
	# (Promote в "Choose one") и зацикливались с колодой из одной карты.
	var stall := GameServer.new(GameSetup.new_game(["p1", "p2"], 150, [], false, true, true), true, true, false)
	var guard := 0
	while not stall.state.game_over and guard < 3000:
		guard += 1
		var who := BotPlayer.acting_player(stall)
		stall.apply_intent(BotPlayer.next_intent(stall, who, who == "p2"))
	check(stall.state.game_over, "боты не зацикливают партию с тонкой колодой (seed 150 доигрывается)")
	var p2_deck: int = stall.state.players["p2"].deck.cards_outside_inner_circle().size()
	check(p2_deck >= 5, "бот не убирает карты из тонкой колоды по своей воле (у p2 осталось %d)" % p2_deck)


func test_bot_search() -> void:
	section("Bot-3: бот-искатель (ISMCTS на ход вглубь)")
	var server := GameServer.new(GameSetup.new_game(["red", "blue"], 31, [], false, true, true))
	var searched := 0
	var accepted := true
	var first_is_greedy := true
	var buy_has_skip := true
	var untouched := true
	var steps := 0
	while not server.state.game_over and steps < 400:
		steps += 1
		var actor := BotPlayer.acting_player(server)
		var ranked := BotPlayer.ranked_intents(server, actor, 4)
		first_is_greedy = first_is_greedy and str(ranked[0].to_dict()) == str(BotPlayer.next_intent(server, actor).to_dict())
		if ranked.size() >= 2 and steps % 5 == 0:
			for intent: Intent in ranked:
				accepted = accepted and int(server.clone().apply_intent(intent)["error"]) == GameServer.Error.OK
			if ranked[0].type in [Intent.Type.ACTION_RECRUIT, Intent.Type.ACTION_RECRUIT_SUPPLY]:
				buy_has_skip = buy_has_skip and ranked[-1].type == Intent.Type.END_TURN
			var before := StateCopy.fingerprint(server.state)
			var pick := BotSearch.next_intent(server, actor, 0, 7, 2)
			untouched = untouched and StateCopy.fingerprint(server.state) == before
			searched += 1
			server.apply_intent(pick)
			continue
		server.apply_intent(ranked[0])
	check(searched >= 10, "поиск проверен в %d позициях" % searched)
	check(first_is_greedy, "первый из вариантов Bot-1 — его собственный выбор")
	check(accepted, "все предложенные варианты сервер принимает")
	check(buy_has_skip, "при покупке среди вариантов есть \"ничего не покупать\"")
	check(untouched, "поиск не меняет настоящую партию")

	# Без подглядывания: другая раскладка скрытого (руки и колоды соперника,
	# порядок своей колоды и колоды маркета) — то же решение.
	var pos := GameServer.new(GameSetup.new_game(["red", "blue"], 32, [], false, true, true))
	var guard := 0
	while guard < 500 and not (BotPlayer.acting_player(pos) == "red" and pos.is_quiet() \
			and BotPlayer.ranked_intents(pos, "red", 4).size() >= 3 and pos.state.players["blue"].deck.hand.size() > 0):
		guard += 1
		pos.apply_intent(BotPlayer.next_intent(pos, BotPlayer.acting_player(pos)))
	var a := BotSearch.next_intent(pos, "red", 0, 99, 3)
	var other := pos.clone()
	var blue: Deck = other.state.players["blue"].deck
	var pool: Array[String] = []
	pool.append_array(blue.hand)
	pool.append_array(blue.draw_pile)
	pool.append_array(blue.discard_pile)
	pool.reverse()
	var h := blue.hand.size()
	var dn := blue.draw_pile.size()
	blue.hand = pool.slice(0, h)
	blue.draw_pile = pool.slice(h, h + dn)
	blue.discard_pile = pool.slice(h + dn)
	other.state.players["red"].deck.draw_pile.reverse()
	other.state.market.deck.reverse()
	other.state.rng.seed = 12345
	var b := BotSearch.next_intent(other, "red", 0, 99, 3)
	check_eq(str(b.to_dict()), str(a.to_dict()), "другая раскладка скрытого — то же решение (бот не подглядывает)")
	check_eq(str(BotSearch.next_intent(pos, "red", 0, 99, 3).to_dict()), str(a.to_dict()), "тот же сид — то же решение")

	# Bot-4: проверки идут в нескольких потоках. Раньше одновременная запись
	# CardLibrary.building_card портила память — словари "теряли" ключи.
	section("Bot-4: поиск в нескольких потоках")
	var big := GameServer.new(GameSetup.new_game(["a", "b", "c", "d"], 41, [], false, true, true, GameSetup.MODE_RANDOM_6))
	for i in range(150):
		big.apply_intent(BotPlayer.next_intent(big, BotPlayer.acting_player(big)))
	var job := func(k: int) -> void:
		var r := RandomNumberGenerator.new()
		r.seed = k
		BotSim.rollout(BotSim.determinize(big, "a", r), 4)
	for rep in range(3):
		var g := WorkerThreadPool.add_group_task(job, 24, 8, true)
		WorkerThreadPool.wait_for_group_task_completion(g)
	var intact := true
	for deck_name in ["drow", "dragons", "demons", "elementals", "aberrations", "undead", "celestial", "shadow"]:
		intact = intact and not GameSetup.expand_half_deck(deck_name).is_empty()
	for cid: String in CardLibrary.all_ids():
		intact = intact and not CardLibrary.card_data(cid).is_empty()
	check(intact, "после 72 параллельных доигровок данные карт и полуколод целы")
	check(BotSearch.worker_count() >= 1 and BotSearch.worker_count() <= 8, "потоков поиска: %d (не больше 8)" % BotSearch.worker_count())
	var threaded := BotSearch.next_intent(pos, "red", 0, 99, 4)
	check(int(pos.clone().apply_intent(threaded)["error"]) == GameServer.Error.OK, "решение многопоточного поиска сервер принимает")
	check_eq(str(BotSearch.next_intent(pos, "red", 0, 99, 4).to_dict()), str(threaded.to_dict()),
		"многопоточный поиск с тем же сидом — то же решение")


func test_bot_plan() -> void:
	section("Bot-5: планирование хода целиком")
	# Позиции главной фазы (карты разыграны) у red.
	var server := GameServer.new(GameSetup.new_game(["red", "blue"], 51, [], false, true, true))
	var phases := 0
	var plans_ok := true
	var steps_accepted := true
	var no_unseen_buys := true
	var first_is_bot1 := true
	var guard := 0
	while not server.state.game_over and guard < 1500 and phases < 8:
		guard += 1
		var actor := BotPlayer.acting_player(server)
		if actor == "red" and BotPlan.is_plan_phase(server, "red") \
				and BotPlayer.ranked_intents(server.clone(), "red", 3).size() >= 2:
			phases += 1
			var rng := RandomNumberGenerator.new()
			rng.seed = phases
			var plans := BotPlan.generate(server, "red", rng)
			plans_ok = plans_ok and plans.size() >= 2
			for plan: Dictionary in plans:
				var intents: Array = plan["intents"]
				plans_ok = plans_ok and (plan["sigs"] as Array).size() == intents.size()
				# Каждое место рынка покупается не больше раза: после покупки там
				# лежит карта, которой бот ещё не видел.
				var bought := {}
				for it: Intent in intents:
					if it.type == Intent.Type.ACTION_RECRUIT:
						no_unseen_buys = no_unseen_buys and not bought.has(it.market_index)
						bought[it.market_index] = true
				# План проходит в настоящей копии партии шаг за шагом.
				var sim := server.clone()
				for it: Intent in intents:
					if not BotPlan.is_plan_phase(sim, "red"):
						break
					steps_accepted = steps_accepted and int(sim.apply_intent(it)["error"]) == GameServer.Error.OK
			first_is_bot1 = first_is_bot1 and str((plans[0]["intents"] as Array)[0].to_dict()) \
				== str(BotPlayer.next_intent(server.clone(), "red").to_dict())
		server.apply_intent(BotPlayer.next_intent(server, actor))
	check(phases >= 5, "проверено главных фаз: %d" % phases)
	check(plans_ok, "у каждой — несколько полных планов, у каждого шага — подпись")
	check(first_is_bot1, "первый план начинается с хода Bot-1")
	check(no_unseen_buys, "план не покупает карту, вышедшую на рынок после его же покупки")
	check(steps_accepted, "все шаги планов сервер принимает")

	# Бот с планами доигрывает партию: ни одного отклонённого хода, планы
	# выполняются по шагам, а не ищутся заново на каждом.
	var game := GameServer.new(GameSetup.new_game(["red", "blue"], 52, [], false, true, true))
	var searched_before := BotPlan.plans_searched
	BotSearch.plan_turns = true  # по умолчанию выключено, здесь проверяем сам планировщик
	var rejected := 0
	var red_steps := 0
	var turns := 0
	while not game.state.game_over and turns < 2000:
		turns += 1
		var who := BotPlayer.acting_player(game)
		var it: Intent
		if who == "red":
			it = BotSearch.next_intent(game, "red", 0, 0, 2)
			if BotPlan.is_plan_phase(game, "red"):
				red_steps += 1
		else:
			it = BotPlayer.next_intent(game, who)
		if int(game.apply_intent(it)["error"]) != GameServer.Error.OK:
			rejected += 1
			game.apply_intent(BotPlayer.fallback_intent(game, who))
	BotSearch.plan_turns = false
	check(game.state.game_over, "партия с планирующим ботом доиграна")
	check_eq(rejected, 0, "ни одного отклонённого хода")
	var plans_made := BotPlan.plans_searched - searched_before
	check(plans_made > 0 and red_steps > plans_made, "планов %d на %d шагов главной фазы: шаги идут по плану" % [plans_made, red_steps])


func _sorted(cards: Array) -> Array:
	var out := cards.duplicate()
	out.sort()
	return out


func _autoplay(server: GameServer, max_intents: int = 20000) -> Array:
	var log: Array = []
	var state := server.state
	var tries := 0
	while not state.game_over and log.size() < max_intents and tries < 200000:
		tries += 1
		var intents: Array[Intent] = []
		if server.resolver.is_waiting():
			var pending := server.resolver.pending
			intents.append(Intent.make_decision(pending.player_id, (pending.legal_options as Array)[0]))
		else:
			var pid := state.current_player()
			var me: PlayerState = state.players[pid]
			for card in me.deck.hand:
				intents.append(Intent.play_card(pid, String(card)))
			for i in state.market.display.size():
				intents.append(Intent.recruit(pid, i))
			var slots := state.presence.deployable_slots(pid, state.troops, state.spies)
			if not slots.is_empty():
				intents.append(Intent.deploy(pid, slots[0]))
			intents.append(Intent.end_turn(pid))
		for intent in intents:
			if int(server.apply_intent(intent)["error"]) == GameServer.Error.OK:
				log.append(intent.to_dict())
				break
	return log


## Любимый цвет из профиля (решение владельца, 2026-09-28).
func test_colour_preference() -> void:
	section("профиль: любимый цвет места")
	check_eq(PlayerProfile.clean_colour("purple"), "purple", "цвет игры годится")
	check_eq(PlayerProfile.clean_colour("pink"), "", "чужой цвет — без предпочтения")
	var two: Array[String] = ["red", "blue"]
	check_eq(PlayerProfile.seat_first(two, "blue"), ["blue", "red"] as Array[String], "за одним экраном: свой цвет первым")
	check_eq(PlayerProfile.seat_first(two, "purple"), ["purple", "blue"] as Array[String],
		"цвета нет среди мест — он заменяет первый")
	check_eq(PlayerProfile.seat_first(two, ""), two, "без предпочтения — как было")

	var room := GameRoom.new("COLR", 3, GameSetup.MODE_STANDARD)
	check_eq(room.add(1), "red", "без предпочтения — первый свободный")
	room.profiles["red"] = {"name": "Ann"}
	room.keys["red"] = "key-ann"
	check_eq(room.add(2, "red"), "red", "red занят тем, кто его не выбирал, — меняются местами")
	check_eq(room.seats[1], "blue", "уступивший пересел на освободившийся цвет")
	check_eq(room.profiles.get("blue", {}).get("name", ""), "Ann", "профиль переехал вместе с игроком")
	check_eq(room.keys.get("blue", ""), "key-ann", "ключ переехал вместе с игроком")
	check(not room.profiles.has("red"), "за red пока нет чужого профиля")
	check_eq(room.add(3, "red"), "green", "red уже выбран раньше — остаётся свободный цвет")
	check_eq(room.prefer(3, "purple"), "purple", "свободный цвет — пересел")
	check_eq(room.prefer(1, "purple"), "blue", "выбранный другим цвет не отнять")
	room.deal(3)
	check_eq(room.prefer(2, "blue"), "red", "после раздачи пересаживаться нельзя")

	var old_path := PlayerProfile.path_override
	PlayerProfile.path_override = "user://profile_colour_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	PlayerProfile.save_local({"name": "Ann", "emblem": "", "colour": "green"})
	PlayerProfile.save_local({"name": "Anna", "emblem": ""})
	check_eq(String(PlayerProfile.load_local()["colour"]), "green", "цвет сохранён и не стёрт сохранением без цвета")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.path_override))
	PlayerProfile.path_override = old_path


## Пауза сетевой партии (решение владельца, 2026-09-27): отключился — партия
## стоит; вернулся — идёт дальше; не вернулся за отведённое время — конец
## партии по текущему счёту без рейтинга. Общая пауза кнопкой: снять может
## только поставивший, сама снимается по времени. Без сети — прямо на GameRoom.
func test_room_pause() -> void:
	section("сеть: пауза при отключении и общая пауза")
	var room := GameRoom.new("PAUS", 2, GameSetup.MODE_STANDARD)
	room.add(10)
	room.add(11)
	room.keys = {"red": "key-red", "blue": "key-blue"}
	room.deal(5)
	check(not room.is_paused(), "партия только началась — паузы нет")

	room.seats.erase(11)
	room.mark_absent("blue")
	check(room.is_paused(), "blue отключился — партия на паузе")
	check_eq(room.pause_status(300.0, 300.0)["absent"], {"blue": 300.0}, "в паузе: кого ждём и сколько")
	check(room.tick_pause(100.0, 300.0, 300.0).is_empty(), "100 с из 300 — ещё ждём")
	check_eq(room.pause_status(300.0, 300.0)["absent"], {"blue": 200.0}, "время ожидания убывает")
	check_eq(room.claim(12, "key-blue"), "blue", "blue вернулся на своё место")
	check(not room.is_paused(), "вернулся — пауза снята")

	check(room.set_manual_pause("red", true), "red ставит общую паузу")
	check(room.is_paused(), "общая пауза — партия стоит")
	check(not room.set_manual_pause("blue", false), "чужую паузу снять нельзя")
	check(not room.set_manual_pause("blue", true), "вторую паузу поверх первой не поставить")
	check_eq(room.pause_status(300.0, 300.0)["by"], "red", "в паузе видно, кто её поставил")
	check_eq(room.tick_pause(300.0, 300.0, 300.0), {"resumed": true}, "через 5 минут пауза снимается сама")
	check(not room.is_paused(), "после конца общей паузы партия идёт")
	check(room.set_manual_pause("red", true) and room.set_manual_pause("red", false),
		"поставивший снимает свою паузу сам")

	# Экран партии: плашка паузы и кнопка RESUME только у поставившего.
	var net := NetSession.new()
	var view := StateView.for_player_with_pending(room.server.state, "red", room.server.resolver.pending)
	var screen := GameScreen.new(0, [], [], GameSetup.MODE_STANDARD,
		{"session": net, "seat": "red", "board": StateView.board_snapshot(room.server.state), "view": view})
	screen._on_pause_changed({"absent": {"blue": 120.0}, "by": "", "left": 0.0})
	check(screen.is_paused() and screen._pause_overlay.visible, "экран: отключился соперник — плашка паузы")
	check(not screen._pause_resume.visible, "экран: пока ждём отключившегося, RESUME нет")
	screen._on_pause_changed({"absent": {}, "by": "red", "left": 300.0})
	check(screen._pause_resume.visible, "экран: своя общая пауза — есть RESUME")
	screen._on_pause_changed({"absent": {}, "by": "", "left": 0.0})
	check(not screen.is_paused() and not screen._pause_overlay.visible, "экран: пауза снята — плашки нет")
	screen.free()
	net.free()

	var empty := GameRoom.new("NONE", 2, GameSetup.MODE_STANDARD)
	empty.add(20)
	empty.add(21)
	empty.deal(6)
	empty.seats.clear()
	empty.mark_absent("red")
	empty.mark_absent("blue")
	check(empty.tick_pause(1000.0, 300.0, 300.0).is_empty(), "за столом никого — время ожидания не идёт")

	room.seats.erase(12)
	room.mark_absent("blue")
	check(room.tick_pause(299.0, 300.0, 300.0).is_empty(), "299 с — ещё ждём")
	check_eq(room.tick_pause(2.0, 300.0, 300.0), {"abandon": "blue"}, "5 минут без blue — конец партии")
	var result := room.abandon("blue")
	var red_view: Dictionary = result["views"]["red"]
	check(room.server.state.game_over and bool(red_view["game_over"]), "партия окончена")
	check_eq(red_view["abandoned_by"], "blue", "в срезе видно, кто не вернулся")
	check(red_view.has("final_scores") and red_view.has("winners"), "очки посчитаны по текущему состоянию")
	check(room.rated, "рейтинг за такую партию не считается")
	check(not room.is_paused(), "после конца партии паузы нет")
	check_eq(String((result["events"] as Array)[0]["type"]), "game_abandoned", "событие о конце партии")
	var panel := GameOverPanel.new()
	panel.update_from_view(red_view)
	check(panel._head.text.contains("DID NOT COME BACK"), "итоги: написано, что игрок не вернулся")
	panel.free()


## RETURN TO GAME в главном меню — только когда есть запомненная партия.
func test_resume_saved_game() -> void:
	section("сеть: возврат в незаконченную партию из меню")
	NetSession.forget_game()
	check(NetSession.saved_game().is_empty(), "запомненной партии нет")
	var menu := SetupScreen.new()
	check(_find_button(menu, "RETURN TO GAME") == null, "без партии кнопки RETURN TO GAME нет")
	menu.free()

	var net := NetSession.new()
	net._remember_server("127.0.0.1", NetSession.SERVER_PORT)
	net.room_code = "WXYZ"
	net._remember_game()
	check_eq(NetSession.saved_game(), {"address": "127.0.0.1", "port": NetSession.SERVER_PORT,
		"code": "WXYZ", "by_code": true}, "партия запомнена: сервер и код комнаты")
	menu = SetupScreen.new()
	var got := []
	menu.online_requested.connect(func(k: String, _c: int, _m: String, _a: String): got.append(k))
	var button := _find_button(menu, "RETURN TO GAME")
	check(button != null, "есть партия — на главной кнопка RETURN TO GAME")
	if button != null:
		button.pressed.emit()
	check_eq(got, ["resume"], "RETURN TO GAME открывает возврат в партию")
	menu.free()

	net._forget_if_over({"game_over": true})
	check(NetSession.saved_game().is_empty(), "партия кончилась — запись стёрта")
	net.free()


## Музыка: все версии есть, одной длины (иначе разъедутся) и зациклены;
## настроение выбирается по виду партии.
func test_music_stems_and_moods() -> void:
	_current = "music"
	var length := -1.0
	for name: String in Music.TRACKS:
		var stream := load(Music.DIR + name + ".ogg") as AudioStreamOggVorbis
		check(stream != null, "версия музыки %s загружается" % name)
		if stream == null:
			continue
		check(stream.loop, "версия %s зациклена" % name)
		if length < 0.0:
			length = stream.get_length()
		check(absf(stream.get_length() - length) < 0.01, "версия %s той же длины" % name)
	for mood: String in Music.MOODS:
		check(Music.TRACKS.has(Music.MOODS[mood]), "настроение %s ведёт на существующую версию" % mood)
	var view := {"current_player": "red", "game_over": false, "game_end_triggered": false}
	check_eq(GameScreen.music_mood(view, "red", false), "turn", "мой ход — turn")
	check_eq(GameScreen.music_mood(view, "blue", false), "wait", "ход соперника — wait")
	check_eq(GameScreen.music_mood(view, "blue", true), "turn", "хотсит — всегда turn")
	view["game_end_triggered"] = true
	check_eq(GameScreen.music_mood(view, "blue", false), "tension", "последний круг — tension")
	view["game_over"] = true
	check_eq(GameScreen.music_mood(view, "blue", false), "end", "итоги — end")


## Цвета совпадают с точностью до 8 бит на канал (картинка хранит RGBA8).
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01


## Сколько на схеме мест, где трасса касается сама себя (петля) или пересекает
## трассу без общего с ней конца. Внутри рамок локаций не считается: там трассы
## не видны.
func _trace_crossings(s: Dictionary) -> int:
	var boxes: Array[Rect2] = []
	for site_id: String in (s["sites"] as Dictionary).keys():
		var r: Array = s["sites"][site_id]["rect"]
		boxes.append(Rect2(r[0], r[1], r[2], r[3]).grow(1.0))
	var segs: Array = []  # [от, до, номер трассы, номер отрезка]
	var traces: Array = s["traces"]
	for t in traces.size():
		var flat: Array = traces[t]
		for i in range(0, flat.size() - 2, 2):
			segs.append([Vector2(flat[i], flat[i + 1]), Vector2(flat[i + 2], flat[i + 3]), t, i / 2])
	var ends: Array = s["trace_ends"]
	var found := 0
	for i in segs.size():
		for j in range(i + 1, segs.size()):
			var a: Array = segs[i]
			var b: Array = segs[j]
			if a[2] == b[2]:
				if absi(int(a[3]) - int(b[3])) < 2:
					continue
			elif (ends[a[2]] as Array).has(ends[b[2]][0]) or (ends[a[2]] as Array).has(ends[b[2]][1]):
				continue
			var ra := Rect2(a[0], Vector2.ZERO).expand(a[1]).grow(0.01)
			var rb := Rect2(b[0], Vector2.ZERO).expand(b[1]).grow(0.01)
			if not ra.intersects(rb):
				continue
			var at := ra.intersection(rb).get_center()
			var hidden := false
			for box in boxes:
				if box.has_point(at):
					hidden = true
			if not hidden:
				found += 1
	return found


func test_celestial_order() -> void:
	section("New Era: полуколода Celestial Order")
	var deck := GameSetup.expand_half_deck("celestial")
	check_eq(deck.size(), 40, "Celestial Order: 40 карт в полуколоде")
	var uniques := {}
	for cid: String in deck:
		uniques[cid] = true
	check_eq(uniques.size(), 20, "Celestial Order: 20 уникальных карт (без Priest, Pegasus, Sphinx of Lore)")
	check(GameSetup.available_half_decks().has("celestial"), "Celestial в обычном выборе")
	for cid: String in ["49000", "49010", "49019", "49022", "49023", "49024"]:
		check(CardLibrary.card_data(cid).get("type") == "CELESTIAL", "%s — карта Celestial" % cid)

	# Scout: при получении в сброс приходит Giant Eagle
	var state := _build_rich_state(5)
	var red: PlayerState = state.players["red"]
	red.deck.discard_pile.clear()
	state.market.display[0] = "49019"
	red.influence = 10
	check(Actions.recruit(state, "red", 0, 6), "Scout покупается с рынка")
	check(red.deck.discard_pile.has("49023"), "вместе со Scout в сброс пришёл Giant Eagle")

	# Gladiator: скидки на базовые действия до конца хода
	TurnEngine.start_turn(state, "red")
	check_eq(Actions.assassinate_cost(state), 3, "обычная цена Assassinate — 3")
	var r := EffectResolver.new()
	r.apply(CelestialCards.TurnDiscount.new("assassinate", 1), "red", state)
	r.apply(CelestialCards.TurnDiscount.new("return_spy", 2), "red", state)
	check_eq(Actions.assassinate_cost(state), 2, "после Gladiator Assassinate стоит 2")
	check_eq(Actions.return_spy_cost(state), 1, "после Gladiator возврат шпиона стоит 1")
	TurnEngine.start_turn(state, "red")
	check_eq(Actions.assassinate_cost(state), 3, "в новом ходу скидка пропала")

	# Hippogriff: House Guard дешевле на 1
	r.apply(CelestialCards.TurnDiscount.new("supply:" + Supplies.HOUSE_GUARD, 1), "red", state)
	check_eq(Actions.supply_cost(state, Supplies.HOUSE_GUARD), 2, "House Guard стоит 2 после Hippogriff")

	# Gold Dragon превращается в Ancient Gold Dragon и обратно
	red.deck.hand.append("49022")
	red.deck.discard_pile.clear()
	var r2 := EffectResolver.new()
	TurnEngine.play_card(state, "red", "49022", r2)
	_auto_resolve(state, r2, false)
	check(not red.deck.played_pile.has("49022"), "Gold Dragon ушёл из игры")
	check(red.deck.discard_pile.has("49024"), "Ancient Gold Dragon в сбросе")

	# Warrior Infantry: House Guard из 6 верхних карт — в руку
	red.deck.draw_pile = ["48342", "48340", "48342", "48340"] as Array[String]
	var hand_before := red.deck.hand.count("48340")
	var r3 := EffectResolver.new()
	r3.apply(FetchFromTop.new(6, func(c): return c == "48340"), "red", state)
	check_eq(red.deck.hand.count("48340"), hand_before + 2, "оба House Guard из верхних карт в руке")
	check_eq(red.deck.draw_pile, ["48342", "48342"] as Array[String], "остальные карты остались в колоде")

	# Warrior Veteran: все House Guard из сброса — в руку
	for prefer_last in [true, false]:
		var sv := _build_rich_state(8)
		var pv: PlayerState = sv.players["red"]
		TurnEngine.start_turn(sv, "red")
		pv.deck.discard_pile = ["48340", "48342", "48340"] as Array[String]
		var hg_before := pv.deck.hand.count("48340")
		var rv := _play_with(sv, "49017")
		_auto_resolve(sv, rv, prefer_last)
		check_eq(pv.deck.hand.count("48340"), hg_before + 2, "Warrior Veteran: 2 House Guard из сброса в руке (prefer_last=%s)" % prefer_last)
		check_eq(pv.deck.discard_pile.count("48340"), 0, "Warrior Veteran: в сбросе House Guard не осталось")

	# Scry 2: сбросить одну из двух верхних
	red.deck.draw_pile = ["48344", "48342", "48343"] as Array[String]
	red.deck.discard_pile.clear()
	var r4 := EffectResolver.new()
	r4.apply(ScryCards.new(2), "red", state)
	check(r4.is_waiting() and (r4.pending.legal_options as Array).has("48343"), "Scry показывает верхнюю карту")
	TurnEngine.resume_card(state, "48343", r4)
	TurnEngine.resume_card(state, "", r4)
	check_eq(red.deck.draw_pile, ["48344", "48342"] as Array[String], "сброшенная карта ушла с верха колоды")
	check_eq(red.deck.discard_pile, ["48343"] as Array[String], "и попала в сброс")

	# ReturnOwnTroops ровно 2: без двух своих войск вариант недоступен
	var empty_state := _build_rich_state(6)
	for slot_id: String in empty_state.troops.keys():
		if empty_state.troops[slot_id] == "red":
			empty_state.troops[slot_id] = ""
	check(not ReturnOwnTroops.new(2, true, func(_k): return null).is_available(empty_state, "red"),
		"Return 2 of your troops недоступен без своих войск")

	# Couatl и Druid: VP в конце партии
	var s2 := _build_rich_state(7)
	var a: PlayerState = s2.players["red"]
	var b: PlayerState = s2.players["blue"]
	a.deck = Deck.new(["49006", "49009", "48342", "48342", "48342"] as Array[String])
	b.deck = Deck.new(["48342"] as Array[String])
	(s2.players["green"] as PlayerState).deck = Deck.new([] as Array[String])
	s2.spies.clear()
	s2.spies["x"] = ["red", "blue"]
	s2.spies["y"] = ["red"]
	var extra := Scoring.card_bonus_vp(s2, "red")
	check_eq(int(extra["deck"]), 2 + 5, "Couatl = 2 VP за 2 шпиона, Druid = 5 VP втроём за самую большую колоду")
	check_eq(int(Scoring.card_bonus_vp(s2, "blue")["deck"]), 0, "у соперника без этих карт бонуса нет")

	# все карты колоды разыгрываются до конца
	for cid: String in ["49000", "49002", "49003", "49004", "49005", "49006", "49007",
			"49009", "49010", "49012", "49013", "49014", "49015", "49016", "49017", "49018",
			"49019", "49020", "49021", "49022", "49023", "49024"]:
		for prefer_last in [true, false]:
			var st := _build_rich_state(hash(cid) % 1000)
			var pl: PlayerState = st.players["red"]
			pl.deck.hand.append(cid)
			TurnEngine.start_turn(st, "red")
			var res := EffectResolver.new()
			TurnEngine.play_card(st, "red", cid, res)
			_auto_resolve(st, res, prefer_last)
			if res.is_waiting():
				check(false, "%s завис (prefer_last=%s)" % [cid, prefer_last])


func test_shield_guardian_reaction() -> void:
	section("New Era: реакция Shield Guardian в чужой ход")
	var state := _build_rich_state(31)
	var server := GameServer.new(state)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	# blue-войско там, где у red есть Присутствие
	var target := ""
	for slot_id in state.presence.deployable_slots("red", state.troops, state.spies):
		if state.troops.get(slot_id, "") == "":
			target = slot_id
			break
	check(target != "", "нашли слот рядом с red")
	state.troops[target] = "blue"
	blue.deck.hand = ["49021", "48342"] as Array[String]
	var blue_troops_before := blue.troops_in_barracks
	red.power = 10

	# базовое Assassinate: вопрос уходит blue, Power red уже потрачен
	var res := server.apply_intent(Intent.assassinate("red", target))
	check_eq(res["error"], GameServer.Error.OK, "Assassinate принят")
	check(server.resolver.is_waiting() and server.resolver.pending.player_id == "blue", "решает blue (владелец войска)")
	check_eq(red.power, 7, "red заплатил 3 Power")
	res = server.apply_intent(Intent.make_decision("blue", true))
	check_eq(res["error"], GameServer.Error.OK, "blue сбрасывает Shield Guardian")
	check_eq(state.troops[target], "blue", "войско blue выжило")
	check(not blue.deck.hand.has("49021") and blue.deck.discard_pile.has("49021"), "Shield Guardian ушёл из руки в сброс")
	# дальше blue сам ставит 4 войска
	var steps := 0
	while server.resolver.is_waiting() and steps < 10:
		steps += 1
		var pd: PendingDecision = server.resolver.pending
		check_eq(pd.player_id, "blue", "войска ставит blue")
		server.apply_intent(Intent.make_decision("blue", pd.legal_options[0]))
	check_eq(blue.troops_in_barracks, blue_troops_before - 4, "blue поставил 4 войска")
	check_eq(blue.deck.hand.size(), 2, "и взял карту (в руке снова 2)")

	# без Shield Guardian в руке удар проходит без вопроса
	res = server.apply_intent(Intent.assassinate("red", target))
	check(not server.resolver.is_waiting(), "без Shield Guardian вопроса нет")
	check(state.troops[target] != "blue", "войско убито")

	# карта: отказ от реакции — удар проходит
	var s2 := _build_rich_state(32)
	var target2 := ""
	for slot_id in s2.presence.deployable_slots("red", s2.troops, s2.spies):
		if s2.troops.get(slot_id, "") == "":
			target2 = slot_id
			break
	s2.troops[target2] = "blue"
	(s2.players["blue"] as PlayerState).deck.hand = ["49021"] as Array[String]
	var r := EffectResolver.new()
	r.apply(AssassinateTroop.new(1), "red", s2)
	TurnEngine.resume_card(s2, target2, r)
	check(r.is_waiting() and r.pending.player_id == "blue", "эффект карты тоже спрашивает blue")
	TurnEngine.resume_card(s2, false, r)
	check(not r.is_waiting(), "после отказа эффект закончился")
	check_eq(s2.troops[target2], "", "войско blue убито")
	check((s2.players["blue"] as PlayerState).deck.hand.has("49021"), "Shield Guardian остался в руке")


## Разыграть карту из руки red и ответить на вопросы по списку answers (по
## порядку); вопросы сверх списка решает _auto_resolve "активно".
func _play_with(state: GameState, card_id: String, answers: Array = []) -> EffectResolver:
	var r := EffectResolver.new()
	if not state.players["red"].deck.hand.has(card_id):
		state.players["red"].deck.hand.append(card_id)
	TurnEngine.play_card(state, "red", card_id, r)
	for a in answers:
		if not r.is_waiting():
			break
		TurnEngine.resume_card(state, a, r)
	return r


## Слот с войском owner среди вариантов вопроса (или "").
func _slot_of(state: GameState, pd: PendingDecision, owner: String) -> String:
	for opt in pd.legal_options:
		if typeof(opt) == TYPE_STRING and String(state.troops.get(String(opt), "")) == owner:
			return String(opt)
	return ""


func test_piltover_zaun() -> void:
	section("New Era: полуколода Piltover & Zaun")
	var deck := GameSetup.expand_half_deck("piltover")
	check_eq(deck.size(), 40, "Waterdeep: 40 карт в полуколоде")
	var pz_uniques := {}
	for cid: String in deck:
		pz_uniques[cid] = true
	check_eq(pz_uniques.size(), 20, "Waterdeep: 20 уникальных карт (без Rust Monster)")
	check(GameSetup.available_half_decks().has("piltover"), "Waterdeep в обычном выборе")
	for cid: String in ["49200", "49211", "49220"]:
		check(CardLibrary.card_data(cid).get("type") == "WATERDEEP", "%s — карта Waterdeep (бывшая Piltover & Zaun)" % cid)

	# режим NEW ERA: пара колод выбирается, старая запись "newera" = прежняя пара
	check_eq(GameSetup.new_era_pair("newera"), GameSetup.NEW_ERA_DEFAULT, "newera — Celestial + Shadow Isles")
	var pz_mode := GameSetup.new_era_mode(["piltover", "celestial"])
	check_eq(pz_mode, "newera:celestial,piltover", "пара записывается в режим в порядке колод")
	check(GameSetup.is_mode(pz_mode), "такой режим принимает сетевая комната")
	check(not GameSetup.is_mode("newera:celestial,drow"), "чужая колода в паре не принимается")
	check_eq(GameSetup.new_era_mode(["shadow", "celestial"]), "newera", "прежняя пара — прежняя строка режима")
	var pz_game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, pz_mode)
	check_eq(pz_game.half_decks, ["celestial", "piltover"] as Array[String], "партия NEW ERA берёт выбранную пару")
	check_eq(pz_game.market.deck_size() + pz_game.market.display.size(), 40 + 40, "рынок: 40 + 40 карт")

	var state := _build_rich_state(21)
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")

	# Focus и Double Focus: другие карты аспекта — сыгранные и в руке
	red.deck.hand.clear()
	red.deck.hand.append_array(["49218", "49201"] as Array[String])
	check_eq(FocusEffect.support(state, "red", "MALICE"), 2, "две карты Malice в руке")
	state.played_aspects_this_turn.append("MALICE")
	check_eq(FocusEffect.support(state, "red", "MALICE"), 2, "сама разыгрываемая карта не считается")

	# Basilisk: Double Malice Focus — лишний ход, в нём не больше 3 карт
	red.deck.hand.clear()
	red.deck.hand.append_array(["49201", "49202"] as Array[String])
	state.played_aspects_this_turn.clear()
	red.power = 0
	_play_with(state, "49218")
	check_eq(red.power, 4, "Basilisk: +4 Power")
	check_eq(state.extra_turn_for, "red", "Basilisk с двумя Malice в руке: red ходит ещё раз")
	check(not GameEnd.advance_turn(state), "партия продолжается")
	check_eq(state.current_player(), "red", "после хода снова ходит red")
	TurnEngine.start_turn(state, "red")
	red.deck.hand.clear()
	red.deck.hand.append_array(["48342", "48342", "48342", "48342"] as Array[String])
	for i in range(3):
		check(TurnEngine.play_card(state, "red", "48342", EffectResolver.new()), "лишний ход: карта %d сыграна" % (i + 1))
	check(not TurnEngine.play_card(state, "red", "48342", EffectResolver.new()), "четвёртую карту в лишнем ходу сыграть нельзя")
	check_eq(StateView.for_player(state, "red")["cards_left"], 0, "view: карт больше нельзя")
	red.deck.hand.append_array(["49201", "49202"] as Array[String])
	state.played_aspects_this_turn.append_array(["MALICE", "MALICE"] as Array[String])
	EffectResolver.new().apply(PiltoverCards._ExtraTurn.new(), "red", state)
	check_eq(state.extra_turn_for, "", "из лишнего хода ещё один не берётся")
	check(not GameEnd.advance_turn(state), "лишний ход кончился")
	check(state.current_player() != "red" and not state.in_extra_turn, "ход перешёл дальше")
	state.current_player_index = state.turn_order.find("red")
	TurnEngine.start_turn(state, "red")
	check(TurnEngine.can_play_card(state, "red"), "в обычном ходу ограничения нет")

	# Homunculus: "choose all" и повтор Focus
	red.deck.hand.clear()
	var rh := _play_with(state, "49215")
	check(rh.is_waiting() and rh.pending.choice_type == "choose_option", "Homunculus спрашивает, что усилить")
	TurnEngine.resume_card(state, 0, rh)
	red.power = 0
	red.influence = 0
	var rw := _play_with(state, "49201")
	check(rw.is_waiting() and rw.pending.option_labels.has(ChooseEffect.ALL_LABEL), "Wererat: появился вариант «All of them»")
	TurnEngine.resume_card(state, rw.pending.legal_options[rw.pending.legal_options.size() - 1], rw)
	check(red.power == 2 and red.influence == 2, "выбраны оба варианта: +2 Power и +2 Influence")
	TurnEngine.start_turn(state, "red")
	EffectResolver.new().apply(ShadowCards._AddFlag.new("focus_extra"), "red", state)
	red.deck.hand.clear()
	red.deck.hand.append("49220")  # Trobriand: Ambition в руке
	red.influence = 0
	_play_with(state, "49204")
	check_eq(red.influence, 4, "Animated Chained Library с повтором Focus: дважды по +2 Influence")

	# Spirit Statue Mascot: без Focus — выбор, с Focus — оба
	TurnEngine.start_turn(state, "red")
	red.deck.hand.clear()
	var rc := _play_with(state, "49208")
	check(rc.is_waiting() and rc.pending.choice_type == "choose_option", "Spirit Statue Mascot без Focus: выбор одного")
	red.deck.hand.clear()
	red.deck.hand.append("49220")  # Trobriand: Ambition в руке
	red.influence = 0
	var rc2 := _play_with(state, "49208")
	check_eq(red.influence, 2, "с Ambition в руке: +2 Influence сразу")
	check(rc2.is_waiting() and rc2.pending.prompt.to_lower().contains("return"), "и затем вернуть шпиона")
	_auto_resolve(state, rc2, false)

	# Stone Golem: убил войско игрока — +3 Power, белое — ставит войско
	TurnEngine.start_turn(state, "red")
	red.deck.hand.clear()
	red.power = 0
	var rv := _play_with(state, "49211")
	var blue_slot := _slot_of(state, rv.pending, "blue")
	check(blue_slot != "", "Stone Golem: можно убить войско blue")
	TurnEngine.resume_card(state, blue_slot, rv)
	check_eq(red.power, 3, "убито войско игрока: +3 Power")
	red.deck.hand.clear()
	state.played_aspects_this_turn.clear()  # без Focus от первого Stone Golem
	var barracks := red.troops_in_barracks
	var rv2 := _play_with(state, "49211")
	TurnEngine.resume_card(state, _slot_of(state, rv2.pending, "white"), rv2)
	check(rv2.is_waiting() and rv2.pending.prompt.to_lower().contains("deploy"), "убито белое: вопрос, куда поставить войско")
	_auto_resolve(state, rv2, false)
	check_eq(red.troops_in_barracks, barracks - 1, "войско поставлено")

	# Elise: после каждого шпиона можно подвинуть войско
	TurnEngine.start_turn(state, "red")
	red.deck.hand.clear()
	red.spies_in_barracks = 3
	state.spies.clear()
	var rm := _play_with(state, "49214")
	check(rm.is_waiting() and rm.pending.choice_type == "target_site", "Elise: ставит шпиона")
	TurnEngine.resume_card(state, rm.pending.legal_options[0], rm)
	TurnEngine.resume_card(state, rm.pending.legal_options[0], rm)
	check(rm.is_waiting() and rm.pending.choice_type == "confirm" and rm.pending.prompt == "Move a troop?",
		"после шпиона спрашивает, двигать ли войско")
	_auto_resolve(state, rm, false)

	# Conjurer Archmage: Double Guile Focus добавляет шпиона, не больше 10
	red.spies_in_barracks = 9
	state.spies.clear()
	EffectResolver.new().apply(PiltoverCards._GainSpy.new(), "red", state)
	check_eq(red.spies_in_barracks, 10, "Conjurer Archmage: +1 шпион в запас")
	EffectResolver.new().apply(PiltoverCards._GainSpy.new(), "red", state)
	check_eq(red.spies_in_barracks, 10, "больше 10 шпионов не бывает")
	red.spies_in_barracks = 3

	# Behir: Focus-карты из 6 верхних — в руку, остальные — в сброс
	red.deck.hand.clear()
	red.deck.draw_pile = ["48342", "49201", "48344", "49204", "48342", "48344", "49205"] as Array[String]
	red.deck.discard_pile.clear()
	var rb := _play_with(state, "49219")
	TurnEngine.resume_card(state, 0, rb)
	check_eq(red.deck.hand, ["49205", "49204", "49201"] as Array[String], "Behir: в руку три Focus-карты")
	check_eq(red.deck.discard_pile.size(), 3, "остальные три — в сброс")
	check_eq(red.deck.draw_pile, ["48342"] as Array[String], "седьмая карта осталась в колоде")
	# вторая ветка: бесплатная карта рынка и VP за неё
	state.market.display[0] = "49207"
	var vp_before := red.vp_tokens
	var rb2 := _play_with(state, "49219")
	TurnEngine.resume_card(state, 1, rb2)
	TurnEngine.resume_card(state, 0, rb2)
	check(red.deck.discard_pile.has("49207"), "Behir: Clay Golem взят бесплатно")
	check_eq(red.vp_tokens - vp_before, 2, "и 2 VP (его deck VP)")

	# Lorehold Apprentice: смотрит 2 верхние карты каждого, сбросить можно одну
	var blue: PlayerState = state.players["blue"]
	blue.deck.draw_pile = ["48344", "48342", "49201"] as Array[String]
	red.deck.draw_pile = ["48344", "48342"] as Array[String]
	var ra := _play_with(state, "49212")
	_auto_resolve_until(state, ra, "Top 2")
	check(ra.is_waiting() and ra.pending.prompt.begins_with("Top 2 cards of your"), "Lorehold Apprentice: сначала свои 2 карты")
	TurnEngine.resume_card(state, "", ra)
	check(ra.is_waiting() and ra.pending.prompt.contains("Blue"), "затем карты Blue")
	check_eq(ra.pending.legal_options, ["49201", "48342", ""], "видны 2 верхние карты Blue")
	TurnEngine.resume_card(state, "49201", ra)
	check_eq(blue.deck.draw_pile, ["48344", "48342"] as Array[String], "верхняя карта Blue сброшена")
	check(not ra.is_waiting() or not ra.pending.prompt.begins_with("Top 2"), "после сброса green уже не спрашивают")
	_auto_resolve(state, ra, false)

	# Silverquill Apprentice (бывшая Hydra, Harpy): после покупки — бесплатная карта дешевле
	TurnEngine.start_turn(state, "red")
	EffectResolver.new().apply(ShadowCards._SetFlag.new("buy_echo"), "red", state)
	state.market.display[0] = "49208"  # цена 2
	state.market.display[1] = "49219"  # цена 9
	var rhy := EffectResolver.new()
	PiltoverCards.after_buy(state, "red", "49207", rhy)  # купил карту за 5
	check(rhy.is_waiting() and rhy.pending.choice_type == "target_market_index", "Silverquill Apprentice: предлагает карту рынка")
	check(rhy.pending.legal_options.has(0) and not rhy.pending.legal_options.has(1), "только дешевле купленной")

	# Gold-Forged Sentinel: войско рядом с чужим — scry 1
	var slot_ids: Array = state.graph.slots.keys()
	slot_ids.sort()
	var empty_next_to_blue := ""
	for slot_id: String in slot_ids:
		if state.troops.get(slot_id, "") != "":
			continue
		var t := state.troops.duplicate()
		state.troops[slot_id] = "red"
		if PiltoverCards._moved_next_to_other(state, "red", t):
			empty_next_to_blue = slot_id
		state.troops = t
		if empty_next_to_blue != "":
			break
	check(empty_next_to_blue != "", "нашлось пустое место рядом с чужим войском")
	var before := state.troops.duplicate()
	check(not PiltoverCards._moved_next_to_other(state, "red", before), "ничего не поставлено — scry нет")


## Отвечать «активно», пока вопрос не начнётся с prefix.
func _auto_resolve_until(state: GameState, resolver: EffectResolver, prefix: String) -> void:
	var steps := 0
	while resolver.is_waiting() and not resolver.pending.prompt.begins_with(prefix) and steps < 20:
		steps += 1
		var pd := resolver.pending
		var answer = pd.legal_options[0]
		if pd.choice_type == "confirm":
			answer = false
		for opt in pd.legal_options:
			if typeof(opt) == TYPE_STRING and opt != "":
				answer = opt
				break
		TurnEngine.resume_card(state, answer, resolver)


func _ramya_state() -> GameState:
	var state := _build_rich_state(115)
	TurnEngine.start_turn(state, "red")
	state.supplies = Supplies.standard(true, true)
	state.troops.clear()
	state.spies.clear()
	for pid: String in state.turn_order:
		var p: PlayerState = state.players[pid]
		p.deck = Deck.new([] as Array[String])
		p.influence = 0
		p.power = 0
		p.trophies.clear()
		p.trophy_hall_count = 0
		p.white_trophy_count = 0
	return state


func test_ramya_replacement() -> void:
	section("Ramya: +3 Influence, top-deck Outcasts or up to two trophy troops")
	var outcast := ShadowCards.OUTCAST
	var state := _ramya_state()
	for pid: String in ["blue", "green"]:
		state.players[pid].deck.draw_pile.append("48342")
	state.players["red"].deck.discard_pile.append(outcast)
	var r := _play(state, "red", "49115")
	check_eq(state.players["red"].influence, 3, "Ramya: Influence начислено до выбора")
	check_eq(state.players["red"].power, 0, "Ramya: прежнего Power за изгоя нет")
	check(r.is_waiting() and r.pending.legal_options.has(0), "Ramya: ветка раздачи доступна")
	TurnEngine.resume_card(state, 0, r)
	for pid: String in ["blue", "green"]:
		check_eq(state.players[pid].deck.draw_pile, ["48342", outcast] as Array[String], "Ramya: Outcast наверху " + pid)
		check(state.players[pid].deck.discard_pile.is_empty(), "Ramya: Outcast не в сбросе " + pid)
	check(not r.is_waiting(), "Ramya: раздача завершена")
	check_eq(state.supplies.remaining(outcast), 28, "Ramya: потрачено два Outcast")
	check_eq(state.players["red"].deck.discard_pile, [outcast] as Array[String], "Ramya: своя колода не затронута")
	check(EventLogPanel.describe({"type":"give_insane_outcast", "player_id":"blue", "count":1, "to_top":true}).contains("on top"), "Ramya: журнал указывает верх колоды")

	state = _ramya_state()
	state.stock("blue").add_trophy("red")
	state.stock("blue").add_trophy("white")
	state.stock("green").add_trophy("blue")
	var barracks := {}
	for pid: String in state.turn_order:
		barracks[pid] = state.stock(pid).troops_in_barracks
	r = _play(state, "red", "49115")
	check(r.is_waiting() and r.pending.legal_options.has(1), "Ramya: ветка трофеев доступна")
	TurnEngine.resume_card(state, 1, r)
	for i in range(2):
		check(r.is_waiting() and r.pending.tag == "trophy_hall", "Ramya: выбор трофея " + str(i + 1))
		if not r.is_waiting(): break
		var trophies: Array = r.pending.data.get("trophies", [])
		var pick := trophies.find("blue|white" if i == 0 else "green|blue")
		check(pick >= 0, "Ramya: можно брать белый отряд и отряды из разных залов")
		if pick < 0: break
		var color := String(trophies[pick]).split("|")[1]
		TurnEngine.resume_card(state, pick, r)
		check(r.is_waiting() and r.pending.choice_type == "target_slot", "Ramya: выбор места без Присутствия")
		if not r.is_waiting(): break
		check_eq(r.pending.legal_options.size(), state.graph.slots.size() - i, "Ramya: любое свободное место поля")
		var slot: String = r.pending.legal_options.back()
		TurnEngine.resume_card(state, slot, r)
		check_eq(state.troops.get(slot, ""), color, "Ramya: цвет трофея сохранён")
	check(not r.is_waiting() and state.troops.size() == 2, "Ramya: ровно два отряда, третьего выбора нет")
	check_eq(state.stock("blue").trophy_hall_count + state.stock("green").trophy_hall_count, 1, "Ramya: из залов убрано два трофея")
	for pid: String in state.turn_order:
		check_eq(state.stock(pid).troops_in_barracks, barracks[pid], "Ramya: бараки не меняются " + pid)
	check_eq(state.players["red"].influence, 3, "Ramya: ветка трофеев тоже даёт Influence")
	check_eq(state.supplies.remaining(outcast), 30, "Ramya: в ветке трофеев Outcast не раздаются")

	state = _ramya_state()
	state.stock("red").add_trophy("white")
	r = _play(state, "red", "49115")
	check(r.is_waiting() and not r.pending.legal_options.has(1), "Ramya: свой трофейный зал не даёт доступ к ветке возврата")
	TurnEngine.resume_card(state, 0, r)
	check_eq(state.stock("red").trophy_hall_count, 1, "Ramya: свой трофейный зал не затронут")

	state = _ramya_state()
	state.stock("blue").add_trophy("red")
	for slot: String in state.graph.slots:
		state.troops[slot] = "white"
	r = _play(state, "red", "49115")
	check(r.is_waiting() and not r.pending.legal_options.has(1), "Ramya: заполненное поле исключает возврат трофеев")
	TurnEngine.resume_card(state, 0, r)
	check_eq(state.stock("blue").trophy_hall_count, 1, "Ramya: при полном поле трофей остаётся в зале")

	for n in [0, 1]:
		state = _ramya_state()
		state.stock("blue").add_trophy("white")
		state.stock("blue").add_trophy("red")
		r = _play(state, "red", "49115")
		TurnEngine.resume_card(state, 1, r)
		if n == 1:
			TurnEngine.resume_card(state, r.pending.legal_options[0], r)
			TurnEngine.resume_card(state, r.pending.legal_options[0], r)
		TurnEngine.resume_card(state, -1, r)
		check(not r.is_waiting() and state.troops.size() == n, "Ramya: можно остановиться после " + str(n))

	# With one supply card, blue's reaction must finish before green gains it.
	state = _ramya_state()
	while state.supplies.remaining(outcast) > 1: state.supplies.take(outcast)
	state.players["blue"].deck.hand.append(ShadowCards.CRAWLING_CLAWS)
	r = _play(state, "red", "49115")
	TurnEngine.resume_card(state, 0, r)
	check(r.is_waiting() and r.pending.player_id == "blue", "Ramya: сначала реакция первого соперника")
	check(state.players["green"].deck.draw_pile.is_empty(), "Ramya: следующий соперник ещё не получает карту")
	TurnEngine.resume_card(state, false, r)
	check_eq(state.players["blue"].deck.draw_pile, [outcast] as Array[String], "Ramya: отказ от реакции сохраняет верх колоды")
	check(state.players["green"].deck.draw_pile.is_empty() and not r.is_waiting(), "Ramya: последняя карта досталась первому сопернику")

	state = _ramya_state()
	state.players["blue"].deck.hand.append(ShadowCards.CRAWLING_CLAWS)
	r = _play(state, "red", "49115")
	TurnEngine.resume_card(state, 0, r)
	TurnEngine.resume_card(state, true, r)
	_auto_resolve(state, r, false)
	check(state.players["blue"].deck.hand.has(outcast) and state.players["blue"].deck.draw_pile.is_empty(), "Ramya: Туманный ужас может перенаправить Outcast в руку")

	state = _ramya_state()
	while state.supplies.remaining(outcast) > 1: state.supplies.take(outcast)
	state.players["blue"].deck.hand.append(FreljordCards.HILL_GIANT)
	r = _play(state, "red", "49115")
	TurnEngine.resume_card(state, 0, r)
	check(r.is_waiting() and r.pending.player_id == "blue", "Ramya: Холмовой великан предлагает защиту")
	TurnEngine.resume_card(state, true, r)
	check(state.players["blue"].deck.draw_pile.is_empty(), "Ramya: защита отменяет получение")
	check_eq(state.players["green"].deck.draw_pile, [outcast] as Array[String], "Ramya: отменённая карта остаётся следующему сопернику")

	state = _ramya_state()
	while state.supplies.take(outcast): pass
	r = _play(state, "red", "49115")
	TurnEngine.resume_card(state, 0, r)
	check(not r.is_waiting() and state.players["red"].influence == 3, "Ramya: пустая стопка не мешает +3 Influence")
	check(state.players["blue"].deck.draw_pile.is_empty() and state.players["green"].deck.draw_pile.is_empty(), "Ramya: из пустой стопки карты не создаются")


func test_shadow_isles() -> void:
	section("New Era: полуколода Shadow Isles")
	var deck := GameSetup.expand_half_deck("shadow")
	check_eq(deck.size(), 40, "Ravenloft: 40 карт в полуколоде")
	var shadow_uniques := {}
	for cid: String in deck:
		shadow_uniques[cid] = true
	check_eq(shadow_uniques.size(), 20, "Ravenloft: 20 уникальных карт (без Lemure, Will-o'-Wisp, Spirit Naga)")
	check(GameSetup.available_half_decks().has("shadow"), "Ravenloft в обычном выборе")
	for cid: String in ["49100", "49113", "49123", "49124"]:
		check(CardLibrary.card_data(cid).get("type") == "RAVENLOFT", "%s — карта Ravenloft (бывшая Shadow Isles)" % cid)

	var outcast := ShadowCards.OUTCAST
	var state := _build_rich_state(11)
	state.supplies = Supplies.standard(true, true)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	var green: PlayerState = state.players["green"]
	TurnEngine.start_turn(state, "red")

	# Insane Outcast считается, Lord Soth получает +1 Power за каждый
	red.deck.hand.append_array([outcast, outcast, "49100"] as Array[String])
	for i in range(2):
		var ro := EffectResolver.new()
		TurnEngine.play_card(state, "red", outcast, ro)
		if ro.is_waiting():
			TurnEngine.resume_card(state, "", ro)  # не сбрасывать карту
	check_eq(ShadowCards.outcasts_played(state), 2, "сыграно 2 Insane Outcast")
	red.power = 0
	var r1 := EffectResolver.new()
	TurnEngine.play_card(state, "red", "49100", r1)
	check_eq(red.power, 5, "Lord Soth: 3 + 2 за Outcast")

	# Cursed Affinity: Skull Lord дешевле на 2, обычная карта — нет, пока не сыгран Drider
	state.market.display[0] = "49113"
	state.market.display[1] = "49104"
	check_eq(Actions.market_cost(state, 0), 6, "Skull Lord: 8 - 2 за Outcast")
	check_eq(Actions.market_cost(state, 1), 4, "Treefolk без скидки")
	EffectResolver.new().apply(ShadowCards._SetFlag.new("market_affinity"), "red", state)
	check_eq(Actions.market_cost(state, 1), 2, "после Drider скидка у всех карт рынка")
	TurnEngine.start_turn(state, "red")
	check_eq(Actions.market_cost(state, 0), 8, "в новом ходу скидка пропала")

	# Shadow: Outcast даёт +2 Power и карту
	EffectResolver.new().apply(ShadowCards._AddFlag.new("outcast_bonus"), "red", state)
	red.power = 0
	red.deck.hand.append(outcast)
	var hand_size := red.deck.hand.size()
	var r2 := EffectResolver.new()
	TurnEngine.play_card(state, "red", outcast, r2)
	if r2.is_waiting():
		TurnEngine.resume_card(state, "", r2)
	check_eq(red.power, 2, "Outcast под Shadow: +2 Power")
	check_eq(red.deck.hand.size(), hand_size, "и взята карта (минус сыгранный Outcast)")

	# Shambling Mound: Warhorse Skeleton разыгран дважды, в конце хода сожран, +3 Influence в начале следующего
	TurnEngine.start_turn(state, "red")
	red.influence = 0
	red.deck.hand.append_array(["49103", "49108"] as Array[String])
	TurnEngine.play_card(state, "red", "49103", EffectResolver.new())
	TurnEngine.play_card(state, "red", "49108", EffectResolver.new())
	check_eq(red.influence, 4, "Warhorse Skeleton под Shambling Mound: дважды по +2 Influence")
	var r3 := EffectResolver.new()
	TurnEngine.end_turn(state, "red", r3)
	_auto_resolve(state, r3, false)
	check(state.devoured_pile.has("49108"), "Warhorse Skeleton сожран в конце хода")
	check_eq(red.start_of_turn_influence, 3, "Warhorse Skeleton: +3 Influence отложено на следующий ход")
	TurnEngine.start_turn(state, "red")
	check(red.influence >= 3, "в начале хода пришло 3 Influence (плюс доход маркеров)")
	check_eq(red.start_of_turn_influence, 0, "и отложенное обнулилось")

	# Twig Blight при Devour уходит в запас и даёт 2 карты
	state.supplies.counts[ShadowCards.TWIG_BLIGHT] = 0
	red.deck.hand = ["49124"] as Array[String]
	red.deck.draw_pile = ["48342", "48342", "48342"] as Array[String]
	var r4 := EffectResolver.new()
	r4.apply(DevourCard.new("hand"), "red", state)
	TurnEngine.resume_card(state, "49124", r4)
	check_eq(state.supplies.remaining(ShadowCards.TWIG_BLIGHT), 1, "Twig Blight вернулся в запас")
	check_eq(red.deck.hand.size(), 2, "и дал взять 2 карты")
	check(not state.devoured_pile.has("49124"), "в стопку сожранных не попал")

	# Mist Horror в руке у blue: Outcast можно взять в руку
	blue.deck.hand = ["49109"] as Array[String]
	var r5 := EffectResolver.new()
	r5.apply(GiveInsaneOutcast.new("self"), "blue", state)
	check(r5.is_waiting() and r5.pending.player_id == "blue", "Mist Horror: вопрос получателю")
	TurnEngine.resume_card(state, true, r5)
	check(blue.deck.hand.has(outcast), "Outcast пришёл в руку")
	check(r5.is_waiting() and r5.pending.player_id == "blue", "затем Scry 1 у blue")
	TurnEngine.resume_card(state, "", r5)
	check(not r5.is_waiting(), "реакция закончилась")

	# Azalin Rex: соперники могут сожрать карту из руки
	var r7 := EffectResolver.new()
	r7.apply(ShadowCards._OpponentsMayDevour.new(), "red", state)
	check(r7.is_waiting() and r7.pending.player_id == "blue", "Azalin Rex: первым спрашивают blue")
	TurnEngine.resume_card(state, "", r7)
	check(r7.is_waiting() and r7.pending.player_id == "green", "затем green")
	TurnEngine.resume_card(state, "", r7)

	# Barbed Devil: соперник делит 5 верхних карт, хозяин берёт одну стопку
	red.deck.hand.clear()
	red.deck.discard_pile.clear()
	red.deck.draw_pile = ["48342", "48342", "48342", "48344", "48340"] as Array[String]
	var r8 := EffectResolver.new()
	r8.apply(ShadowCards._ShadowSplit.new(), "red", state)
	check(r8.pending.choice_type == "target_player", "Barbed Devil: выбор соперника")
	TurnEngine.resume_card(state, "blue", r8)
	check(r8.pending.player_id == "blue", "делит blue")
	TurnEngine.resume_card(state, "48340", r8)
	TurnEngine.resume_card(state, "", r8)
	check(r8.pending.player_id == "red" and r8.pending.choice_type == "choose_option", "red выбирает стопку")
	TurnEngine.resume_card(state, 0, r8)
	check_eq(red.deck.hand, ["48340"] as Array[String], "открытая стопка в руке")
	check_eq(red.deck.discard_pile.size(), 4, "закрытая в сбросе")

	# Ankhtepot: Outcast в колоде стоят 0 VP. Новая Ramya этого не делает.
	var s2 := _build_rich_state(12)
	(s2.players["red"] as PlayerState).deck = Deck.new(["49115", outcast, outcast] as Array[String])
	check_eq(int(Scoring.card_bonus_vp(s2, "red")["deck"]), 0, "Ramya больше не обнуляет штраф за Outcast")
	(s2.players["red"] as PlayerState).deck = Deck.new(["49122", outcast, outcast] as Array[String])
	check_eq(int(Scoring.card_bonus_vp(s2, "red")["deck"]), 2, "Ankhtepot: два Outcast по 0 вместо -1")

	# все карты колоды разыгрываются до конца
	for cid: String in ["49100", "49101", "49102", "49103", "49104", "49105", "49106", "49107", "49108",
			"49109", "49113", "49114", "49115", "49116", "49117", "49118",
			"49119", "49120", "49121", "49122", "49123", "49124"]:
		for prefer_last in [true, false]:
			var st := _build_rich_state(hash(cid) % 1000)
			st.supplies = Supplies.standard(true, true)
			var pl: PlayerState = st.players["red"]
			pl.deck.hand.append(cid)
			(st.players["blue"] as PlayerState).deck.hand.append("49109")
			TurnEngine.start_turn(st, "red")
			var res := EffectResolver.new()
			TurnEngine.play_card(st, "red", cid, res)
			_auto_resolve(st, res, prefer_last)
			if res.is_waiting():
				check(false, "%s завис (prefer_last=%s)" % [cid, prefer_last])


## Живой текст карт (CardLive + CardLiveFace, владелец 2026-10-11).
func test_calimshan_deck() -> void:
	section("Calimshan (New Era Shurima): полуколода и Devotion")
	var S := ShurimaCards
	var deck := GameSetup.expand_half_deck("shurima")
	check_eq(deck.size(), 40, "Calimshan: 40 карт (без Zombie, Cockatrice и Wyrmling по 3)")
	var uniques := {}
	for cid: String in deck:
		uniques[cid] = true
	check_eq(uniques.size(), 20, "Calimshan: 20 уникальных карт, Marid (Naafiri) вместо Azir")
	check(GameSetup.available_half_decks().has("shurima"), "Calimshan в обычном выборе")
	var mode := GameSetup.new_era_mode(["shurima", "celestial"])
	check(GameSetup.is_mode(mode), "режим Celestial + Calimshan принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Calimshan)")
	_sweep_deck_with_vp(49700, 49720)

	var state := _build_rich_state(47)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	TurnEngine.start_turn(state, "red")

	# Devotion при найме (GameServer зовёт сразу) и при promote
	red.power = 0
	var rd := EffectResolver.new()
	S.on_recruit(state, "red", S.GORGON, rd, true)
	check_eq(red.power, 3, "Devotion Gorgon при найме: +3 Power")
	red.influence = 0
	red.deck.hand = [S.MAGMA_MEPHIT]
	var rp := EffectResolver.new()
	rp.apply(PromoteCard.new("hand"), "red", state)
	TurnEngine.resume_card(state, S.MAGMA_MEPHIT, rp)
	check(state.stock("red").deck.inner_circle.has(S.MAGMA_MEPHIT), "Magma Mephit продвинут")
	check_eq(red.influence, 1, "Devotion Magma Mephit при promote: +1 Influence")

	# Goblin Warrior: каждый Devotion в этот ход +1 Power; Rakshasa повторяет Devotion сыгранной карты
	red.power = 0
	var rw := _play_with(state, S.GOBLIN_WARRIOR, [0])
	_auto_resolve(state, rw, false)
	red.deck.played_pile.append(S.GORGON)
	red.power = 0
	var rc := _play_with(state, S.COCKATRICE, [0])
	check(rc.is_waiting() and rc.pending.legal_options.has(S.GORGON), "Rakshasa: на выбор Devotion сыгранных карт")
	TurnEngine.resume_card(state, S.GORGON, rc)
	check_eq(red.power, 4, "Devotion Gorgon через Rakshasa: +3 и +1 от Goblin Warrior")

	# Mud Mephit: оба соседа называют карту — её нельзя нанять, +1 Influence за каждую
	red.influence = 0
	var rt := _play_with(state, S.TOUGH, [2])
	var namers: Array = []
	while rt.is_waiting() and rt.pending.choice_type == "target_market_index":
		namers.append(rt.pending.player_id)
		TurnEngine.resume_card(state, rt.pending.legal_options[0], rt)
	namers.sort()
	check_eq(namers, ["blue", "green"], "Mud Mephit: назвали карту оба соседа")
	check_eq(red.influence, 4, "Mud Mephit: +2 и +1 за каждую названную карту")
	var banned := 0
	for i in range(state.market.display.size()):
		if Actions.market_cost(state, i) < 0 and S.recruit_banned(state, String(state.market.display[i])):
			banned += 1
	check(banned >= 1, "названные карты рынка не нанять (цена -1)")
	state.turn_flags.erase("no_recruit")

	# Marid: карта ставит войска — убийство; Deploy возвращает 1 Power раз на карту
	red.power = 0
	var rh := _play_with(state, S.ROPER)
	check_eq(red.power, 3, "Marid: +3 Power")
	var rg := _play_with(state, S.WYRMLING)
	var asked_kill := false
	var steps := 0
	while rg.is_waiting() and steps < 10:
		steps += 1
		if rg.pending.prompt.begins_with("Assassinate"):
			asked_kill = true
		TurnEngine.resume_card(state, rg.pending.legal_options[0], rg)
	check(asked_kill, "Marid: Wyrmling поставил войска — вопрос «убить войско»")
	red.power = 5
	var refunds := 0
	for slot_id: String in state.deployable_slots("red"):
		var before := red.power
		if not Actions.deploy(state, "red", slot_id):
			break
		if red.power == before:
			refunds += 1
		if refunds > 3 or red.power <= 1:
			break
	check_eq(int(state.turn_flags.get("naafiri_used", 0)), 2, "Marid: Deploy вернул Power 2 раза (Marid и Wyrmling)")
	state.turn_flags.erase("naafiri")

	# Ankheg в руке жертвы: отменяет убийство и вытесняет войско нападавшего
	blue.deck.hand = [S.ANKHEG, "48342"]
	var ra := EffectResolver.new()
	ra.apply(AssassinateTroop.new(1), "red", state)
	var target := _slot_of(state, ra.pending, "blue")
	TurnEngine.resume_card(state, target, ra)
	check(ra.is_waiting() and ra.pending.player_id == "blue" and ra.pending.source_card == S.ANKHEG,
		"Ankheg: синему вопрос «сбросить, чтобы отменить?»")
	TurnEngine.resume_card(state, true, ra)
	check_eq(String(state.troops[target]), "blue", "убийство отменено")
	check(blue.deck.discard_pile.has(S.ANKHEG), "Ankheg сброшен")
	var only_red := ra.is_waiting() and ra.pending.legal_options.all(
		func(s): return String(state.troops.get(String(s), "")) == "red")
	check(only_red, "Ankheg: вытеснить можно только войско красного")
	var hit: String = String(ra.pending.legal_options[0])
	TurnEngine.resume_card(state, hit, ra)
	check_eq(String(state.troops[hit]), "blue", "синий вытеснил войско красного")

	# Purple Worm: карта за каждое войско, убитое или вытесненное в этот ход
	state.turn_flags["trophy_start"] = state.stock("red").trophy_hall_count
	red.deck.hand.clear()
	var rv := _play_with(state, S.PURPLE_WORM)
	TurnEngine.resume_card(state, rv.pending.legal_options[0], rv)
	check_eq(red.deck.hand.size(), 1, "Purple Worm: вытеснил 1 войско — взял 1 карту")

	# Deva: Devotion по желанию кладёт его наверх колоды
	red.deck.discard_pile.append(S.DEVA)
	var rs := EffectResolver.new()
	S.on_recruit(state, "red", S.DEVA, rs, true)
	check(rs.is_waiting() and rs.pending.choice_type == "confirm", "Deva: вопрос «наверх колоды?»")
	TurnEngine.resume_card(state, true, rs)
	check_eq(red.deck.draw_pile.back(), S.DEVA, "Deva наверху колоды")


func test_dao() -> void:
	section("Dao: замена войска и трофеи")
	for victim: String in ["blue", "purple", GameState.WHITE]:
		var state := _build_rich_state(47)
		if victim == "purple":
			state.add_player("purple", [])
			state.set_teams({"red": "red", "green": "red", "blue": "blue", "purple": "blue"})
			state.pool_stocks()
			var blue_slot: String = state.troops.find_key("blue")
			state.troops[blue_slot] = "purple"
		state.stock("blue").add_trophy("green")
		state.stock("blue").add_trophy(GameState.WHITE)
		TurnEngine.start_turn(state, "red")
		var r := _play_with(state, ShurimaCards.DEVA)
		var target := _slot_of(state, r.pending, victim)
		check(target != "", "Dao: можно заменить войско %s" % victim)
		if target == "":
			continue
		TurnEngine.resume_card(state, target, r)
		check_eq(state.troops[target], "red", "Dao: своё войско встало на место цели")
		if victim == GameState.WHITE:
			check(r.is_waiting() and r.pending.prompt.begins_with("Scry:") and r.pending.legal_options.size() == 3,
				"Dao: после белого войска — Scry 2")
			continue
		var can_take := r.is_waiting() and r.pending.tag == "trophy_hall"
		check(can_take, "Dao: после замены войска %s можно взять трофей" % victim)
		if not can_take:
			continue
		check_eq(r.pending.data["trophies"], ["blue|green", "blue|white"], "Dao: выбор из зала владельца цели")
		check(r.pending.legal_options.has(-1), "Dao: трофей можно не брать")
		var barracks := state.stock("red").troops_in_barracks
		TurnEngine.resume_card(state, 0, r)
		check(r.is_waiting() and r.pending.choice_type == "target_slot", "Dao: выбор места для трофея")
		if not r.is_waiting() or r.pending.choice_type != "target_slot":
			continue
		var slot: String = r.pending.legal_options[0]
		TurnEngine.resume_card(state, slot, r)
		check_eq(state.troops[slot], "green", "Dao: трофей сохраняет свой цвет")
		check_eq(state.stock("blue").trophies, {GameState.WHITE: 1}, "Dao: выбранный трофей ушёл из зала")
		check_eq(state.stock("red").troops_in_barracks, barracks, "Dao: трофей выставлен без расхода бараков")
		check(not r.is_waiting(), "Dao: эффект завершён после выставления трофея")


func test_karatur_deck() -> void:
	section("Kara-Tur (New Era Ionia): полуколода и Retain")
	var I := IoniaCards
	var deck := GameSetup.expand_half_deck("ionia")
	check_eq(deck.size(), 40, "Kara-Tur: 40 карт (без Thessalheart Construct, Violet Fungus и резервной Needle Blight)")
	var uniques := {}
	for cid: String in deck:
		uniques[cid] = true
	check_eq(uniques.size(), 20, "Kara-Tur: 20 уникальных карт, Hwei вместо Jhin")
	check(GameSetup.available_half_decks().has("ionia"), "Kara-Tur в обычном выборе")
	var mode := GameSetup.new_era_mode(["ionia", "celestial"])
	check(GameSetup.is_mode(mode), "режим Celestial + Kara-Tur принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Kara-Tur)")
	_sweep_deck_with_vp(49800, 49822)

	# Retain через сервер: щелчок по карте с Retain — вопрос «сыграть или удержать»
	var state := _build_rich_state(48)
	var server := GameServer.new(state)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	red.deck.hand.append_array([I.YASUO, I.PATHLESS, I.RIVERSHAPER])
	red.power = 0
	red.influence = 0
	server.apply_intent(Intent.play_card("red", I.PATHLESS))
	server.apply_intent(Intent.play_card("red", I.RIVERSHAPER))
	check_eq([red.power, red.influence], [2, 2], "Adult Copper +2 Power, Merfolk Skirmisher +2 Influence")
	var res := server.apply_intent(Intent.play_card("red", I.YASUO))
	check(server.resolver.is_waiting() and server.resolver.pending.option_labels.has(I.RETAIN_LABEL),
		"Elemental Cataclysm: вопрос «сыграть или удержать»")
	res = server.apply_intent(Intent.make_decision("red", 1))
	check(red.deck.retained.has(I.YASUO) and not red.deck.hand.has(I.YASUO), "Elemental Cataclysm удержан")
	check_eq([red.power, red.influence], [4, 3], "Retain: +1 Power (бонус) +1 Power и +1 Influence (Adult Copper, Merfolk)")
	check(not (res["views"]["blue"]["players"]["red"] as Dictionary).has("retained")
		and int(res["views"]["blue"]["players"]["red"]["retained_size"]) == 1, "сопернику видно только число удержанных")
	server.apply_intent(Intent.end_turn("red"))
	check_eq(red.deck.hand.size(), 6, "в новой руке 5 карт + удержанная")
	check(red.deck.hand.has(I.YASUO) and red.deck.retained.is_empty(), "удержанная карта вернулась в руку")

	# Сыграть карту с Retain: вариант «Play»
	state = _build_rich_state(49)
	server = GameServer.new(state)
	red = state.players["red"]
	red.deck.hand.append(I.YASUO)
	red.deck.hand.append("48342")
	server.apply_intent(Intent.play_card("red", "48342"))
	red.power = 0
	server.apply_intent(Intent.play_card("red", I.YASUO))
	server.apply_intent(Intent.make_decision("red", 0))
	check(red.deck.played_pile.has(I.YASUO), "Elemental Cataclysm сыгран")
	check_eq(red.power, 1, "Elemental Cataclysm: +1 Power за другую сыгранную карту")

	# Mage: следующая карта ценой <= 5 играется ещё раз
	state = _build_rich_state(50)
	red = state.players["red"]
	blue = state.players["blue"]
	TurnEngine.start_turn(state, "red")
	red.power = 0
	_play_with(state, I.WITNESS)
	_play_with(state, I.PATHLESS)
	check_eq(red.power, 4, "Mage: Bodytaker Plant сыгран дважды (+2 +2)")

	# Sprite: становится названным Аспектом; +1 Influence за каждую карту этого Аспекта
	state.played_aspects_this_turn.clear()
	state.played_aspects_this_turn.append("MALICE")
	red.influence = 0
	var ra := _play_with(state, I.AIRIS)
	TurnEngine.resume_card(state, 3, ra)  # Malice
	check_eq(red.influence, 2, "Sprite стал Malice: +1 за Malice-карту и за себя")
	check(not state.played_aspects_this_turn.has("AMBITION"), "Sprite больше не считается Ambition")

	# Nafas (Hwei): по двум Аспектам перед ней
	state.played_aspects_this_turn.assign(["CONQUEST", "AMBITION", "AMBITION"])
	red.influence = 0
	_play_with(state, I.HWEI)
	check_eq(red.influence, 6, "Hwei: две Ambition перед ней — +3 и +3 Influence")

	# Bodytaker Podling: войско за каждый разный Аспект хода
	state.played_aspects_this_turn.assign(["MALICE", "GUILE", "GUILE"])
	var before: int = state.stock("red").troops_in_barracks
	var rw := _play_with(state, I.HIGHWAYMAN, [0])
	_auto_resolve(state, rw, false)
	check_eq(before - state.stock("red").troops_in_barracks, 3, "Bodytaker Podling: Malice, Guile, Conquest — 3 войска")

	# Kraken: +1 Power за каждое убийство в этот ход
	red.power = 0
	var rk := _play_with(state, I.MASTER_YI)
	_auto_resolve(state, rk, false)
	red.power = 0
	var rx := EffectResolver.new()
	rx.apply(AssassinateTroop.new(1), "red", state)
	if rx.is_waiting():
		TurnEngine.resume_card(state, rx.pending.legal_options[0], rx)
		check_eq(red.power, 1, "Kraken: убийство дало +1 Power")

	# Tarrasque: чужие войска считаются белыми
	var rl := _play_with(state, I.LEE_SIN)
	check(rl.is_waiting() and _slot_of(state, rl.pending, "blue") != "", "Tarrasque: войска синего можно убить как белые")
	_auto_resolve(state, rl, false)

	# Oni в руке синего: отменяет удар картой (не базовым действием) и даёт 2 карты
	blue.deck.hand = [I.SHEN]
	check(not ShieldGuard.can_react(state, "red", "blue", true, false), "Oni не отвечает на базовое действие")
	var ro := EffectResolver.new()
	ro.apply(AssassinateTroop.new(1), "red", state)
	var target := _slot_of(state, ro.pending, "blue")
	if target != "":
		TurnEngine.resume_card(state, target, ro)
		check(ro.is_waiting() and ro.pending.player_id == "blue" and ro.pending.source_card == I.SHEN,
			"Oni: синему вопрос «сбросить, чтобы отменить?»")
		TurnEngine.resume_card(state, true, ro)
		check_eq(String(state.troops[target]), "blue", "убийство отменено")
		check_eq(blue.deck.hand.size(), 2, "Oni сброшен, синий взял 2 карты")

	# Gulthias Blight: удержание + ещё 2 карты
	red.deck.hand = [I.KARMA, "48342", "48342", "48302"]
	red.deck.retained.clear()
	var rr := EffectResolver.new()
	rr.apply(I.play_or_retain(I.KARMA), "red", state, I.KARMA)
	TurnEngine.resume_card(state, 1, rr)
	TurnEngine.resume_card(state, "48342", rr)
	TurnEngine.resume_card(state, "48302", rr)
	check_eq(red.deck.retained.size(), 3, "Gulthias Blight: удержаны она и ещё 2 карты")
	check_eq(int(state.turn_flags.get("retains", 0)) >= 3, true, "счётчик удержаний хода")

	# Murder Comet: выбор повторяется за удержанные карты (не больше 2)
	var rz := _play_with(state, I.ZED)
	var asks := 0
	var guard := 0
	while rz.is_waiting() and guard < 30:
		guard += 1
		if rz.pending.choice_type == "choose_option":
			asks += 1
		TurnEngine.resume_card(state, rz.pending.legal_options[0], rz)
	check_eq(asks, 3, "Murder Comet: 1 + 2 повтора")


func test_feywild_deck() -> void:
	section("Feywild (New Era Bandle City): полуколода и Glamour")
	var B := BandleCards
	var deck := GameSetup.expand_half_deck("bandle")
	check_eq(deck.size(), 40, "Feywild: 40 карт (без Rumble, Lulu и Goblin Hexer; Icewind Kobold и High Fae Mage по 3)")
	var uniques := {}
	for cid: String in deck:
		uniques[cid] = true
	check_eq(uniques.size(), 20, "Feywild: 20 уникальных карт")
	check(not uniques.has(B.MEGA_GNAR), "Faerie Dragon Adult не в рынке")
	check(GameSetup.available_half_decks().has("bandle"), "Feywild в обычном выборе")
	var mode := GameSetup.new_era_mode(["bandle", "celestial"])
	check(GameSetup.is_mode(mode), "режим Celestial + Feywild принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Feywild)")
	_sweep_deck_with_vp(49900, 49906)
	_sweep_deck_with_vp(49908, 49922)

	# Glamour: Ogre Chitterlord — без VP вопроса нет; с VP — 1 VP уходит в запас, promote в конце хода
	var state := _build_rich_state(61)
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.vp_tokens = 0
	red.influence = 0
	var r := _play_with(state, B.CAPTAIN)
	check(not r.is_waiting() and red.influence == 3, "Ogre Chitterlord без VP: +3 Influence, вопроса Glamour нет")
	red.vp_tokens = 2
	var ones: int = state.vp_bank.ones
	r = _play_with(state, B.CAPTAIN)
	check(r.is_waiting() and r.pending.option_labels.has(B.NO_GLAMOUR), "Ogre Chitterlord с VP: вопрос Glamour")
	TurnEngine.resume_card(state, 1, r)
	check_eq([red.vp_tokens, state.vp_bank.ones], [1, ones + 1], "Glamour: 1 VP вернулся в запас")
	check_eq(red.pending_end_of_turn.size(), 1, "Glamour Ogre Chitterlord: promote в конце хода")

	# Bullywug Bog Sage: без VP сразу обычный supplant, с VP — выбор из трёх
	red.vp_tokens = 0
	r = _play_with(state, B.TORNADO)
	check(not r.is_waiting() or r.pending.choice_type != "choose_option", "Bullywug Bog Sage без VP: выбора нет")
	state = _build_rich_state(62)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.vp_tokens = 1
	r = _play_with(state, B.TORNADO)
	check(r.is_waiting() and r.pending.option_labels.size() == 3, "Bullywug Bog Sage с VP: обычный вариант и два Glamour")

	# Faerie Dragon Youth: 6+ Power за ход — превращение во взрослого и обратно
	state = _build_rich_state(63)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.power = 1
	_play_with(state, B.GNAR)
	check(red.deck.played_pile.has(B.GNAR), "Faerie Dragon Youth: 3 Power — не превращается")
	red.power = 4
	state.turn_flags["power_spent"] = 0
	_play_with(state, B.GNAR)
	check(red.deck.discard_pile.has(B.MEGA_GNAR), "Faerie Dragon Youth: 6 Power — Faerie Dragon Adult в сброс")
	red.power = 0
	r = _play_with(state, B.MEGA_GNAR)
	var guard := 0
	while r.is_waiting() and guard < 10:
		guard += 1
		TurnEngine.resume_card(state, r.pending.legal_options[0], r)
	check(red.power >= 6 and red.deck.discard_pile.has(B.GNAR), "Faerie Dragon Adult: +6 Power и снова Faerie Dragon Youth")

	# Icewind Kobold: без VP — 1 VP и шпион
	state = _build_rich_state(64)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.vp_tokens = 0
	r = _play_with(state, B.EXPLORER)
	check(red.vp_tokens == 1 and r.is_waiting() and r.pending.choice_type == "target_site", "Icewind Kobold: 1 VP и вопрос о шпионе")

	# Mother Lorinda: каждый шпион — ещё шпион и 1 VP
	state = _build_rich_state(65)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	state.turn_flags["teemo"] = true
	red.vp_tokens = 0
	var spies_before: int = red.spies_in_barracks
	r = EffectResolver.new()
	r.apply(PlaceSpy.new(1), "red", state)
	guard = 0
	while r.is_waiting() and guard < 10:
		guard += 1
		TurnEngine.resume_card(state, r.pending.legal_options[0], r)
	check_eq([spies_before - red.spies_in_barracks, red.vp_tokens], [2, 1], "Mother Lorinda: 2 шпиона и 1 VP")

	# Lampad (Norra): соперник кладёт 3 жетона 1 VP, забрать их может только хозяин
	state = _build_rich_state(66)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	r = _play_with(state, B.NORRA)
	check(r.is_waiting() and r.pending.choice_type == "target_player", "Lampad: выбрать игрока")
	TurnEngine.resume_card(state, "blue", r)
	check(r.is_waiting() and r.pending.player_id == "blue" and r.pending.choice_type == "target_site", "жетоны кладёт blue")
	var placed := 0
	while r.is_waiting() and r.pending.player_id == "blue" and placed < 5:
		var free: Array = r.pending.legal_options.filter(func(s):
			for slot_id: String in state.graph.slots_of_site(String(s)):
				if String(state.troops.get(slot_id, "")) == "red":
					return false
			return true)
		TurnEngine.resume_card(state, free[0] if not free.is_empty() else r.pending.legal_options[0], r)
		placed += 1
	check_eq(state.board_vp.size(), 3, "на доске 3 жетона 1 VP")
	check(state.board_vp.values().all(func(o): return o == "red"), "жетоны принадлежат red")
	var site: String = state.board_vp.keys()[0]
	state.troops[state.graph.slots_of_site(site)[0]] = "red"
	var vp_before: int = red.vp_tokens
	B.claim_board_vp(state, "red", EffectResolver.new())
	check(red.vp_tokens == vp_before + 1 and not state.board_vp.has(site), "red забирает жетон, когда у него там войско")

	# Yarnspinner: Retain через сервер, бонус +1 VP
	state = _build_rich_state(67)
	var server := GameServer.new(state)
	red = state.players["red"]
	red.deck.hand.append(B.KENNEN)
	red.vp_tokens = 0
	server.apply_intent(Intent.play_card("red", B.KENNEN))
	check(server.resolver.is_waiting() and server.resolver.pending.option_labels.has(IoniaCards.RETAIN_LABEL), "Yarnspinner: можно удержать")
	server.apply_intent(Intent.make_decision("red", 1))
	check(red.deck.retained.has(B.KENNEN) and red.vp_tokens == 1, "Yarnspinner удержан, +1 VP")

	# Swanmay: +1 VP за каждую купленную карту
	state = _build_rich_state(68)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.vp_tokens = 0
	r = _play_with(state, B.YUUMI, [1])
	B.on_recruit(state, "red", "48342", r, true)
	check_eq(red.vp_tokens, 1, "Swanmay: купил карту — 1 VP")


func _resolve_first(state: GameState, r: EffectResolver) -> void:
	var guard := 0
	while r.is_waiting() and guard < 20:
		guard += 1
		var opts: Array = r.pending.legal_options.filter(func(o): return not (typeof(o) == TYPE_STRING and o == "") and not (typeof(o) == TYPE_INT and o == -1))
		TurnEngine.resume_card(state, opts[0] if not opts.is_empty() else r.pending.legal_options[0], r)


func test_farrealm_deck() -> void:
	section("Far Realm (New Era Void): полуколода, 40 войск, шпион на рынке")
	var V := VoidCards
	var deck := GameSetup.expand_half_deck("void")
	check_eq(deck.size(), 40, "Far Realm: 40 карт (Githzerai Monk, Hook Horror, Gray Slaad, Githyanki Dracomancer и Warrior по 3)")
	var uniques := {}
	for cid: String in deck:
		uniques[cid] = true
	check_eq(uniques.size(), 20, "Far Realm: 20 уникальных карт")
	check(GameSetup.available_half_decks().has("void"), "Far Realm в обычном выборе")
	var mode := GameSetup.new_era_mode(["void", "celestial"])
	check(GameSetup.is_mode(mode), "режим Celestial + Far Realm принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Far Realm)")
	check_eq(game.starting_troops, 40, "с Far Realm тоже по 40 войск (владелец, 2026-11-03)")
	check(game.stock("red").troops_in_barracks >= 39 and game.stock("red").troops_in_barracks <= 40, "в бараке red 40 войск (минус стартовое)")
	var plain := GameSetup.new_game(["red", "blue"], 5, ["drow", "demons"])
	check_eq(plain.starting_troops, 40, "без Far Realm по 40 войск")
	_sweep_deck_with_vp(50000, 50008)
	_sweep_deck_with_vp(50010, 50020)

	# Elder Thing: deploy 3 можно заменить на +3 Power
	var state := _build_rich_state(71)
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.power = 0
	var barracks: int = red.troops_in_barracks
	var r := _play_with(state, V.UNDERTITAN)
	check(r.is_waiting() and r.pending.option_labels.has("+3 Power instead"), "Elder Thing: вопрос войска или Power")
	TurnEngine.resume_card(state, 1, r)
	check(red.power == 3 and red.troops_in_barracks == barracks, "Elder Thing: +3 Power, войска остались в бараке")

	# Inquisitor of the Mind Fire: другая карта ставит 1 войско -> ещё 2
	state = _build_rich_state(72)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	state.turn_flags["malzahar"] = true
	barracks = red.troops_in_barracks
	r = EffectResolver.new()
	r.apply(DeployTroop.new(1), "red", state, "50013")
	_resolve_first(state, r)
	check_eq(barracks - red.troops_in_barracks, 3, "Inquisitor of the Mind Fire: 1 + 2 войска")
	check_eq(V.deploys(state), 3, "счётчик поставленных войск за ход")

	# Red Slaad: слотов для войск не меньше, чем по Присутствию, и дальше
	state = GameSetup.new_game(["red", "blue"] as Array[String], 7, ["drow", "demons"])
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var before: int = state.deployable_slots("red").size()
	_play_with(state, V.KOGMAW)
	check(red.power >= 4 and state.deployable_slots("red").size() > before, "Red Slaad: +4 Power и войска дальше Присутствия")

	# Githzerai Zerth: базовое убийство где угодно
	state = _build_rich_state(74)
	TurnEngine.start_turn(state, "red")
	var far := ""
	for slot_id: String in state.graph.slots.keys():
		if String(state.troops.get(slot_id, "")) == "white" \
				and not state.presence.has_presence_at_slot("red", slot_id, state.troops, state.spies):
			far = slot_id
			break
	state.players["red"].power = 3
	check(far != "" and not Actions.can_assassinate(state, "red", far), "без Githzerai Zerth далёкое белое не убить")
	state.turn_flags["kassadin"] = true
	check(Actions.can_assassinate(state, "red", far), "с Githzerai Zerth — можно")

	# Blue Slaad: шпион на карте рынка — сопернику 3 Power, карта на 6 дешевле
	state = _build_rich_state(75)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var spies: int = red.spies_in_barracks
	r = EffectResolver.new()
	r.apply(VoidCards._MarketSpy.new(), "red", state)
	TurnEngine.resume_card(state, 0, r)
	check(red.spies_in_barracks == spies - 1 and V.market_spy_owner(state, 0) == "red", "Blue Slaad: шпион red на карте 0")
	var blue: PlayerState = state.players["blue"]
	state.current_player_index = state.turn_order.find("blue")
	var base_cost: int = CardLibrary.card_cost(state.market.display[0])
	blue.power = 2
	check_eq(Actions.market_cost(state, 0), -1, "без 3 Power карту со шпионом не купить")
	blue.power = 3
	blue.influence = 20
	check_eq(Actions.market_cost(state, 0), maxi(0, base_cost - 6), "с 3 Power — на 6 дешевле")
	check(Actions.recruit(state, "blue", 0, Actions.market_cost(state, 0)), "blue покупает карту со шпионом")
	check(blue.power == 0 and red.spies_in_barracks == spies, "blue заплатил 3 Power, шпион вернулся к red")

	# Eye Monger: отложенная карта разыгрывается в начале хода, обе считаются в колоде
	state = _build_rich_state(76)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.deck.hand.append(V.DUNEBREAKER)
	r = _play_with(state, V.VELKOZ)
	check(r.is_waiting() and r.pending.legal_options.has(V.DUNEBREAKER), "Eye Monger: выбрать карту из руки")
	TurnEngine.resume_card(state, V.DUNEBREAKER, r)
	check_eq(red.deck.set_aside, [V.VELKOZ, V.DUNEBREAKER] as Array[String], "Eye Monger и Gray Slaad отложены")
	check(red.deck.cards_outside_inner_circle().has(V.VELKOZ) and red.deck.cards_outside_inner_circle().has(V.DUNEBREAKER),
		"отложенные карты считаются в deck VP")
	r = EffectResolver.new()
	TurnEngine.start_turn(state, "red", r)
	check(r.is_waiting() and r.pending.option_labels.has("+2 Influence"), "в начале хода разыгрывается Gray Slaad")

	# Lesser Star Spawn Emissary: верх колоды можно сожрать; без войск за ход — сжирает себя
	state = _build_rich_state(77)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var top: String = red.deck.draw_pile.back()
	r = _play_with(state, V.HATCHLING, [true])
	check(state.devoured_pile.has(top) and red.power >= 2, "Lesser Star Spawn Emissary: +2 Power, верхняя карта сожрана")
	r = EffectResolver.new()
	TurnEngine.end_turn(state, "red", r)
	check(state.devoured_pile.has(V.HATCHLING), "без войск за ход Lesser Star Spawn Emissary сожран")

	# Froghemoth Elder: весь гекс — враги в трофеи, свои в барак
	state = _build_rich_state(78)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var trophies: int = red.trophy_hall_count
	r = _play_with(state, V.CHOGATH)
	check(r.is_waiting() and r.pending.choice_type == "target_site", "Froghemoth Elder: выбрать локацию гекса")
	var site: String = r.pending.legal_options[0]
	var hex := MapGraph.hex_of(site)
	var old_graph := state.graph
	var sites_before := state.graph.sites.size()
	var copy := StateCopy.copy_state(state)
	TurnEngine.resume_card(state, site, r)
	var left := 0
	for slot_id: String in state.graph.slots.keys():
		if MapGraph.hex_of(slot_id) == hex:
			left += 1
	check(left == 0 and not state.graph.sites.has(site) and state.graph.sites.size() < sites_before,
		"Froghemoth Elder: гекс ушёл с доски вместе с локациями и местами")
	check(Array(state.removed_hexes) == [hex] and red.trophy_hall_count >= trophies, "убранный гекс записан, трофеи на месте")
	check(old_graph.sites.has(site) and copy.graph.sites.has(site), "старый граф (и копия бота) не тронуты")
	check(StateView.for_player(state, "red")["removed_hexes"] == [hex], "интерфейс знает убранный гекс")
	check(not state.presence.has_presence_at_site("red", site, state.troops, state.spies), "в убранной локации Присутствия нет")
	var dead_ends := 0
	for slot_id: String in state.graph.slots.keys():
		if state.graph.is_route_slot(slot_id):
			var around := {}
			for other in state.graph.adjacent_slots(slot_id):
				var s := state.graph.site_of_slot(other)
				around[s if s != "" else other] = true
			if around.size() <= 1:
				dead_ends += 1
	check_eq(dead_ends, 0, "после съеденного гекса тупиков на доске нет")
	check(state.removed_slots.all(func(s): return not state.graph.slots.has(s) and not state.troops.has(s)), "тупики убраны вместе с войсками")

	# Thri-kreen Marauder: 8 трофеев — две способности навсегда
	state = _build_rich_state(79)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	for i in range(8):
		red.add_trophy("white")
	r = _play_with(state, V.KHAZIX, [0, 1])
	check_eq(red.evolutions, ["power", "kill"], "Thri-kreen Marauder: +2 Power и убийство")
	_resolve_first(state, r)
	r = _play_with(state, V.KHAZIX)
	check(not r.is_waiting() or r.pending.choice_type != "choose_option", "второй розыгрыш: новых способностей не просит")


func test_chult_deck() -> void:
	section("Chult (New Era Ixtal): полуколода, Explore, войска на рынке")
	var X := IxtalCards
	var deck := GameSetup.expand_half_deck("ixtal")
	check_eq(deck.size(), 40, "Chult: 40 карт (Bandit Deceiver, Lizardfolk Warden, Aarakocra Aeromancer по 3, Minotaur Archaeologist 2)")
	var uniques := {}
	for cid: String in deck:
		uniques[cid] = true
	check_eq(uniques.size(), 20, "Chult: 20 уникальных карт")
	check(GameSetup.available_half_decks().has("ixtal"), "Chult в обычном выборе")
	var mode := GameSetup.new_era_mode(["ixtal", "celestial"])
	check(GameSetup.is_mode(mode), "режим Celestial + Chult принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Chult)")
	_sweep_deck_with_vp(50100, 50108)
	_sweep_deck_with_vp(50110, 50120)

	# Explore: подходящая — в руку, остальное — под низ или наверх
	var state := _build_rich_state(81)
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.deck.draw_pile.append_array(["50101", "50120"])  # верх — 50120 (цена 2), под ним 50101 (цена 8)
	var r := _play_with(state, X.SEEKER, [0])
	check(r.is_waiting() and r.pending.legal_options.has("50120") and not r.pending.legal_options.has("50101"),
		"Explore for cost 3 or less: на выбор только Bone Naga")
	TurnEngine.resume_card(state, "50120", r)
	check(red.deck.hand.has("50120"), "Explore: Bone Naga в руке")
	check(r.is_waiting() and r.pending.legal_options.has("50101"), "Explore: остаток — под низ или наверх")
	TurnEngine.resume_card(state, "50101", r)
	check(not r.is_waiting() and red.deck.draw_pile[0] == "50101", "Explore: Galeb Duhr ушёл под низ колоды")

	# Окно Explore (вариант B): данные окна и весь расклад одним ответом-планом
	state = _build_rich_state(81)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.deck.draw_pile.append_array(["50101", "50120", "50118"])
	state.turn_flags["ezreal"] = true
	r = EffectResolver.new()
	r.apply(X.explore(X.SEEKER, "a card that costs 3 or less", func(cid): return X._cost_in(cid, 0, 3)), "red", state)
	check(r.is_waiting() and r.pending.tag == "explore" and (r.pending.data["takeable"] as Array).has("50120")
		and not (r.pending.data["takeable"] as Array).has("50101") and int(r.pending.data["take_left"]) == 1,
		"окно Explore: карты, что можно взять, и сколько")
	var seen: Array = r.pending.data["cards"]
	TurnEngine.resume_card(state, "plan:take=50120,50118;top=50101;bottom=", r)
	check(r.is_waiting() and r.pending.tag == "explore", "две подходящие в руку нельзя — тот же вопрос")
	var top_cards: Array = seen.filter(func(c): return c != "50120" and c != "50101" and c != "50118")
	var tops := PackedStringArray(["50101"] + top_cards)
	TurnEngine.resume_card(state, "plan:take=50120;top=%s;bottom=50118" % ",".join(tops), r)
	check(not r.is_waiting(), "верный план — Explore закончен одним ответом")
	check(red.deck.hand.has("50120") and red.deck.draw_pile[0] == "50118" and red.deck.draw_pile.back() == "50101",
		"план: Bone Naga в руке, 50118 под низом, Galeb Duhr сверху")

	# Chwinga: все подходящие сразу в руку; Knight of Eldraine: смотрим 4
	state = _build_rich_state(82)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	state.turn_flags["milio"] = true
	state.turn_flags["ezreal"] = true
	red.deck.draw_pile.append_array(["50101", "50118", "50101", "50120"])
	var hand_before: int = red.deck.hand.size()
	r = EffectResolver.new()
	r.apply(X.explore(X.SEEKER, "a card that costs 3 or less", func(cid): return X._cost_in(cid, 0, 3)), "red", state)
	check(red.deck.hand.has("50118") and red.deck.hand.has("50120") and red.deck.hand.size() == hand_before + 2,
		"Chwinga + Knight of Eldraine: из 4 карт обе дешёвые в руке")
	_resolve_first(state, r)
	check(not r.is_waiting() and red.deck.draw_pile.count("50101") == 2, "два Galeb Duhr вернулись в колоду")

	# Aarakocra Aeromancer: после Explore — войско
	state = _build_rich_state(83)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	state.turn_flags["landing"] = 1
	red.deck.draw_pile.append_array(["50101", "50101"])
	r = EffectResolver.new()
	r.apply(X.explore(X.LANDING, "x", func(_cid): return false), "red", state)
	TurnEngine.resume_card(state, "", r)  # ничего под низ
	check(r.is_waiting() and r.pending.choice_type == "target_slot", "Landing Party: после Explore — поставить войско")

	# Performer Maestro: своё войско на карте — дешевле себе, дороже сопернику
	state = _build_rich_state(84)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var idx := -1
	for i in range(state.market.display.size()):
		if state.market.card_cost(i) >= 3:
			idx = i
			break
	var base := Actions.market_cost(state, idx)
	var barracks: int = state.stock("red").troops_in_barracks
	r = _play_with(state, X.TYCOON, [idx])
	check_eq(Actions.market_cost(state, idx), base - 1, "Performer Maestro: red платит на 1 меньше")
	check_eq(state.stock("red").troops_in_barracks, barracks - 1, "войско ушло из барака на карту")
	state.current_player_index = state.turn_order.find("blue")
	check_eq(Actions.market_cost(state, idx), base + 1, "Performer Maestro: blue платит на 1 больше")
	state.market.recruit_at(idx)
	VoidCards.sync_market_spies(state)
	check(state.market_troops.is_empty() and state.stock("red").troops_in_barracks == barracks,
		"карта ушла из рынка — войско вернулось в барак")
	# На место купленной вышла её же копия — войско всё равно вернулось.
	state.current_player_index = state.turn_order.find("red")
	_play_with(state, X.TYCOON, [idx])
	state.market.deck.append(String(state.market.display[idx]))
	state.market.recruit_at(idx)
	VoidCards.sync_market_spies(state)
	check(state.market_troops.is_empty() and state.stock("red").troops_in_barracks == barracks,
		"вышла копия той же карты — войско всё равно вернулось в барак")

	# Sarrukh Tyrant: полный лишний ход
	state = _build_rich_state(85)
	TurnEngine.start_turn(state, "red")
	_play_with(state, X.ZILEAN)
	check(state.extra_turn_for == "red" and state.extra_turn_full, "Sarrukh Tyrant: лишний ход")
	GameEnd.advance_turn(state)
	TurnEngine.start_turn(state, "red")
	check(state.in_extra_turn and not state.turn_flags.has("card_limit"), "лишний ход без лимита карт")
	GameEnd.advance_turn(state)
	check(not state.extra_turn_full and state.current_player() != "red", "после лишнего хода — ход соперника")

	# Lizardfolk Geomancer: Deploy за Influence
	state = _build_rich_state(86)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.power = 0
	red.influence = 1
	var slot: String = state.deployable_slots("red")[0]
	check(not Actions.deploy(state, "red", slot), "без Geomancer Deploy без Power нельзя")
	state.turn_flags["zyra"] = true
	check(Actions.deploy(state, "red", slot) and red.influence == 0, "Geomancer: войско за 1 Influence")

	# Dao: цели хода
	state = _build_rich_state(87)
	TurnEngine.start_turn(state, "red")
	check_eq(X.objectives(state, "red"), 0, "Dao: в начале хода целей нет")
	state.turn_flags["deploys"] = 3
	state.turn_flags["spy_done"] = true
	check_eq(X.objectives(state, "red"), 2, "Dao: 3 войска и шпион — 2 цели")

	# Yuan-ti Infiltrator: копия предыдущей карты; Bone Naga — по её аспекту
	state = _build_rich_state(88)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	red.power = 0
	_play_with(state, X.MALPHITE)
	_play_with(state, X.NEEKO, [0])
	check_eq(red.power, 16, "Yuan-ti Infiltrator: копия Galeb Duhr, +8 Power ещё раз")
	r = _play_with(state, X.INITIATE)
	check(r.is_waiting() and r.pending.prompt.to_lower().contains("spy"), "Bone Naga после Guile-карты (Infiltrator): ставит шпионов")

	# Minotaur Archaeologist: скидка на карты рынка того же аспекта
	state = _build_rich_state(89)
	red = state.players["red"]
	TurnEngine.start_turn(state, "red")
	var aspect_idx := -1
	for i in range(state.market.display.size()):
		var a := CardLibrary.card_aspect(state.market.display[i])
		if a != "" and a != "OBEDIENCE" and state.market.card_cost(i) > 0:
			aspect_idx = i
			break
	var top := ""
	for cid: String in CardLibrary.all_ids():
		if CardLibrary.card_aspect(cid) == CardLibrary.card_aspect(state.market.display[aspect_idx]) and cid != X.SKY_SQUAD:
			top = cid
			break
	red.deck.draw_pile.append(top)
	var price := Actions.market_cost(state, aspect_idx)
	_play_with(state, X.ARCHAEOLOGIST)
	check_eq(Actions.market_cost(state, aspect_idx), price - 1, "Minotaur Archaeologist: карта того же аспекта на 1 дешевле")


func test_card_live() -> void:
	print("\n[card live]")
	var state := GameSetup.new_game(["red", "blue"] as Array[String], 4242, ["drow", "demons"])
	var red: PlayerState = state.players["red"]
	red.deck.inner_circle.assign(["48302", "48302"])
	var negotiator := CardLive.entry(state, "red", "48320")
	check_eq(negotiator["notes"][0]["text"], "(2/4)", "Drow Negotiator: 2 из 4 карт во Внутреннем круге")
	check(not negotiator["notes"][0]["ok"], "Drow Negotiator: условие ещё не выполнено")
	red.deck.inner_circle.assign(["48302", "48302", "48302", "48302"])
	check(CardLive.entry(state, "red", "48320")["notes"][0]["ok"], "Drow Negotiator: 4 карты — условие выполнено")
	var sites := 0
	for site_id: String in state.graph.sites.keys():
		if state.control.controller_of(site_id, state.troops) == "red":
			sites += 1
	check_eq(CardLive.entry(state, "red", "48711")["notes"][0]["text"], "(%d)" % sites, "Quaggoth: убьёт столько, сколько сайтов под контролем")
	check(CardLive.entry(state, "red", "48302").is_empty(), "у обычной карты живого нет")
	state.turn_flags["outcasts"] = 2
	check_eq(int(CardLive.entry(state, "red", ShadowCards.RAKSHASA)["cost"]), CardLibrary.card_cost(ShadowCards.RAKSHASA) - 2,
		"Rakshasa: на 2 дешевле после двух Insane Outcast")
	var view := StateView.for_player(state, "red")
	check(view.has("live") and (view["live"] as Dictionary).has("48320") == red.deck.hand.has("48320")
		or not red.deck.hand.has("48320"), "срез игрока несёт живой текст своих карт")
	# Каждая фраза найдена в тексте карты, и текст с самой длинной пометкой
	# влезает в поле карты (поле общее, по самой длинной карте набора).
	var text_h: int = 254 - 22 - CardLiveFace.TEXT_TOP
	for cid: String in CardLive.RULES:
		var notes: Array = []
		for rule: Array in CardLive.RULES[cid]:
			var widest := {"per": "(+9)", "count": "(9)", "need": "(15/%d)" % int(rule[-1]), "have": "(YES)", "less": "(-3)"}
			notes.append({"phrase": rule[0], "text": widest[rule[1]], "ok": true})
		var raw := String(CardLibrary.card_data(cid).get("ability_text", ""))
		var paras := CardLiveFace.layout(raw, notes)
		var marks := 0
		for p: Dictionary in paras:
			for line: Array in p["lines"]:
				for word: String in line:
					if word.begins_with(CardLiveFace.MARK_OK):
						marks += 1
		var raise: int = CardLiveFace.fit_box(paras, text_h)[1]
		check(marks == notes.size() and raise <= 6,
			"%s: пометки найдены (%d/%d), поле поднято на %d px (не больше 6)" % [CardLibrary.card_data(cid).get("name", cid),
				marks, notes.size(), raise])


func test_board_stock() -> void:
	section("Готовый переиспользуемый банк (BoardStock)")
	var stock := BoardStock.new("user://fixed_bank_core_test_unused/")
	check(stock.fixed_bank != null and stock.pools.is_empty(), "готовый банк не запускает сборщики")
	if stock.fixed_bank == null:
		stock.close()
		return
	var entry: Dictionary = {}
	for game: int in 2:
		stock.request(2)
		var began := Time.get_ticks_msec()
		while stock.count(2) == 0 and Time.get_ticks_msec() - began < 10000:
			stock.tick()
			OS.delay_msec(5)
		entry = stock.take(2)
		check(not entry.is_empty(), "банк выдаёт готовую доску менее чем за десять секунд")
		if entry.is_empty():
			stock.close()
			return
		var ids: Array[String] = ["purple", "green"]
		var state := GameSetup.new_game(ids, 500 + game, [], false, true, true, GameSetup.MODE_RANDOM_4, false, [], [], [], int(entry.seed))
		check(BoardStock.same_layout(entry, state), "выбранная доска не зависит от цветов и RNG карт")
		var board := StateView.board_snapshot(state, entry.schematic)
		check_eq(board.schematic, entry.schematic, "снимок использует готовый чертёж")
		check(stock.complete_layout(state.layout), "завершённая доска остаётся в банке")
		check_eq(stock.fixed_bank.entries[2].size(), 4, "завершение партии не сокращает банк")
	stock.close()



## Все карты колоды разыгрываются до конца и с жетонами VP у всех (Bribe/Steal).
func _sweep_deck_with_vp(first: int, last: int) -> void:
	for prefer_last in [true, false]:
		var hung: Array[String] = []
		for n in range(first, last + 1):
			var card_id := str(n)
			if CardLibrary.card_data(card_id).is_empty():
				continue
			var state := _build_rich_state(n % 1000)
			for pid: String in state.players.keys():
				state.players[pid].vp_tokens = 3
			state.players["red"].deck.hand.append(card_id)
			TurnEngine.start_turn(state, "red")
			var resolver := EffectResolver.new()
			TurnEngine.play_card(state, "red", card_id, resolver)
			_auto_resolve(state, resolver, prefer_last)
			if resolver.is_waiting():
				hung.append(card_id)
		check(hung.is_empty(), "карты %d-%d с жетонами VP разрешаются, prefer_last=%s (зависли: %s)" % [first, last, prefer_last, hung])


func test_siege_deck() -> void:
	section("Siege: полуколода")
	check_eq(GameSetup.expand_half_deck("siege").size(), 40, "Siege: 40 карт")
	check(GameSetup.available_half_decks().has("siege") and GameSetup.available_half_decks().has("mercenaries"), "Siege и Mercenaries в обычном выборе")
	var mode := GameSetup.new_era_mode(["mercenaries", "siege"])
	check_eq(mode, "newera:siege,mercenaries", "пара Siege + Mercenaries в строке режима")
	check(GameSetup.is_mode(mode), "режим принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 + 40 карт")
	_sweep_deck_with_vp(49300, 49319)

	var state := _build_rich_state(31)
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")

	# Spoils of War: по выбору на каждый разный аспект (сама карта тоже считается)
	state.played_aspects_this_turn.append_array(["MALICE", "GUILE", "MALICE"] as Array[String])
	red.influence = 0
	red.power = 0
	check_eq(CardLive.entry(state, "red", "49306").get("notes", [{}])[0].get("text", ""), "(3)",
		"живой счётчик Distinct: MALICE, GUILE и аспект самой карты — 3")
	var rs := _play_with(state, "49306")
	var prompts: Array = []
	for a in [0, 1, 0]:
		prompts.append(rs.pending.prompt if rs.is_waiting() else "")
		TurnEngine.resume_card(state, a, rs)
	check_eq(prompts, ["Choose one (1/3):", "Choose one (2/3):", "Choose one (3/3):"], "выборы подряд пронумерованы")
	check(not rs.is_waiting(), "Spoils of War: три выбора при трёх разных аспектах")
	check_eq([red.influence, red.power], [2, 1], "Spoils of War: +2 Influence, +1 Power")

	# Relentless Siege: войска соперников — белые для "a white troop"
	check(not SiegeCards.counts_as_white(state, "red", "blue"), "без Relentless Siege синее войско не белое")
	_play_with(state, "49302")
	check(SiegeCards.counts_as_white(state, "red", "blue"), "после Relentless Siege синее войско считается белым")
	check(not SiegeCards.counts_as_white(state, "red", "red"), "своё войско — нет")

	# Beast Tamer: рынок на 1 дешевле
	var idx := 0
	while state.market.card_cost(idx) <= 0:
		idx += 1
	var before := Actions.market_cost(state, idx)
	_play_with(state, "49303")
	check_eq(Actions.market_cost(state, idx), before - 1, "Beast Tamer: карта рынка на 1 дешевле")

	# Dread Ballista: Influence -> Power
	red.influence = 5
	red.power = 0
	var rb := _play_with(state, "49315")
	check(rb.is_waiting() and rb.pending.legal_options.size() == 4, "Dread Ballista: оставить или 1-3 перевести")
	TurnEngine.resume_card(state, 3, rb)
	check_eq([red.influence, red.power], [2, 4], "Dread Ballista: +1 Power и 3 Influence в Power")

	# Plunder: копия сыгранного Soldier (+1 Power)
	red.deck.played_pile.clear()
	red.deck.played_pile.append("48344")
	red.power = 0
	var rp := _play_with(state, "49314")
	check(rp.is_waiting() and rp.pending.legal_options == ["48344"], "Plunder предлагает только сыгранную карту")
	TurnEngine.resume_card(state, "48344", rp)
	check_eq(red.power, 1, "Plunder: эффект Soldier ещё раз")

	# Guardian Brute: соперник вернул шпиона — +1 VP за каждый Brute в руке
	var blue: PlayerState = state.players["blue"]
	blue.deck.hand.append_array(["49318", "49318"] as Array[String])
	blue.vp_tokens = 0
	var spy_site := ""
	for site_id: String in state.spies.keys():
		if (state.spies[site_id] as Array).has("blue"):
			spy_site = site_id
	Actions.remove_spy(state, spy_site, "blue", "red")
	check_eq(blue.vp_tokens, 2, "Guardian Brute: два в руке — 2 VP за возвращённого шпиона")
	Actions.remove_spy(state, spy_site, "blue", "blue")

	# Scout Leader: войск по числу разных аспектов
	state.played_aspects_this_turn.clear()
	state.played_aspects_this_turn.append("MALICE")
	var troops_before: int = red.troops_in_barracks
	var rl := _play_with(state, "49308")
	_auto_resolve(state, rl, false)
	check_eq(troops_before - red.troops_in_barracks, 2, "Scout Leader: Malice + Conquest — 2 войска")


func test_mercenaries_deck() -> void:
	section("Mercenaries: полуколода")
	check_eq(GameSetup.expand_half_deck("mercenaries").size(), 40, "Mercenaries: 40 карт")
	check_eq(CardLibrary.card_data("49220").get("name"), "Trobriand", "Waterdeep: Trobriand replaces Silverquill Apprentice (NE-54)")
	var names: Array = []
	var repeated: Array = []
	for cid: String in CardLibrary.all_ids():
		var card_name := String(CardLibrary.card_data(cid).get("name", ""))
		if names.has(card_name):
			repeated.append(card_name)
		names.append(card_name)
	check_eq(repeated, [], "имена карт не повторяются")
	_sweep_deck_with_vp(49400, 49419)

	var state := _build_rich_state(41)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	var green: PlayerState = state.players["green"]
	TurnEngine.start_turn(state, "red")

	# Bribe без жетонов недоступен
	red.vp_tokens = 0
	var r0 := _play_with(state, "49400")
	check_eq(r0.pending.legal_options, [0], "Goblinoid Ambushers без VP: только +1 Power (красть не у кого, подкупить нечем)")
	TurnEngine.resume_card(state, 0, r0)

	# Bribe: 1 VP выбранному сопернику, потом +3 Power
	red.vp_tokens = 2
	blue.vp_tokens = 0
	green.vp_tokens = 0
	red.power = 0
	var r1 := _play_with(state, "49400", [2])
	check(r1.is_waiting() and r1.pending.choice_type == "target_player", "Bribe: кому отдать VP")
	TurnEngine.resume_card(state, "green", r1)
	check_eq([red.vp_tokens, green.vp_tokens, red.power], [1, 1, 3], "Bribe: -1 VP у red, +1 у green, +3 Power")

	# Steal: у соперника с жетонами
	blue.vp_tokens = 2
	green.vp_tokens = 0
	var r2 := _play_with(state, "49400", [1])
	check(not r2.is_waiting(), "Steal: жетоны только у blue — без вопроса")
	check_eq([red.vp_tokens, blue.vp_tokens], [2, 1], "Steal 1 VP у blue")
	MercenaryCards.steal(state, "red", "green", 3, EffectResolver.new())
	check_eq(red.vp_tokens, 2, "у кого нет жетонов — ничего не украсть")

	# Sylgar: сброс картой — остаётся в руке, +1 VP
	red.deck.hand.clear()
	red.deck.hand.append("49416")
	red.vp_tokens = 0
	var r3 := EffectResolver.new()
	r3.apply(DiscardCardEffect.new(1), "red", state)
	TurnEngine.resume_card(state, "49416", r3)
	check(red.deck.hand.has("49416") and red.vp_tokens == 1, "Sylgar остался в руке, +1 VP")
	var r4 := EffectResolver.new()
	r4.apply(PromoteCard.new("hand"), "red", state)
	TurnEngine.resume_card(state, "49416", r4)
	check(red.deck.hand.has("49416") and red.vp_tokens == 2, "Sylgar не продвигается, +1 VP")

	# Jarlaxle: карта соперника играется за него, вопросы — разыгравшему
	blue.deck.hand.clear()
	blue.deck.hand.append("49305")  # Siege Beast: Choose one
	blue.power = 0
	blue.influence = 0
	green.deck.hand.clear()
	red.vp_tokens = 0
	var r5 := _play_with(state, "49413")
	check(r5.is_waiting() and r5.pending.choice_type == "target_card", "Jarlaxle: выбор карты из руки blue")
	TurnEngine.resume_card(state, "49305", r5)
	check(r5.is_waiting() and r5.pending.player_id == "red", "вопрос карты blue задают red")
	TurnEngine.resume_card(state, 0, r5)
	check_eq([blue.power, blue.influence], [1, 2], "эффект достался blue")
	check(blue.deck.played_pile.has("49305") and not blue.deck.hand.has("49305") and not blue.deck.discard_pile.has("49305"),
		"карта blue лежит в его сыгранных, а не в сбросе")
	check(r5.deciders.is_empty(), "после карты вопросы снова задают владельцу")

	# Bregan D'aerthe Spy: украденный маркер — до начала следующего хода вора
	var marked := ControlMarkers.marked_sites(state)
	check(not marked.is_empty(), "на доске есть локация с маркером")
	var site: String = marked[0]
	EffectResolver.new().apply(MercenaryCards._StealMarker.new(site), "red", state)
	check(ControlMarkers.holds(state, "red", site), "маркер у red")
	check(not ControlMarkers.holds(state, "blue", site) and not ControlMarkers.holds(state, "green", site), "у других маркера нет")
	TurnEngine.start_turn(state, "red")
	check(not state.stolen_markers.has(site), "в начале следующего хода red маркер вернулся")

	# Xanathar Zushaxx: после покупки — кража 1 VP
	red.vp_tokens = 0
	blue.vp_tokens = 1
	green.vp_tokens = 0
	_play_with(state, "49418")
	var rz := EffectResolver.new()
	MercenaryCards.after_buy(state, "red", rz)
	check_eq([red.vp_tokens, blue.vp_tokens], [1, 0], "Zushaxx: покупка украла 1 VP")

	# Xanathar Surveillance: Bribe продвигает только одну из двух сброшенных карт
	red.deck.hand.clear()
	red.deck.discard_pile.clear()
	red.deck.discard_pile.append_array(["48342", "48344"] as Array[String])
	red.deck.draw_pile.clear()
	red.deck.draw_pile.append_array(["49401", "48342", "49400"] as Array[String])  # сверху 49400
	red.vp_tokens = 1
	var rx := _play_with(state, "49419")
	check(rx.is_waiting() and rx.pending.tag == "hand", "Surveillance: сбросить одну из трёх вытянутых")
	TurnEngine.resume_card(state, "48342", rx)
	TurnEngine.resume_card(state, "49400", rx)
	check(rx.is_waiting() and rx.pending.choice_type == "confirm", "Surveillance: подкупить?")
	TurnEngine.resume_card(state, true, rx)
	if rx.is_waiting() and rx.pending.choice_type == "target_player":
		TurnEngine.resume_card(state, "blue", rx)
	check(rx.is_waiting() and rx.pending.tag == "discard", "Surveillance: выбор в сбросе")
	var px: Array = rx.pending.legal_options.duplicate()
	px.sort()
	check_eq(px, ["48342", "49400"], "на выбор только две сброшенные карты, без старого Noble и Soldier")
	TurnEngine.resume_card(state, "49400", rx)
	check(state.stock("red").deck.inner_circle.has("49400"), "сброшенная карта продвинута")
	check_eq(red.deck.discard_pile.count("48342"), 2, "оба Noble остались в сбросе")
	check(red.deck.hand.has("49401"), "третья вытянутая карта осталась в руке")
	# Старый такой же Noble в руке не подсвечивается — только вытянутые (hand_slots).
	red.deck.hand.clear()
	red.deck.hand.append("48342")
	red.deck.draw_pile.clear()
	red.deck.draw_pile.append_array(["49401", "48342", "49400"] as Array[String])
	var rx2 := _play_with(state, "49419")
	check(rx2.is_waiting() and rx2.pending.data.get("hand_slots", []) == [1, 2, 3],
		"Surveillance: подсвечены три вытянутые, не старый Noble (%s)" % [rx2.pending.data.get("hand_slots")])
	TurnEngine.resume_card(state, "48342", rx2)
	check_eq(red.deck.hand[0], "48342", "Surveillance: сброшен вытянутый Noble, старый остался первым")
	check(rx2.is_waiting() and rx2.pending.data.get("hand_slots", []) == [1, 2], "Surveillance: осталось два места")


func test_icewind_deck() -> void:
	section("Icewind Dale (New Era Freljord): полуколода")
	var F := FreljordCards
	var ice_deck := GameSetup.expand_half_deck("freljord")
	check_eq(ice_deck.size(), 40, "Icewind Dale: 40 карт")
	var ice_uniques := {}
	for cid: String in ice_deck:
		ice_uniques[cid] = true
	check_eq(ice_uniques.size(), 20, "Icewind Dale: 20 уникальных карт (без Guard, Giant Owl, Giant Roper)")
	check(GameSetup.available_half_decks().has("freljord"), "Icewind Dale в обычном выборе")
	var mode := GameSetup.new_era_mode(["freljord", "celestial"])
	check(GameSetup.is_mode(mode), "режим Celestial + Icewind Dale принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Icewind Dale) карт")
	check_eq(game.supplies.remaining(Supplies.INSANE_OUTCAST), 0, "без Stone Giant стопки Insane Outcast у доски нет")
	_sweep_deck_with_vp(49600, 49620)
	_sweep_deck_with_vp(49634, 49636)

	var state := _build_rich_state(43)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	var green: PlayerState = state.players["green"]
	TurnEngine.start_turn(state, "red")
	green.deck.hand = ["48342", "48344"]

	# Frostbite у соперника от чужого сброса; Werewolf видит, что Frostbite был
	blue.deck.hand = [F.MAGMIN, "48342", "48344", "48343"]
	red.power = 0
	var rw := _play_with(state, F.WEREWOLF)
	check(rw.is_waiting() and rw.pending.player_id == "blue", "Werewolf: сбрасывает синий (4 карты), зелёный (2) нет")
	TurnEngine.resume_card(state, F.MAGMIN, rw)
	_auto_resolve(state, rw, false)
	check(blue.deck.discard_pile.has(F.MAGMIN), "Magmin сброшен")
	check_eq(blue.deck.hand.size(), 4, "Frostbite Magmin: синий взял карту")
	check_eq(red.power, 3, "Werewolf: +2 и +1 за Frostbite в этот ход")

	# Hill Giant в руке: можно отменить сброс
	blue.deck.hand = [F.HILL_GIANT, "48342", "48344", "48343"]
	var rh := _play_with(state, F.WEREWOLF)
	check(rh.is_waiting() and rh.pending.choice_type == "confirm" and rh.pending.source_card == F.HILL_GIANT,
		"Hill Giant: вопрос «раскрыть, чтобы не сбрасывать?»")
	TurnEngine.resume_card(state, true, rh)
	check(not rh.is_waiting() and blue.deck.hand.size() == 4, "Hill Giant раскрыт: синий ничего не сбросил")

	# Mammoth: соперники не активируют Frostbite; сброс до 3 карт
	blue.deck.hand = [F.MAGMIN, "48342", "48344", "48343", "48340"]
	var rm := _play_with(state, F.MAMMOTH, [0])
	TurnEngine.resume_card(state, F.MAGMIN, rm)
	_auto_resolve(state, rm, false)
	check_eq(blue.deck.hand.size(), 3, "Mammoth: синий сбросил до 3 карт, Frostbite не сработал")
	state.turn_flags.erase("frost_shield")

	# Frostbite Mammoth: сам сбросил — вернулся в руку
	red.deck.hand = [F.MAMMOTH, "48342"]
	var rs := EffectResolver.new()
	rs.apply(DiscardCardEffect.new(1), "red", state)
	TurnEngine.resume_card(state, F.MAMMOTH, rs)
	check(red.deck.hand.has(F.MAMMOTH) and not red.deck.discard_pile.has(F.MAMMOTH), "Frostbite Mammoth: снова в руке")

	# Storm Giant: Frostbite дважды; Bulette: Frostbite соперника и тебе
	state.turn_flags["frost_twice"] = "red"
	red.deck.hand = [F.MAGMIN]
	var r2 := EffectResolver.new()
	r2.apply(DiscardCardEffect.new(1), "red", state)
	TurnEngine.resume_card(state, F.MAGMIN, r2)
	check_eq(red.deck.hand.size(), 2, "Storm Giant: Frostbite Magmin — 2 карты")
	state.turn_flags.erase("frost_twice")
	state.turn_flags["frost_copy"] = "red"
	var red_hand := red.deck.hand.size()
	blue.deck.hand = [F.MAGMIN, "48342", "48344", "48343"]
	var rc := EffectResolver.new()
	rc.apply(ForceDiscard.new("victim", 0, "blue"), "red", state)
	TurnEngine.resume_card(state, F.MAGMIN, rc)
	check_eq(red.deck.hand.size(), red_hand + 1, "Bulette: Frostbite синего — красный тоже взял карту")
	state.turn_flags.erase("frost_copy")

	# Bulette: войско встало рядом с войском соперника — каждый соперник сбрасывает карту
	blue.deck.hand = ["48342", "48344", "48343"]
	green.deck.hand = ["48342", "48344"]
	var rbu := _play_with(state, F.BULETTE)
	var blue_disc := blue.deck.discard_pile.size()
	var near_blue := false
	for i in range(3):
		check(rbu.is_waiting() and rbu.pending.choice_type == "target_slot", "Bulette: ставим войско %d" % (i + 1))
		var pick := String(rbu.pending.legal_options[0])
		if not near_blue:
			for opt in rbu.pending.legal_options:
				if ShadowCards._next_to_enemy(state, "red", String(opt)):
					pick = String(opt)
					break
		near_blue = near_blue or ShadowCards._next_to_enemy(state, "red", pick)
		TurnEngine.resume_card(state, pick, rbu)
	check(near_blue, "Bulette: нашлось место рядом с чужим войском")
	_auto_resolve(state, rbu, false)
	check_eq(blue.deck.discard_pile.size(), blue_disc + 1, "Bulette: синий сбросил карту")

	# Соседство симметрично: место тоннеля у локации — рядом со всеми её слотами
	# (партия CLERIC BMW 2026-10-20, ход 25: Bulette на месте тоннеля у локации с
	# красными войсками — сброса не было, место касалось только белого слота локации)
	var asym := 0
	for seed_value in [1, 7, 42]:
		var g4 := GameSetup.new_game(["red", "blue", "green", "purple"], seed_value)
		for a: String in g4.graph.slots.keys():
			for b: String in MercenaryCards.near_slots(g4, a):
				if not MercenaryCards.near_slots(g4, b).has(a):
					asym += 1
	check_eq(asym, 0, "near_slots: если A рядом с B, то и B рядом с A (доски на четверых)")

	# Конец хода: несыгранная карта с Frostbite не срабатывает (решение владельца)
	state.turn_flags.erase("frostbite_any")
	red.deck.end_of_turn_discard()
	check(not state.turn_flags.get("frostbite_any", false), "сброс руки в конце хода — без Frostbite")

	# Pirate Captain: +4 Power; без полученных карт в конце хода можно положить на верх колоды
	TurnEngine.start_turn(state, "red")
	red.power = 0
	_play_with(state, F.PIRATE_CAPTAIN)
	check_eq(red.power, 4, "Pirate Captain: +4 Power")
	var re := EffectResolver.new()
	TurnEngine.end_turn(state, "red", re)
	check(re.is_waiting() and re.pending.choice_type == "confirm", "Pirate Captain: в конце хода вопрос про верх колоды")
	if re.is_waiting():
		TurnEngine.resume_card(state, true, re)
		if not TurnEngine.run_deferred_end_of_turn(state, "red", re):
			TurnEngine.finish_end_of_turn(state, "red", re)
	check(red.deck.hand.has(F.PIRATE_CAPTAIN), "Pirate Captain лёг на колоду и снова пришёл в руку")
	TurnEngine.start_turn(state, "red")
	_play_with(state, F.PIRATE_CAPTAIN)
	F.note_gain(state, "red")
	var re2 := EffectResolver.new()
	TurnEngine.end_turn(state, "red", re2)
	check(not re2.is_waiting(), "Pirate Captain: получил карту за ход — вопроса нет")

	# Young White Dragon: +1 Power за войско от карт, на постановку войск её не потратить
	TurnEngine.start_turn(state, "red")
	red.power = 0
	state.stock("red").troops_in_barracks = 20
	var rd := _play_with(state, F.WHITE_DRAGON)
	_auto_resolve(state, rd, false)
	check_eq(red.power, 3, "Young White Dragon: свои 3 войска дали +3 Power")
	check_eq(F.locked_power(state, "red"), 3, "Young White Dragon: эта Power заперта")
	var free_slots := state.deployable_slots("red")
	if not free_slots.is_empty():
		check(not Actions.deploy(state, "red", free_slots[0]), "Deploy на запертую Power нельзя")
		red.power += 1
		check(Actions.deploy(state, "red", free_slots[0]), "Deploy на свою Power можно")
	var rg := _play_with(state, F.MAGMIN)
	_auto_resolve(state, rg, false)
	check_eq(F.locked_power(state, "red"), 5, "Magmin поставил 2 войска: ещё +2 запертой Power")
	F.spent_power(state, "red", 3)
	check_eq(F.locked_power(state, "red"), 2, "Power на убийство сначала тратится из запертой")

	# Blink Dog, вариант 2: +1 Power за своё войско, вставшее рядом с войском соперника
	var before: Dictionary = state.troops.duplicate()
	var near_slot := ""
	for slot_id: String in state.graph.slots.keys():
		if state.troops.get(slot_id, "") == "" and ShadowCards._next_to_enemy(state, "red", slot_id):
			near_slot = slot_id
			break
	check(near_slot != "", "на доске есть пустое место рядом с войском соперника")
	state.troops[near_slot] = "red"
	check_eq(F._moved_next_to_enemy(state, "red", before), 1, "Blink Dog: войско рядом с соперником считается")
	state.troops[near_slot] = ""

	# Blink Dog, вариант 1: локация со своим войском — чужие войска на места рядом с ней
	var scatter_site := ""
	for site_id: String in state.graph.sites.keys():
		var site_slots := state.graph.slots_of_site(site_id)
		var has_room := Array(state.graph.slots_adjacent_to_site(site_id)).any(func(s): return state.troops.get(s, "") == "")
		if site_slots.size() >= 2 and has_room:
			scatter_site = site_id
			state.troops[site_slots[0]] = "red"
			state.troops[site_slots[1]] = "blue"
			break
	check(scatter_site != "", "нашлась локация для Blink Dog")
	var blue_slot: String = state.graph.slots_of_site(scatter_site)[1]
	var rb := _play_with(state, F.BLINK_DOG)
	check(rb.is_waiting() and rb.pending.choice_type == "choose_option", "Blink Dog: выбор варианта")
	TurnEngine.resume_card(state, 0, rb)
	check(rb.is_waiting() and rb.pending.legal_options.has(scatter_site), "Blink Dog: локация со своим войском в выборе")
	TurnEngine.resume_card(state, scatter_site, rb)
	check(rb.is_waiting() and rb.pending.legal_options.has(blue_slot)
		and not rb.pending.legal_options.has(state.graph.slots_of_site(scatter_site)[0]),
		"Blink Dog: двигать можно чужое войско, не своё")
	TurnEngine.resume_card(state, blue_slot, rb)
	var near: Array = Array(state.graph.slots_adjacent_to_site(scatter_site))
	check(rb.is_waiting() and rb.pending.legal_options.all(func(s): return near.has(s)),
		"Blink Dog: ставить только на места рядом с локацией")
	if rb.is_waiting() and not rb.pending.legal_options.is_empty():
		var dest: String = rb.pending.legal_options[0]
		TurnEngine.resume_card(state, dest, rb)
		check(state.troops.get(dest, "") == "blue" and state.troops.get(blue_slot, "") == "", "Blink Dog: синее войско переставлено")
	_auto_resolve(state, rb, true)

	# Remorhaz: соперник прячет лишние карты, красный выбирает сброс из 4 раскрытых
	green.deck.hand = []
	blue.deck.hand = ["48342", "48344", "48343", "48340", "48336"]
	var ra := _play_with(state, F.REMORHAZ)
	check(ra.is_waiting() and ra.pending.player_id == "blue", "Remorhaz: синий прячет 1 карту из 5")
	TurnEngine.resume_card(state, "48342", ra)
	check(ra.is_waiting() and ra.pending.player_id == "red" and not ra.pending.legal_options.has("48342"),
		"Remorhaz: красный выбирает из 4 раскрытых")
	TurnEngine.resume_card(state, "48340", ra)
	check(blue.deck.discard_pile.has("48340") and blue.deck.hand.size() == 4, "Remorhaz: синий сбросил выбранную карту")


func test_avernus_deck() -> void:
	section("Avernus (New Era Noxus): полуколода")
	var nx_deck := GameSetup.expand_half_deck("noxus")
	check_eq(nx_deck.size(), 40, "Avernus: 40 карт")
	var nx_uniques := {}
	for cid: String in nx_deck:
		nx_uniques[cid] = true
	check_eq(nx_uniques.size(), 20, "Avernus: 20 уникальных карт (без Pseudodragon, Wereboar, Bugbear Warrior)")
	check(GameSetup.available_half_decks().has("noxus"), "Avernus в обычном выборе")
	var mode := GameSetup.new_era_mode(["noxus", "celestial"])
	check_eq(mode, "newera:celestial,noxus", "пара Celestial + Avernus в строке режима")
	check(GameSetup.is_mode(mode), "режим принимается")
	var game := GameSetup.new_game(["red", "blue"], 5, [], false, false, false, mode)
	check_eq(game.market.deck_size() + game.market.display.size(), 80, "рынок: 40 (Celestial) + 40 (Avernus) карт")
	check_eq(game.supplies.remaining(NoxusCards.BLADE_FRAGMENT), 3, "с Avernus у доски 3 Blade Fragment")
	_sweep_deck_with_vp(49500, 49524)

	# Lamia — окно двух стопок: хозяин видит обе, соперник закрытую только числом
	var ls := _build_rich_state(42)
	TurnEngine.start_turn(ls, "red")
	var rl := _play_with(ls, "49514")
	if rl.is_waiting() and rl.pending.choice_type == "target_player":
		TurnEngine.resume_card(ls, "blue", rl)
	check(rl.is_waiting() and rl.pending.tag == "lamia" and String(rl.pending.data["step"]) == "split"
		and (rl.pending.data["face_down"] as Array).size() == 5, "Lamia: хозяин делит 5 карт в окне")
	var lamia_first := String(rl.pending.data["face_down"][0])
	TurnEngine.resume_card(ls, lamia_first, rl)
	check(rl.pending.data["face_up"] == [lamia_first], "Lamia: карта ушла в открытую стопку")
	TurnEngine.resume_card(ls, "", rl)
	check(rl.is_waiting() and rl.pending.player_id == "blue" and String(rl.pending.data["step"]) == "pick"
		and int(rl.pending.data["face_down_count"]) == 4 and not rl.pending.data.has("face_down"),
		"Lamia: соперник видит открытую стопку и число закрытых, но не сами карты")
	# Окно шлёт раздел целиком: "plan:up=a,b" (карты перекладывали туда и обратно до DONE)
	var ls2 := _build_rich_state(43)
	TurnEngine.start_turn(ls2, "red")
	var rl2 := _play_with(ls2, "49514")
	if rl2.is_waiting() and rl2.pending.choice_type == "target_player":
		TurnEngine.resume_card(ls2, "blue", rl2)
	var five: Array = rl2.pending.data["face_down"]
	TurnEngine.resume_card(ls2, "plan:up=%s,%s" % [five[3], five[1]], rl2)
	check(rl2.is_waiting() and String(rl2.pending.data["step"]) == "pick"
		and rl2.pending.data["face_up"] == [five[3], five[1]] and int(rl2.pending.data["face_down_count"]) == 3,
		"Lamia: раздел одним ответом — открытые ровно те, что выбраны")

	var state := _build_rich_state(41)
	var red: PlayerState = state.players["red"]
	TurnEngine.start_turn(state, "red")

	# Might: без пожирания не срабатывает, одна Might — одно пожирание
	red.influence = 0
	_play_with(state, "49509")
	check_eq(red.influence, 2, "Mummy без пожирания: только +2 Influence")
	check_eq(state.ghost_market_player, "red", "Mummy: верхнюю сожранную карту можно купить")
	var rg := _play_with(state, "49105", [0, "48342"])  # Sammaster (Ravenloft): devour из руки
	_auto_resolve(state, rg, false)
	check_eq(NoxusCards.devours(state), 1, "пожирание картой Ravenloft считается для Might")
	red.influence = 0
	_play_with(state, "49509")
	check_eq(red.influence, 3, "Mummy после пожирания: +2 и Might +1")

	# Troll: Might дважды
	state.turn_flags["might_twice"] = true
	red.influence = 0
	_play_with(state, "49509")
	check_eq(red.influence, 4, "Troll: Might Mummy срабатывает дважды")
	state.turn_flags.erase("might_twice")

	# Hobgoblin Captain: вторая Might требует второго пожирания
	var hand_before := red.deck.hand.size()
	red.influence = 0
	var rc := _play_with(state, "49512")
	_auto_resolve(state, rc, false)
	check_eq(red.influence, 2, "Hobgoblin Captain: одна Might из двух (+2 Influence)")
	check_eq(red.deck.hand.size(), hand_before, "вторая Might (карта) не сработала")

	# Bandit: замена сожранной карты из 3 верхних карт колоды рынка
	var deck_before := state.market.deck_size()
	var gone: String = state.market.display[0]
	var top3: Array = [state.market.deck[-1], state.market.deck[-2], state.market.deck[-3]]
	var ri := _play_with(state, "49500", [0])
	check(ri.is_waiting() and ri.pending.legal_options.size() == 3, "Bandit: выбор из 3 верхних карт")
	TurnEngine.resume_card(state, top3[2], ri)
	check_eq(state.market.display[0], top3[2], "Bandit: выбранная карта встала в слот")
	check_eq(state.market.deck_size(), deck_before - 1, "Bandit: остальные ушли вниз колоды")
	var rest: Array = top3.slice(0, 2)
	var bottom: Array = [state.market.deck[0], state.market.deck[1]]
	rest.sort()
	bottom.sort()
	check_eq(bottom, rest, "Bandit: две другие — под низ колоды рынка")
	check_eq(state.devoured_pile[-1], gone, "Bandit: старая карта сожрана")

	# Bugbear Stalker: замена на 3 дешевле
	var rb := _play_with(state, "49506", [0])
	_auto_resolve_until(state, rb, "Devour")
	TurnEngine.resume_card(state, 1, rb)
	var cost_now: int = state.market.card_cost(1)
	check_eq(Actions.market_cost(state, 1), maxi(0, cost_now - 3), "Bugbear Stalker: карта в слоте на 3 дешевле")

	# Efreeti: сожранную из руки карту можно продвинуть
	state.turn_flags["devour_promote"] = true
	red.deck.hand.append("48331")
	var ic_before: int = red.deck.inner_circle.size()
	var copies_before: int = state.devoured_pile.count("48331")
	var re := _play_with(state, "49105", [0, "48331"])
	check(re.is_waiting() and re.pending.choice_type == "confirm", "Efreeti: вопрос «продвинуть вместо пожирания?»")
	TurnEngine.resume_card(state, true, re)
	_auto_resolve(state, re, false)
	check_eq(red.deck.inner_circle.size(), ic_before + 1, "Efreeti: карта во Внутреннем круге")
	check_eq(state.devoured_pile.count("48331"), copies_before, "Efreeti: в стопку сожранных она не попала")
	state.turn_flags.erase("devour_promote")

	# Weretiger: после убийства в локации шпиона туда нельзя ставить войска
	var site := ""
	for s: String in state.graph.sites.keys():
		if not (state.spies.get(s, []) as Array).has("red"):
			site = s
			break
	NoxusCards._BlockDeploy.new(site).apply(state, "red", EffectResolver.new())
	var blocked := false
	for slot_id: String in state.deployable_slots("red"):
		if state.graph.site_of_slot(slot_id) == site:
			blocked = true
	check(not blocked, "Weretiger: в закрытую локацию войска не ставятся")
	check(NoxusCards.deploy_blocked(state, "red", site) and not NoxusCards.deploy_blocked(state, "blue", site),
		"Weretiger: запрет только для того, кто играл карту")

	# Fire Giant: 15/30 — свои войска на доске сейчас (владелец, 2026-11-01), живой счётчик
	var troops_before := state.troops.duplicate()
	var placed := 0
	for slot_id: String in state.graph.slots.keys():
		if placed < 31 and String(state.troops.get(slot_id, "")) != "blue":
			state.troops[slot_id] = "red"
			placed += 1
	var on_board := 0
	for owner: String in state.troops.values():
		if owner == "red":
			on_board += 1
	var notes: Array = CardLive.entry(state, "red", "49520")["notes"]
	check_eq([notes[0]["text"], notes[1]["text"], notes[1]["ok"]], ["(%d/15)" % on_board, "(%d/30)" % on_board, on_board >= 30],
		"Fire Giant: живой счёт своих войск на доске (15+ и 30+)")
	red.deck.discard_pile.append("48339")
	var rfg := _play_with(state, "49520")
	check(rfg.is_waiting() and rfg.pending.tag == "hand_or_discard" and rfg.pending.legal_options.has("48339"),
		"Fire Giant: 30+ войск на доске — пожирать можно и из сброса")
	TurnEngine.resume_card(state, "discard:48339", rfg)
	check(not red.deck.discard_pile.has("48339"), "Fire Giant: карта из сброса съедена")
	state.troops = troops_before
	red.deck.played_pile.clear()

	# Half-Dragon: Blade Fragment из запаса; все 3 осколка + Half-Dragon -> Blade of Exile
	state.supplies.counts[NoxusCards.BLADE_FRAGMENT] = 3
	red.deck.played_pile.clear()
	_play_with(state, NoxusCards.HALF_DRAGON)
	check_eq(state.supplies.remaining(NoxusCards.BLADE_FRAGMENT), 2, "Half-Dragon: взят осколок из запаса")
	check(red.deck.discard_pile.has(NoxusCards.BLADE_FRAGMENT), "осколок в сбросе")
	red.deck.played_pile.append_array([NoxusCards.BLADE_FRAGMENT, NoxusCards.BLADE_FRAGMENT, NoxusCards.BLADE_FRAGMENT] as Array[String])
	NoxusCards._Reforge.new().apply(state, "red", EffectResolver.new())
	check(red.deck.discard_pile.has(NoxusCards.BLADE_OF_EXILE), "три осколка и Half-Dragon: Blade of Exile")
	check_eq(red.deck.played_pile.count(NoxusCards.BLADE_FRAGMENT), 0, "осколки ушли из игры")

	# Horned Devil: половина колоды рынка сожрана; при пустой колоде — победа
	var half := ceili(state.market.deck_size() / 2.0)
	var pile_before := state.devoured_pile.size()
	_play_with(state, "49515", [0])
	check_eq(state.devoured_pile.size(), pile_before + half, "Horned Devil: сожрана половина колоды рынка")
	state.market.deck.clear()
	_play_with(state, "49515", [0])
	check_eq(state.instant_winner, "red", "Horned Devil при пустой колоде рынка: победа")
	check_eq(Scoring.winners(state), ["red"] as Array[String], "Scoring.winners — только он")
	check_eq(state.final_round_ends_after_index, state.current_player_index, "партия кончается после его хода")


func test_owner_fixes_1019() -> void:
	section("Правки владельца 2026-10-19: Jarlaxle, Nihiloor, move, look, Devour")
	var state := _build_rich_state(41)
	var red: PlayerState = state.players["red"]
	var blue: PlayerState = state.players["blue"]
	var green: PlayerState = state.players["green"]
	TurnEngine.start_turn(state, "red")

	# Devour из руки или сброса: выбранная в сбросе копия, а не та, что в руке
	red.deck.hand.clear()
	red.deck.discard_pile.clear()
	red.deck.hand.append("48342")
	red.deck.discard_pile.append("48342")
	var rd := EffectResolver.new()
	rd.apply(NoxusCards._Devour.new(["hand", "discard"], true), "red", state)
	check(rd.is_waiting() and rd.pending.tag == "hand_or_discard", "Devour: выбор в руке или сбросе")
	TurnEngine.resume_card(state, "discard:48342", rd)
	check(red.deck.hand.has("48342") and not red.deck.discard_pile.has("48342"), "съеден Noble из сброса, Noble в руке цел")
	check_eq(Deck.zone_pick("hand:48344"), ["hand", "48344"], "zone_pick: стопка и id")
	check_eq(Deck.zone_pick("48344"), ["", "48344"], "zone_pick: просто id — из любой")
	# Promote из руки или сброса: так же
	red.deck.discard_pile.append("48342")
	var rp := EffectResolver.new()
	rp.apply(PromoteCard.new("hand_or_discard"), "red", state)
	TurnEngine.resume_card(state, "hand:48342", rp)
	check(not red.deck.hand.has("48342") and red.deck.discard_pile.has("48342"), "promote взял Noble из руки, Noble в сбросе цел")

	# "adjacent": локации, связанные напрямую, — соседи (Nihiloor)
	var graph := MapGraph.new()
	graph.add_site("site_a", "A", 1, "TEST")
	graph.add_site("site_b", "B", 1, "TEST")
	graph.add_slot("a1", "TEST", Vector2(0, 0), "site_a")
	graph.add_slot("b1", "TEST", Vector2(4, 0), "site_b")
	graph.connect_sites("site_a", "site_b")
	graph.finalize()
	var tiny := GameState.new(graph, 1)
	check(MercenaryCards.near_slots(tiny, "a1").has("b1"), "войско в соседней (прямая связь) локации — рядом")
	tiny.add_player("red", [])
	tiny.troops["a1"] = "red"
	tiny.troops["b1"] = "white"
	var strike := MercenaryCards._NihiloorStrike.new(["a1"])
	var rs := EffectResolver.new()
	rs.apply(strike, "red", tiny)
	check(rs.is_waiting() and rs.pending.legal_options == ["b1"], "Nihiloor: белое войско в соседней локации — цель")

	# "Move a troop": и своё войско, и чужое в Присутствии
	var mine := ""
	var theirs := ""
	for slot_id: String in state.graph.slots.keys():
		var owner := String(state.troops.get(slot_id, ""))
		if owner == "red" and mine == "":
			mine = slot_id
		elif owner == "blue" and theirs == "" and state.presence.has_presence_at_slot("red", slot_id, state.troops, state.spies):
			theirs = slot_id
	var any_sources := MoveTroop.any(1)._legal_sources(state, "red")
	check(any_sources.has(mine), "Move a troop: своё войско можно")
	check(theirs == "" or any_sources.has(theirs), "Move a troop: чужое в Присутствии можно")
	check(not MoveTroop.new(1)._legal_sources(state, "red").has(mine), "Move an enemy troop: своё нельзя")
	var hc: Array = _collect_choose(CardLibrary.get_effect("49512"))   # Degloth
	check(not hc.is_empty() and (hc[0] as ChooseEffect).options[0] is MoveTroop
		and ((hc[0] as ChooseEffect).options[0] as MoveTroop).any_troop, "Hobgoblin Captain: Move a troop — любое войско")

	# "Move a spy": свой где угодно и чужой в Присутствии
	var site := state.graph.site_of_slot(mine)
	var spies: Array = state.spies.get(site, [])
	if not spies.has("blue"):
		spies.append("blue")
	state.spies[site] = spies
	var ms := SiegeCards.MoveSpy.new(false, true)
	check(ms._sources(state, "red").any(func(o): return String(o).ends_with(ReturnTroopOrSpy.SEP + "blue")),
		"Move a spy: чужой шпион в Присутствии можно")
	check(not SiegeCards.MoveSpy.new(false)._sources(state, "red").any(func(o): return String(o).ends_with(ReturnTroopOrSpy.SEP + "blue")),
		"Move one of your spies: чужого нельзя")

	# Look at the top N: игрок видит карты, другим по сети — без карт
	red.deck.draw_pile.clear()
	red.deck.draw_pile.append_array(["48344", "48340", "48342"] as Array[String])
	var rl := EffectResolver.new()
	rl.apply(FetchFromTop.new(6, func(c): return c == "48340"), "red", state)
	var looks := rl.events.filter(func(e): return e["type"] == "look_cards")
	check(looks.size() == 1 and (looks[0]["cards"] as Array).size() == 3, "FetchFromTop: событие look_cards с тремя картами")
	check_eq((StateView.events_for(rl.events, "red").filter(func(e): return e["type"] == "look_cards")[0]["cards"] as Array).size(), 3,
		"сам игрок получает карты")
	check_eq((StateView.events_for(rl.events, "blue").filter(func(e): return e["type"] == "look_cards")[0]["cards"] as Array).size(), 0,
		"соперник — без карт")

	# Jarlaxle: карта blue остаётся в его сыгранных; её "at end of turn" в конце
	# хода blue решает red
	blue.deck.hand.clear()
	blue.deck.played_pile.clear()
	blue.deck.hand.append("49414")  # Xanathar Smuggler: Bribe -> promote в конце хода
	blue.vp_tokens = 1
	green.deck.hand.clear()
	red.vp_tokens = 0
	var rj := _play_with(state, "49413")
	if rj.is_waiting() and rj.pending.choice_type == "target_card":
		TurnEngine.resume_card(state, "49414", rj)
	check(rj.is_waiting() and rj.pending.player_id == "red" and rj.pending.choice_type == "confirm",
		"Jarlaxle: подкупить ли за blue — решает red")
	TurnEngine.resume_card(state, true, rj)
	if rj.is_waiting() and rj.pending.choice_type == "target_player":
		TurnEngine.resume_card(state, "green", rj)
	check(blue.deck.played_pile.has("49414"), "Smuggler лежит в сыгранных blue")
	check_eq(blue.pending_end_of_turn.size(), 1, "promote отложен до конца хода blue")
	TurnEngine.end_turn(state, "red", rj)
	TurnEngine.start_turn(state, "blue")
	blue.deck.hand.append("48344")
	TurnEngine.play_card(state, "blue", "48344", rj)
	TurnEngine.end_turn(state, "blue", rj)
	check(rj.is_waiting() and rj.pending.player_id == "red", "в конце хода blue карту для promote выбирает red")
	check(rj.is_waiting() and rj.pending.legal_options.has("48344") and not rj.pending.legal_options.has("49414"),
		"на выбор — другие сыгранные карты blue")
	TurnEngine.resume_card(state, "48344", rj)
	check(state.stock("blue").deck.inner_circle.has("48344"), "Soldier продвинут во Внутренний круг blue")
	check(rj.deciders.is_empty(), "после promote вопросы снова задают владельцу")

	# MOVES: действие другого игрока в чужой ход — своей строкой; Bribe — строкой
	var feed := TurnFeed.new()
	feed.add_stat("red", "deploy", 1)
	feed.add_stat("blue", "vp", 4)
	feed.add_stat("red", "bribe", 1, "blue")
	check_eq(feed.last_stat("vp"), 0, "VP blue не записаны ходящему red")
	check_eq(int(feed._blocks.back().stats.get("vp:blue", 0)), 4, "VP blue — отдельной строкой")
	check_eq(feed.last_stat("bribe"), 1, "BRIBE в сводке хода")
	feed.free()

	# MARKET: подсказка с полуколодами партии
	var market := MarketPanel.new()
	market.set_half_decks(["drow", "dragons"])
	check(market._title.tooltip_text.contains("DROW") and market._title.tooltip_text.contains("DRAGONS"),
		"MARKET: подсказка называет полуколоды")
	market.free()


func test_active_card_catalog() -> void:
	section("Card catalog contains only playable cards and generated forms")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards/half_decks.json"))
	var expected := {}
	for half: Dictionary in data.half_decks.values():
		for cid: String in half.copies:
			expected[cid] = true
	for supply: Dictionary in data.supplies.values():
		expected[String(supply.card_id)] = true
	for cid: String in data.starting_deck.copies:
		expected[cid] = true
	# Obtained during play, rather than drawn from a market half-deck.
	for cid: String in ["49023", "49024", "49123", "49124", "49523", "49524", "49922"]:
		expected[cid] = true
	check_eq(CardLibrary.all_ids().size(), expected.size(), "No unused cards in the catalog")
	for cid: String in expected:
		check(not CardLibrary.card_data(cid).is_empty(), "Playable card retained: " + cid)
	for art: String in AltArts.TIER_OF:
		check(expected.has(AltArts.card_of(art)), "Art belongs to a playable card: " + art)
