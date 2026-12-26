extends VBoxContainer

const L10n := preload("res://scenes/localization.gd")
const Chat := preload("res://net/world_chat.gd")
var net: NetSession
var _counts: Label
var _status: Label
var _messages: RichTextLabel
var _input: LineEdit
var _send: Button
var _rows: Array = []
var _population := {}
var _translation_available := false
var _wait := 0.0
var _subscribed := false
var _last_connected := false
var _pending_text := ""
var _pending_after := 0
var _archive: Array = []
var _archive_busy := false
var _archive_exhausted := false
var _archive_retry_after := 0
var _render_pending := false
var _render_version := 0
var _scroll_anchor := 0.0
var _height_anchor := 0.0
var _bottom_anchor := true
var _prepend_anchor := false


func _init(session: NetSession = null) -> void:
	net = session
	custom_minimum_size = Vector2(306, 350)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	_counts = Label.new()
	_counts.add_theme_color_override("font_color", PixelTheme.GOLD)
	_counts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_counts)
	add_child(HSeparator.new())
	var title := Label.new()
	L10n.bind(title, "online.world_chat")
	add_child(title)
	_status = Label.new()
	_status.custom_minimum_size.x = 290
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	add_child(_status)
	_messages = RichTextLabel.new()
	_messages.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_messages.bbcode_enabled = false
	_messages.scroll_following = false
	_messages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_messages.custom_minimum_size.y = 230
	add_child(_messages)
	_messages.get_v_scroll_bar().value_changed.connect(_scroll_changed)
	_messages.gui_input.connect(_scroll_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	_input = LineEdit.new()
	_input.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_input.max_length = Chat.TEXT_LIMIT
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.custom_minimum_size.y = 18
	L10n.bind(_input, "online.message_placeholder", {}, "placeholder_text")
	_input.text_submitted.connect(func(_text: String): _submit())
	row.add_child(_input)
	_send = Button.new()
	L10n.bind(_send, "online.send")
	SetupScreen._style_button(_send)
	_send.pressed.connect(_submit)
	row.add_child(_send)
	L10n.events.changed.connect(_refresh)
	_refresh()


func _ready() -> void:
	if net != null:
		net.leaderboard_received.connect(show_population)
		net.world_chat_received.connect(show_messages)
		net.world_chat_rejected.connect(func(reason: String): L10n.bind(_status, "online.storage_error" if reason == "storage" else "online.slow_down"))
		show_messages(net.world_messages, net.world_translation_available)


func _process(delta: float) -> void:
	var connected := net != null and net.is_connected_to_server()
	_send.disabled = not connected
	if not connected:
		_subscribed = false
	elif not _subscribed:
		_subscribed = true
		net.subscribe_world_chat()
	if connected != _last_connected:
		_last_connected = connected
		_refresh()
	_wait -= delta
	if _wait > 0.0 or net == null: return
	_wait = 5.0
	if connected:
		net.request_leaderboard()
		# Retry the initial subscription if presence was not authenticated yet.
		if _rows.is_empty(): net.subscribe_world_chat()
	else:
		var peer := net.multiplayer.multiplayer_peer
		if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			net.watch(SetupScreen.LeaderboardPage.server_address(), NetSession.SERVER_PORT)


func show_population(data: Dictionary) -> void:
	_population = data
	_refresh_counts()


func show_messages(messages: Array, translation_available: bool) -> void:
	if not _pending_text.is_empty():
		var mine := String(PlayerProfile.load_local().get("name", ""))
		for message: Dictionary in messages:
			if int(message.get("id", 0)) > _pending_after and String(message.get("name", "")) == mine and String(message.get("text", "")) == _pending_text:
				if Chat.clean_text(_input.text) == _pending_text: _input.clear()
				_pending_text = ""
				break
	# Keep already visible history when the server advances its latest-100 cache.
	if not messages.is_empty():
		var first_id := int(messages[0].get("id", 0))
		for old: Dictionary in _rows:
			if int(old.get("id", 0)) < first_id: _archive.append(old)
	_rows = messages.duplicate(true)
	_translation_available = translation_available
	_refresh()


func _scroll_changed(value: float) -> void:
	if not _render_pending and value <= 40.0: _load_older()


func _scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		if not _render_pending and _messages.get_v_scroll_bar().value <= 40.0: _load_older()


func _load_older() -> void:
	if _archive_busy or _archive_exhausted or Time.get_ticks_msec() < _archive_retry_after: return
	var accounts := AccountClient.current
	if accounts == null or accounts.token.is_empty(): return
	var all := _archive + _rows
	if all.is_empty(): return
	var before := int(all[0].get("id", 0))
	if before <= 1:
		_archive_exhausted = true
		return
	_archive_busy = true
	var reply := await accounts._request(HTTPClient.METHOD_GET, "/v2/world-chat?before=%d" % before)
	_archive_busy = false
	if reply.get("messages") is Array:
		var page: Array = []
		for message: Dictionary in reply.messages:
			if int(message.get("id", 0)) < before: page.append(message)
		_archive = page + _archive
		_archive_exhausted = page.is_empty() or not bool(reply.get("has_more", false))
		_refresh(not page.is_empty())
	else:
		_archive_retry_after = Time.get_ticks_msec() + 3000
		L10n.bind(_status, "online.storage_error")


func _submit() -> void:
	var text := Chat.clean_text(_input.text)
	if text.is_empty() or net == null or not net.is_connected_to_server(): return
	_pending_text = text
	_pending_after = int(_rows.back().get("id", 0)) if not _rows.is_empty() else 0
	net.send_world_chat(text)
	# Preserve the draft until the server echoes acceptance, including rate limits.


func _refresh_counts() -> void:
	if _population.is_empty() or (net != null and not net.is_connected_to_server()):
		L10n.bind(_counts, "online.population_loading")
	else:
		L10n.bind(_counts, "online.population", {"total": int(_population.get("registered", 0)),
			"online": int(_population.get("online", 0)), "playing": int(_population.get("in_game", 0))})


func _refresh(prepended: bool = false) -> void:
	_refresh_counts()
	var connected := net != null and net.is_connected_to_server()
	L10n.bind(_status, "online.connecting" if not connected else
		("online.translation_on" if _translation_available else "online.translation_off"))
	var bar := _messages.get_v_scroll_bar()
	if not _render_pending:
		_scroll_anchor = bar.value
		_height_anchor = _messages.get_content_height()
		_bottom_anchor = _messages.get_total_character_count() == 0 or bar.value >= bar.max_value - bar.page - 2
		_prepend_anchor = false
	_render_pending = true
	_prepend_anchor = _prepend_anchor or prepended
	_render_version += 1
	_messages.clear()
	for message: Dictionary in _archive + _rows:
		var translations: Dictionary = message.get("translations", {})
		var body := String(translations.get(L10n.locale(), message.get("text", "")))
		var time := Time.get_datetime_dict_from_unix_time(int(message.get("time", 0)))
		_messages.push_color(PixelTheme.TEXT_DIM)
		_messages.add_text("%02d:%02d  " % [time.hour, time.minute])
		_messages.pop()
		_messages.push_color(PixelTheme.GOLD)
		_messages.add_text(String(message.get("name", "")) + ": ")
		_messages.pop()
		_messages.add_text(body)
		if _translation_available and not translations.has(L10n.locale()):
			_messages.push_color(PixelTheme.TEXT_DIM)
			_messages.add_text(" " + L10n.text("online.original"))
			_messages.pop()
		_messages.add_text("\n\n")
	_restore_scroll.call_deferred(_render_version)


func _restore_scroll(version: int) -> void:
	if not is_inside_tree(): return
	# RichTextLabel updates wrapped line heights and its scrollbar during layout.
	await get_tree().process_frame
	await get_tree().process_frame
	if version != _render_version: return
	var bar := _messages.get_v_scroll_bar()
	if _prepend_anchor:
		bar.value = _scroll_anchor + _messages.get_content_height() - _height_anchor
	elif _bottom_anchor:
		bar.value = bar.max_value - bar.page
	else:
		bar.value = _scroll_anchor
	_render_pending = false
