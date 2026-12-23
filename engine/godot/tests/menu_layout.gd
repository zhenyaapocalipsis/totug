extends SceneTree
const L10n := preload("res://scenes/localization.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MENU LAYOUT FAIL: " + message)

func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var output := ProjectSettings.globalize_path("res://../../Codex outputs/menu_6/")
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + name + ".png")

func stable(setup: SetupScreen, expected: Rect2, message: String) -> void:
	check(setup._window.get_global_rect().is_equal_approx(expected), message + " immediately")
	for i in 4:
		await process_frame
		check(setup._window.get_global_rect().is_equal_approx(expected), message + " frame " + str(i))

func run() -> void:
	PlayerProfile.path_override = "user://menu_layout/profile.cfg"
	PlayerProfile.save_local({"name":"JEKADISCO","emblem":""})
	PlayerProfile.save_favourite("48342")
	var cfg := ConfigFile.new()
	cfg.load(PlayerProfile.path())
	cfg.set_value("collection", "owned", ["shader:faerie"])
	cfg.set_value("collection", "dust", 1000)
	PlayerProfile.save_cfg(cfg)
	PlayerProfile.cache_stats({"rating":978,"games":71,"wins":17})
	PlayerProfile.add_history({"time":1798030000,"place":4,"seat":"red","rating":978,"delta":-15,"vp":66,"players":[]})
	for language in ["ru","en"]:
		L10n.set_locale(language)
		var setup := SetupScreen.new(SetupScreen.PAGE_PROFILE)
		root.add_child(setup)
		for i in 8: await process_frame
		var bounds := setup._window.get_global_rect()
		print("MENU BOUNDS ", language, " ", bounds)
		var viewport := root.get_visible_rect().size
		check(bounds.size.x <= viewport.x * 0.85 and bounds.size.y <= viewport.y * 0.9, language + " menu stays compact and fits the viewport")
		var profile: ProfileScreen = setup._tabs[SetupScreen.PAGE_PROFILE]
		var fav = profile._stats.get_child(0).get_child(0).get_child(0)
		check(fav.size == CardView.MINI_SIZE, language + " favourite retains native card dimensions")
		check(fav._pixel_rects()[1] == Rect2(Vector2.ZERO, CardView.MINI_SIZE), language + " favourite shows the complete face")
		await shot("profile_" + language)
		for tab: String in SetupScreen.TABS:
			setup.show_page(tab)
			await stable(setup,bounds,language + " switch to " + tab)
		var shop: ShopPage = setup._tabs[SetupScreen.PAGE_SHOP]
		shop.refresh()
		await stable(setup,bounds,language + " shop refresh")
		shop._kind.select(1)
		shop.refresh()
		await stable(setup,bounds,language + " shop shaders")
		shop._kind.select(0)
		shop.refresh()
		await stable(setup,bounds,language + " shop arts")
		shop.show_item("shader:faerie")
		await stable(setup,bounds,language + " owned shader explanation")
		shop._search.text = "no_matching_item_123"
		shop.refresh()
		await stable(setup,bounds,language + " empty shop")
		shop._search.clear()
		shop.refresh()
		await stable(setup,bounds,language + " populated shop")
		await shot("shop_" + language)
		setup.free()
	PlayerProfile.path_override = ""
	print("MENU LAYOUT PASSED checks=%d failures=%d" % [checks,failures])
	quit(0 if failures == 0 else 1)
