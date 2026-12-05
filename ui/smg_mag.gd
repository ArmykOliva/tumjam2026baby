class_name SmgMag
extends AmmoWidget
## The SMG's stick magazine, seen from the side with a window down it: 30 rounds in a staggered
## double stack, the follower and spring under them. Drawn at Fiah's 1280x720 scale (smg_mag_*.png).
##   shoot(): the top round kicks out of the lips (pops up, spins, fades), the stack rises half a
##            round, the mag nudges down and flashes.
##   drop():  the empty mag falls out of frame.          insert(): a full one slides up, clicks in.
##   jam():   fired empty, a twitch.                      set_rounds(n): snap, no animation.

const ROUNDS := 30
const SIZE := Vector2(42, 116)
const WINDOW := Rect2(8, 0, 26, 100)
const ROUND_PITCH := 6.0  # a column's rounds share their outlines
const COLUMN_SHIFT := Vector2(6, 4)  # the second column of the double stack
const STACK_TOP := 2.0

var _window: Control
var _stack: Control
var _slots: Array[TextureRect] = []
var _stack_tween: Tween
var _dropped := false


func _ready() -> void:
	_make_body(SIZE, Vector2(SIZE.x / 2.0, SIZE.y))
	sprite("res://ui/smg_mag_back.png", _body)
	_window = Control.new()
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.position = WINDOW.position
	_window.size = WINDOW.size
	_window.clip_contents = true
	_body.add_child(_window)
	_stack = Control.new()
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_stack)
	# deepest first, so each round's top outline lies over the one below
	var made: Array[TextureRect] = []
	for k in range(ROUNDS - 1, -1, -1):
		made.append(sprite("res://ui/smg_round.png", _stack, _slot_at(k)))
	made.reverse()
	_slots = made
	sprite("res://ui/smg_follower.png", _stack, Vector2(0, _slot_at(ROUNDS - 1).y + 8.0))
	sprite("res://ui/smg_mag_front.png", _body)
	set_rounds(ROUNDS)


## Where slot k sits in the stack (0 is the top round of a full mag).
func _slot_at(k: int) -> Vector2:
	var at := Vector2(0, floorf(k / 2.0) * ROUND_PITCH)
	if k % 2 == 1:
		at += COLUMN_SHIFT
	return at


## The stack's offset with `spent` rounds gone: the next round sits in the lips.
func _stack_y(spent: int) -> float:
	return STACK_TOP - _slot_at(spent).y


func set_rounds(rounds: int) -> void:
	_rounds = clampi(rounds, 0, ROUNDS)
	var spent := ROUNDS - _rounds
	for k in ROUNDS:
		_slots[k].modulate.a = 0.0 if k < spent else 1.0
	if _stack_tween and _stack_tween.is_valid():
		_stack_tween.kill()
	_stack.position.y = _stack_y(spent)
	_dropped = false
	_body.position = Vector2.ZERO
	_body.rotation = 0.0
	_body.scale = Vector2.ONE
	_body.modulate = Color.WHITE


func shoot() -> void:
	if _rounds <= 0 or _dropped:
		jam()
		return
	var k := ROUNDS - _rounds
	var round_rect := _slots[k]
	var side := -1.0 if k % 2 == 0 else 1.0
	_throw(round_rect, Vector2(side * randf_range(40, 70), randf_range(-170, -130)), 700.0,
		side * randf_range(5.0, 9.0), 0.45)
	round_rect.modulate.a = 0.0
	_rounds -= 1
	# the spring pushes the stack up into the lips
	if _stack_tween and _stack_tween.is_valid():
		_stack_tween.kill()
	_stack_tween = create_tween()
	_stack_tween.tween_property(_stack, "position:y", _stack_y(ROUNDS - _rounds), 0.09) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# the mag takes the kick
	var tw := _body_anim()
	_body.rotation = 0.0
	_body.position = Vector2(randf_range(-2, 2), 6)
	tw.tween_property(_body, "position", Vector2.ZERO, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flash(0.35, 0.08)


## Fired empty: a twitch (nothing to twitch while the mag is out).
func jam() -> void:
	if not _dropped:
		super()


## The empty mag drops out of the gun and falls out of frame.
func drop() -> void:
	if _dropped:
		return
	_dropped = true
	var tw := _body_anim()
	tw.set_parallel(true)
	tw.tween_property(_body, "position", Vector2(10, 190), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_body, "rotation", deg_to_rad(18), 0.32).set_ease(Tween.EASE_IN)
	tw.tween_property(_body, "modulate:a", 0.0, 0.32).set_delay(0.12)


## A full mag slides up into frame and clicks home with a bounce.
func insert() -> void:
	set_rounds(ROUNDS)
	_body.position = Vector2(0, 90)
	_body.modulate.a = 0.0
	var tw := _body_anim()
	tw.tween_property(_body, "modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(_body, "position", Vector2.ZERO, 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: flash(0.8, 0.15))
	tw.tween_property(_body, "scale", Vector2(1.12, 0.9), 0.04)
	tw.tween_property(_body, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
