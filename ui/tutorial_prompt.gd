class_name TutorialPrompt
extends Control
## One tutorial prompt (ui/tutorial.gd stacks them at the bottom of the screen): a drawn mouse
## clicking the button, the button in honey ("LMB", "TAP RMB", "HOLD RMB") and below it what it
## does. Comes in sliding up, leaves with a flash when it has been learned.

const MOUSE := preload("res://ui/tutorial/mouse.png")
## The mouse sheet: idle, LMB down, RMB down.
const FRAME := Vector2(17, 22)
const HONEY := Color(1.0, 0.74, 0.22)
const PANEL := Color(0.02, 0.02, 0.03, 0.8)
const PAD := 5.0
const ICON_GAP := 7.0

var id: String = ""
## "lmb", "rmb_tap", "rmb_hold", "wheel" (the mouse, wheel rolling) or "key" (just the key, no mouse).
var icon: String = "lmb"
var key: String = ""
var action: String = ""
## Where Tutorial wants it; it glides there.
var target: Vector2 = Vector2.ZERO
var leaving: bool = false

var _t: float = 0.0
var _key_label: PixelLabel
var _action_label: PixelLabel
var _flash: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_label = PixelLabel.new()
	_key_label.pixel_scale = 2
	_key_label.color = HONEY
	_key_label.text = key
	add_child(_key_label)
	_action_label = PixelLabel.new()
	_action_label.pixel_scale = 1
	_action_label.color = Color(0.95, 0.93, 0.88)
	_action_label.text = action
	add_child(_action_label)
	var text_x := PAD + (0.0 if icon == "key" else FRAME.x + ICON_GAP)
	_key_label.position = Vector2(text_x, PAD)
	_action_label.position = Vector2(text_x, PAD + _key_label.size.y + 3.0)
	var text_w := maxf(_key_label.size.x, _action_label.size.x)
	size = Vector2(text_x + text_w + PAD + 3.0, PAD * 2.0 + (_key_label.size.y + 3.0 + _action_label.size.y if icon == "key" else FRAME.y))
	# in: from a little lower, fading up
	Sfx.play("ui_prompt")
	modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, 0.25)


## Learned (done) or no longer needed: it flashes (if done) and goes.
func leave(done: bool) -> void:
	if leaving:
		return
	leaving = true
	var tween := create_tween()
	if done:
		_flash = 1.0
		tween.tween_property(self, "_flash", 0.0, 0.35)
	tween.tween_property(self, "modulate:a", 0.0, 0.35)
	tween.tween_callback(queue_free)


func _process(delta: float) -> void:
	_t += delta
	if position == Vector2.ZERO:
		position = target + Vector2(0, 10)
	position = position.lerp(target + (Vector2(0, 8) if leaving else Vector2.ZERO), minf(1.0, delta * 12.0))
	position = position.round()
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var border := HONEY.lerp(Color.WHITE, _flash)
	draw_rect(r, PANEL.lerp(Color(HONEY, 0.9), _flash * 0.6))
	# a thin honey frame with clipped corners and a diamond at each end
	draw_rect(Rect2(2, 0, size.x - 4, 1), border)
	draw_rect(Rect2(2, size.y - 1, size.x - 4, 1), border)
	draw_rect(Rect2(0, 2, 1, size.y - 4), Color(border, 0.6))
	draw_rect(Rect2(size.x - 1, 2, 1, size.y - 4), Color(border, 0.6))
	for x in [0.0, size.x - 1.0]:
		var cy := roundf(size.y / 2.0)
		draw_rect(Rect2(x - 1, cy - 2, 3, 5), border)
		draw_rect(Rect2(x - 2, cy - 1, 5, 3), border)

	var frame := 0
	var ticks := false
	var hold := -1.0
	match icon:
		"lmb":  # a click every second
			var c := fmod(_t, 1.0)
			frame = 1 if c < 0.18 else 0
			ticks = c < 0.3
		"rmb_tap":  # two quick taps, then a rest
			var c := fmod(_t, 1.3)
			frame = 2 if (c < 0.12 or (c > 0.24 and c < 0.36)) else 0
			ticks = c < 0.5
		"rmb_hold":  # held down while the bar fills
			var c := fmod(_t, 1.8)
			frame = 2 if c < 1.4 else 0
			hold = clampf(c / 1.1, 0.0, 1.0) if c < 1.4 else 0.0
	if icon == "key":
		# a key: no mouse; the key itself pulses a little
		var glow := 0.5 + 0.5 * sin(_t * 5.0)
		_key_label.modulate = Color(1, 1, 1, 0.8 + 0.2 * glow)
		return
	var icon_at := Vector2(PAD, PAD)
	draw_texture_rect_region(MOUSE, Rect2(icon_at, FRAME), Rect2(Vector2(FRAME.x * frame, 0), FRAME))
	if icon == "wheel":
		# the wheel rolling: a tick that runs up the middle of the mouse, then down
		var c := fmod(_t, 1.2)
		var up := c < 0.6
		var y := icon_at.y + (5.0 - floorf(c / 0.6 * 4.0) if up else 2.0 + floorf((c - 0.6) / 0.6 * 4.0))
		draw_rect(Rect2(icon_at.x + floorf(FRAME.x / 2.0), y, 1, 2), HONEY)
	if ticks:
		var right := icon != "lmb"
		var bx := icon_at.x + (FRAME.x + 1.0 if right else -2.0)
		var dir := 1.0 if right else -1.0
		draw_rect(Rect2(bx, icon_at.y + 1, 1, 1), HONEY)
		draw_rect(Rect2(bx + dir, icon_at.y, 1, 1), HONEY)
		draw_rect(Rect2(bx, icon_at.y + 4, 1, 1), HONEY)
		draw_rect(Rect2(bx + dir, icon_at.y + 4, 1, 1), HONEY)
		draw_rect(Rect2(bx - dir, icon_at.y - 2, 1, 1), HONEY)
	if hold >= 0.0:
		# the hold bar, under the button word
		var bar := Rect2(_key_label.position + Vector2(0, _key_label.size.y + 1), Vector2(_key_label.size.x, 1))
		draw_rect(bar, Color(HONEY, 0.25))
		draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * hold), 1)), HONEY)
