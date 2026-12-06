class_name HoneypotHUD
extends Control

## Honeypot HP widget for combat: honeypot.png with honeypot_hp.png on top.
## The lower the HP, the more the HP sprite is cut from the top: full HP
## shows it as-is, half HP shows the bottom half, 25% shows the bottom 25%.
## damage() shakes the pot and throws a honeypot_splat.png that fades fast.

const POT_PATH := "res://ui/honeypot.png"
const POT_HP_PATH := "res://ui/honeypot_hp.png"
const SPLAT_PATH := "res://ui/honeypot_splat.png"
const SHAKE_TIME := 0.3
const SHAKE_AMOUNT := 6.0
const SPLAT_FADE := 0.3

@export var max_hp := 10
@export var hp := 10:
	set(v):
		hp = clampi(v, 0, max_hp)
		_update_hp()

var _clip: Control
var _hp_sprite: TextureRect

func _ready() -> void:
	var pot := _load_tex(POT_PATH)
	var pot_hp := _load_tex(POT_HP_PATH)
	var size := pot.get_size() if pot != null else Vector2(64, 64)
	custom_minimum_size = size
	size = size

	var base := TextureRect.new()
	base.texture = pot
	base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.size = size
	add_child(base)

	# Clip container shows only the bottom `hp/max_hp` fraction of the HP sprite.
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.size = size
	add_child(_clip)
	_hp_sprite = TextureRect.new()
	_hp_sprite.texture = pot_hp
	_hp_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hp_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_sprite.size = size
	_clip.add_child(_hp_sprite)
	_update_hp()

func _update_hp() -> void:
	if _hp_sprite == null:
		return
	var frac := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	# Shift the sprite up so only its bottom fraction stays inside the clip.
	_hp_sprite.position.y = size.y * (1.0 - frac)

## Damage the pot by 1 HP: shake the widget and throw out a splat.
func damage() -> void:
	hp -= 1
	_shake()
	_splat()

func _shake() -> void:
	var home := position
	var tw := create_tween()
	var steps := 5
	for i in range(steps):
		tw.tween_property(self, "position", home + Vector2(
			 randf_range(-SHAKE_AMOUNT, SHAKE_AMOUNT),
			 randf_range(-SHAKE_AMOUNT, SHAKE_AMOUNT)
		), SHAKE_TIME / steps)
	tw.tween_property(self, "position", home, 0.05)

func _splat() -> void:
	var splat := TextureRect.new()
	splat.texture = _load_tex(SPLAT_PATH)
	splat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	splat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if splat.texture != null:
		splat.size = splat.texture.get_size()
	splat.position = Vector2(size.x / 2.0, 0) + Vector2(randf_range(-8, 8), randf_range(-8, 0))
	add_child(splat)
	var tw := create_tween()
	tw.tween_property(splat, "modulate:a", 0.0, SPLAT_FADE)
	tw.tween_callback(splat.queue_free)

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null
