extends SceneTree

const Chat := preload("res://net/world_chat.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TRANSLATION FAIL: " + why)


func run() -> void:
	var chat := Chat.new()
	var endpoint := chat.endpoint
	chat.endpoint = ""
	root.add_child(chat)
	for i in 100:
		chat.submit("Tyrant", "message %d" % i)
	check(chat.messages.size() == Chat.HISTORY_LIMIT and chat.messages[0].id == 101 - Chat.HISTORY_LIMIT, "history cache is bounded")
	chat.submit("Tyrant", " \n\t ")
	check(chat.messages.size() == Chat.HISTORY_LIMIT and chat.messages.back().id == 100, "blank messages are ignored")
	chat.submit("Tyrant", "a".repeat(500))
	check(chat.messages.back().text.length() == 300, "message length is bounded")
	chat.messages.clear()
	chat.endpoint = endpoint
	check(chat.available(), "local translation fixture configured")
	chat.submit("Secret nickname", "success")
	chat.submit("Secret nickname", "unavailable")
	chat.submit("Secret nickname", "invalid")
	var end := Time.get_ticks_msec() + 15000
	while chat.messages.any(func(m): return m.pending) and Time.get_ticks_msec() < end:
		await process_frame
	check(chat.messages.all(func(m): return not m.pending), "translation queue finishes")
	check(chat.messages[0].translations == {"en": "Hello, tyrants!", "ru": "Привет, тираны!"}, "both languages translated")
	for i in [1, 2]:
		check(chat.messages[i].translations.is_empty() and not chat.messages[i].text.is_empty(), "HTTP or invalid JSON response retains original")
	chat.queue_free()
	await process_frame
	print("WORLD TRANSLATION PASSED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
