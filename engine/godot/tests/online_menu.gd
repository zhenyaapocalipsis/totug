extends SceneTree

const L10n := preload("res://scenes/localization.gd")
const ChatPanel := preload("res://scenes/ui/world_chat_panel.gd")
var failures := 0
var checks := 0

class ArchiveAccount extends AccountClient:
	var requests: Array = []
	func _ready() -> void:
		current = self
		token = "isolated-chat-history-fixture"
	func _request(_method: HTTPClient.Method, endpoint: String, _body: Dictionary = {}) -> Dictionary:
		requests.append(endpoint)
		for i in 3: await get_tree().process_frame
		var before := int(endpoint.get_slice("=", 1))
		var page: Array = []
		for id in range(maxi(1, before - 100), before):
			page.append({"id": id, "name": "Tyrant", "time": 1798195200, "text": "Message %d, original archive text" % id})
		return {"messages": page, "has_more": before > 101}



func _initialize() -> void:
	PlayerProfile.path_override = "user://online_menu/profile.cfg"
	NetSession.resume_path = "user://online_menu/resume.cfg"
	NetSession.forget_game()
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ONLINE MENU FAIL: " + message)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(960, 540))
	PlayerProfile.save_local({"name": "Tyrant", "emblem": ""})
	PlayerProfile.save_ban("dragons")
	var english_chat_height := 0.0
	for language: String in ["en", "ru"]:
		L10n.set_locale(language)
		var menu := SetupScreen.new()
		root.add_child(menu)
		for i in 12: await process_frame
		var chat: ChatPanel = menu._col.find_children("*", "RichTextLabel", true, false)[0].get_parent()
		chat.show_population({"registered": 248, "online": 36, "in_game": 20})
		chat.show_messages([
			{"id": 1, "name": "Viconia", "time": 1798195200, "text": "Good luck, tyrants!", "translations": {"ru": "Удачи, тираны!", "en": "Good luck, tyrants!"}},
			{"id": 2, "name": "Drizzt", "time": 1798195300, "text": "Кто хочет сыграть на четверых?", "translations": {"en": "Who wants to play a four-player game?", "ru": "Кто хочет сыграть на четверых?"}},
			{"id": 3, "name": "[b]Tyrant[/b]", "time": 1798195400, "text": "[b]Literal message[/b]"}], true)
		chat._input.text = "draft [b]text[/b]"
		chat._input.caret_column = 5
		var draft_id := chat._input.get_instance_id()
		var texts := chat._messages.get_parsed_text()
		check(texts.contains("Удачи") if language == "ru" else texts.contains("Good luck"), language + " client-language translation")
		check(texts.contains("[b]Literal message[/b]"), "user markup remains literal")
		menu._match_casual = true
		menu._refresh_online_options()
		check(menu.wants_casual("find") and not menu.wants_casual("create"), "casual only applies to matchmaking")
		check(menu._ban_boxes.all(func(box): return box.disabled), "casual disables all half-deck bans")
		L10n.set_locale("ru" if language == "en" else "en")
		check(chat._input.text == "draft [b]text[/b]" and chat._input.caret_column == 5 and chat._input.get_instance_id() == draft_id, "language switch retains the chat draft and caret")
		L10n.set_locale(language)
		menu._match_casual = false
		menu._refresh_online_options()
		check(PlayerProfile.ban() == "dragons" and menu._ban_boxes.any(func(box): return box.button_pressed), "ranked ban preference survives casual mode")
		var first := menu._ban_boxes[0]
		first.button_pressed = true
		check(menu._ban_boxes.filter(func(box): return box.button_pressed).size() == 1 and PlayerProfile.ban() == first.get_meta("half_deck"), "only one half-deck can be selected")
		first.button_pressed = false
		check(PlayerProfile.ban().is_empty(), "unchecking clears the ban")
		PlayerProfile.save_ban("dragons")
		for i in 5: await process_frame
		var bounds := menu._window.get_global_rect()
		print("ONLINE MENU BOUNDS ", language, " ", bounds)
		check(root.get_visible_rect().encloses(bounds), language + " menu fits viewport")
		check(chat.get_global_rect().end.x < menu._ban_panel.get_global_rect().position.x, "chat and options do not overlap")
		check(absf(chat.get_global_rect().end.y - menu._col.get_global_rect().end.y) <= 6.0, language + " chat stretches to the bottom of the content area")
		if language == "en": english_chat_height = chat.size.y
		else: check(is_equal_approx(chat.size.y, english_chat_height), "Russian chat has the same height as English")
		check(not (menu._tabs[SetupScreen.PAGE_LEADERBOARD] as SetupScreen.LeaderboardPage)._counts.visible, "population moved out of leaderboard")
		var originals: Array = chat._rows.slice(0, 2).duplicate(true)
		for message: Dictionary in originals: message.erase("translations")
		chat.show_messages(originals, false)
		check(chat._messages.get_parsed_text().contains("Good luck, tyrants!") and chat._messages.get_parsed_text().contains("Кто хочет сыграть на четверых?"), "untranslated chat preserves each sender's language")
		if DisplayServer.get_name() != "headless":
			chat.set_process(false)
			chat._input.clear()
			chat._send.disabled = false
			L10n.bind(chat._status, "online.translation_off")
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../../Codex outputs/online_menu_" + language + ".png")
		menu.free()
	await check_chat_scrolling()
	print("ONLINE MENU PASSED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func check_chat_scrolling() -> void:
	var previous_account := AccountClient.current
	var accounts := ArchiveAccount.new()
	root.add_child(accounts)
	accounts.set_process(false)
	var chat := ChatPanel.new()
	root.add_child(chat)
	chat.set_process(false)
	chat.size = Vector2(420, 420)
	var rows: Array = []
	for id in range(201, 301):
		rows.append({"id": id, "name": "Tyrant", "time": 1798195200, "text": "Message %d, original archive text" % id})
	chat.show_messages(rows, false)
	for i in 8: await process_frame
	var bar := chat._messages.get_v_scroll_bar()
	check(chat._rows.size() == 100 and accounts.requests.is_empty(), "latest 100 render automatically without loading older pages")
	check(bar.value >= bar.max_value - bar.page - 2, "initial chat opens at newest messages")
	check(chat.find_children("*", "Button", true, false).size() == 1, "chat only has the send button")
	bar.value = 20
	chat._scroll_changed(10)
	for i in 12: await process_frame
	check(accounts.requests == ["/v2/world-chat?before=201"], "scrolling near top fetches one older page; concurrent requests are suppressed")
	check(chat._archive.size() == 100 and int(chat._archive[0].id) == 101, "first older page prepended")
	check(absf(bar.value - (20 + chat._messages.get_content_height() / 2.0)) < 8, "prepending keeps the same visible message position")
	var scroll_before := bar.value
	var advanced := rows.slice(1).duplicate(true)
	advanced.append({"id": 301, "name": "New", "time": 1798195200, "text": "Live message"})
	chat.show_messages(advanced, false)
	for i in 8: await process_frame
	check(chat._archive.any(func(message):return int(message.id) == 201), "live cache advance preserves the oldest visible message")
	check(absf(bar.value - scroll_before) < 2, "live messages do not move a reader away from older history")
	bar.value = 0
	for i in 12: await process_frame
	check(accounts.requests.size() == 2 and accounts.requests[1] == "/v2/world-chat?before=101", "continued upward scrolling loads the next page automatically")
	check(chat._archive_exhausted and int(chat._archive[0].id) == 1, "oldest page marks the archive exhausted")
	bar.value = 0
	chat._scroll_changed(0)
	for i in 8: await process_frame
	check(accounts.requests.size() == 2, "no more requests after reaching the beginning")
	chat.queue_free()
	accounts.queue_free()
	await process_frame
	AccountClient.current = previous_account
