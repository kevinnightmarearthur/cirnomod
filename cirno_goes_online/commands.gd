extends Node

var vote_kind = ""

var vote_target = 0

var vote_time = 0.0

var vote_yes = {}


func run(text: String) -> void:
	var parts = text.split(" ", false, 1)
	var cmd = parts[0].to_lower()
	var arg = ""
	if parts.size() > 1:
		arg = parts[1].strip_edges()
	if cmd == "/help":
		show_help()
	elif cmd == "/yes":
		send_to_host({"cmd": "yes"})
	elif cmd in ["/kick", "/ban", "/votekick", "/voteban", "/admin", "/demote"]:
		if arg == "":
			say("Usage: " + cmd + " (user)")
			return
		var target = find_player(arg)
		if target == 0:
			say("Couldn't find a player called " + arg + ".")
			return
		send_to_host({"cmd": cmd.substr(1), "target": target})
	else:
		say("Unknown command. Type /help to see them all.")


func show_help() -> void:
	say("/votekick (user) - Start a vote to kick someone.")
	say("/voteban (user) - Start a vote to ban someone.")
	say("/yes - Agree with the current vote.")
	if is_admin(SteamManager.STEAM_USER_ID):
		say("/kick (user) - Kick someone.")
		say("/ban (user) - Ban someone from the lobby.")
	if Online.is_host():
		say("/admin (user) - Give someone host commands.")
		say("/demote (user) - Take someone's host commands away.")


func find_player(n: String) -> int:
	n = n.to_lower()
	var found = []
	for id in Online.members():
		var pname = Online.player_name(id).to_lower()
		if pname == n:
			return id
		if pname.begins_with(n):
			found.append(id)
	if found.size() == 1:
		return found[0]
	return 0


func is_admin(id: int) -> bool:
	if id == Steam.getLobbyOwner(Online.lobby_id):
		return true
	return str(id) in Steam.getLobbyData(Online.lobby_id, "admins").split(",", false)


func send_to_host(data: Dictionary) -> void:
	if Online.is_host():
		handle(SteamManager.STEAM_USER_ID, data)
	else:
		Online._send(Steam.getLobbyOwner(Online.lobby_id), Online.EVENT_CHANNEL, data)


func say(text: String) -> void:
	if is_instance_valid(Online._chat):
		Online._chat.add_system_message(text)


func tell(id: int, text: String) -> void:
	if id == SteamManager.STEAM_USER_ID:
		say(text)
	else:
		Online._send(id, Online.EVENT_CHANNEL, {"sys": text})


func tell_everyone(text: String, skip := 0) -> void:
	for id in Online.members():
		if id != skip:
			tell(id, text)


func sound_everyone(s: String, skip := 0) -> void:
	for id in Online.members():
		if id == SteamManager.STEAM_USER_ID:
			Online._sounds[s].play()
		elif id != skip:
			Online._send(id, Online.EVENT_CHANNEL, {"sfx": s})


func handle(sender: int, data: Dictionary) -> void:
	if not Online.is_host():
		return
	var cmd = str(data.get("cmd", ""))
	if cmd == "yes":
		if vote_target == 0:
			tell(sender, "There's no vote going on right now.")
		elif vote_yes.has(sender):
			tell(sender, "You already voted.")
		else:
			vote_yes[sender] = true
			tell_everyone(Online.player_name(sender) + " voted yes.")
			check_vote()
		return

	var target = int(data.get("target", 0))
	if not target in Online.members():
		tell(sender, "That player isn't here anymore.")
		return
	if target == SteamManager.STEAM_USER_ID:
		tell(sender, "I wouldn't do that if I were you.")
		return
	if target == sender:
		tell(sender, "What the fuck?")
		return
	var target_name = Online.player_name(target)

	if cmd == "kick" or cmd == "ban":
		if not is_admin(sender):
			tell(sender, "Only the host and admins can use /" + cmd + ".")
			return
		if cmd == "ban":
			ban(target)
		boot(target)
	elif cmd == "admin":
		if sender != SteamManager.STEAM_USER_ID:
			tell(sender, "Only the host can use /admin.")
			return
		if is_admin(target):
			tell(sender, target_name + " is already an admin.")
			return
		var admins = Steam.getLobbyData(Online.lobby_id, "admins").split(",", false)
		admins.append(str(target))
		Steam.setLobbyData(Online.lobby_id, "admins", ",".join(admins))
		tell_everyone(target_name + " is now an admin.")
		sound_everyone("admin")
	elif cmd == "demote":
		if sender != SteamManager.STEAM_USER_ID:
			tell(sender, "Only the host can use /demote.")
			return
		if not is_admin(target):
			tell(sender, target_name + " isn't an admin.")
			return
		var admins = Steam.getLobbyData(Online.lobby_id, "admins").split(",", false)
		admins.erase(str(target))
		Steam.setLobbyData(Online.lobby_id, "admins", ",".join(admins))
		tell_everyone(target_name + " isn't an admin anymore.")
		sound_everyone("demote")
	elif cmd == "votekick" or cmd == "voteban":
		if vote_target != 0:
			tell(sender, "People want that guy gone too.")
			return
		vote_kind = cmd
		vote_target = target
		vote_time = 30.0
		vote_yes = {sender: true}
		var what = "kick "
		if cmd == "voteban":
			what = "ban "
		tell_everyone(Online.player_name(sender) + " started a vote to " + what + target_name + ". Type /yes to agree (30s).")
		sound_everyone("vote")
		check_vote()


func check_vote() -> void:
	var members = Online.members()
	for id in vote_yes.keys():
		if not id in members:
			vote_yes.erase(id)
	if vote_yes.size() * 2 < members.size():
		return
	var target = vote_target
	vote_target = 0
	tell_everyone("Vote passed.", target)
	if vote_kind == "voteban":
		ban(target)
	boot(target)


func ban(id: int) -> void:
	var bans = Steam.getLobbyData(Online.lobby_id, "bans").split(",", false)
	bans.append(str(id))
	Steam.setLobbyData(Online.lobby_id, "bans", ",".join(bans))


func boot(id: int) -> void:
	var admins = Steam.getLobbyData(Online.lobby_id, "admins").split(",", false)
	if str(id) in admins:
		admins.erase(str(id))
		Steam.setLobbyData(Online.lobby_id, "admins", ",".join(admins))
	Online._send(id, Online.EVENT_CHANNEL, {"boot": true})
	sound_everyone("kick", id)


func _process(delta: float) -> void:
	if vote_target == 0:
		return
	if not Online.is_host() or not vote_target in Online.members():
		vote_target = 0
		return
	vote_time -= delta
	if vote_time <= 0.0:
		vote_target = 0
		tell_everyone("Vote failed. Not enough people agreed.")
