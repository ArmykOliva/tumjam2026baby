class_name Voices
extends CanvasLayer
## The voices in his head: whispers on screen (ui/whisper.gd). Scripts/Story.gd adds one of
## these to the current scene and calls say().
## Where a whisper goes:
##   "edge"   - somewhere along the edges of the screen, clear of the HUD
##   "player" - close around him (the middle of the screen, the camera follows him)
##   "center" - right above him, bigger: the lines that matter
##   "top"    - along the top of the screen

const WHISPER := preload("res://ui/whisper.gd")
## Screen regions that stay clear: the HUD's stats (top left) and message (top middle), and its
## key help along the bottom.
const KEEP_CLEAR: Array[Rect2] = [
	Rect2(0, 0, 112, 96), Rect2(150, 36, 340, 56), Rect2(0, 330, 640, 30),
]

## Keep this many pixels at the bottom free (the dialogue bar in the intro, the tutorial).
@export var avoid_bottom: float = 34.0
## No more than this many at once; the oldest goes quiet when another comes.
@export var max_whispers: int = 5


func _ready() -> void:
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS


## Whispers a line. Returns the whisper (it frees itself when it has faded).
func say(line: String, where: String = "edge", big: bool = false) -> Whisper:
	var list := whispers()
	if list.size() >= max_whispers:
		list[0].fade_out(0.4)
	var w: Whisper = WHISPER.new()
	w.text = line
	w.pixel_scale = 2 if big else 1
	match where:
		"center":
			w.max_alpha = 0.85
			w.char_time = 0.085
			w.hold_time = 2.2
			w.wobble = 1.0
			w.drift = Vector2(0, -2.5)
		"player":
			w.max_alpha = randf_range(0.6, 0.75)
			w.drift = Vector2(randf_range(-3, 3), randf_range(-4, -1.5))
		_:
			w.max_alpha = randf_range(0.45, 0.65)
			w.drift = Vector2(randf_range(-4, 4), randf_range(-3, 3))
			w.hold_time = randf_range(1.4, 2.4)
	w.position = _place(where, w.text_size(), _screen())
	add_child(w)
	# a faint breath of a whisper under the words (no words in it)
	Sfx.play("whisper", null, -1.0 if big or where == "center" else -5.0)
	return w


func whispers() -> Array[Whisper]:
	var out: Array[Whisper] = []
	for child in get_children():
		if child is Whisper and not child.is_queued_for_deletion():
			out.append(child)
	return out


func count() -> int:
	return whispers().size()


## All the voices go quiet.
func hush(time: float = 0.5) -> void:
	for w in whispers():
		w.fade_out(time)


func _screen() -> Vector2:
	var vp := get_viewport()
	return vp.get_visible_rect().size if vp else Vector2(640, 360)


## Finds a spot of the given kind that is on screen, clear of the HUD, and, if it can, not on
## top of another whisper (overlapping now and then is fine).
func _place(where: String, sz: Vector2, screen: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_overlap := INF
	for attempt in 10:
		var p := _candidate(where, sz, screen)
		var rect := Rect2(p, sz).grow(3)
		var overlap := 0.0
		for w in whispers():
			overlap += rect.intersection(Rect2(w.position, w.size).grow(3)).get_area()
		if where in ["edge", "top"]:
			for keep in KEEP_CLEAR:
				overlap += rect.intersection(keep).get_area() * 4.0
		if overlap < best_overlap:
			best_overlap = overlap
			best = p
		if overlap <= 0.0:
			break
	return best.round()


func _candidate(where: String, sz: Vector2, screen: Vector2) -> Vector2:
	var center := screen / 2.0
	var bottom := screen.y - avoid_bottom
	var p: Vector2
	match where:
		"center":  # above him; one row higher or lower if another line is still there
			var row: float = [0.0, -1.0, 1.0, -2.0].pick_random()
			p = Vector2(center.x - sz.x / 2.0, center.y - 46.0 - sz.y + row * (sz.y + 6.0))
		"player":
			var angle := randf_range(0.0, TAU)
			var r := Vector2(randf_range(36, 64), randf_range(26, 44))
			p = center + Vector2(cos(angle) * r.x, sin(angle) * r.y) - sz / 2.0
		"top":
			p = Vector2(randf_range(120, screen.x - sz.x - 8), randf_range(8, 30))
		_:
			match randi() % 4:
				0:  # top band, right of the stats
					p = Vector2(randf_range(120, screen.x - sz.x - 8), randf_range(8, 30))
				1:  # left side, under the stats
					p = Vector2(randf_range(8, 60), randf_range(104, bottom - sz.y - 4))
				2:  # right side
					p = Vector2(screen.x - sz.x - randf_range(8, 60), randf_range(40, bottom - sz.y - 4))
				_:  # lower corners
					var left := randf() < 0.5
					p = Vector2(randf_range(8, 90) if left else screen.x - sz.x - randf_range(8, 90),
						randf_range(bottom - 50, bottom - sz.y - 4))
	p.x = clampf(p.x, 4.0, screen.x - sz.x - 4.0)
	p.y = clampf(p.y, 4.0, maxf(4.0, screen.y - avoid_bottom - sz.y))
	return p
