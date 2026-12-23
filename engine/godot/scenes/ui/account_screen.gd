extends VBoxContainer

## Embedded in Profile. Authentication is a temporary page, not another menu tab.
const L10n := preload("res://scenes/localization.gd")
signal closed
signal identity_changed
signal form_changed(open: bool)
var client: AccountClient
var authentication := false
var _cancel: Button
var _login: LineEdit
var _password: LineEdit
var _confirm: LineEdit
var _confirm_row: Control
var _note: Label
var _status: Label
var _identity: Label
var _form: VBoxContainer
var _guest_actions: HBoxContainer
var _logout: Button
var _submit: Button
var _register_button: Button
var _login_button: Button
var _hint: Label
var _remember: CheckBox
var _actions: Array[Button] = []
var _working := false
var _register := false

func _ready() -> void:
	theme = PixelTheme.theme()
	custom_minimum_size.x = 360
	add_theme_constant_override("separation", 4)
	var summary := HBoxContainer.new()
	add_child(summary)
	_identity = _label(summary)
	_identity.custom_minimum_size.x = 0
	_identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_identity.add_theme_color_override("font_color", PixelTheme.GOLD)
	_status = _label(self)
	_status.add_theme_color_override("font_color", PixelTheme.TEXT_DIM)
	_guest_actions = HBoxContainer.new()
	add_child(_guest_actions)
	_login_button = _button(_guest_actions, "account.login_tab", show_form.bind(false))
	_register_button = _button(_guest_actions, "account.register", show_form.bind(true))
	_login_button.toggle_mode = true
	_register_button.toggle_mode = true
	_logout = _button(summary, "account.logout", _sign_out)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 5)
	add_child(_form)
	_hint = _label(_form)
	_login = _field(_form, "account.login_label", false)
	_login.text = client.login if client != null else ""
	_password = _field(_form, "account.password_label", true)
	_confirm_row = VBoxContainer.new()
	_form.add_child(_confirm_row)
	_confirm = _field(_confirm_row, "account.confirm_label", true)
	_remember = CheckBox.new()
	L10n.bind(_remember, "account.remember")
	_remember.button_pressed = AccountClient.SessionStore.available()
	_remember.disabled = not AccountClient.SessionStore.available()
	_form.add_child(_remember)
	var actions := HBoxContainer.new()
	_form.add_child(actions)
	_submit = _button(actions, "account.login", _authenticate)
	_cancel = _button(actions, "account.cancel", close_form)
	_cancel.visible = false
	_login.text_submitted.connect(func(_text: String): _password.grab_focus())
	_password.text_submitted.connect(func(_text: String):
		if _register: _confirm.grab_focus()
		else: _authenticate())
	_confirm.text_submitted.connect(func(_text: String): _authenticate())
	_note = _label(self)
	_note.add_theme_color_override("font_color", PixelTheme.GOLD)
	_form.hide()
	if client != null: client.changed.connect(_refresh)
	L10n.events.changed.connect(_refresh)
	_refresh()

func _label(parent: Node) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = 360
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _field(parent: Node, title: String, secret: bool) -> LineEdit:
	var caption := _label(parent)
	L10n.bind(caption, title)
	var edit := LineEdit.new()
	edit.secret = secret
	edit.max_length = 128 if secret else 32
	edit.custom_minimum_size.y = 20
	parent.add_child(edit)
	return edit

func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	L10n.bind(button, title)
	button.pressed.connect(action)
	button.custom_minimum_size.y = 20
	parent.add_child(button)
	_actions.append(button)
	return button

func show_form(register: bool = false) -> void:
	if _working or (client != null and client.restoring): return
	_register = register
	_form.show()
	_password.clear()
	_confirm.clear()
	_note.text = ""
	_update_mode()
	form_changed.emit(true)
	_refresh()
	_login.grab_focus()

func close_form() -> void:
	if _working: return
	_form.hide()
	_password.clear()
	_confirm.clear()
	form_changed.emit(false)
	_refresh()

func _update_mode() -> void:
	_confirm_row.visible = _register
	var importing := client != null and client.has_legacy_import()
	L10n.bind(_hint, ("account.register_hint" if importing else "account.fresh_hint") if _register else "account.login_hint")
	L10n.bind(_submit, ("account.create" if importing else "account.create_fresh") if _register else "account.login")

func _refresh() -> void:
	if _status == null: return
	var signed := client != null and client.token != "" and not client.restoring
	_identity.text = L10n.text("account.identity", {"login":client.login}) if signed else L10n.text("account.title")
	_status.text = client.status_text() if client != null else L10n.text("account.local")
	_guest_actions.visible = authentication and not signed
	_register_button.visible = true
	_login_button.set_pressed_no_signal(_form.visible and not _register)
	_register_button.set_pressed_no_signal(_form.visible and _register)
	_logout.visible = signed
	if not authentication: _form.hide()
	_note.text = client.localized_note() if client != null else ""
	_note.visible = _note.text != "" and (_form.visible or client == null or client.token == "" or client.note == "Signed in. Automatic sign-in could not be saved on this PC.")
	for button in _actions: button.disabled = _working or client == null or not client.configured() or client.restoring
	_update_mode()

func _set_working(value: bool) -> void:
	_working = value
	_login.editable = not value
	_password.editable = not value
	_confirm.editable = not value
	_refresh()

func _authenticate() -> void:
	if _working or client == null: return
	if _register and _password.text != _confirm.text:
		_note.show()
		_note.text = L10n.text("account.password_mismatch")
		return
	_set_working(true)
	_note.show()
	_note.text = L10n.text("account.connecting")
	var success := await client.sign_in(_login.text, _password.text, _register, _remember.button_pressed)
	_password.clear()
	_confirm.clear()
	_set_working(false)
	if success:
		_form.hide()
		identity_changed.emit()
		closed.emit()
	_refresh()

func _sign_out() -> void:
	if _working or client == null: return
	_set_working(true)
	var success := await client.sign_out()
	_set_working(false)
	if success:
		identity_changed.emit()
		closed.emit()
	_refresh()
