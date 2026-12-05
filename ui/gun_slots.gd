class_name GunSlots
extends Control
## The three gun slots (pistol, SMG, shotgun) as small frames in Fiah's style, each with its round:
## a gun he has is lit, the one in hand glows yellow (her HP yellow) and pops when he switches to it;
## one he hasn't found is a dim empty frame. Drawn at her 1280x720 scale (gun_slot*.png).

const KINDS := ["pistol", "smg", "shotgun"]
const SLOT := 24.0
const STEP := 28.0
const HAND := Color(1.0, 0.85, 0.1)
const OWNED := Color(0.23, 0.23, 0.23)

var _slots: Array[Control] = []
var _fills: Array[ColorRect] = []
var _icons: Array[TextureRect] = []
var _in_hand := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(STEP * (KINDS.size() - 1) + SLOT, SLOT)
	var icons: Texture2D = load("res://ui/gun_slot_icons.png")
	for i in KINDS.size():
		var slot := Control.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.position = Vector2(STEP * i, 0)
		slot.size = Vector2(SLOT, SLOT)
		slot.pivot_offset = slot.size / 2.0
		add_child(slot)
		var fill := ColorRect.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.position = Vector2(4, 4)
		fill.size = Vector2(16, 16)
		slot.add_child(fill)
		var icon := TextureRect.new()
		var atlas := AtlasTexture.new()
		atlas.atlas = icons
		atlas.region = Rect2(16 * i, 0, 16, 16)
		icon.texture = atlas
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(4, 4)
		icon.size = Vector2(16, 16)
		slot.add_child(icon)
		AmmoWidget.sprite("res://ui/gun_slot.png", slot)
		_slots.append(slot)
		_fills.append(fill)
		_icons.append(icon)


## Lights the slots for the guns he has and the one in his hand; a pop when it's a new one.
func show_guns(player: PlayerController) -> void:
	for i in KINDS.size():
		var kind: String = KINDS[i]
		var owned := player.has_gun(kind)
		var hand := player.gun != null and player.gun.kind == kind
		_fills[i].color = HAND if hand else OWNED
		_fills[i].visible = owned
		_icons[i].visible = owned
		_slots[i].modulate.a = 1.0 if owned else 0.35
	var kind_in_hand := player.gun.kind if player.gun else ""
	if kind_in_hand != _in_hand:
		_in_hand = kind_in_hand
		pop(KINDS.find(kind_in_hand))


func pop(i: int) -> void:
	if i < 0:
		return
	var slot := _slots[i]
	slot.scale = Vector2(1.45, 1.45)
	slot.rotation = deg_to_rad(-8)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(slot, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(slot, "rotation", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
