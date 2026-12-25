extends Node

## Server-owned, bounded chat history. Only message bodies go to the translator.
## Compatible with LibreTranslate POST /translate; credentials stay on the server.
signal changed(message: Dictionary)
const HISTORY_LIMIT := 60
const TEXT_LIMIT := 300
const QUEUE_LIMIT := 32
const LANGUAGES := ["en", "ru"]
var endpoint := OS.get_environment("TYRANTS_CHAT_TRANSLATE_URL").strip_edges()
var api_key := OS.get_environment("TYRANTS_CHAT_TRANSLATE_KEY")
var messages: Array = []
var _next_id := 0
var _pending: Array = []
var _busy := false


static func clean_text(value: String) -> String:
	var result := ""
	for i in mini(value.length(), TEXT_LIMIT):
		var code := value.unicode_at(i)
		result += " " if code < 32 or code == 127 else value[i]
	return result.strip_edges()


func available() -> bool:
	return not endpoint.is_empty()


func submit(player_name: String, text: String) -> void:
	var clean := clean_text(text)
	if clean.is_empty(): return
	_next_id += 1
	var translate := available() and _pending.size() < QUEUE_LIMIT
	var message := {"id": _next_id, "name": player_name, "text": clean,
		"time": int(Time.get_unix_time_from_system()), "translations": {}, "pending": translate}
	messages.append(message)
	if messages.size() > HISTORY_LIMIT: messages.pop_front()
	changed.emit(message)
	if translate:
		_pending.append(message)
		_drain.call_deferred()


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
