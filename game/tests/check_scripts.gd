extends Node
## 加载工程内全部脚本以捕获解析 / 编译错误（含 autoload 上下文）。

func _ready() -> void:
	var files := []
	_collect("res://scripts", files)
	_collect("res://tests", files)
	for f in files:
		var s = load(f)
		if s == null:
			print("LOAD_FAIL ", f)
	print("CHECKED ", files.size())
	get_tree().quit()


func _collect(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for sub in d.get_directories():
		_collect(dir + "/" + sub, out)
