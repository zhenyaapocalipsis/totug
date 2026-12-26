extends SceneTree
const Chat := preload("res://net/world_chat.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAT STORAGE FAIL: ", message)
func run() -> void:
	var first := Chat.new()
	root.add_child(first)
	check(await first.load_history() and first.messages.is_empty(), "new storage is empty")
	check(await first.submit("Tyrant", "Сохранить после перезапуска"), "commit succeeds")
	var id := int(first.messages.back().id)
	first.queue_free()
	await process_frame
	var restarted := Chat.new()
	root.add_child(restarted)
	check(await restarted.load_history(), "fresh game-server instance loads SQLite")
	check(restarted.messages.size() == 1 and int(restarted.messages[0].id) == id, "same durable message ID after restart")
	check(restarted.messages[0].text == "Сохранить после перезапуска", "original Unicode body retained")
	check(await restarted.submit("Second", "next message"), "new message after restart")
	check(int(restarted.messages.back().id) > id, "IDs continue across restarts")
	var before := restarted.messages.size()
	restarted.storage_url = "http://127.0.0.1:1"
	check(not await restarted.submit("Tyrant", "must not appear as saved"), "storage outage rejects send")
	check(restarted.messages.size() == before, "failed save never broadcasts or enters cache")
	restarted.queue_free()
	await process_frame
	print("WORLD CHAT PERSISTENCE PASSED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
