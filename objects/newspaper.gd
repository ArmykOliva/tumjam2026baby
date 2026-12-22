class_name Newspaper
extends Area2D
## A newspaper lying on a desk (aseprite/newspaper.ase). Walk up to it and the page comes up on the
## screen (ui/newspaper.png), big, over a dark veil; walk away and it goes again. It glints now and
## then so it reads as something to look at. Run puts one on the lobby's desk, beside the desk lamp
## (Run.NEWSPAPER_AT).

const FLOOR := preload("res://ui/newspaper_floor.png")
const PAGE := preload("res://ui/newspaper.png")
## The page on the screen: this many screen pixels per pixel of the drawing.
const PAGE_SCALE := 2.5
const FADE := 0.25
## How close he has to come (px): it lies on a desk he can't step onto.
const REACH := 22.0

var _layer: CanvasLayer
var _veil: ColorRect
var _page: TextureRect
var _time: float = 0.0
var _tween: Tween


## Puts one in the level at `at`, turned a little.
static func place(level: Node, at: Vector2) -> Newspaper:
	var paper := Newspaper.new()
	paper.name = "Newspaper"
	paper.position = at
	paper.rotation = -0.25
	level.add_child(paper)
	return paper


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # the player
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = REACH
	shape.shape = circle
	add_child(shape)
	var sprite := Sprite2D.new()
	sprite.texture = FLOOR
	add_child(sprite)
	body_entered.connect(func(body: Node2D) -> void:
		if body is PlayerController:
			RunStats.note_newspaper_read()  # statistics build
			_show(true))
	body_exited.connect(func(body: Node2D) -> void:
		if body is PlayerController:
			_show(false))
	_build_page()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


## A glint now and then on its corner.
func _draw() -> void:
	var c := fmod(_time, 2.2)
	if c > 0.3:
		return
	var a := sin(c / 0.3 * PI)
	var p := Vector2(6, -5)
	draw_rect(Rect2(p, Vector2.ONE), Color(1, 1, 1, a))
	for o in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_rect(Rect2(p + o, Vector2.ONE), Color(1, 1, 1, a * 0.6))


func _build_page() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 25
	add_child(_layer)
	var view := get_viewport().get_visible_rect().size
	_veil = ColorRect.new()
	_veil.color = Color(0.02, 0.01, 0.03, 0.75)
	_veil.size = view
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_veil)
	_page = TextureRect.new()
	_page.texture = PAGE
	_page.size = PAGE.get_size()
	_page.scale = Vector2.ONE * PAGE_SCALE
	_page.position = ((view - PAGE.get_size() * PAGE_SCALE) / 2.0).round()
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_page)
	_veil.modulate.a = 0.0
	_page.modulate.a = 0.0
	_layer.visible = false


func _show(on: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	if on:
		_layer.visible = true
		Sfx.play("ui_prompt")
	_tween = create_tween().set_parallel()
	_tween.tween_property(_veil, "modulate:a", 1.0 if on else 0.0, FADE)
	_tween.tween_property(_page, "modulate:a", 1.0 if on else 0.0, FADE)
	if not on:
		_tween.chain().tween_callback(func() -> void: _layer.visible = false)
