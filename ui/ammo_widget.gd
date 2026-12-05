class_name AmmoWidget
extends Control
## What the HUD's ammo widgets share (the SMG mag, the shotgun's shell holder): drawn at Fiah's
## 1280x720 scale like her revolver (the HUD shows them at half size), with a `_body` that holds the
## art and takes the kicks, flashes and twitches. The HUD drives them: shoot(), set_rounds(), jam().

const JAM_DEG := 14.0
const JAM_TIME := 0.07

var _body: Control
var _rounds := 0
var _body_tween: Tween


func _make_body(body_size: Vector2, pivot: Vector2) -> void:
	custom_minimum_size = body_size
	size = body_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size = body_size
	_body.pivot_offset = pivot
	add_child(_body)


static func sprite(path: String, parent: Node, at: Vector2 = Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = load(path)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.position = at
	rect.size = rect.texture.get_size()
	rect.pivot_offset = rect.size / 2.0
	parent.add_child(rect)
	return rect


## A fresh tween on the body, killing the last one so kicks don't fight.
func _body_anim() -> Tween:
	if _body_tween and _body_tween.is_valid():
		_body_tween.kill()
	_body_tween = create_tween()
	return _body_tween


## The whole thing goes bright for a moment.
func flash(strength: float = 0.6, time: float = 0.12) -> void:
	_body.modulate = Color(1.0 + strength, 1.0 + strength, 1.0 + strength)
	create_tween().tween_property(_body, "modulate", Color.WHITE, time)


## Fired empty: a twitch like Fiah's revolver jam.
func jam() -> void:
	var tw := _body_anim()
	_body.position = Vector2.ZERO
	tw.tween_property(_body, "rotation", deg_to_rad(-JAM_DEG), JAM_TIME) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "rotation", deg_to_rad(JAM_DEG * 0.4), JAM_TIME) \
		.set_trans(Tween.TRANS_SINE)
	tw.tween_property(_body, "rotation", 0.0, JAM_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


## A round (or shell) thrown out of the widget: a copy of `from` that flies on a little arc,
## spinning, and fades. The original is hidden by the caller.
func _throw(from: TextureRect, velocity: Vector2, gravity: float, spin: float, time: float) -> void:
	var piece := TextureRect.new()
	piece.texture = from.texture
	piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece.size = from.size
	piece.pivot_offset = from.size / 2.0
	piece.rotation = from.rotation
	add_child(piece)
	var start := get_global_transform().affine_inverse() * from.get_global_transform().origin
	piece.position = start
	var tw := create_tween()
	tw.tween_method(_fly.bind(piece, start, velocity, gravity, spin, time), 0.0, time, time)
	tw.tween_callback(piece.queue_free)


func _fly(t: float, piece: Control, start: Vector2, velocity: Vector2, gravity: float, spin: float,
		time: float) -> void:
	piece.position = start + velocity * t + Vector2(0, 0.5 * gravity * t * t)
	piece.rotation = spin * t
	piece.modulate.a = clampf(1.0 - (t / time - 0.55) / 0.45, 0.0, 1.0)
