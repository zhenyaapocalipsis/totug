extends SceneTree

const L10n := preload("res://scenes/localization.gd")
const GameScene := preload("res://scenes/ui/game_scene.gd")
class Flow extends GameScene:
	var destination := ""
	func _show_setup(_seed: int, _page: String = SetupScreen.PAGE_ONLINE) -> void:
		destination = "menu"
	func _show_tutorial_offer(_seed: int) -> void:
		destination = "tutorial"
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
	var output := ProjectSettings.globalize_path("res://../../Codex outputs/accounts_5/")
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
	var flow := Flow.new()
	root.add_child(flow)
	await process_frame
	check(flow.get_child_count() == 1 and flow.get_child(0).get_script() == preload("res://scenes/ui/authentication_screen.gd"), "startup requires authentication even with a local profile")
	flow.free()
	client.token = "a".repeat(64)
	client.restoring = true
	flow = Flow.new()
	root.add_child(flow)
	await process_frame
	check(flow.get_child_count() == 1 and flow.get_child(0).get_script() == preload("res://scenes/ui/authentication_screen.gd"), "cached token cannot open the menu before server validation")
	flow.free()
	client.token = ""
	client.restoring = false
	var setup := SetupScreen.new(SetupScreen.PAGE_PROFILE)
	root.add_child(setup)
	await process_frame
	await process_frame
	var profile: ProfileScreen = setup._tabs[SetupScreen.PAGE_PROFILE]
	var account = profile._account
	check(account != null and account.client == client, "account page belongs to Profile")
	check(buttons(setup).has("ACCOUNT") and not buttons(setup).has("SYNC NOW"), "account sidebar tab present and no manual sync")
	check(not account.visible and not account._guest_actions.visible, "statistics have no authentication header")
	await shot("profile")
	var auth := preload("res://scenes/ui/authentication_screen.gd").new()
	auth.client = client
	root.add_child(auth)
	await process_frame
	var panel = auth.panel
	panel.show_form(false)
	check(panel._form.visible and panel.authentication, "login has a dedicated startup window")
	check(not panel._confirm_row.visible and panel._password.secret and panel._submit.text == "Войти", "login has no registration fields and password is masked")
	check(panel._login_caption.text == "Логин" and panel._password_caption.text == "Пароль" and panel._title.text == "TYRANTS OF THE UNDERDARK", "login has only the requested title and field labels")
	check(not panel._status.visible and not panel._summary.visible and panel._remember.visible and panel._register_button.visible and panel._quit.visible, "login hides explanatory text and shows remember/register/exit")
	panel._login.text = "typed_login"
	panel._password.text = "synthetic secret"
	L10n.set_locale("en")
	L10n.set_locale("ru")
	check(panel._login.text == "typed_login" and panel._password.text == "synthetic secret", "language changes preserve typed input")
	await shot("login")
	var login_bounds: Rect2 = panel.get_global_rect()
	var input_bounds: Rect2 = panel._login.get_global_rect()
	var action_bounds: Rect2 = panel._guest_actions.get_global_rect()
	var error_bounds: Rect2 = panel._note.get_global_rect()
	panel.show_form(true)
	check(panel._confirm_row.visible and panel._password.text == "" and panel._submit.text.contains("Создать аккаунт"), "registration is separate and explains progress preservation")
	await process_frame
	check(not panel._remember.visible and not panel._register_button.visible and panel._cancel.visible and not panel._quit.visible, "registration has Create and Back without login-only controls")
	check(panel.get_global_rect().is_equal_approx(login_bounds) and panel._login.get_global_rect().is_equal_approx(input_bounds), "both layouts share outer width/height and input alignment")
	check(panel._guest_actions.get_global_rect().is_equal_approx(action_bounds) and panel._note.get_global_rect().is_equal_approx(error_bounds), "button and error areas stay aligned across modes")
	panel._password.text = "one password"
	panel._confirm.text = "another password"
	panel._authenticate()
	check(panel._note.text == "Пароли не совпадают.", "password mismatch is explained in Russian before a request")
	await process_frame
	check(panel._guest_actions.get_global_rect().is_equal_approx(action_bounds), "showing an error does not shift buttons")
	await shot("register")
	panel.close_form()
	check(panel._password.text == "" and panel._confirm.text == "" and not panel._confirm_row.visible, "Back returns to login and clears password inputs")
	client.note = "Incorrect login or password."
	client.changed.emit()
	check(panel._note.text == "Неверный логин или пароль.", "server errors are localized")
	await shot("login_error")
	client.note = "Unsynced progress exists on this PC and the server profile changed. Both copies were kept. Resolve this before signing in."
	client.changed.emit()
	await process_frame
	check(panel._guest_actions.get_global_rect().is_equal_approx(action_bounds) and panel.get_global_rect().is_equal_approx(login_bounds), "long localized errors fit without moving controls")
	client.token = "a".repeat(64)
	client.login = "owner_test"
	client.note = ""
	client.changed.emit()
	check(not panel._guest_actions.visible and not panel._form.visible, "authenticated startup form closes")
	auth.free()
	profile._show_tab("ACCOUNT")
	check(account.visible and not profile._stats.visible and not account._form.visible, "account sidebar shows only account details")
	await shot("signed_in")
	var fresh := ConfigFile.new()
	fresh.set_value("profile", "name", "")
	fresh.set_value("onboarding", "stage", "profile")
	PlayerProfile.save_cfg(fresh)
	client.token = ""
	var fresh_auth := preload("res://scenes/ui/authentication_screen.gd").new()
	fresh_auth.client = client
	root.add_child(fresh_auth)
	fresh_auth.panel.show_form(true)
	check(fresh_auth.panel._submit.text == "Создать аккаунт" and not fresh_auth.panel._status.visible and fresh_auth.panel._login_caption.text == "Логин" and fresh_auth.panel._password_caption.text == "Пароль", "fresh registration has only the requested field labels")
	await shot("register_fresh")
	fresh_auth.free()
	client.token = "a".repeat(64)
	flow = Flow.new()
	root.add_child(flow)
	await process_frame
	check(flow.get_child_count() == 1 and flow.get_child(0) is ProfileScreen and flow.get_child(0)._first_run, "new account is sent to name and emblem creation")
	PlayerProfile.save_local({"name":"New Player","emblem":""})
	flow._after_authentication(1)
	check(flow.destination == "tutorial", "newly named profile is offered the tutorial")
	fresh.load(PlayerProfile.path())
	fresh.set_value("onboarding", "stage", "complete")
	PlayerProfile.save_cfg(fresh)
	flow._after_authentication(1)
	check(flow.destination == "menu", "completed account goes straight to the main menu")
	flow.free()
	setup.free()
	client.free()
	PlayerProfile.path_override = ""
	print("ACCOUNT UI PASSED checks=%d failures=%d" % [checks,failures])
	quit(0 if failures == 0 else 1)
