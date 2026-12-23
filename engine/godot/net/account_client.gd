class_name AccountClient
extends Node

const Config := preload("res://net/account_config.gd")
const ROOT := "user://accounts/"
const SessionStore := preload("res://net/session_store.gd")
const L10n := preload("res://scenes/localization.gd")
static var current: AccountClient
signal changed
signal collection_changed
signal restored
var storage_root := ROOT
var url := Config.URL
var certificate_pem := Config.CERTIFICATE_PEM
var allow_local_http := false # Explicit test override; never a player-facing setting.
var game_address := NetSession.DEFAULT_SERVER
var account_id := ""
var login := ""
var token := "" # Persistent copy, if requested, is protected by the OS credential store.
var restoring := false
var _remember := false
var _resume_token := ""
var _resume_elapsed := 0.0
var _sync_failed := false
var note := ""
var _revision := 0
var _synced_hash := ""
var _busy := false
var _elapsed := 0.0
var _legacy_path := ""
var _legacy_resume := ""
var _collection: Dictionary = {}
var _economy_revision := 0
var _economy_busy := false

func _ready() -> void:
	current = self
	SkinCollection.backend = self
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
			var cfg := ConfigFile.new()
			if cfg.load(_profile_path(selected)) == OK and int(cfg.get_value("collection","economy_version",0)) == 2:
				_collection = _collection_from_cfg(cfg)
				_economy_revision = int(cfg.get_value("collection","economy_revision",0))
	PlayerProfile.saved_callback = _profile_saved
	var saved: Variant = JSON.parse_string(SessionStore.transform(_text(storage_root + "session.dat"), false)) if FileAccess.file_exists(storage_root + "session.dat") else null
	if saved is Dictionary and saved.get("origin") == url and saved.get("certificate") == certificate_pem.sha256_text() and saved.get("id") == account_id and String(saved.get("token", "")).length() == 64:
		_resume_token = String(saved.token)
		_remember = true
		restoring = true
		resume_session.call_deferred()

func _exit_tree() -> void:
	if current == self:
		PlayerProfile.saved_callback = Callable()
		PlayerProfile.account_path = ""
		NetSession.resume_path = _legacy_resume
		current = null
		SkinCollection.backend = null

func _process(delta: float) -> void:
	if _resume_token != "" and token == "" and not _busy:
		_resume_elapsed += delta
		if _resume_elapsed >= 15.0:
			_resume_elapsed = 0.0
			resume_session()
	_elapsed += delta
	if _elapsed < 3.0 or _busy or _economy_busy or token == "": return
	_elapsed = 0.0
	if FileAccess.file_exists(_pending_path()):
		_recover_operation()
	elif has_pending(): flush()
	else: refresh_collection()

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

func _forget_session() -> void:
	_resume_token = ""
	_remember = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(storage_root + "session.dat"))

func _remember_session() -> bool:
	if not _remember:
		_forget_session()
		return true
	var protected := SessionStore.transform(JSON.stringify({"token":token,"id":account_id,"origin":url,"certificate":certificate_pem.sha256_text()}), true)
	return protected != "" and _write(storage_root + "session.dat", protected) == OK

func resume_session() -> bool:
	if _busy or _resume_token == "": return false
	_busy = true
	restoring = true
	token = _resume_token
	changed.emit()
	var reply := await _request(HTTPClient.METHOD_GET, "/v1/me")
	var success := false
	if reply.has("error"):
		token = ""
		note = String(reply.error)
	else:
		reply.token = _resume_token
		success = _activate(reply)
		if not success:
			token = ""
			_forget_session()
		else:
			_resume_token = ""
	_busy = false
	restoring = false
	if success:
		if FileAccess.file_exists(_pending_path()): await _recover_operation()
		await flush()
	changed.emit()
	restored.emit()
	return success

func status_text() -> String:
	if restoring: return L10n.text("account.restoring")
	if token == "": return L10n.text("account.offline" if _resume_token != "" else "account.sign_in_needed" if account_id != "" else "account.local")
	if _busy or _economy_busy: return L10n.text("account.saving")
	if _sync_failed: return L10n.text("account.retrying")
	if has_pending() or FileAccess.file_exists(_pending_path()): return L10n.text("account.pending")
	return L10n.text("account.saved")

func localized_note() -> String:
	if note == "": return ""
	var english := L10n.catalog("en")
	for key: String in english:
		if key.begins_with("account.message.") and english[key] == note: return L10n.text(key)
	return L10n.text("account.request_failed")

func has_pending() -> bool:
	return account_id != "" and _text(_profile_path(account_id)).sha256_text() != _synced_hash

func has_legacy_import() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(_legacy_path) != OK or String(cfg.get_value("profile", "name", "")) == "": return false
	var key := String(cfg.get_value("rating", "key", ""))
	var receipt := ConfigFile.new()
	receipt.load(storage_root + "imports.cfg")
	if receipt.has_section_key("imports", key.sha256_text()): return false
	var dir := DirAccess.open(storage_root)
	if dir != null:
		for id in dir.get_directories():
			var cached := ConfigFile.new()
			if _valid_id(id) and cached.load(_profile_path(id)) == OK and String(cached.get_value("rating", "key", "")) == key:
				return false
	return true

func _retire_legacy(legacy_id: String) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_legacy_path) != OK: return
	var key := String(cfg.get_value("rating", "key", ""))
	if key == "" or key.sha256_text() != legacy_id: return
	# Preserve any newer offline copy under its proven owner before retiring
	# the unbound source. Never offer an account cache for another registration.
	var receipt := ConfigFile.new()
	receipt.load(storage_root + "imports.cfg")
	receipt.set_value("imports", legacy_id, account_id)
	if _write(storage_root + account_id + "/legacy-import.cfg", _text(_legacy_path)) != OK: return
	if FileAccess.file_exists(_legacy_path + ".before_accounts") and _write(storage_root + account_id + "/legacy-before-accounts.cfg", _text(_legacy_path + ".before_accounts")) != OK: return
	if FileAccess.file_exists(_legacy_resume) and not FileAccess.file_exists(NetSession.resume_path) and _write(NetSession.resume_path, _text(_legacy_resume)) != OK: return
	if _write(storage_root + "imports.cfg", receipt.encode_to_text()) != OK: return
	for target in [_legacy_path, _legacy_path + ".before_accounts"]:
		if FileAccess.file_exists(target): DirAccess.remove_absolute(ProjectSettings.globalize_path(target))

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
	var headers := PackedStringArray(["Content-Type: application/json", "X-Tyrants-Economy: 2"])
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
			_forget_session()
		return {"error": String(parsed.get("error", "Account request failed."))}
	return parsed

func sign_in(player_login: String, password: String, register: bool = false, remember: bool = true) -> bool:
	if _busy: return false
	if account_id != "" and token != "":
		note = "Sign out before switching accounts."
		changed.emit()
		return false
	_busy = true
	var body := {"login": player_login, "password": password, "remember": remember and SessionStore.available()}
	# Before the one-time migration closes, the usual PC can supply newer,
	# unsynced legacy progress if its profile revision still matches the cloud.
	if not register and account_id != "" and login.to_lower() == player_login.strip_edges().to_lower():
		var cached := ConfigFile.new()
		if cached.load(_profile_path(account_id)) == OK and int(cached.get_value("collection","economy_version",0)) < 2:
			body.migration = {"legacy_key":String(cached.get_value("rating","key","")),
				"base_revision":_revision,"collection":_collection_from_cfg(cached),"profile":_text(_profile_path(account_id))}
	if register:
		if has_legacy_import():
			var legacy := ConfigFile.new()
			legacy.load(_legacy_path)
			var key := String(legacy.get_value("rating", "key", ""))
			if key == "":
				key = Crypto.new().generate_random_bytes(16).hex_encode()
				legacy.set_value("rating", "key", key)
				if _write(_legacy_path, legacy.encode_to_text()) != OK:
					_busy = false
					return false
			body.legacy_key = key
			body.profile = _text(_legacy_path)
		else:
			body.legacy_key = Crypto.new().generate_random_bytes(16).hex_encode()
			var fresh := ConfigFile.new()
			fresh.set_value("rating", "key", body.legacy_key)
			fresh.set_value("profile", "name", "")
			fresh.set_value("onboarding", "stage", "profile")
			body.profile = fresh.encode_to_text()
	var reply := await _request(HTTPClient.METHOD_POST, "/v1/register" if register else "/v1/login", body)
	var success := false
	if reply.has("error"):
		note = String(reply.error)
	else:
		success = _activate(reply)
		if success:
			_remember = body.remember
			_resume_token = ""
			if not _remember_session(): note = "Signed in. Automatic sign-in could not be saved on this PC."
	_busy = false
	if success and FileAccess.file_exists(_pending_path()): await _recover_operation()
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
	if existing != "":
		var prior := ConfigFile.new()
		if prior.parse(existing) == OK and int(prior.get_value("collection","economy_version",0)) < 2:
			if not FileAccess.file_exists(target + ".before_economy") and _write(target + ".before_economy",existing) != OK:
				note = "Could not back up the original collection. Migration stopped."
				return false
	var pending := existing != "" and existing.sha256_text() != String(state.get_value("sync", "hash", ""))
	if pending and _profile_fields(existing) != _profile_fields(snapshot) and int(state.get_value("sync", "revision", 0)) != int(reply.get("revision", -1)):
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
	_apply_collection(reply)
	NetSession.resume_path = storage_root + id + "/online_game.cfg"
	if _save_state() != OK or _select() != OK:
		note = "Signed in, but account settings could not be saved. Keep this window open."
	else:
		note = "Signed in. Existing progress preserved." if not pending else "Signed in. Local progress is waiting to sync."
		_retire_legacy(String(reply.get("legacy_id", "")))
	return true

func flush() -> bool:
	if _busy or _economy_busy: return false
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
		var canonical := String(reply.get("profile",snapshot))
		if _text(_profile_path(account_id)) == snapshot:
			_write(_profile_path(account_id),canonical)
		_synced_hash = canonical.sha256_text()
		_apply_collection(reply)
		success = _save_state() == OK
		note = "Profile synced." if success else "Profile uploaded. Could not save sync settings on this PC."
	else:
		note = String(reply.error)
	_busy = false
	_sync_failed = not success
	changed.emit()
	return success

func sign_out() -> bool:
	if _economy_busy: return false
	if account_id != "" and FileAccess.file_exists(_pending_path()) and not await _recover_operation(): return false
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
	_forget_session()
	login = ""
	token = ""
	_collection = {}
	_economy_revision = 0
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


static func _collection_from_cfg(cfg: ConfigFile) -> Dictionary:
	var data := {}
	for field in ["dust","boxes","owned","shader","arts","refunded_retired_arts"]:
		if cfg.has_section_key("collection",field): data[field] = cfg.get_value("collection",field)
	return data

static func _profile_fields(text: String) -> String:
	var cfg := ConfigFile.new()
	if cfg.parse(text) != OK: return text
	if cfg.has_section("collection"): cfg.erase_section("collection")
	return cfg.encode_to_text()

func collection_data() -> Dictionary:
	return _collection.duplicate(true)

func _pending_path() -> String:
	return storage_root + account_id + "/economy-pending.json"

func _apply_collection(reply: Dictionary) -> void:
	if not reply.get("collection") is Dictionary: return
	var revision := int(reply.get("economy_revision",0))
	if revision < _economy_revision: return
	var changed_collection: bool = revision != _economy_revision or _collection != reply.collection
	_collection = (reply.collection as Dictionary).duplicate(true)
	_economy_revision = revision
	if account_id != "":
		var cfg := ConfigFile.new()
		cfg.load(_profile_path(account_id))
		var dirty := int(cfg.get_value("collection","economy_version",0)) != 2 or int(cfg.get_value("collection","economy_revision",0)) != revision
		for field in _collection:
			if not cfg.has_section_key("collection",field) or cfg.get_value("collection",field) != _collection[field]: dirty = true
			cfg.set_value("collection",field,_collection[field])
		cfg.set_value("collection","economy_version",2)
		cfg.set_value("collection","economy_revision",revision)
		if dirty: _write(_profile_path(account_id),cfg.encode_to_text())
	if changed_collection: collection_changed.emit()

func refresh_collection() -> bool:
	if token == "" or _busy or _economy_busy: return false
	_economy_busy = true
	var reply := await _request(HTTPClient.METHOD_GET,"/v2/collection")
	_economy_busy = false
	_sync_failed = reply.has("error")
	if reply.has("error"):
		note = String(reply.error)
		changed.emit()
		return false
	_apply_collection(reply)
	changed.emit()
	return true

func _send_operation(body: Dictionary) -> Dictionary:
	var reply := await _request(HTTPClient.METHOD_POST,"/v2/economy",body)
	if reply.has("error"):
		note = String(reply.error) + " Pending action kept for retry."
		changed.emit()
		return {"ok":false,"error":note}
	_apply_collection(reply)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_pending_path()))
	var result: Dictionary = reply.get("result",{})
	note = "Collection saved on server." if bool(result.get("ok",false)) else String(result.get("error","Action failed."))
	changed.emit()
	return result

func _recover_operation() -> bool:
	if token == "" or _busy or _economy_busy: return false
	var body: Variant = JSON.parse_string(_text(_pending_path()))
	if not body is Dictionary:
		note = "Pending action could not be read. Its file was kept for recovery."
		changed.emit()
		return false
	_economy_busy = true
	await _send_operation(body)
	_economy_busy = false
	return not FileAccess.file_exists(_pending_path())

func economy_action(action: String, args: Dictionary = {}) -> Dictionary:
	if token == "" or account_id == "":
		note = "Sign in to use your server collection. Existing progress is kept on this PC."
		changed.emit()
		return {"ok":false,"error":note}
	if _busy or _economy_busy:
		note = "Please wait for the current action."
		changed.emit()
		return {"ok":false,"error":note}
	var body := args.duplicate(true)
	body.action = action
	if FileAccess.file_exists(_pending_path()):
		var pending: Variant = JSON.parse_string(_text(_pending_path()))
		if not pending is Dictionary: return {"ok":false,"error":"Unreadable pending action. Original file kept."}
		_economy_busy = true
		var recovered := await _send_operation(pending)
		_economy_busy = false
		var original: Dictionary = pending.duplicate(true)
		original.erase("id")
		return recovered if original == body else {"ok":false,"error":"Previous action recovered. Select your next action again."}
	body.id = Crypto.new().generate_random_bytes(16).hex_encode()
	if _write(_pending_path(),JSON.stringify(body)) != OK:
		return {"ok":false,"error":"Could not save action for safe retry. Nothing was spent."}
	_economy_busy = true
	var result := await _send_operation(body)
	_economy_busy = false
	return result
