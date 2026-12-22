extends SceneTree

const AccountConfig := preload("res://net/account_config.gd")
const AccountScreen := preload("res://scenes/ui/account_screen.gd")
const GameScene := preload("res://scenes/ui/game_scene.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("TARGETED FAIL: " + message)

func run() -> void:
	check(NetSession.PROTOCOL == 52, "server-authoritative economy protocol")
	check(AccountConfig.URL == "https://129.101.123.70:4433", "public HTTPS endpoint configured")
	var certificate := X509Certificate.new()
	check(certificate.load_from_string(AccountConfig.CERTIFICATE_PEM) == OK, "pinned certificate included")
	check(ReplayBook.same_rules(49) and ReplayBook.same_rules(50) and ReplayBook.same_rules(51), "previous bank replays remain compatible")
	check(RatingBook.score_deltas({"red":1000,"blue":1000},{"red":100,"blue":50},["red"]) == {"red":20,"blue":-20}, "new score-gap rating formula")
	check(Updater.own_build() > 1797867323, "new build number")
	PlayerProfile.path_override = "user://targeted_smoke/profile.cfg"
	var accounts := AccountClient.new()
	accounts.storage_root = "user://targeted_smoke/accounts/"
	accounts.name = "Accounts"
	root.add_child(accounts)
	var screen := AccountScreen.new()
	screen.client = accounts
	root.add_child(screen)
	await process_frame
	check(screen.get_child_count() > 0, "account UI loads in real package")
	screen.free()
	accounts.free()
	var bonus = load("res://scenes/ui/board_bonus_layout.gd")
	check(bonus != null, "new board legend helper included")
	check(GameScene != null, "game scene and all script dependencies load")
	print("TARGETED PACKAGE ", "PASSED" if failures == 0 else "FAILED", " build=",Updater.own_build()," protocol=",NetSession.PROTOCOL)
	quit(0 if failures == 0 else 1)
