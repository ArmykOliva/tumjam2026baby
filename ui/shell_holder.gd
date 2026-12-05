class_name ShellHolder
extends AmmoWidget
## The shotgun's side saddle: six red shells (brass bases) standing in a holder under a strap.
## Drawn at Fiah's 1280x720 scale (shell_holder_*.png, shotgun_shell.png).
##   shoot():      the last shell flips out of its loop (up, spinning, falls away), the holder kicks.
##   load_shell(): the next shell slides down into its loop with a little bump (one per shell loaded).
##   pump():       the pump at the end of the reload: the holder kicks back and flashes.
##   jam():        fired empty, a twitch.                set_rounds(n): snap, no animation.

const SLOTS := 6
const SIZE := Vector2(106, 44)
const FIRST_SLOT := Vector2(6, 0)
const SLOT_STEP := 16.0

var _shells: Array[TextureRect] = []


func _ready() -> void:
	_make_body(SIZE, Vector2(SIZE.x / 2.0, SIZE.y))
	sprite("res://ui/shell_holder_back.png", _body)
	for i in SLOTS:
		_shells.append(sprite("res://ui/shotgun_shell.png", _body, _slot_at(i)))
	sprite("res://ui/shell_holder_front.png", _body)
	set_rounds(SLOTS)


func _slot_at(i: int) -> Vector2:
	return FIRST_SLOT + Vector2(SLOT_STEP * i, 0)


func set_rounds(rounds: int) -> void:
	_rounds = clampi(rounds, 0, SLOTS)
	for i in SLOTS:
		var shell := _shells[i]
		shell.position = _slot_at(i)
		shell.modulate.a = 1.0 if i < _rounds else 0.0
		shell.scale = Vector2.ONE
	_body.position = Vector2.ZERO
	_body.rotation = 0.0
	_body.modulate = Color.WHITE


func shoot() -> void:
	if _rounds <= 0:
		jam()
		return
	_rounds -= 1
	var shell := _shells[_rounds]
	_throw(shell, Vector2(randf_range(60, 110), randf_range(-260, -210)), 1100.0,
		randf_range(10.0, 16.0), 0.6)
	shell.modulate.a = 0.0
	var tw := _body_anim()
	_body.rotation = deg_to_rad(-3)
	_body.position = Vector2(-6, 2)
	tw.set_parallel(true)
	tw.tween_property(_body, "position", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "rotation", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flash(0.4, 0.1)


## One shell pushed into the next empty loop.
func load_shell() -> void:
	if _rounds >= SLOTS:
		return
	var shell := _shells[_rounds]
	_rounds += 1
	shell.position = _slot_at(_rounds - 1) + Vector2(0, -26)
	shell.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(shell, "modulate:a", 1.0, 0.06)
	tw.tween_property(shell, "position", _slot_at(_rounds - 1), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_bump)


func _bump() -> void:
	var tw := _body_anim()
	_body.rotation = 0.0
	_body.position = Vector2(0, 4)
	tw.tween_property(_body, "position", Vector2.ZERO, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flash(0.25, 0.08)


## The pump racked at the end of the reload: a hard kick back and a flash.
func pump() -> void:
	var tw := _body_anim()
	_body.position = Vector2(-10, 0)
	_body.rotation = deg_to_rad(4)
	tw.set_parallel(true)
	tw.tween_property(_body, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "rotation", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flash(0.9, 0.18)
