extends SceneTree
## Regression: a play credits time before its delayed visual result is applied.

class ClickScreen extends GameScreen:
	var sent := 0
	var time_at_send := 0.0
	func send(_intent: Intent) -> void:
		sent += 1
		time_at_send = _time_left

var failures := 0
var passed := 0

func check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var screen := ClickScreen.new()
	screen.viewer_id = "red"
	screen._timed_player = "red"
	screen._view = {"current_player": "red", "legal": {"play_card": ["card"]},
		"players": {"red": {"played_pile": []}}}
	screen._time_left = 40.0
	screen._on_hand_card_clicked("card")
	check(screen.time_at_send == 50.0, "Click must add ten seconds before sending the play")
	screen._on_hand_card_clicked("card")
	check(screen._time_left == 50.0 and screen.sent == 1, "Repeated pending click must not award time or send twice")

	# A real result enters the animation queue, leaving the displayed pile unchanged.
	screen._hs_play = HsPlay.new()
	screen._hs_pending.append([0, [], {}])
	var events := [{"type": "play_card", "player_id": "red", "card_id": "card"}]
	screen._on_result(GameServer.Error.OK, events, screen._view)
	check(screen._hs_pending.size() == 2 and screen._time_left == 50.0,
		"Server acknowledgement during animation must not award a second bonus")
	screen._add_turn_bonus("red")
	check(screen._time_left == 50.0, "Old displayed pile must not alter the early bonus")
	screen._view.players.red.played_pile.append("card")
	screen._add_turn_bonus("red")
	check(screen._time_left == 50.0, "Applying the result after the effect must not award a second bonus")

	# The other client gets the bonus at receipt, before animation, as well.
	screen._on_result(GameServer.Error.OK, events, screen._view)
	check(screen._time_left == 60.0, "Remote play must award time before its queued effect")
	screen._view.players.red.played_pile.append("card")
	screen._add_turn_bonus("red")
	check(screen._time_left == 60.0, "Remote play must be credited only once")

	screen._time_left = 297.0
	screen._on_hand_card_clicked("card")
	check(screen._time_left == 300.0, "Click bonus must respect the five-minute cap")
	screen._on_result(GameServer.Error.INVALID_ACTION, [], screen._view)
	check(screen._time_left == 297.0, "Rejected play must refund only the actual capped bonus")
	screen._on_hand_card_clicked("illegal")
	check(screen._time_left == 297.0, "Illegal card must not award time")
	screen._hs_play.free()
	screen.free()
	var retained := ClickScreen.new()
	retained.viewer_id = "red"
	retained._timed_player = "red"
	retained._view = {"current_player": "red", "legal": {"play_card": ["49817", "48344"]},
		"players": {"red": {"played_pile": []}}}
	retained._time_left = 40.0
	retained._on_hand_card_clicked("49817")
	retained._credit_play_time(GameServer.Error.OK, [{"type": "retain", "player_id": "red", "card_id": "49817"}])
	check(retained._bonus_request == "" and retained._time_left == 40.0, "Retain releases pending click without a play bonus")
	retained._on_hand_card_clicked("48344")
	check(retained.sent == 2, "Remaining cards can be played after retaining Treefolk")
	retained._restore_room_clock({"clock": {"player": "red", "left": 23.0, "decision_left": 7.0}})
	check(retained._time_left == 23.0 and retained._decision_left == 7.0, "Reconnect restores room time instead of a fresh turn")
	retained.free()
	print("turn timer: passed %d, failed %d" % [passed, failures])
	quit(1 if failures else 0)
