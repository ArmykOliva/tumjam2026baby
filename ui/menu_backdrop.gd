extends ColorRect
## The menu's background: the same void that's behind the hospital (effects/backdrop.gdshader,
## LevelFx), at the level's quiet pace: dark bands and rings that slowly turn and breathe.

const BACKDROP_SHADER := preload("res://effects/backdrop.gdshader")
## How fast the void's clock runs: LevelFx's pace before the music starts.
const PACE := 0.35

var _clock := 0.0
var _material: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = BACKDROP_SHADER
	material = _material


func _process(delta: float) -> void:
	_clock += delta * PACE
	_material.set_shader_parameter("size", get_viewport_rect().size)
	_material.set_shader_parameter("clock", _clock)
