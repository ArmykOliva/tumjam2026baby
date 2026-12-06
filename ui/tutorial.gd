class_name Tutorial
extends CanvasLayer
## Tutorial prompts at the bottom of the screen (ui/tutorial_prompt.gd), stacked and centred.
## Scripts/Story.gd adds one of these to the level and shows / hides the prompts.

const PROMPT := preload("res://ui/tutorial_prompt.gd")
## The lowest prompt sits this far above the bottom (clear of the HUD's key help).
const BOTTOM := 30.0
const GAP := 4.0
## Everything a little bigger than the pixel art (1 = as drawn).
const SIZE := 1.25


func _ready() -> void:
	layer = 4
	scale = Vector2.ONE * SIZE
	process_mode = Node.PROCESS_MODE_ALWAYS


## Shows a prompt (or keeps the one already showing under that id).
## icon: "lmb", "rmb_tap" or "rmb_hold". key: the button ("LMB"), action: what it does.
func show_prompt(id: String, icon: String, key: String, action: String) -> TutorialPrompt:
	var existing := get_prompt(id)
	if existing:
		return existing
	var p: TutorialPrompt = PROMPT.new()
	p.id = id
	p.icon = icon
	p.key = key
	p.action = action
	add_child(p)
	_layout()
	return p


## done: he did it (it flashes on the way out); otherwise it just fades.
func hide_prompt(id: String, done: bool = true) -> void:
	var p := get_prompt(id)
	if p:
		p.leave(done)
		_layout()


func hide_all() -> void:
	for p in prompts():
		p.leave(false)


func get_prompt(id: String) -> TutorialPrompt:
	for p in prompts():
		if p.id == id:
			return p
	return null


func has_prompt(id: String) -> bool:
	return get_prompt(id) != null


## The prompts showing now (not the ones on their way out).
func prompts() -> Array[TutorialPrompt]:
	var out: Array[TutorialPrompt] = []
	for child in get_children():
		if child is TutorialPrompt and not child.leaving and not child.is_queued_for_deletion():
			out.append(child)
	return out


func _process(_delta: float) -> void:
	_layout()


func _layout() -> void:
	var screen := (get_viewport().get_visible_rect().size if get_viewport() else Vector2(640, 360)) / SIZE
	var y := screen.y - BOTTOM
	var list := prompts()
	list.reverse()  # the newest at the bottom
	for p in list:
		if p.size.y <= 0.0:
			continue
		y -= p.size.y
		p.target = Vector2(roundf((screen.x - p.size.x) / 2.0), y)
		y -= GAP
