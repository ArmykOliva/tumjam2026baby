class_name HPCells
extends Control
## His health as chunky cells in Fiah's style (her outline, bevel and HP yellow), one per hit point.
## Drawn at her 1280x720 scale (hp_cell.png, hp_chunk.png); the HUD shows it at half size.
##   hit:   the lost chunk flashes white and bursts into bits, a red ghost of it drains away, the
##          cells shake and flush red;
##   heal:  the chunk pops back into its cell with a glow;
##   low (1-2 left): the cells beat like a heart.
## set_hp() animates whatever changed since the last call (the first one just snaps).

const CELL := Vector2(32, 40)
const STEP := 34.0
const CHUNK_AT := Vector2(4, 4)
const CHUNK := Vector2(24, 32)
const LOW := 2
const BEAT_PERIOD := 0.85
const GHOST := Color(1.0, 0.3, 0.25, 0.9)
const BITS := [Color(1.0, 0.85, 0.1), Color(1.0, 1.0, 1.0), Color(0.84, 0.59, 0.0)]

var _body: Control
var _cells: Array[Control] = []
var _chunks: Array[TextureRect] = []
var _flashes: Array[ColorRect] = []
var _ghosts: Array[ColorRect] = []
var _hp := -1
var _max := 0
var _shake := 0.0
var _red := 0.0
var _beat_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)


func _build(count: int) -> void:
	for cell in _cells:
		cell.queue_free()
	_cells.clear(); _chunks.clear(); _flashes.clear(); _ghosts.clear()
	_max = count
	size = Vector2(STEP * (count - 1) + CELL.x, CELL.y)
	_body.size = size
	for i in count:
		var cell := Control.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.position = Vector2(STEP * i, 0)
		cell.size = CELL
		cell.pivot_offset = CELL / 2.0
		_body.add_child(cell)
		AmmoWidget.sprite("res://ui/hp_cell.png", cell)
		var ghost := _rect(cell, GHOST)
		ghost.pivot_offset = Vector2(CHUNK.x / 2.0, CHUNK.y)
		ghost.visible = false
		var chunk := AmmoWidget.sprite("res://ui/hp_chunk.png", cell, CHUNK_AT)
		var flash := _rect(cell, Color(1, 1, 1, 0))
		_cells.append(cell); _chunks.append(chunk); _flashes.append(flash); _ghosts.append(ghost)


func _rect(parent: Control, colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = colour
	rect.position = CHUNK_AT
	rect.size = CHUNK
	parent.add_child(rect)
	return rect


func set_hp(hp: int, max_hp: int) -> void:
	max_hp = maxi(1, max_hp)
	hp = clampi(hp, 0, max_hp)
	if max_hp != _max:
		_build(max_hp)
		_hp = -1
	if _hp < 0:
		for i in _max:
			_chunks[i].modulate.a = 1.0 if i < hp else 0.0
		_hp = hp
		return
	if _hp > hp:
		Sfx.play("ui_hp_lost")
	elif _hp < hp:
		Sfx.play("ui_hp_heal")
	while _hp > hp:
		_hp -= 1
		_lose(_hp)
	while _hp < hp:
		_gain(_hp)
		_hp += 1


## The next set_hp() shows the health as it is, no animation (a level loading, a checkpoint).
func snap() -> void:
	_hp = -1


func _lose(i: int) -> void:
	var chunk := _chunks[i]
	var flash := _flashes[i]
	chunk.scale = Vector2(1.25, 1.25)
	flash.color.a = 1.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(flash, "color:a", 0.0, 0.18).set_delay(0.05)
	tw.tween_property(chunk, "scale", Vector2(1.7, 1.7), 0.16).set_delay(0.05)
	tw.tween_property(chunk, "modulate:a", 0.0, 0.16).set_delay(0.05)
	var ghost := _ghosts[i]
	ghost.visible = true
	ghost.scale = Vector2.ONE
	ghost.color = GHOST
	var drain := create_tween()
	drain.tween_property(ghost, "scale:y", 0.0, 0.35).set_delay(0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drain.tween_callback(ghost.hide)
	var centre := _cells[i].position + CHUNK_AT + CHUNK / 2.0
	for n in 10:
		_bit(centre, BITS[n % BITS.size()])
	_shake = 12.0
	_red = 1.0


func _gain(i: int) -> void:
	var chunk := _chunks[i]
	var flash := _flashes[i]
	_ghosts[i].hide()
	chunk.modulate.a = 1.0
	chunk.scale = Vector2(0.1, 0.1)
	flash.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(chunk, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(flash, "color:a", 0.9, 0.08)
	tw.tween_property(flash, "color:a", 0.0, 0.35)
	var cell := _cells[i]
	cell.scale = Vector2(1.25, 1.25)
	create_tween().tween_property(cell, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A bit of the chunk flying out of the burst.
func _bit(at: Vector2, colour: Color) -> void:
	var bit := ColorRect.new()
	bit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bit.color = colour
	bit.size = Vector2(4, 4) * (1 + randi() % 2)
	add_child(bit)
	var velocity := Vector2(randf_range(-260, 260), randf_range(-340, -90))
	var time := randf_range(0.35, 0.55)
	var tw := create_tween()
	tw.tween_method(_fly.bind(bit, at, velocity, time), 0.0, time, time)
	tw.tween_callback(bit.queue_free)


func _fly(t: float, bit: Control, at: Vector2, velocity: Vector2, time: float) -> void:
	bit.position = at + velocity * t + Vector2(0, 600.0 * t * t)
	bit.modulate.a = clampf((1.0 - t / time) * 1.5, 0.0, 1.0)


func _process(delta: float) -> void:
	if _max == 0:
		return
	_shake = maxf(0.0, _shake - delta * 60.0)
	_red = maxf(0.0, _red - delta * 3.0)
	_body.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	# low: a heartbeat, two thumps a beat
	var beat := 0.0
	if _hp > 0 and _hp <= LOW:
		_beat_time = fmod(_beat_time + delta, BEAT_PERIOD)
		beat = maxf(_thump(_beat_time), _thump(_beat_time - 0.17) * 0.7)
	else:
		_beat_time = 0.0
	if beat > 0.0:
		for i in _hp:
			_cells[i].scale = Vector2.ONE * (1.0 + 0.14 * beat)
	var red := maxf(_red, beat * 0.6)
	_body.modulate = Color(1.0, 1.0 - 0.6 * red, 1.0 - 0.6 * red)


func _thump(t: float) -> float:
	return exp(-t * 16.0) if t >= 0.0 else 0.0
