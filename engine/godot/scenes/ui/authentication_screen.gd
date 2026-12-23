extends Control

const AccountPanel := preload("res://scenes/ui/account_screen.gd")
const UnderdarkBg := preload("res://scenes/ui/underdark_bg.gd")
signal authenticated
var client: AccountClient
var panel: VBoxContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PixelTheme.theme()
	add_child(UnderdarkBg.make())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", PixelTheme.box(PixelTheme.PANEL, PixelTheme.GOLD, 1, 10, 8))
	center.add_child(card)
	panel = AccountPanel.new()
	panel.client = client
	panel.authentication = true
	panel.identity_changed.connect(func():
		if client.token != "": authenticated.emit())
	client.restored.connect(func():
		if client.token != "": authenticated.emit())
	card.add_child(panel)
	var quit := Button.new()
	preload("res://scenes/localization.gd").bind(quit, "account.quit")
	quit.pressed.connect(func(): get_tree().quit())
	panel.add_child(quit)
	panel.show_form(false)
