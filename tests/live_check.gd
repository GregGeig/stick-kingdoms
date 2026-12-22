extends SceneTree
# Checks that an exported game reaches the online server. The login has to be refused,
# so no account is created:
#   ./stick-kingdoms.x86_64 --headless --script /full/path/to/tests/live_check.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	create_timer(60.0).timeout.connect(func():
		print("FAIL no answer from the server")
		quit(1))
	var net := root.get_node("Net")
	var address: String = root.get_node("Settings").server_address
	net.remember_login = false
	print("connecting to ", address, ", error ", net.connect_to(address))
	await net.connection_ok
	net.c_login.rpc_id(1, "no-such-user", "xxxx")
	var res: Array = await net.auth_result
	var ok: bool = not res[0] and res[1] == "ERR_WRONG_LOGIN"
	print("ok   " if ok else "FAIL ", "server answered ", res)
	quit(0 if ok else 1)
