extends Control
const UnderdarkBg := preload("res://scenes/ui/underdark_bg.gd")

signal closed
var client: AccountClient
var _login: LineEdit
var _password: LineEdit
var _confirm: LineEdit
var _note: Label
var _actions: Array[Button] = []
var _working := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PixelTheme.theme()
	add_child(UnderdarkBg.make())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PixelTheme.box(PixelTheme.PANEL, PixelTheme.GOLD, 1, 10, 8))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 420
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var title := Label.new()
	title.text = "ACCOUNT"
	title.add_theme_color_override("font_color", PixelTheme.GOLD)
	col.add_child(title)
	var explanation := Label.new()
	explanation.text = "Register on your usual PC to keep your current progress.\nOn another PC, sign in to the same account.\nSigning in disconnects the previous account session."
	col.add_child(explanation)
	_login = _field(col, "LOGIN (3-32 letters, digits or underscores)", false)
	_password = _field(col, "PASSWORD (12-128 characters)", true)
	_confirm = _field(col, "CONFIRM PASSWORD (registration only)", true)
	_login.text = client.login
	var row := HBoxContainer.new()
	col.add_child(row)
	_button(row, "SIGN IN", func(): _authenticate(false))
	_button(row, "REGISTER & KEEP PROGRESS", func(): _authenticate(true))
	_button(row, "SIGN OUT", _sign_out)
	_note = Label.new()
	_note.custom_minimum_size = Vector2(420, 52)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_note)
	_button(col, "SYNC NOW", _sync)
	_button(col, "BACK", func(): if not _working: closed.emit())
	client.changed.connect(_refresh)
	_refresh()

func _field(col: VBoxContainer, title: String, secret: bool) -> LineEdit:
	var label := Label.new()
	label.text = title
	col.add_child(label)
	var edit := LineEdit.new()
	edit.secret = secret
	edit.max_length = 128 if secret else 32
	edit.custom_minimum_size.y = 24
	col.add_child(edit)
	return edit

func _button(parent: Node, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	button.custom_minimum_size.y = 24
	parent.add_child(button)
	_actions.append(button)

func _refresh() -> void:
	if _note == null: return
	_note.text = client.note
	if client.account_id != "":
		_note.text = "Account: " + client.login + "\n" + _note.text
	if not client.configured():
		_note.text = "Account service is not configured yet.\nYour existing progress is safe on this PC."

func _set_working(value: bool) -> void:
	_working = value
	for button in _actions: button.disabled = value
	_login.editable = not value
	_password.editable = not value
	_confirm.editable = not value

func _authenticate(register: bool) -> void:
	if _working: return
	if register and _password.text != _confirm.text:
		_note.text = "Passwords do not match."
		return
	_set_working(true)
	_note.text = "Connecting securely..."
	var success := await client.sign_in(_login.text, _password.text, register)
	_password.clear()
	_confirm.clear()
	_set_working(false)
	_refresh()
	if success: closed.emit()

func _sign_out() -> void:
	if _working: return
	_set_working(true)
	var success := await client.sign_out()
	_set_working(false)
	_refresh()
	if success: closed.emit()

func _sync() -> void:
	if _working: return
	_set_working(true)
	await client.flush()
	_set_working(false)
	_refresh()
