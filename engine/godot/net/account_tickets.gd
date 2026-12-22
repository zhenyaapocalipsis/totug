extends RefCounted

## Read-only bridge from the HTTPS account service. Existing rating IDs and
## saved-room keys never change. Missing/corrupt configured storage fails closed.
var path := ""
var bound: Dictionary = {}
var _data: Dictionary = {}

func _init(bridge_path: String = "") -> void:
	path = bridge_path

func resolve(peer: int, credential: String, now: float = -1.0) -> String:
	if path == "":
		return credential if not credential.begins_with("ticket:") else ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or parsed.get("version") != 1 \
			or not parsed.get("protected") is Array or not parsed.get("tickets") is Dictionary:
		return ""
	_data = parsed
	for old: String in bound.keys():
		if not _data.tickets.has(old): bound.erase(old)
	if not credential.begins_with("ticket:"):
		return "" if _data.protected.has(RatingBook.account_of(credential)) else credential
	var digest := credential.trim_prefix("ticket:").sha256_text()
	var entry: Variant = _data.tickets.get(digest)
	if not entry is Dictionary:
		return ""
	if now < 0: now = Time.get_unix_time_from_system()
	if now >= float(entry.get("expires", 0)):
		return ""
	if bound.has(digest):
		if int(bound[digest]) != peer: return ""
	elif now >= float(entry.get("redeem_before", 0)):
		return ""
	else:
		bound[digest] = peer
	return String(entry.get("key", ""))

func disconnect_peer(peer: int) -> void:
	# Retain consumed tickets until service expiry: a disconnected peer cannot
	# redeem the same ticket again. A new connection obtains a fresh ticket.
	for digest: String in bound:
		if bound[digest] == peer: bound[digest] = -1

func cosmetics(account: String) -> Dictionary:
	if path == "": return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null: return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.get("cosmetics") is Dictionary: return {}
	var data: Variant = parsed.cosmetics.get(account,{})
	return data if data is Dictionary else {}
