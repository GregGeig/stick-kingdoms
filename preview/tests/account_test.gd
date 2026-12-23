extends Node
# Accounts must survive quitting right after registering. Starts its own local server:
#   godot --headless --path . res://tests/account_test.tscn -- --client
# Set HOME (macOS) or XDG_DATA_HOME (Linux) to an empty folder to keep your own saves clean.

const Server := preload("res://scripts/server/server.gd")

var _failed := false


func _ready() -> void:
	Net.remember_login = false
	var user := "acc%d" % (randi() % 1000000)
	await _start()
	Net.c_register.rpc_id(1, user, "secret1")
	var res: Array = await Net.auth_result
	_check(res[0], "register " + str(res))
	# on disk before the client hears back, so even a killed server keeps it
	var saved = JSON.parse_string(FileAccess.get_file_as_string(Server.ACCOUNTS_FILE))
	_check(saved is Dictionary and saved.has(user), "account saved immediately")
	Net.c_create_kingdom.rpc_id(1)
	var world: Dictionary = await Net.world_init
	var pos: Vector3 = world.me.pos + Vector3(2, 0, 0)
	Net.c_state.rpc_id(1, pos, 0.0, 0.0)
	await get_tree().create_timer(0.3).timeout
	var t := Time.get_ticks_msec()
	Net.stop_local_server()
	_check(Time.get_ticks_msec() - t < 2500, "server stopped by itself")
	Net.close()

	await _start()
	Net.c_login.rpc_id(1, user, "wrong")
	res = await Net.auth_result
	_check(not res[0], "wrong password refused")
	Net.c_login.rpc_id(1, user, "secret1")
	res = await Net.auth_result
	_check(res[0], "login after restart " + str(res))
	_check(Net.my_kingdoms.size() == 1, "kingdom still listed")
	Net.c_join_kingdom.rpc_id(1, world.pin)
	var again: Dictionary = await Net.world_init
	_check(again.me.pos.distance_to(pos) < 0.5, "position saved on quit")
	Net.stop_local_server()
	Net.close()
	print("FAILED" if _failed else "ALL TESTS PASSED")
	get_tree().quit(1 if _failed else 0)


func _start() -> void:
	Net.start_local_server()
	for i in 10:
		await get_tree().create_timer(1.0).timeout
		Net.connect_to("127.0.0.1")
		for f in 60:
			await get_tree().create_timer(0.05).timeout
			if Net.is_online():
				return
		Net.close()
	_check(false, "connect to local server")
	get_tree().quit(1)


func _check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		_failed = true
