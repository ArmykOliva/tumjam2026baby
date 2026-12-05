class_name WeaponPickup
extends Area2D
## A gun lying on the floor that the player can pick up. PLACEHOLDER: the player combat work
## gives it its art and makes picking it up add the gun to the player's guns.

@export_enum("smg", "shotgun", "pistol") var weapon: String = "smg"
