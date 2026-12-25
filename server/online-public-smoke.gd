extends SceneTree

## Read-only protocol check. An invalid synthetic ticket must never create an
## account, enter a room, join matchmaking, or post a world-chat message.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	PlayerProfile.path_override = "user://online_protocol_probe/profile.cfg"
	NetSession.resume_path = "user://online_protocol_probe/resume.cfg"
	var net := NetSession.new()
	net.name = "Net"
	net.rating_key = "ticket:release-readonly-protocol-probe"
	net.bug_outbox = "user://online_protocol_probe/empty_outbox/"
	root.add_child(net)
	var reason := [""]
	net.connection_lost.connect(func(value: String): reason[0] = value)
	var address := NetSession.DEFAULT_SERVER
	var port := NetSession.SERVER_PORT
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--address="): address = arg.trim_prefix("--address=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
	var error := net.watch(address, port)
	var deadline := Time.get_ticks_msec() + 20000
	while error == OK and reason[0].is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	var old := OS.get_cmdline_user_args().has("--old")
	var good: bool = reason[0].contains("yours 54, server 55") if old else \
		(NetSession.PROTOCOL == 55 and reason[0].contains("Sign in to your account"))
	net.close()
	net.free()
	if not good: printerr("PUBLIC PROBE DETAIL: error=", error, " refusal=", reason[0])
	print("ONLINE PUBLIC PROTOCOL ", "PASSED" if good else "FAILED", " client=", NetSession.PROTOCOL,
		" no account created; no chat posted")
	quit(0 if good else 1)
