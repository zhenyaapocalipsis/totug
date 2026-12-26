extends Node

## Internal game-server transport only. SQLite owns messages and unread state.
signal idle
var storage_url := OS.get_environment("TYRANTS_PRIVATE_CHAT_STORAGE_URL").trim_suffix("/")
var storage_key_file := OS.get_environment("TYRANTS_CHAT_STORAGE_KEY_FILE")
var unread: Dictionary = {}
var _loaded := false
var _busy := false


func _request(method: HTTPClient.Method, route: String, body: Dictionary = {}) -> Dictionary:
	while _busy: await idle
	_busy = true
	var reply := await _perform(method, route, body)
	if reply.get("unread") is Dictionary: unread = reply.unread
	else: _loaded = false
	_busy = false
	idle.emit()
	return reply


func _perform(method: HTTPClient.Method, route: String, body: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(storage_key_file): return {"error": true}
	var key := FileAccess.get_file_as_string(storage_key_file).strip_edges()
	if key.length() != 64: return {"error": true}
	for attempt in 2:
		var request := HTTPRequest.new()
		request.timeout = 3.0
		request.body_size_limit = 1048576
		request.max_redirects = 0
		add_child(request)
		var error := request.request(storage_url + route, ["Content-Type: application/json", "X-Tyrants-Chat-Key: " + key], method, JSON.stringify(body))
		if error != OK:
			request.queue_free()
			continue
		var response: Array = await request.request_completed
		request.queue_free()
		if int(response[0]) != HTTPRequest.RESULT_SUCCESS: continue
		var result: Variant = JSON.parse_string((response[3] as PackedByteArray).get_string_from_utf8())
		if int(response[1]) == 200 and result is Dictionary: return result
		if int(response[1]) < 500: break
	return {"error": true}


func load_unread() -> bool:
	if _loaded: return true
	var result := await _request(HTTPClient.METHOD_GET, "/state")
	_loaded = result.get("unread") is Dictionary
	return _loaded


func append(sender: String, recipient: String, text: String) -> bool:
	var reply := await _request(HTTPClient.METHOD_POST, "/append", {
		"request_id": Crypto.new().generate_random_bytes(16).hex_encode(),
		"sender": sender, "recipient": recipient, "text": text})
	return reply.get("id") is float or reply.get("id") is int


func thread(owner: String, peer: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/thread", {"owner": owner, "peer": peer})
