class_name Patient
extends CharacterBody2D
## An innocent patient: a cat, dog or fox in a hospital gown (people in the real world).
## PLACEHOLDER: the patients work gives them their art and their behaviour (wander, panic when
## the shooting starts, run and hide, bleed and die). Unlike enemies, the scene is not scaled:
## everything is 1:1 pixels.

@export_enum("cat", "dog", "fox") var kind: String = "cat"
