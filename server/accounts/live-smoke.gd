extends SceneTree
var failures := 0
var client: AccountClient

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("LIVE ACCOUNT FAIL: " + message)

func run() -> void:
	var unique := str(Updater.own_build())
	var suffix := Crypto.new().generate_random_bytes(3).hex_encode()
	var folder := "user://live_account_smoke/"
	PlayerProfile.path_override = folder + "original.cfg"
	var cfg := ConfigFile.new()
	var key := Crypto.new().generate_random_bytes(16).hex_encode()
	var password := Crypto.new().generate_random_bytes(24).hex_encode()
	var nick := "Probe" + suffix
	var fixture: Dictionary = {}
	var allow_registration := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--allow-public-registration": allow_registration = true
		if arg.begins_with("--fixture="):
			var loaded: Variant = JSON.parse_string(AccountClient._text(arg.trim_prefix("--fixture=")))
			if not loaded is Dictionary or not ["login","password","key","name"].all(func(field: String): return loaded.get(field) is String and loaded[field] != ""):
				printerr("Invalid synthetic fixture; no public registration performed.")
				quit(1)
				return
			fixture = loaded
	if fixture.is_empty() and not allow_registration:
		printerr("Synthetic fixture required; public registration was not authorized.")
		quit(1)
		return
	if not fixture.is_empty():
		key = String(fixture.key)
		password = String(fixture.password)
		nick = String(fixture.name)
	cfg.set_value("profile", "name", nick)
	cfg.set_value("rating", "key", key)
	cfg.set_value("collection", "dust", 777)
	cfg.set_value("collection", "boxes", 3)
	cfg.set_value("collection", "owned", ["shader:faerie"])
	cfg.set_value("collection", "shader", "faerie")
	check(PlayerProfile.save_cfg(cfg) == OK, "synthetic profile created")
	client = AccountClient.new()
	client.name = "Accounts"
	client.storage_root = folder + "pc1/"
	root.add_child(client)
	var account_login := "deploy_" + unique + "_" + suffix
	if not fixture.is_empty(): account_login = String(fixture.login)
	check(await client.sign_in(account_login, password, fixture.is_empty()), "public pinned HTTPS authentication")
	if client.token == "":
		printerr(client.note)
		client.queue_free()
		await process_frame
		quit(1)
		return
	var identity := client.account_id
	client.set_process(false)
	client.queue_free()
	await process_frame
	PlayerProfile.path_override = folder + "original.cfg"
	client = AccountClient.new()
	client.name = "Accounts"
	client.storage_root = folder + "pc1/"
	root.add_child(client)
	client.set_process(false)
	if client.restoring: await client.restored
	check(client.token != "" and client.account_id == identity, "public remembered session restores automatically")
	check(await client.sign_out(), "first PC signs out")
	client.storage_root = folder + "pc2/"
	check(await client.sign_in(account_login, password), "second PC signs in")
	check(client.account_id == identity, "same account identity")
	PlayerProfile.path_override = client._profile_path(identity)
	check(PlayerProfile.key() == key and int(SkinCollection.load_data().dust) == 777 and SkinCollection.owns_shader("faerie"), "cloud profile and collection preserved")
	var purchase := await client.economy_action("purchase",{"item":"alt:48310_1","equip":true})
	check(bool(purchase.get("ok",false)),"public server purchase")
	check(int(client.collection_data().dust)==577 and SkinCollection.owns_art("48310_1"),"public server debits authoritative price")
	var operation := {"id":Crypto.new().generate_random_bytes(16).hex_encode(),"action":"open","count":1}
	AccountClient._write(client._pending_path(),JSON.stringify(operation))
	var first := await client._request(HTTPClient.METHOD_POST,"/v2/economy",operation)
	check(first.get("result",{}).get("ok",false),"public box roll")
	check(await client._recover_operation(),"public retry recovers committed roll")
	check(int(client.collection_data().boxes)==2,"public retry spends one box")
	var again := await client._request(HTTPClient.METHOD_POST,"/v2/economy",operation)
	check(again.get("result")==first.get("result"),"public retry returns the original box reward")
	var net := NetSession.new()
	net.name = "Net"
	net.profile = PlayerProfile.load_local()
	root.add_child(net)
	net.profile.shader = "eclipse"
	net.profile.arts = "48400_1"
	var received := [false]
	var lost := [""]
	net.leaderboard_received.connect(func(_data: Dictionary): received[0] = true)
	net.connection_lost.connect(func(reason: String): lost[0] = reason)
	check(net.watch(NetSession.DEFAULT_SERVER, NetSession.SERVER_PORT) == OK, "connect to live game server")
	var until := Time.get_ticks_msec() + 20000
	while not received[0] and lost[0] == "" and Time.get_ticks_msec() < until:
		await process_frame
	check(received[0], "live game accepts HTTPS ticket: " + lost[0])
	net.close()
	net.free()
	check(await client.sign_out(), "public account session revoked")
	client.queue_free()
	await process_frame
	PlayerProfile.path_override = ""
	print("LIVE ACCOUNTS ", "PASSED" if failures == 0 else "FAILED", " build=",Updater.own_build())
	quit(0 if failures == 0 else 1)
