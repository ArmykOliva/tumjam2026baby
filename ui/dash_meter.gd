class_name DashMeter
extends Control
## The dash, under the health in Fiah's style (her grey bevelled frame, the HP yellow and its glint),
## drawn at her 1280x720 scale; the HUD shows it at half size.
##   used:      it empties;
##   charging:  a pale grey fill creeps back along it;
##   ready:     the fill turns honey yellow, flashes faintly, the bar bumps and a glint runs along it.
## set_charge() each frame with how far the cooldown is (0..1); the first call just snaps.

const SIZE := Vector2(100, 18)
const INSET := 4.0  # frame (2 px rim + 2 px bevel) around the fill
const OUTER := Color8(86, 86, 86)
const DARK := Color8(58, 58, 58)
const LIGHT := Color8(242, 242, 242)
const SHADE := Color8(167, 167, 167)
const HONEY := Color8(255, 217, 26)
const HONEY_LOW := Color8(214, 150, 0)
const PALE := Color8(150, 150, 150)
const PALE_LOW := Color8(110, 110, 110)
const GLINT_TIME := 0.32

var _body: Control
var _charge: float = -1.0
var _flash: float = 0.0
var _glint: float = -1.0  # seconds into the glint's run, negative when none


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SIZE
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size = SIZE
	_body.pivot_offset = SIZE / 2.0
	_body.draw.connect(_draw_body)
	add_child(_body)


## How far the dash has recharged: 0 just used, 1 ready.
func set_charge(fraction: float) -> void:
	fraction = clampf(fraction, 0.0, 1.0)
	var was := _charge
	_charge = fraction
	if was >= 0.0 and was < 1.0 and fraction >= 1.0:
		_ready_again()
	_body.queue_redraw()


func _ready_again() -> void:
	_flash = 0.45
	_glint = 0.0
	_body.scale = Vector2(1.02, 1.18)
	var pop := create_tween()
	pop.tween_property(_body, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _flash > 0.0 or _glint >= 0.0:
		_flash = maxf(0.0, _flash - delta / 0.16)
		if _glint >= 0.0:
			_glint += delta
			if _glint > GLINT_TIME:
				_glint = -1.0
		_body.queue_redraw()


func _draw_body() -> void:
	var w := SIZE.x
	var h := SIZE.y
	# the frame: outer rim, light bevel top/left, shade bottom/right, dark well
	_body.draw_rect(Rect2(0, 0, w, h), OUTER)
	_body.draw_rect(Rect2(2, 2, w - 4, h - 4), SHADE)
	_body.draw_rect(Rect2(2, 2, w - 6, 2), LIGHT)
	_body.draw_rect(Rect2(2, 2, 2, h - 6), LIGHT)
	_body.draw_rect(Rect2(INSET, INSET, w - INSET * 2.0, h - INSET * 2.0), DARK)
	if _charge <= 0.0:
		return
	var inner := Rect2(INSET, INSET, w - INSET * 2.0, h - INSET * 2.0)
	var fill_w := floorf(inner.size.x * _charge / 2.0) * 2.0  # in whole (screen) pixels
	if fill_w <= 0.0:
		return
	var full := _charge >= 1.0
	var top := HONEY if full else PALE
	var low := HONEY_LOW if full else PALE_LOW
	_body.draw_rect(Rect2(inner.position, Vector2(fill_w, inner.size.y)), top)
	_body.draw_rect(Rect2(inner.position + Vector2(0, inner.size.y - 4), Vector2(fill_w, 4)), low)
	if full:
		# her glint in the top-left corner
		_body.draw_rect(Rect2(inner.position + Vector2(2, 2), Vector2(6, 2)), LIGHT)
		_body.draw_rect(Rect2(inner.position + Vector2(2, 2), Vector2(2, 4)), LIGHT)
		# a slanted glint running along the bar
		if _glint >= 0.0:
			var x := inner.position.x + (inner.size.x + 16.0) * (_glint / GLINT_TIME) - 8.0
			for row in int(inner.size.y / 2.0):
				var rx := roundf((x - row * 2.0) / 2.0) * 2.0
				var seg := Rect2(rx, inner.position.y + row * 2.0, 4, 2).intersection(inner)
				if seg.size.x > 0.0:
					_body.draw_rect(seg, Color(1, 1, 1, 0.6))
		if _flash > 0.0:
			_body.draw_rect(inner, Color(1, 1, 1, _flash))
