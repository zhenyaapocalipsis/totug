extends Node

## Server-owned, bounded chat history. Only message bodies go to the translator.
## Compatible with LibreTranslate POST /translate; credentials stay on the server.
signal changed(message: Dictionary)
signal storage_idle
const HISTORY_LIMIT := 100
const TEXT_LIMIT := 300
const QUEUE_LIMIT := 32
const LANGUAGES := ["en", "ru"]
var endpoint := OS.get_environment("TYRANTS_CHAT_TRANSLATE_URL").strip_edges()
var api_key := OS.get_environment("TYRANTS_CHAT_TRANSLATE_KEY")
var messages: Array = []
var _next_id := 0
var _pending: Array = []
var _busy := false
var storage_url := OS.get_environment("TYRANTS_CHAT_STORAGE_URL").trim_suffix("/")
var storage_key_file := OS.get_environment("TYRANTS_CHAT_STORAGE_KEY_FILE")
var _storage_loaded := false
var _storage_busy := false


func _lock_storage() -> void:
	while _storage_busy: await storage_idle
	_storage_busy = true


func _unlock_storage() -> void:
	_storage_busy = false
	storage_idle.emit()


func _storage_request(method: HTTPClient.Method, route: String, body: Dictionary = {}) -> Dictionary:
	if storage_key_file.is_empty(): return {"error": true}
	if not FileAccess.file_exists(storage_key_file): return {"error": true}
	var key := FileAccess.get_file_as_string(storage_key_file).strip_edges()
	if key.length() != 64: return {"error": true}
	for attempt in 2:
		var request := HTTPRequest.new()
		request.timeout = 3.0
		request.body_size_limit = 1048576
		request.max_redirects = 0
		add_child(request)
		var headers := PackedStringArray(["Content-Type: application/json", "X-Tyrants-Chat-Key: " + key])
		var error := request.request(storage_url + route, headers, method, JSON.stringify(body))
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


func load_history() -> bool:
	if storage_url.is_empty() or _storage_loaded: return true
	await _lock_storage()
	if _storage_loaded:
		_unlock_storage()
		return true
	var reply := await _storage_request(HTTPClient.METHOD_GET, "/history")
	var ok: bool = reply.get("messages") is Array
	if ok:
		messages = reply.messages
		_next_id = int(messages.back().id) if not messages.is_empty() else 0
		_storage_loaded = true
	_unlock_storage()
	return ok


static func clean_text(value: String) -> String:
	var result := ""
	for i in mini(value.length(), TEXT_LIMIT):
		var code := value.unicode_at(i)
		result += " " if code < 32 or code == 127 else value[i]
	return result.strip_edges()


func available() -> bool:
	return not endpoint.is_empty()


func submit(player_name: String, text: String) -> bool:
	var clean := clean_text(text)
	if clean.is_empty(): return false
	if not await load_history(): return false
	_next_id += 1
	var translate := available() and _pending.size() < QUEUE_LIMIT
	var message := {"id": _next_id, "name": player_name, "text": clean,
		"time": int(Time.get_unix_time_from_system()), "translations": {}, "pending": translate}
	if not storage_url.is_empty():
		await _lock_storage()
		var reply := await _storage_request(HTTPClient.METHOD_POST, "/append", {
			"request_id": Crypto.new().generate_random_bytes(16).hex_encode(), "name": player_name, "text": clean})
		if not reply.get("message") is Dictionary:
			_unlock_storage()
			return false
		message = reply.message
		message.pending = translate
		_next_id = int(message.id)
		messages.append(message)
		_unlock_storage()
	else:
		messages.append(message)
	if messages.size() > HISTORY_LIMIT: messages.pop_front()
	changed.emit(message)
	if translate:
		_pending.append(message)
		_drain.call_deferred()
	return true


func _drain() -> void:
	if _busy or _pending.is_empty(): return
	_busy = true
	while not _pending.is_empty():
		var message: Dictionary = _pending.pop_front()
		if not messages.has(message): continue
		for language: String in LANGUAGES:
			var translated := await _translate(String(message.text), language)
			if not translated.is_empty():
				message.translations[language] = translated
		message.pending = false
		if messages.has(message): changed.emit(message)
	_busy = false


func _translate(text: String, target: String) -> String:
	var request := HTTPRequest.new()
	request.timeout = 5.0
	request.body_size_limit = 16384
	request.max_redirects = 0
	add_child(request)
	var payload := {"q": text, "source": "auto", "target": target, "format": "text"}
	if not api_key.is_empty(): payload["api_key"] = api_key
	var error := request.request(endpoint, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		request.queue_free()
		return ""
	var response: Array = await request.request_completed
	request.queue_free()
	if int(response[0]) != HTTPRequest.RESULT_SUCCESS or int(response[1]) != 200: return ""
	var data: Variant = JSON.parse_string((response[3] as PackedByteArray).get_string_from_utf8())
	if not data is Dictionary or not data.get("translatedText") is String: return ""
	return String(data.translatedText).strip_edges().left(1200)
