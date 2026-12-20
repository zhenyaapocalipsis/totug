extends "res://tests/run_tests.gd"
const ROOT="res://../../Codex outputs/board_constructor/connector_bank/"
const Prepared=preload("res://core/map/prepared/constructor.gd")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	Prepared.CACHE=ROOT+String(args[1]).get_base_dir()+"/runtime_cache4.bin"
	test_game_setup_real_game()
	test_card_ban_lobby()
	test_half_deck_ban()
	var report:Dictionary={"complete":_failed==0,"passed":_passed,"failed":_failed,"packet_sha256":FileAccess.get_sha256(ROOT+args[0])}
	var out:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);out.store_string(JSON.stringify(report));out.close()
	print("SEED REGRESSION passed=",_passed," failed=",_failed);quit(1 if _failed else 0)
