extends SceneTree
## Exercise the actual launcher startup, with separate books and journals.
const Launcher = preload("res://scenes/launcher.gd")
const TEST_DIR = "user://release_launcher_test/"

class TestLauncher extends Launcher:
	func _ready() -> void:
		pass

	func _create_server_session() -> NetSession:
		var session := NetSession.new()
		session.saves_dir = TEST_DIR + "saves/"
		session.records_dir = TEST_DIR + "records/"
		session.replays_dir = TEST_DIR + "replays/"
		session.ratings = RatingBook.new(TEST_DIR + "ratings.json")
		return session

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var launcher := TestLauncher.new()
	root.add_child(launcher)
	launcher._start_server(17879)
	var net := root.get_node_or_null("Net") as NetSession
	var good := net != null and net.dedicated and net.board_stock != null and net.board_stock.fixed_bank != null
	if good:
		good = net.board_stock.fixed_bank.entries[2].size() == 4 and net.board_stock.fixed_bank.entries[4].size() == 4 and net.board_stock.pools.is_empty()
	if net != null:
		net.close()
		net.free()
	launcher.free()
	for name: String in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	print("SERVER LAUNCHER ", "PASSED" if good else "FAILED")
	quit(0 if good else 1)
