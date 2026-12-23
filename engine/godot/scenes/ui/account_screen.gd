extends VBoxContainer

const L10n := preload("res://scenes/localization.gd")
const FORM_WIDTH := 420.0
const FORM_HEIGHT := 326.0
signal closed
signal identity_changed
signal form_changed(open: bool)
var client: AccountClient
var authentication := false
var _login: LineEdit
var _password: LineEdit
var _confirm: LineEdit
var _login_caption: Label
var _password_caption: Label
var _confirm_row: Control
var _note: Label
var _status: Label
var _identity: Label
var _summary: HBoxContainer
var _form: VBoxContainer
var _guest_actions: HBoxContainer
var _logout: Button
var _submit: Button
var _register_button: Button
var _cancel: Button
var _remember: CheckBox
var _quit: Button
var _quit_slot: Control
var _title: Label
var _actions: Array[Button] = []
var _working := false
var _register := false

func _ready() -> void:
	theme = PixelTheme.theme()
	custom_minimum_size = Vector2(FORM_WIDTH if authentication else 360.0, FORM_HEIGHT if authentication else 0.0)
	add_theme_constant_override("separation", 6)
	_title = Label.new()
	_title.text = "TYRANTS OF THE UNDERDARK"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", PixelTheme.SIZE_BIG)
	_title.add_theme_color_override("font_color", PixelTheme.GOLD)
	_title.custom_minimum_size.y = 42
	add_child(_title)
	_summary = HBoxContainer.new()
	add_child(_summary)
	_identity = _label(_summary)
	_identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_identity.add_theme_color_override("font_color", PixelTheme.GOLD)
	_logout = _button(_summary, "account.logout", _sign_out)
	_status = _label(self)
	_status.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 6)
	_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_form)
	_login_caption = _label(_form)
	_login = _field(_form, false)
	_login.text = client.login if client != null else ""
	_password_caption = _label(_form)
	_password = _field(_form, true)
	_confirm_row = VBoxContainer.new()
	_confirm_row.add_theme_constant_override("separation", 6)
	_form.add_child(_confirm_row)
	L10n.bind(_label(_confirm_row), "account.confirm_label")
	_confirm = _field(_confirm_row, true)
	_remember = CheckBox.new()
	L10n.bind(_remember, "account.remember")
	_remember.button_pressed = AccountClient.SessionStore.available()
	_remember.disabled = not AccountClient.SessionStore.available()
	_remember.custom_minimum_size.y = 24
	_form.add_child(_remember)
	_note = _label(self)
	_note.custom_minimum_size = Vector2(0, 40)
	_note.add_theme_color_override("font_color", PixelTheme.DANGER)
	_guest_actions = HBoxContainer.new()
	_guest_actions.add_theme_constant_override("separation", 8)
	add_child(_guest_actions)
	_submit = _button(_guest_actions, "account.login", _authenticate)
	_register_button = _button(_guest_actions, "account.register", show_form.bind(true))
	_cancel = _button(_guest_actions, "account.back", close_form)
	for button in [_submit, _register_button, _cancel]: button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quit_slot = VBoxContainer.new()
	_quit_slot.custom_minimum_size.y = 24
	add_child(_quit_slot)
	_quit = _button(_quit_slot, "account.quit", func(): get_tree().quit())
	_login.text_submitted.connect(func(_text: String): _password.grab_focus())
	_password.text_submitted.connect(func(_text: String):
		if _register: _confirm.grab_focus()
		else: _authenticate())
	_confirm.text_submitted.connect(func(_text: String): _authenticate())
	if client != null: client.changed.connect(_refresh)
	L10n.events.changed.connect(_refresh)
	_refresh()

func _label(parent: Node) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Hidden account pages are measured before their first container layout.
	# Give wrapping text a real width instead of measuring a zero-width column.
	label.size.x = FORM_WIDTH if authentication else 360.0
	parent.add_child(label)
	return label

func _field(parent: Node, secret: bool) -> LineEdit:
	var edit := LineEdit.new()
	edit.secret = secret
	edit.max_length = 128 if secret else 32
	edit.custom_minimum_size.y = 24
	parent.add_child(edit)
	return edit

func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	L10n.bind(button, title)
	button.pressed.connect(action)
	button.custom_minimum_size.y = 24
	parent.add_child(button)
	_actions.append(button)
	return button

func show_form(register: bool = false) -> void:
	if _working or (client != null and client.restoring): return
	_register = register
	_password.clear()
	_confirm.clear()
	if client != null: client.note = ""
	_refresh()
	form_changed.emit(true)
	_login.grab_focus()

func close_form() -> void:
	if _working: return
	show_form(false)
	form_changed.emit(false)

func _refresh() -> void:
	if _status == null: return
	var signed := client != null and client.token != "" and not client.restoring
	_title.visible = authentication
	_summary.visible = not authentication
	_status.visible = not authentication
	_identity.text = L10n.text("account.identity", {"login":client.login}) if signed else L10n.text("account.title")
	_status.text = client.status_text() if client != null else L10n.text("account.local")
	_logout.visible = signed
	_form.visible = authentication and not signed
	_guest_actions.visible = authentication and not signed
	_confirm_row.visible = _register
	_remember.visible = not _register
	_register_button.visible = not _register
	_cancel.visible = _register
	_quit_slot.visible = authentication and not signed
	_quit.visible = not _register
	L10n.bind(_login_caption, "account.short_login")
	L10n.bind(_password_caption, "account.short_password")
	L10n.bind(_submit, "account.create_fresh" if _register else "account.login")
	_note.text = client.localized_note() if client != null else ""
	if client != null and client.restoring: _note.text = L10n.text("account.restoring")
	_note.visible = authentication or (client != null and client._sync_failed)
	_note.add_theme_color_override("font_color", PixelTheme.TEXT_DIM if _working or (client != null and client.restoring) else PixelTheme.DANGER)
	for button in _actions: button.disabled = _working or client == null or not client.configured() or client.restoring
	_quit.disabled = false
	_remember.disabled = _working or not AccountClient.SessionStore.available() or (client != null and client.restoring)

func _set_working(value: bool) -> void:
	_working = value
	_login.editable = not value
	_password.editable = not value
	_confirm.editable = not value
	_refresh()

func _authenticate() -> void:
	if _working or client == null: return
	if _register and _password.text != _confirm.text:
		_note.text = L10n.text("account.password_mismatch")
		return
	_set_working(true)
	_note.text = L10n.text("account.connecting")
	var success := await client.sign_in(_login.text, _password.text, _register, _remember.button_pressed)
	_password.clear()
	_confirm.clear()
	_set_working(false)
	if success:
		identity_changed.emit()
		closed.emit()

func _sign_out() -> void:
	if _working or client == null: return
	_set_working(true)
	var success := await client.sign_out()
	_set_working(false)
	if success:
		identity_changed.emit()
		closed.emit()
