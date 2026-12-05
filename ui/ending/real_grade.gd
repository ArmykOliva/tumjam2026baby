class_name RealGrade
extends CanvasLayer
## The real world's light: a full-screen grade over the level (ui/ending/real_grade.gdshader).
## Cold clinical white, the colour drained out of everything but the blood, which turns a deep,
## saturated red. The delusion is warm (honey and void); this is the other world. The reveal puts
## one in at the cut, the replay keeps one on.

const SHADER := preload("res://ui/ending/real_grade.gdshader")
const LAYER := 2

var _rect: ColorRect


static func make(parent: Node) -> RealGrade:
	var grade := RealGrade.new()
	parent.add_child(grade)
	return grade


func _init() -> void:
	name = "RealGrade"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.size = Vector2(640, 360)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_rect.material = material
	add_child(_rect)


## 0 = no grade, 1 = all of it.
func set_amount(amount: float) -> void:
	(_rect.material as ShaderMaterial).set_shader_parameter("amount", amount)
	_rect.visible = amount > 0.0
