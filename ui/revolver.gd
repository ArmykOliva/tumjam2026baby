class_name Revolver
extends Control

## Revolver UI. Layers back to front: gun_inner, the spinning case
## (6 gun_bullethole + 6 gun_bullet, each rotated in 60 deg jumps around the
## bottom-center of the sprite), gun_outer.
## Left click: remove the top bullet (fade out) and rotate the case left.
## R: rotate the case back right to its original position and refill all
## bullets (fade in).

const INNER_PATH := "res://ui/gun_inner.png"
const OUTER_PATH := "res://ui/gun_outer.png"
const HOLE_PATH := "res://ui/gun_bullethole.png"
const BULLET_PATH := "res://ui/gun_bullet.png"

const SLOTS := 6
const STEP_DEG := 60.0  # rotation jump per slot
const ORIGIN_LIFT := 53.0  # case/bullet rotation origin shifted up by this many px
const JAM_DEG := 20.0  # empty-gun jam rotation
const JAM_TIME := 0.15
const FADE_TIME := 0.25
const SPIN_TIME := 0.3
const FALLBACK_SIZE := Vector2(96, 96)

var _case: Control  # rotates around its bottom-center pivot
var _holes: Array[TextureRect] = []
var _bullets: Array[TextureRect] = []
var _case_angle := 0.0
var _top_index := 0
var _bullets_left := SLOTS
var _base_size := FALLBACK_SIZE

## Off in the game's HUD: there the pistol's ammo drives it (shoot / reload / set_rounds).
@export var handles_input := true

func _ready() -> void:
	var inner := _load_tex(INNER_PATH, _placeholder(FALLBACK_SIZE, Color(0.25, 0.25, 0.3)))
	var outer := _load_tex(OUTER_PATH, _placeholder(FALLBACK_SIZE, Color(0.8, 0.8, 0.85, 0.4)))
	var hole := _load_tex(HOLE_PATH, _placeholder(Vector2(16, 16), Color(0.1, 0.1, 0.1)))
	var bullet := _load_tex(BULLET_PATH, _placeholder(Vector2(12, 12), Color(0.95, 0.75, 0.2)))

	_base_size = inner.get_size() if inner != null else FALLBACK_SIZE
	custom_minimum_size = _base_size
	size = _base_size

	# Backmost: gun_inner as-is.
	var inner_rect := TextureRect.new()
	inner_rect.texture = inner
	inner_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	inner_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_rect.size = _base_size
	add_child(inner_rect)

	# The spinning case, rotating around the bottom-center of the image.
	_case = Control.new()
	_case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case.size = _base_size
	_case.pivot_offset = Vector2(_base_size.x / 2.0, _base_size.y - ORIGIN_LIFT)  # bottom-center, lifted
	add_child(_case)

	# Six bulletholes, each rotated in 60 deg jumps around the sprite's
	# bottom-center pivot.
	var hole_size := hole.get_size() if hole != null else Vector2(16, 16)
	for i in range(SLOTS):
		var h := TextureRect.new()
		h.texture = hole
		h.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.size = hole_size
		h.position = Vector2(_base_size.x / 2.0 - hole_size.x / 2.0, _base_size.y - hole_size.y - ORIGIN_LIFT)
		h.pivot_offset = Vector2(hole_size.x / 2.0, hole_size.y)  # bottom-center
		h.rotation = deg_to_rad(STEP_DEG * i)
		_case.add_child(h)
		_holes.append(h)

	# Six bullets in the same manner.
	var bullet_size := bullet.get_size() if bullet != null else Vector2(12, 12)
	for i in range(SLOTS):
		var b := TextureRect.new()
		b.texture = bullet
		b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.size = bullet_size
		b.position = Vector2(_base_size.x / 2.0 - bullet_size.x / 2.0, _base_size.y - bullet_size.y - ORIGIN_LIFT)
		b.pivot_offset = Vector2(bullet_size.x / 2.0, bullet_size.y)  # bottom-center
		b.rotation = deg_to_rad(STEP_DEG * i)
		_case.add_child(b)
		_bullets.append(b)

	# Topmost: gun_outer as-is.
	var outer_rect := TextureRect.new()
	outer_rect.texture = outer
	outer_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	outer_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_rect.size = _base_size
	add_child(outer_rect)

func _unhandled_input(event: InputEvent) -> void:
	if not handles_input:
		return
	if event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		shoot()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R:
		reload()
		get_viewport().set_input_as_handled()

## Remove the top bullet (fade out) and rotate the whole case left by one
## slot. With no bullets left, the case just jams: 20 deg left, then back.
func shoot() -> void:
	if _bullets_left <= 0:
		_jam()
		return
	var bullet := _bullets[_top_index]
	if bullet.modulate.a > 0.0:
		var tw := create_tween()
		tw.tween_property(bullet, "modulate:a", 0.0, FADE_TIME)
	_bullets_left -= 1
	_case_angle -= STEP_DEG
	_top_index = (_top_index + 1) % SLOTS
	_spin_case()

## Rotate the case back right to its original position and refill all bullets.
func reload() -> void:
	_case_angle = 0.0
	_top_index = 0
	_bullets_left = SLOTS
	_spin_case()
	for b in _bullets:
		b.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(b, "modulate:a", 1.0, FADE_TIME)

func _spin_case() -> void:
	var tw := create_tween()
	tw.tween_property(_case, "rotation", deg_to_rad(_case_angle), SPIN_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Fired empty (the HUD calls it): the jam twitch.
func jam() -> void:
	_jam()

## Empty gun: rotate left by JAM_DEG, then return to the current angle.
func _jam() -> void:
	var tw := create_tween()
	tw.tween_property(_case, "rotation", deg_to_rad(_case_angle - JAM_DEG), JAM_TIME) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_case, "rotation", deg_to_rad(_case_angle), JAM_TIME) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

func _load_tex(path: String, placeholder: Texture2D) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return placeholder

func _placeholder(size: Vector2, color: Color) -> Texture2D:
	var img := Image.create(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

## Snap to a number of rounds left (no animation): spent chambers empty, the case turned to match.
func set_rounds(rounds: int) -> void:
	var spent := SLOTS - clampi(rounds, 0, SLOTS)
	for i in range(SLOTS):
		_bullets[i].modulate.a = 0.0 if i < spent else 1.0
	_top_index = spent % SLOTS
	_case_angle = -STEP_DEG * spent
	_case.rotation = deg_to_rad(_case_angle)
