@tool
class_name StoryTrigger
extends Area2D
## A spot in the level where the story reacts: voices in his head, tutorial hints, dialogue.
## When the player walks in, it fires once (or every time if `once` is off) and tells the Story
## autoload: Story.trigger(id). Scripts/Story.gd decides what each id does (see trigger() there).
## In the editor it shows its id above it.
##
## Ids used in the hospital (keep them in sync with Scripts/Story.gd):
##   enter_hospital, pickup_room, penguins_door, after_penguins, pigs_arrive, smg_room,
##   cafeteria, storeroom, patients_room, gallery, pharmacy, waiting_room, exit_near

signal triggered(id: String)

const IDS := ["enter_hospital", "pickup_room", "penguins_door", "after_penguins", "pigs_arrive",
	"smg_room", "cafeteria", "storeroom", "patients_room", "gallery", "pharmacy", "waiting_room",
	"exit_near"]

@export var id: String = "":
	set(value):
		id = value
		queue_redraw()
@export var once: bool = true


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = 2  # the player
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body is PlayerController:
		return
	triggered.emit(id)
	var story := get_node_or_null("/root/Story")
	if story and story.has_method("trigger"):
		story.trigger(id)
	if once:
		set_deferred("monitoring", false)


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var known := id in IDS
	var label := id if id != "" else "(no id)"
	var color := Color(1.0, 0.75, 0.25) if known else Color(1.0, 0.35, 0.3)
	draw_string(ThemeDB.fallback_font, Vector2(-32, -36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
