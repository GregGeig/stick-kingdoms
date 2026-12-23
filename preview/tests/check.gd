extends Node
# Loads every script so parse/type errors surface: godot --headless -s res://tests/check.gd

func _ready() -> void:
	var failed := 0
	for path in _scripts("res://scripts"):
		var s = load(path)
		if s == null or (s is GDScript and not s.can_instantiate() and not path.ends_with("items.gd")):
			print("FAIL ", path)
			failed += 1
	print("checked, failures: ", failed)
	get_tree().quit(failed)


func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out
