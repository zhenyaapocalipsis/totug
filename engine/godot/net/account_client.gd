class_name AccountClient
extends Node

const Config := preload("res://net/account_config.gd")
const ROOT := "user://accounts/"
static var current: AccountClient
signal changed
var storage_root := ROOT
var url := Config.URL
var certificate_pem := Config.CERTIFICATE_PEM
var allow_local_http := false # Explicit test override; never a player-facing setting.
var game_address := NetSession.DEFAULT_SERVER
var account_id := ""
var login := ""
var token := "" # Memory only. Passwords and persistent bearer tokens are never saved.
var note := ""
var _revision := 0
var _synced_hash := ""
var _busy := false
var _elapsed := 0.0
var _legacy_path := ""
var _legacy_resume := ""

func _ready() -> void:
	current = self
	_legacy_path = PlayerProfile.path()
	_legacy_resume = NetSession.resume_path
	if storage_root == ROOT and _legacy_path != PlayerProfile.PATH:
		storage_root += _legacy_path.get_file().get_basename() + "/"
	var selection := ConfigFile.new()
	if selection.load(storage_root + "selection.cfg") == OK:
		var selected := String(selection.get_value("account", "id", ""))
		if _valid_id(selected) and FileAccess.file_exists(_profile_path(selected)):
			account_id = selected
			login = String(selection.get_value("account", "login", ""))
			PlayerProfile.account_path = _profile_path(selected)
			NetSession.resume_path = storage_root + selected + "/online_game.cfg"
			_read_state()
	PlayerProfile.saved_callback = _profile_saved

func _exit_tree() -> void:
	if current == self:
		PlayerProfile.saved_callback = Callable()
		PlayerProfile.account_path = ""
		NetSession.resume_path = _legacy_resume
		current = null

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 3.0 or _busy or token == "": return
	_elapsed = 0.0
	if has_pending(): flush()

func configured() -> bool:
	return url.begins_with("https://") or (allow_local_http and url.begins_with("http://127.0.0.1:"))

static func _valid_id(value: String) -> bool:
	if value.length() != 36: return false
	for ch in value:
		if not "0123456789abcdef-".contains(ch): return false
	return true

func _profile_path(id: String) -> String:
	return storage_root + id + "/profile.cfg"

func _state_path() -> String:
	return storage_root + account_id + "/state.cfg"

func _read_state() -> void:
	var state := ConfigFile.new()
	state.load(_state_path())
	_revision = int(state.get_value("sync", "revision", 0))
	_synced_hash = String(state.get_value("sync", "hash", ""))

func _save_state() -> Error:
	var state := ConfigFile.new()
	state.set_value("sync", "revision", _revision)
	state.set_value("sync", "hash", _synced_hash)
	return _write(_state_path(), state.encode_to_text())

func _select() -> Error:
	var selection := ConfigFile.new()
	selection.set_value("account", "id", account_id)
	selection.set_value("account", "login", login)
	return _write(storage_root + "selection.cfg", selection.encode_to_text())

static func _write(target: String, text: String) -> Error:
	var err := PlayerProfile.ensure_dir(target)
	if err != OK: return err
	var file := FileAccess.open(target + ".tmp", FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	err = file.get_error()
	file.close()
	if err != OK: return err
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(target + ".tmp"), ProjectSettings.globalize_path(target))

static func _text(target: String) -> String:
	var file := FileAccess.open(target, FileAccess.READ)
	return file.get_as_text() if file != null else ""

func _profile_saved() -> void:
	_elapsed = 0.0
	if account_id != "":
		note = "Saved on this PC. Waiting to sync."
		changed.emit()

func has_pending() -> bool:
	return account_id != "" and _text(_profile_path(account_id)).sha256_text() != _synced_hash

func _request(method: HTTPClient.Method, endpoint: String, body: Dictionary = {}) -> Dictionary:
	if not configured(): return {"error": "Account service is not configured. Your current progress is safe on this PC."}
	var request := HTTPRequest.new()
	request.timeout = 15.0
	request.body_size_limit = 1048576
	request.max_redirects = 0 # Credentials must never follow a redirect to another origin.
	if url.begins_with("https://"):
		var certificate := X509Certificate.new()
		if certificate_pem == "" or certificate.load_from_string(certificate_pem) != OK:
			request.free()
			return {"error": "Account server certificate is missing. Update the game before signing in."}
		request.set_tls_options(TLSOptions.client(certificate, Config.SERVER_NAME))
	add_child(request)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "": headers.append("Authorization: Bearer " + token)
	var err := request.request(url.trim_suffix("/") + endpoint, headers, method, JSON.stringify(body))
	if err != OK:
		request.queue_free()
		return {"error": "Could not reach the account service. Local progress is safe."}
	var reply: Array = await request.request_completed
	request.queue_free()
	if int(reply[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"error": "Secure connection failed. Local progress is safe. Try again later."}
	var parsed: Variant = JSON.parse_string((reply[3] as PackedByteArray).get_string_from_utf8())
	if not parsed is Dictionary: return {"error": "Invalid account service response."}
	if int(reply[1]) < 200 or int(reply[1]) >= 300:
		if int(reply[1]) == 401 and endpoint not in ["/v1/login", "/v1/register"]:
			token = ""
		return {"error": String(parsed.get("error", "Account request failed."))}
	return parsed

func sign_in(player_login: String, password: String, register: bool = false) -> bool:
	if _busy: return false
	if account_id != "" and token != "":
		note = "Sign out before switching accounts."
		changed.emit()
		return false
	_busy = true
	var body := {"login": player_login, "password": password}
	if register:
		if account_id != "":
			_busy = false
			note = "This profile already has an account. Sign in."
			changed.emit()
			return false
		body.legacy_key = PlayerProfile.key()
		body.profile = _text(PlayerProfile.path())
		# Preserve the complete original bytes, including collection, key and stats.
		var backup := PlayerProfile.path() + ".before_accounts"
		if not FileAccess.file_exists(backup) and _write(backup, body.profile) != OK:
			_busy = false
			note = "Could not back up the existing profile. Registration stopped."
			changed.emit()
			return false
	var reply := await _request(HTTPClient.METHOD_POST, "/v1/register" if register else "/v1/login", body)
	var success := false
	if reply.has("error"):
		note = String(reply.error)
	else:
		success = _activate(reply)
		if success and register and FileAccess.file_exists(_legacy_resume):
			_write(NetSession.resume_path, _text(_legacy_resume))
	_busy = false
	changed.emit()
	return success

func _activate(reply: Dictionary) -> bool:
	var id := String(reply.get("id", ""))
	var snapshot := String(reply.get("profile", ""))
	var cfg := ConfigFile.new()
	if not _valid_id(id) or cfg.parse(snapshot) != OK \
			or RatingBook.account_of(String(cfg.get_value("rating", "key", ""))) != String(reply.get("legacy_id", "")):
		note = "Invalid profile response. Existing files were kept."
		return false
	var target := _profile_path(id)
	var state := ConfigFile.new()
	state.load(storage_root + id + "/state.cfg")
	var existing := _text(target)
	var pending := existing != "" and existing.sha256_text() != String(state.get_value("sync", "hash", ""))
	if pending and existing != snapshot and int(state.get_value("sync", "revision", 0)) != int(reply.get("revision", -1)):
		note = "Unsynced progress exists on this PC and the server profile changed. Both copies were kept. Resolve this before signing in."
		return false
	if not pending or existing == snapshot:
		if existing != "" and _write(target + ".before_login", existing) != OK:
			note = "Could not back up the cached profile. Sign-in stopped."
			return false
		if _write(target, snapshot) != OK:
			note = "Could not save the profile. Existing progress was kept."
			return false
	account_id = id
	login = String(reply.get("login", ""))
	token = String(reply.get("token", ""))
	_revision = int(reply.get("revision", 0))
	_synced_hash = snapshot.sha256_text()
	PlayerProfile.account_path = target
	NetSession.resume_path = storage_root + id + "/online_game.cfg"
	if _save_state() != OK or _select() != OK:
		note = "Signed in, but account settings could not be saved. Keep this window open."
	else:
		note = "Signed in. Existing progress preserved." if not pending else "Signed in. Local progress is waiting to sync."
	return true

func flush() -> bool:
	if _busy: return false
	if account_id == "" or not has_pending(): return true
	if token == "":
		note = "Sign in to sync. Changes are saved on this PC."
		changed.emit()
		return false
	_busy = true
	var snapshot := _text(_profile_path(account_id))
	var reply := await _request(HTTPClient.METHOD_PUT, "/v1/profile", {"profile": snapshot, "revision": _revision})
	var success := not reply.has("error")
	if success:
		_revision = int(reply.revision)
		_synced_hash = snapshot.sha256_text()
		success = _save_state() == OK
		note = "Profile synced." if success else "Profile uploaded. Could not save sync settings on this PC."
	else:
		note = String(reply.error)
	_busy = false
	changed.emit()
	return success

func sign_out() -> bool:
	if _busy or not await flush(): return false
	if token != "":
		_busy = true
		var reply := await _request(HTTPClient.METHOD_POST, "/v1/logout")
		_busy = false
		if reply.has("error"):
			note = String(reply.error)
			changed.emit()
			return false
	account_id = ""
	login = ""
	token = ""
	PlayerProfile.account_path = ""
	NetSession.resume_path = _legacy_resume
	DirAccess.remove_absolute(ProjectSettings.globalize_path(storage_root + "selection.cfg"))
	note = "Signed out. Profiles are kept on this PC."
	changed.emit()
	return true

func game_ticket() -> String:
	if token == "":
		note = "Sign in to your account before playing online."
		changed.emit()
		return ""
	var reply := await _request(HTTPClient.METHOD_POST, "/v1/ticket")
	if reply.has("error"):
		note = String(reply.error)
		changed.emit()
		return ""
	return String(reply.get("ticket", ""))
