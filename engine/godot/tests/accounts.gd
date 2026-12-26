extends SceneTree

const Tickets := preload("res://net/account_tickets.gd")
const Screen := preload("res://scenes/ui/account_screen.gd")
var failures := 0
var checks := 0
var folder := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ACCOUNT FAIL: " + message)

func run() -> void:
	var endpoint := ""
	var bridge_path := ""
	var certificate_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--account-test-url="): endpoint = arg.trim_prefix("--account-test-url=")
		if arg.begins_with("--account-test-bridge="): bridge_path = arg.trim_prefix("--account-test-bridge=")
		if arg.begins_with("--account-test-cert="): certificate_path = arg.trim_prefix("--account-test-cert=")
	if endpoint == "" or bridge_path == "":
		printerr("Run node server/accounts/test.cjs")
		quit(1)
		return
	folder = "user://accounts_test_%d/" % OS.get_process_id()
	PlayerProfile.path_override = folder + "legacy.cfg"
	NetSession.resume_path = folder + "legacy_game.cfg"
	var cfg := ConfigFile.new()
	var key := "c".repeat(32)
	cfg.set_value("profile", "name", "Existing")
	cfg.set_value("profile", "emblem", PlayerProfile.blank_emblem())
	cfg.set_value("rating", "key", key)
	cfg.set_value("rating", "value", 1478)
	cfg.set_value("collection", "dust", 999)
	cfg.set_value("collection", "boxes", 4)
	cfg.set_value("collection", "owned", ["shader:faerie"])
	cfg.set_value("history", "games", [{"old": true}])
	check(PlayerProfile.save_cfg(cfg) == OK, "synthetic original profile saved")
	var original := AccountClient._text(PlayerProfile.path())
	var client := AccountClient.new()
	client.name = "Accounts"
	client.storage_root = folder + "pc1/"
	client.url = endpoint
	client.certificate_pem = AccountClient._text(certificate_path)
	root.add_child(client)
	client.set_process(false)
	check(not await client.sign_in("x", "test password long enough", true), "failed registration is reported")
	check(AccountClient._text(folder + "legacy.cfg") == original, "failed registration keeps the unbound profile byte for byte")
	check(await client.sign_in("player_test", "test password long enough", true), "register links existing profile")
	check(not FileAccess.file_exists(folder + "legacy.cfg"), "unbound source is retired after server confirmation")
	check(AccountClient._text(client.storage_root + client.account_id + "/legacy-import.cfg") == original, "original bytes retained only under the owning account")
	check(AccountClient._profile_fields(AccountClient._text(client._profile_path(client.account_id))) == AccountClient._profile_fields(original), "cloud cache preserves profile outside server collection")
	PlayerProfile.path_override = client._profile_path(client.account_id)
	var ticket := await client.game_ticket()
	var book := Tickets.new(bridge_path)
	check(book.resolve(11, ticket) == key, "ticket resolves to original reconnect key")
	check(book.resolve(12, ticket) == "", "ticket bound to one connection")
	check(book.resolve(13, key) == "", "linked account requires login")
	check(book.resolve(13, "d".repeat(32)) == "d".repeat(32), "unlinked players remain intact")
	check(PlayerProfile.key() == key and PlayerProfile.cached_rating() == 1478, "identity and cached rating retained")
	check(int(SkinCollection.load_data().dust) == 999, "dust retained")
	SkinCollection.grant({"dust": 10})
	while client._economy_busy: await process_frame
	await client.refresh_collection()
	check(int(SkinCollection.load_data().dust) == 999, "client reward cannot mint server dust")
	var bought := await client.economy_action("purchase",{"item":"alt:48310_1"})
	if not bool(bought.get("ok",false)): printerr("PURCHASE NOTE: ",client.note," / ",bought)
	check(bool(bought.get("ok",false)), "server purchase succeeds")
	check(int(SkinCollection.load_data().dust) == 799 and SkinCollection.owns_art("48310_1"), "server purchase updates cache")
	check(not SkinCollection.purchase_art("48318_1") and not SkinCollection.set_shader("eclipse"),"legacy mutation helpers cannot change an account collection")
	# Simulate a reply lost after commit: the journal still has the exact ID.
	var operation := {"id":"a".repeat(32),"action":"open","count":1}
	AccountClient._write(client._pending_path(),JSON.stringify(operation))
	var committed := await client._request(HTTPClient.METHOD_POST,"/v2/economy",operation)
	check(committed.get("result",{}).get("ok",false),"box committed before simulated lost reply")
	check(await client._recover_operation(),"pending operation recovered with the same ID")
	check(int(client.collection_data().boxes) == 3,"lost reply retry spends exactly one box")
	var replayed := await client._request(HTTPClient.METHOD_POST,"/v2/economy",operation)
	check(replayed.get("result") == committed.get("result"),"retry preserves exact box result")
	var after_box_dust := int(client.collection_data().dust)
	check(await client.flush(), "new progress synced")
	var remembered_token := client.token
	var protected_session := AccountClient._text(client.storage_root + "session.dat")
	check(protected_session.length() > 64 and not protected_session.contains(remembered_token) and not protected_session.contains("test password long enough"), "remembered login is protected by Windows without plaintext credentials")
	client.queue_free()
	await process_frame
	PlayerProfile.path_override = folder + "legacy.cfg"
	client = AccountClient.new()
	client.name = "Accounts"
	client.storage_root = folder + "pc1/"
	client.url = endpoint
	client.certificate_pem = AccountClient._text(certificate_path)
	root.add_child(client)
	client.set_process(false)
	if client.restoring: await client.restored
	check(client.token == remembered_token and client.account_id != "", "restart restores login without asking for a password")
	check(int(client.collection_data().dust) == after_box_dust and int(client.collection_data().boxes) == 3, "automatic login preserves authoritative progress")
	check(await client.sign_out(), "logout flushes progress")
	check(not FileAccess.file_exists(client.storage_root + "session.dat"), "logout removes remembered login")
	check(not client.has_legacy_import(), "linked source is never offered to another account")
	check(await client.sign_in("fresh_player", "another test password", true), "another account can register independently on the same PC")
	check(not PlayerProfile.has_local() and int(client.collection_data().dust) == 0 and client.account_id != "", "new account gets a blank profile and no previous dust")
	PlayerProfile.path_override = client._profile_path(client.account_id)
	var onboarding := ConfigFile.new()
	onboarding.load(PlayerProfile.path())
	check(String(onboarding.get_value("profile","name","")) == "" and String(onboarding.get_value("onboarding","stage","")) == "profile", "fresh server profile starts before name and emblem selection")
	onboarding.set_value("profile","name","NewPlayer")
	onboarding.set_value("onboarding","stage","tutorial")
	check(PlayerProfile.save_cfg(onboarding) == OK and await client.flush(), "onboarding progress is saved to the server")
	check(await client.sign_out(), "fresh account signs out independently")
	check(await client.sign_in("fresh_player", "another test password"), "fresh account can sign back in")
	PlayerProfile.path_override = client._profile_path(client.account_id)
	onboarding.load(PlayerProfile.path())
	check(String(onboarding.get_value("onboarding","stage","")) == "tutorial" and PlayerProfile.has_local(), "onboarding resumes at the tutorial after another sign-in")
	check(await client.sign_out(), "onboarding account signs out")
	check(book.resolve(11, ticket) == "", "logout revokes game ticket")
	# A second PC uses a different cache directory and logs into the same identity.
	PlayerProfile.path_override = folder + "pc2_legacy.cfg"
	client.storage_root = folder + "pc2/"
	check(await client.sign_in("player_test", "test password long enough", false, false), "sign in from second PC")
	check(not FileAccess.file_exists(client.storage_root + "session.dat"), "remember option can be disabled on a shared PC")
	PlayerProfile.path_override = client._profile_path(client.account_id)
	check(PlayerProfile.key() == key and PlayerProfile.cached_rating() == 1478, "second PC keeps identity and rating")
	check(int(SkinCollection.load_data().dust) == after_box_dust and SkinCollection.owns_shader("faerie") and SkinCollection.owns_art("48310_1") and int(SkinCollection.load_data().boxes) == 3, "second PC restores authoritative dust and collection")
	# A newer remote revision must never overwrite unsynced local progress.
	var local_cfg := ConfigFile.new()
	local_cfg.load(PlayerProfile.path())
	local_cfg.set_value("profile","name","ChangedLocal")
	PlayerProfile.save_cfg(local_cfg)
	var pending := AccountClient._text(PlayerProfile.path())
	var remote := await client._request(HTTPClient.METHOD_PUT, "/v1/profile", {"profile": original.replace("Existing","ChangedCloud"), "revision": client._revision})
	check(not remote.has("error"), "simulate progress on another PC")
	client.token = ""
	check(not await client.sign_in("player_test", "test password long enough"), "conflicting local progress blocks overwrite")
	check(AccountClient._text(PlayerProfile.path()) == pending, "pending local collection survives conflict")
	var missing := Tickets.new(folder + "missing.json")
	check(missing.resolve(1, key) == "", "missing configured bridge fails closed")
	check(ReplayBook.same_rules(NetSession.PROTOCOL) and not ReplayBook.same_rules(49), "account changes preserve the current replay-rules boundary")
	await _network(client, bridge_path, key)
	# Build the actual account screen as well, catching UI parse/runtime errors.
	var screen := Screen.new()
	screen.client = client
	root.add_child(screen)
	await process_frame
	check(screen.get_child_count() > 0, "account screen constructed")
	screen.free()
	client.free()
	PlayerProfile.path_override = ""
	PlayerProfile.account_path = ""
	_remove_tree(folder)
	if failures == 0: print("ACCOUNTS PASSED checks=%d" % checks)
	else: printerr("ACCOUNTS FAILED checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _session(label: String) -> NetSession:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var net := NetSession.new()
	net.name = "Net"
	branch.add_child(net)
	return net

func _network(client: AccountClient, bridge_path: String, key: String) -> void:
	# Complete the client's pending sync using the latest revision, preserving
	# the pending local copy. This models an explicit conflict resolution.
	var reply := await client._request(HTTPClient.METHOD_POST, "/v1/login", {"login": "player_test", "password": "test password long enough"})
	client.token = String(reply.get("token", ""))
	client._revision = int(reply.get("revision", 0))
	check(await client.flush(), "explicit conflict resolution uploads retained local progress")
	var server := _session("AccountServer")
	server.account_tickets.path = bridge_path
	server.ratings = RatingBook.new(folder + "ratings.json")
	server.saves_dir = folder + "saves/"
	var legacy_id := RatingBook.account_of(key)
	server.ratings.accounts[legacy_id] = {"rating": 1675, "games": 12, "wins": 7}
	check(server.serve(17951, true) == OK, "account game server listening")
	client.game_address = "127.0.0.1"
	var player := _session("AccountPlayer")
	player.profile = PlayerProfile.load_local()
	player.profile.shader = "eclipse"
	player.profile.arts = "48400_1"
	check(player.create_room("127.0.0.1", 17951, 2, GameSetup.MODE_STANDARD) == OK, "connect with HTTPS-issued game ticket")
	for frame in 300:
		await process_frame
		if player.room_code != "" and server.rooms.has(player.room_code):
			var room: GameRoom = server.rooms[player.room_code]
			if room.accounts.values().has(legacy_id): break
	var room: GameRoom = server.rooms.get(player.room_code)
	check(room != null and room.accounts.values().has(legacy_id), "real ENet connection keeps original rating identity")
	if room != null:
		check(room.keys.values().has(key), "real ENet room stores original reconnect key")
		check(int((room.profiles.get(player.seat, {}) as Dictionary).get("rating", 0)) == 1675, "server rating preserved through ticket login")
		check(String(room.profiles[player.seat].shader) == String(client.collection_data().shader) and String(room.profiles[player.seat].arts) != "48400_1","game server ignores unowned cosmetic claims")
		# Durable event emitted by the actual game-server method, consumed by
		# the real service even though the client receives no _rating packet.
		room.server = GameServer.new(GameSetup.new_game(["red","blue"] as Array[String],1))
		room.matched = true
		room.accounts = {"red":legacy_id,"blue":"d".repeat(64)}
		var prior := client.collection_data()
		check(server._queue_economy_rewards(room),"game server persists completed-match reward event")
		var until := Time.get_ticks_msec() + 5000
		var updated := false
		while Time.get_ticks_msec() < until:
			await create_timer(0.1).timeout
			await client.refresh_collection()
			if client.collection_data() != prior:
				updated = true
				break
		check(updated,"service delivers reward without client result packet")
		var rewarded := client.collection_data()
		room.economy_reward_queued = false
		check(server._queue_economy_rewards(room),"same match can be retried after game-server restart")
		await create_timer(1.2).timeout
		await client.refresh_collection()
		check(client.collection_data() == rewarded,"durable match ID prevents duplicate rewards")
	player.close()
	server.close()
	player.get_parent().free()
	server.get_parent().free()

func _remove_tree(target: String) -> void:
	var dir := DirAccess.open(target)
	if dir == null: return
	for file in dir.get_files(): DirAccess.remove_absolute(target + file)
	for sub in dir.get_directories(): _remove_tree(target + sub + "/")
	DirAccess.remove_absolute(target)
