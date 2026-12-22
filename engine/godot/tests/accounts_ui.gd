extends SceneTree

const L10n := preload("res://scenes/localization.gd")
const GameScene := preload("res://scenes/ui/game_scene.gd")
var failures := 0
var checks := 0
var folder := "user://account_ui_test/"

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ACCOUNT UI FAIL: " + why)

func buttons(node: Node) -> Array[String]:
	var result: Array[String] = []
	if node is Button: result.append(node.text)
	for child in node.get_children(): result.append_array(buttons(child))
	return result

func shot(name: String) -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() == "headless": return
	var output := ProjectSettings.globalize_path("res://../../Codex outputs/accounts_3/")
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + name + ".png")

func run() -> void:
	L10n.set_locale("ru")
	PlayerProfile.path_override = folder + "profile.cfg"
	PlayerProfile.save_local({"name":"Account Test", "emblem":""})
	var client := AccountClient.new()
	client.name = "Accounts"
	client.storage_root = folder + "cache/"
	root.add_child(client)
	client.set_process(false)
	var setup := SetupScreen.new(SetupScreen.PAGE_PROFILE)
	root.add_child(setup)
	await process_frame
	await process_frame
	var profile: ProfileScreen = setup._tabs[SetupScreen.PAGE_PROFILE]
	var panel = profile._account
	check(panel != null and panel.client == client, "authentication embedded in Profile")
	check(not buttons(setup).has("ACCOUNT") and not buttons(setup).has("SYNC NOW"), "no extra account tab or manual sync")
	check(not panel._form.visible and panel._guest_actions.visible, "local profile has clear login and registration choices")
	await shot("profile")
	panel.show_form(false)
	check(profile._page == "ACCESS" and not profile._stats.visible and panel._form.visible, "login replaces profile body without opening another window")
	check(not panel._confirm_row.visible and panel._password.secret and panel._submit.text == "Войти", "login has no registration fields and password is masked")
	panel._login.text = "typed_login"
	panel._password.text = "synthetic secret"
	L10n.set_locale("en")
	L10n.set_locale("ru")
	check(panel._login.text == "typed_login" and panel._password.text == "synthetic secret", "language changes preserve typed input")
	await shot("login")
	panel.show_form(true)
	check(panel._confirm_row.visible and panel._password.text == "" and panel._submit.text.contains("Создать аккаунт"), "registration is separate and explains progress preservation")
	panel._password.text = "one password"
	panel._confirm.text = "another password"
	panel._authenticate()
	check(panel._note.text == "Пароли не совпадают.", "password mismatch is explained in Russian before a request")
	await shot("register")
	panel.close_form()
	check(profile._stats.visible and panel._password.text == "" and panel._confirm.text == "", "back restores profile and clears password inputs")
	client.note = "Incorrect login or password."
	client.changed.emit()
	check(panel._note.text == "Неверный логин или пароль.", "server errors are localized")
	client.token = "a".repeat(64)
	client.login = "owner_test"
	client.note = ""
	client.changed.emit()
	check(panel._identity.text == "Вы вошли как owner_test" and not panel._guest_actions.visible and panel._logout.visible and not panel._form.visible, "signed-in player sees identity and logout, not login form")
	await shot("signed_in")
	setup.free()
	client.free()
	PlayerProfile.path_override = ""
	print("ACCOUNT UI PASSED checks=%d failures=%d" % [checks,failures])
	quit(0 if failures == 0 else 1)
