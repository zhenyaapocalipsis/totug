extends SceneTree

const Screen := preload("res://scenes/ui/account_screen.gd")
var folder := ""

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	folder = "user://account_ui_test/"
	PlayerProfile.path_override = folder + "profile.cfg"
	PlayerProfile.save_local({"name": "Account Test", "emblem": ""})
	var client := AccountClient.new()
	client.name = "Accounts"
	client.storage_root = folder + "cache/"
	root.add_child(client)
	var screen := Screen.new()
	screen.client = client
	root.add_child(screen)
	await process_frame
	await process_frame
	var output := ProjectSettings.globalize_path("res://../../Codex outputs/accounts_1/")
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "account.png")
	screen.free()
	var setup := SetupScreen.new()
	root.add_child(setup)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "menu.png")
	setup.free()
	client.free()
	PlayerProfile.path_override = ""
	print("ACCOUNT UI CAPTURED")
	quit()
