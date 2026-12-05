@tool
class_name AlarmLight
extends Sprite2D
## Blinks while the alarm is on. Turn every alarm on at once with:
##     get_tree().call_group("alarm", "set_on", true)

const T := 16
const COL_OFF := 5  # columns in objects.png, row 0
const COL_ON := 6

@export var on := false:
	set(value):
		on = value
		_lit = value
		_update()
@export var blink_time := 0.25

var _lit := false
var _t := 0.0


func _ready() -> void:
	_update()


func set_on(value: bool) -> void:
	on = value


func _process(delta: float) -> void:
	if not on or Engine.is_editor_hint():
		return
	_t += delta
	if _t >= blink_time:
		_t = 0.0
		_lit = not _lit
		_update()


func _update() -> void:
	region_rect = Rect2((COL_ON if _lit else COL_OFF) * T, 0, T, T)
