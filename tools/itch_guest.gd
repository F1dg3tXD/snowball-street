extends Node
## Headless lobby guest for the itch.io media capture. tools/itch_media.gd
## starts it with OS.create_process once the host has a session ID:
##   godot --headless --path . res://tools/itch_guest.tscn -- \
##       --session-file=/tmp/snowball_itch_media/session.txt --name=Snow Kid --stay=40
## It waits for the host to write its 5-character WebRTC session ID, joins the
## lobby, stays there until the host leaves (or "stay" seconds pass) and quits.
## The lobby screenshots and the trailer then show a real two-player lobby.

func _ready() -> void:
	var session_file := ""
	var guest_name := "Snow Kid"
	var stay := 40.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--session-file="):
			session_file = arg.substr("--session-file=".length())
		elif arg.begins_with("--name="):
			guest_name = arg.substr("--name=".length())
		elif arg.begins_with("--stay="):
			stay = float(arg.substr("--stay=".length()))
	_run.call_deferred(session_file, guest_name, stay)


func _run(session_file: String, guest_name: String, stay: float) -> void:
	var sid := ""
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if session_file != "" and FileAccess.file_exists(session_file):
			sid = FileAccess.get_file_as_string(session_file).strip_edges()
			if sid.length() == 5:
				break
		await get_tree().create_timer(0.15).timeout
	if sid.length() != 5:
		printerr("GUEST no session id in ", session_file)
		get_tree().quit(1)
		return
	print("GUEST joining ", sid, " as ", guest_name)
	var err := Net.join_game(sid, guest_name)
	if err != "":
		print("GUEST join message: ", err)
	var joined := false
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 30000:
		if Net.in_lobby and not Net.is_host:
			joined = true
			break
		await get_tree().create_timer(0.1).timeout
	print("GUEST joined=", joined, " players=", Net.players.size())
	if not joined:
		get_tree().quit(1)
		return
	# Stay in the lobby while the host records the media, then leave soon after
	# the host closes the lobby or when "stay" seconds have passed.
	var stay_until := Time.get_ticks_msec() + int(maxf(0.5, stay) * 1000.0)
	while Time.get_ticks_msec() < stay_until and Net.in_lobby:
		await get_tree().create_timer(0.1).timeout
	Net.leave_game()
	await get_tree().create_timer(0.2).timeout
	print("GUEST left")
	get_tree().quit(0)
