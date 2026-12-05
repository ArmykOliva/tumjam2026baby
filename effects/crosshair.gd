class_name Crosshair
extends Node2D
## The aiming crosshair, drawn in game (LevelFx adds one to every level and hides the system
## cursor there; menus keep the normal cursor).
##   - White ticks with a dark outline and a centre dot, readable on light and dark floors.
##   - A shot kicks the ticks out; they settle back.
##   - A bullet hitting someone: a quick white X.
##   - A kill: the crosshair flashes red, swells and turns 45 degrees, with a red X; kills close
##     together stack.

const WHITE := Color(1, 1, 1)
const RED := Color(1.0, 0.18, 0.15)
const OUTLINE := Color(0.05, 0.03, 0.04, 0.9)
const GAP := 3.0
const TICK := 5.0

var _spread := 0.0      # extra gap from shooting
var _hit := 0.0         # white X, 1 -> 0
var _kill := 0.0        # red flash / swell, 1 -> 0
var _combo := 0
var _combo_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func shot(power: float = 1.0) -> void:
	_spread = minf(8.0, _spread + 2.5 * power)


func hit() -> void:
	_hit = 1.0


func kill() -> void:
	_combo = _combo + 1 if _combo_left > 0.0 else 1
	_combo_left = 0.8
	_kill = 1.0
	_hit = 0.0
	# a tiny crunchy tick, a little higher with every kill in a row
	Sfx.play("ui_kill_tick", null, -2.0, 1.0 + 0.07 * minf(_combo - 1, 5))


func _process(delta: float) -> void:
	_spread = move_toward(_spread, 0.0, delta * 30.0)
	_hit = maxf(0.0, _hit - delta / 0.15)
	_kill = maxf(0.0, _kill - delta / 0.4)
	_combo_left -= delta
	visible = GameManager.game_over_reason != "escaped"
	position = get_viewport().get_mouse_position().round()
	queue_redraw()


func _draw() -> void:
	var k := _kill
	var swell := 1.0 + k * (0.5 + 0.15 * minf(_combo, 4))
	var colour := WHITE.lerp(RED, k)
	draw_set_transform(Vector2.ZERO, k * PI / 4.0, Vector2(swell, swell))
	var gap := roundf(GAP + _spread)
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var from: Vector2 = dir * gap
		var to: Vector2 = dir * (gap + TICK)
		draw_line(from, to, OUTLINE, 3.0)
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		draw_line(dir * gap, dir * (gap + TICK), colour, 1.0)
	draw_rect(Rect2(-1.5, -1.5, 3, 3), OUTLINE)
	draw_rect(Rect2(-0.5, -0.5, 1, 1), colour)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the hit / kill X
	var x_amount := maxf(_hit, k)
	if x_amount > 0.0:
		var x_colour := Color(RED if k > 0.0 else WHITE, x_amount)
		var r0 := 3.0 + (1.0 - x_amount) * 2.0
		var r1 := r0 + (5.0 if k > 0.0 else 3.0)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var n: Vector2 = d.normalized()
			draw_line(n * r0, n * r1, Color(OUTLINE, x_amount), 3.0)
			draw_line(n * r0, n * r1, x_colour, 1.0)
