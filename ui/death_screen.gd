class_name DeathScreen
extends Control
## What shows when the player dies (the HUD calls play()): a row of 10 blood
## splats stamped across a 384x128 area slightly below the middle of the
## screen, then "YOU DIED..." in black on top, and a pulsing
## "ENTER OR CLICK TO TRY AGAIN" tooltip underneath (GameManager takes the click).
##
## Splats come from death_splats (4 sprites in 64x64 boxes, side by side).
## Godot can't read .ase, so it loads res://ui/death_splats.png (export it
## from Aseprite as a horizontal strip); a generated placeholder is used
## until then.
##
## Quick test: run the game and press P in a debug build.

const SPLATS_PATH := "res://ui/death_splats.png"
const SPLAT_BOX := 64
const SPLAT_VARIANTS := 4
const AREA_W := 128.0 * 3.0
const AREA_H := 128.0
const AREA_AT := 0.6  # area center as a share of screen height (slightly below middle)
const SPLAT_COUNT := 20
const MAX_DELAY := 0.1
const MAX_Y_OFFSET := 32.0
const MIN_SCALE := 1.7
const MAX_SCALE := 2.2
const TITLE_SCALE := 5
const FADE_SPEED := 2.5

var _splat_layer: Control
var _title: PixelLabel
var _tooltip: PixelLabel
var _time := 0.0
var _played := false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_splat_layer = Control.new()
	_splat_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_splat_layer)
	_title = PixelLabel.new()
	_title.text = "You died..."
	_title.pixel_scale = TITLE_SCALE
	_title.color = Color.BLACK
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	_tooltip = PixelLabel.new()
	_tooltip.text = "ENTER or CLICK to try again"
	_tooltip.pixel_scale = 2
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tooltip)

func _process(delta: float) -> void:
	if not visible or _tooltip == null:
		return
	_time += delta
	# Tooltip fades in and out.
	_tooltip.modulate.a = 0.45 + 0.45 * sin(_time * FADE_SPEED)

func _unhandled_input(event: InputEvent) -> void:
	# Quick test: P in a debug build shows the death screen.
	if OS.is_debug_build() and event is InputEventKey and event.pressed \
			and event.keycode == KEY_P and not visible:
		play.call_deferred("shot")
	# ENTER clears the death screen and respawns.
	if visible and event is InputEventKey and event.pressed \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		visible = false
		_played = false
		_time = 0.0
		GameManager.restart()

## Shows it. `reason` is kept for the HUD's call signature ("shot"/"captured").
func play(_reason: String = "shot") -> void:
	if _played:
		return
	_played = true
	visible = true
	var view := get_viewport().get_visible_rect().size
	size = view
	var area := Rect2(
		view.x / 2.0 - AREA_W / 2.0,
		view.y * AREA_AT - AREA_H / 2.0,
		AREA_W,
		AREA_H
	)
	Sfx.play("death_splat_quick")  # once, when the splats appear
	_stamp_splats(area)
	_layout_text(area, view)
	# The title fades in on top of the splats once they've landed.
	_title.modulate.a = 0.0
	var title_tw := create_tween()
	title_tw.tween_interval(MAX_DELAY + 0.1)
	title_tw.tween_property(_title, "modulate:a", 1.0, 0.4)

func _stamp_splats(area: Rect2) -> void:
	var sprites := _load_splat_sprites()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(SPLAT_COUNT):
		var splat := TextureRect.new()
		splat.texture = sprites[rng.randi_range(0, sprites.size() - 1)]
		splat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		splat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		splat.size = Vector2(SPLAT_BOX, SPLAT_BOX)
		# Even spacing left to right, plus a random vertical offset.
		var x := area.position.x + (i + 0.5) * (area.size.x / SPLAT_COUNT) - SPLAT_BOX / 2.0
		var y := area.position.y + area.size.y / 2.0 - SPLAT_BOX / 2.0 \
			+ rng.randf_range(-MAX_Y_OFFSET, MAX_Y_OFFSET)
		splat.position = Vector2(x, y)
		splat.pivot_offset = Vector2(SPLAT_BOX, SPLAT_BOX) / 2.0
		splat.rotation = deg_to_rad(rng.randf_range(0.0, 360.0))
		var rolled := rng.randf_range(MIN_SCALE, MAX_SCALE)
		splat.scale = Vector2.ONE * rolled * 1.3  # starts oversized, shrinks to rolled
		splat.modulate.a = 0.0
		_splat_layer.add_child(splat)
		# All splats are scheduled at once; each rolls its own delay, then
		# quickly fades in and shrinks to its rolled size.
		var delay := rng.randf_range(0.0, MAX_DELAY)
		var tw := _splat_layer.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(splat, "modulate:a", 1.0, 0.08)
		var tw2 := _splat_layer.create_tween()
		tw2.tween_interval(delay)
		tw2.tween_property(splat, "scale", Vector2.ONE * rolled, 0.08)

func _layout_text(area: Rect2, view: Vector2) -> void:
	_title.position = (area.size - _title.size) / 2.0 + area.position
	_tooltip.position = Vector2(
		(view.x - _tooltip.size.x) / 2.0,
		area.position.y + area.size.y + 16.0
	)

## The 4 splat sprites as AtlasTextures cut from the horizontal strip.
func _load_splat_sprites() -> Array[Texture2D]:
	var strip: Texture2D = null
	if ResourceLoader.exists(SPLATS_PATH):
		strip = load(SPLATS_PATH)
	var sprites: Array[Texture2D] = []
	for i in range(SPLAT_VARIANTS):
		if strip != null and strip.get_width() >= (i + 1) * SPLAT_BOX:
			var atlas := AtlasTexture.new()
			atlas.atlas = strip
			atlas.region = Rect2i(i * SPLAT_BOX, 0, SPLAT_BOX, SPLAT_BOX)
			sprites.append(atlas)
		else:
			# Placeholder blob until death_splats.png is exported.
			var img := Image.create(SPLAT_BOX, SPLAT_BOX, false, Image.FORMAT_RGBA8)
			img.fill(Color.TRANSPARENT)
			var rng := RandomNumberGenerator.new()
			rng.seed = i
			for p in range(120):
				img.set_pixel(rng.randi_range(8, 55), rng.randi_range(8, 55), Color(0.7, 0.05, 0.1))
			sprites.append(ImageTexture.create_from_image(img))
	return sprites
