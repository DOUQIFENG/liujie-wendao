extends CanvasLayer
## 场景切换：带淡入淡出（云海穿梭时使用白色“云雾”遮罩，掩盖加载）。

var payload: Dictionary = {}
var _rect: ColorRect
var _busy := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.color = Color(1, 1, 1, 0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)


func go(path: String, data: Dictionary = {}, color := Color(0.95, 0.97, 1.0)) -> void:
	if _busy:
		return
	_busy = true
	payload = data
	_rect.color = Color(color.r, color.g, color.b, 0.0)
	var tw := create_tween()
	tw.tween_property(_rect, "color:a", 1.0, 0.45)
	await tw.finished
	get_tree().paused = false
	GameState.save_game()
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_rect, "color:a", 0.0, 0.6)
	await tw2.finished
	_busy = false


func flash(color: Color, duration := 0.25) -> void:
	_rect.color = Color(color.r, color.g, color.b, 0.6)
	var tw := create_tween()
	tw.tween_property(_rect, "color:a", 0.0, duration)
