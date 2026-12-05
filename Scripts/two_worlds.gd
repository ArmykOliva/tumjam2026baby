class_name TwoWorlds
extends Node
## Switches everything in the "two_worlds" group between the delusion (Superhot style: one flat
## colour per category) and the real world (full colour). Those nodes use one of the category
## materials in res://materials/ (all built on res://shaders/two_worlds.gdshader).
## Change a category's delusion colour in its material: delusion_light / delusion_dark.
##
## Debug keys (debug builds only): F1 flip, F2 reveal from the mouse, F3 glitch.

const GROUP := "two_worlds"
const FAR := 4000.0

@export var debug_keys := true

var real_amount := 0.0
var reveal_origin := Vector2.ZERO
var reveal_radius := 0.0
var _tween: Tween


## The materials are shared files, so whatever the last level left them at (an escape's reveal,
## an F1 flip) would carry over into a restart. Every level starts in the delusion.
func _ready() -> void:
	set_state(0.0)


## Set the look directly. Useful for the replay, or for a scripted moment.
func set_state(amount: float, origin := Vector2.ZERO, radius := 0.0) -> void:
	real_amount = amount
	reveal_origin = origin
	reveal_radius = radius
	var done := {}
	for node in get_tree().get_nodes_in_group(GROUP):
		var mat := (node as CanvasItem).material as ShaderMaterial
		if mat and not done.has(mat):
			done[mat] = true
			mat.set_shader_parameter("real_amount", real_amount)
			mat.set_shader_parameter("reveal_origin", reveal_origin)
			mat.set_shader_parameter("reveal_radius", reveal_radius)


func is_real() -> bool:
	return real_amount >= 0.5


## Switch worlds instantly.
func flip() -> void:
	_stop()
	set_state(0.0 if is_real() else 1.0)


## Let the real world spread out from a point (world position) over a few seconds, or shrink back.
func reveal(origin: Vector2, duration := 2.0) -> void:
	_stop()
	var to_real := not is_real()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if to_real:
		set_state(0.0, origin, 0.0)
		_tween.tween_method(func(r: float) -> void: set_state(0.0, origin, r), 0.0, FAR, duration)
		_tween.tween_callback(set_state.bind(1.0))
	else:
		set_state(0.0, origin, FAR)
		_tween.tween_method(func(r: float) -> void: set_state(0.0, origin, r), FAR, 0.0, duration)


## Flash the other world for a split second: colour flashing back in a glitch.
func glitch(duration := 0.08) -> void:
	_stop()
	var before := real_amount
	set_state(1.0 - before)
	_tween = create_tween()
	_tween.tween_interval(duration)
	_tween.tween_callback(set_state.bind(before))


func _stop() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()


func _unhandled_input(event: InputEvent) -> void:
	if not (debug_keys and OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F1:
			flip()
		KEY_F2:
			var vp := get_viewport()
			reveal(vp.get_canvas_transform().affine_inverse() * vp.get_mouse_position())
		KEY_F3:
			glitch()
