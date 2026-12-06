class_name BossBar
extends Control
## A miniboss's name and health at the top of the screen, in the HUD's style (Fiah's grey
## bevelled frame, a red fill): shows once it is in the fight, flashes white on every hit while a
## paler "ghost" of the lost health drains away behind the fill, pops when the helmet comes off,
## and empties, flashes and fades when it dies. The HUD calls track() every frame.

const BAR := Vector2(180, 8)
const TOP := 9.0
const OUTER := Color8(86, 86, 86)
const DARK := Color8(40, 36, 38)
const LIGHT := Color8(242, 242, 242)
const SHADE := Color8(167, 167, 167)
const RED := Color8(214, 52, 60)
const RED_LOW := Color8(140, 24, 34)
const GHOST := Color8(255, 196, 150)

var _boss: MiniBoss
var _name: PixelLabel
var _shadow: PixelLabel
var _shown: float = 0.0  # 0..1, fades in and out
var _fill: float = 1.0
var _ghost: float = 1.0
var _flash: float = 0.0
var _health: int = -1
var _dead_for: float = -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_shadow = _label(Color(0.1, 0.02, 0.04, 0.9))
	_name = _label(Color(1.0, 0.92, 0.85))
	modulate.a = 0.0


func _label(color: Color) -> PixelLabel:
	var label := PixelLabel.new()
	label.pixel_scale = 1
	label.color = color
	add_child(label)
	return label


## The boss in the fight right now (the nearest one fighting him), or the one that just died.
func track(tree: SceneTree) -> void:
	if _boss == null or not is_instance_valid(_boss) or (_dead_for < 0.0 and not _fighting(_boss)):
		_boss = null
		var player := tree.get_first_node_in_group("player") as Node2D
		var best := INF
		for node in tree.get_nodes_in_group("bosses"):
			var boss := node as MiniBoss
			if boss and _fighting(boss) and player:
				var d := boss.global_position.distance_to(player.global_position)
				if d < best:
					best = d
					_boss = boss
		if _boss:
			_set_name(_boss.boss_name)
			_health = _boss.health
			_fill = float(_boss.health) / float(_boss.max_health)
			_ghost = _fill
			_dead_for = -1.0
			if not _boss.helmet_lost.is_connected(_on_helmet):
				_boss.helmet_lost.connect(_on_helmet)


func _fighting(boss: MiniBoss) -> bool:
	return boss.current_state != Enemy.State.DEAD and boss.current_state != Enemy.State.PEACEFUL \
			and boss.is_hunting()


func _set_name(text: String) -> void:
	_name.text = text
	_shadow.text = text


func _on_helmet() -> void:
	_flash = 1.0
	scale = Vector2(1.0, 1.35)
	pivot_offset = Vector2(size.x / 2.0, TOP + 12.0)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	var view := get_viewport().get_visible_rect().size
	var target := 0.0
	if _boss and is_instance_valid(_boss):
		var dead := _boss.current_state == Enemy.State.DEAD
		if dead and _dead_for < 0.0:
			_dead_for = 0.0
			_flash = 1.0
		var hp := 0 if dead else maxi(_boss.health, 0)
		if hp != _health:
			if hp < _health:
				_flash = 1.0
			_health = hp
		_fill = float(hp) / float(maxi(_boss.max_health, 1))
		target = 1.0
	elif _dead_for >= 0.0:
		_fill = 0.0
		target = 1.0
	if _dead_for >= 0.0:
		_dead_for += delta
		if _dead_for > 1.2:
			target = 0.0
			if _shown <= 0.0:
				_dead_for = -1.0
				_boss = null
	_shown = move_toward(_shown, target, delta / 0.25)
	modulate.a = _shown
	_ghost = maxf(_fill, _ghost - delta * 0.35)
	_flash = maxf(0.0, _flash - delta / 0.15)
	var x := roundf((view.x - _name.size.x) / 2.0)
	_name.position = Vector2(x, TOP)
	_shadow.position = Vector2(x + 1, TOP + 1)
	queue_redraw()


func _draw() -> void:
	if _shown <= 0.0:
		return
	var view := get_viewport().get_visible_rect().size
	var at := Vector2(roundf((view.x - BAR.x) / 2.0), TOP + 10.0)
	# the frame: rim, light bevel top/left, shade bottom/right, dark well
	draw_rect(Rect2(at - Vector2(2, 2), BAR + Vector2(4, 4)), OUTER)
	draw_rect(Rect2(at - Vector2(1, 1), BAR + Vector2(2, 2)), SHADE)
	draw_rect(Rect2(at - Vector2(1, 1), Vector2(BAR.x + 1, 1)), LIGHT)
	draw_rect(Rect2(at - Vector2(1, 1), Vector2(1, BAR.y + 1)), LIGHT)
	draw_rect(Rect2(at, BAR), DARK)
	var ghost_w := roundf(BAR.x * _ghost)
	if ghost_w > 0.0:
		draw_rect(Rect2(at, Vector2(ghost_w, BAR.y)), GHOST)
	var fill_w := roundf(BAR.x * _fill)
	if fill_w > 0.0:
		draw_rect(Rect2(at, Vector2(fill_w, BAR.y)), RED)
		draw_rect(Rect2(at + Vector2(0, BAR.y - 3), Vector2(fill_w, 3)), RED_LOW)
		draw_rect(Rect2(at + Vector2(1, 1), Vector2(minf(4.0, fill_w - 1.0), 1)), LIGHT)
	if _flash > 0.0:
		draw_rect(Rect2(at, BAR), Color(1, 1, 1, _flash * 0.85))
