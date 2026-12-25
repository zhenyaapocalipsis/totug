extends SceneTree

const L10n := preload("res://scenes/localization.gd")
const ChatPanel := preload("res://scenes/ui/world_chat_panel.gd")
var failures := 0
var checks := 0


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
	print("ONLINE MENU PASSED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
