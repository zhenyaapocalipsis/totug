extends SceneTree
const Storage := preload("res://net/private_chat.gd")
var checks := 0
var failures := 0
class MailNet extends NetSession:
	var commands: Array = []
	func is_connected_to_server() -> bool: return true
	func friends_action(action: String, args: Array = []) -> void: commands.append([action, args])
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PRIVATE CHAT FAIL: ", message)
func run() -> void:
	var a := "a".repeat(64)
	var b := "b".repeat(64)
	var store := Storage.new()
	root.add_child(store)
	check(await store.load_unread() and store.unread.is_empty(), "new migrated storage has no unread mail")
	check(await store.append(a, b, "Личное сообщение"), "commit private message")
	check(int(store.unread[b][a]) == 1, "offline recipient has unread mail")
	store.queue_free()
	await process_frame
	store = Storage.new()
	root.add_child(store)
	check(await store.load_unread() and int(store.unread[b][a]) == 1, "unread state survives a game server restart")
	var reply := await store.thread(b, a)
	check(reply.messages.size() == 1 and not bool(reply.messages[0].mine) and reply.messages[0].text == "Личное сообщение", "recipient sees original saved message")
	check(store.unread.is_empty(), "reading durably clears unread count")
	var id := int(reply.messages[0].id)
	store.queue_free()
	await process_frame
	store = Storage.new()
	root.add_child(store)
	check(await store.load_unread() and store.unread.is_empty(), "read state survives another restart")
	reply = await store.thread(a, b)
	check(bool(reply.messages[0].mine) and int(reply.messages[0].id) == id, "sender sees the same durable message")
	store.storage_url = "http://127.0.0.1:1"
	check(not await store.append(a, b, "must not be acknowledged"), "storage outage rejects uncommitted send")
	store.queue_free()
	await process_frame
	await check_draft_and_metadata()
	print("PRIVATE CHAT PERSISTENCE PASSED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

func check_draft_and_metadata() -> void:
	var net := MailNet.new()
	root.add_child(net)
	net.set_process(false)
	var page = load("res://scenes/ui/friends_page.gd").new(net)
	root.add_child(page)
	page.set_process(false)
	page._selected = "Friend"
	page._message.text = "draft retained"
	page._send_message()
	check(page._message.text == "draft retained", "draft remains until durable acknowledgement")
	page._send_message()
	check(net.commands.size() == 1, "pending send cannot be duplicated by repeated clicks")
	var friends := [{"name": "Friend", "status": "OFFLINE", "room": "", "unread": 0}]
	page.show_data({"friends": friends, "note": "Message storage unavailable. Try again shortly."})
	check(page._message.text == "draft retained" and page._pending_message.is_empty(), "failed save keeps a retryable draft")
	page._send_message()
	page.show_data({"friends": friends, "note": "Message sent."})
	check(page._message.text.is_empty(), "commit acknowledgement clears the accepted draft")
	page.queue_free()
	net.queue_free()
	await process_frame
	var path := "user://private-metadata-test.json"
	var book := FriendBook.new(path)
	book.request("a", "b")
	book.answer("b", "a", true)
	book.send("a", "b", "old local message", 123)
	check(RatingBook._read(path).has("threads"), "legacy JSON retained until storage migration is verified")
	book.external_chat = true
	book.note_person("a", "Tyrant")
	var metadata := RatingBook._read(path)
	check(metadata.chat_storage == "sqlite" and not metadata.has("threads") and not metadata.has("unread") and metadata.links.a.friends.has("b"), "after migration JSON retains friend metadata while SQLite owns chat")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
