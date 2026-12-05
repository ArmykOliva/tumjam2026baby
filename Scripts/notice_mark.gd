class_name NoticeMark
extends Node2D
## The mark over an enemy's head: a red "!" that pops when it notices the player (the tell before it
## attacks), a yellow "?" while it searches where it last saw him. Drawn in pixels, upright and at
## full size whatever the enemy's rotation and scale (top_level), following it.

const OFFSET := Vector2(0, -15)
const OUTLINE := Color(0.08, 0.04, 0.05, 1.0)
const ALERT := Color(1.0, 0.22, 0.18)
const SEARCH := Color(1.0, 0.85, 0.3)

## "!" or "?" or "" (hidden).
var glyph: String = ""
var _owner_node: Node2D
var _tween: Tween


static func attach(to: Node2D) -> NoticeMark:
	var mark := NoticeMark.new()
	mark.name = "NoticeMark"
	mark._owner_node = to
	mark.top_level = true
	mark.z_index = 30
	mark.visible = false
	# bright in the dark: the level's lights don't shade it
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	mark.material = unshaded
	to.add_child(mark)
	return mark


func _process(_delta: float) -> void:
	if is_instance_valid(_owner_node):
		global_position = (_owner_node.global_position + OFFSET).round()
		global_rotation = 0.0
	# Once he's out (the reveal, the real world, the replay) nobody is noticing anything.
	if GameManager.game_over_reason == "escaped":
		visible = false


## Pops the mark: grows in with an overshoot, holds `hold` seconds (forever if negative), fades.
func pop(new_glyph: String, hold: float = 0.6) -> void:
	glyph = new_glyph
	visible = true
	modulate.a = 1.0
	scale = Vector2(0.3, 0.3)
	queue_redraw()
	_process(0.0)
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2(1.4, 1.4), 0.07)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.08)
	if hold >= 0.0:
		_tween.tween_interval(hold)
		_tween.tween_property(self, "modulate:a", 0.0, 0.25)
		_tween.tween_callback(hide_mark)


func hide_mark() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	visible = false
	glyph = ""


func _draw() -> void:
	match glyph:
		"!":
			_px_rects([Rect2(-1, -9, 3, 7), Rect2(-1, -1, 3, 2)], ALERT)
		"?":
			_px_rects([Rect2(-2, -9, 5, 2), Rect2(2, -8, 2, 3), Rect2(0, -6, 3, 2), Rect2(0, -4, 2, 2),
				Rect2(0, -1, 2, 2)], SEARCH)


## Pixel rectangles with a 1 px dark outline around them.
func _px_rects(rects: Array, color: Color) -> void:
	for r in rects:
		draw_rect((r as Rect2).grow(1.0), OUTLINE)
	for r in rects:
		draw_rect(r as Rect2, color)
