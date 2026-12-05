class_name SwingDoor
extends Node2D
## Swings open away from whoever walks into it, Hotline Miami style.
## Put the node on the hinge: the leaf points along +X. Rotate the node 90° for doors in vertical walls.

signal opened

@export var open_angle := 90.0
@export var swing_time := 0.12

var is_open := false
var _tween: Tween

@onready var leaf: AnimatableBody2D = $Leaf
@onready var sensor: Area2D = $Sensor


func _ready() -> void:
	sensor.body_entered.connect(func(body: Node2D) -> void: open_from(body.global_position))


## Swing the door away from a world position (the person pushing it).
func open_from(pos: Vector2) -> void:
	var target := -open_angle if to_local(pos).y > 0.0 else open_angle
	if is_open and is_equal_approx(leaf.rotation_degrees, target):
		return
	is_open = true
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(leaf, "rotation_degrees", target, swing_time)
	opened.emit()
