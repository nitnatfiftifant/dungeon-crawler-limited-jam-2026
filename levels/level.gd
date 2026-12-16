extends Node3D
class_name Level


@onready var nav_grid_map: GridMap = $NavGridMap

@export var gui: GUI


func _ready() -> void:
	nav_grid_map.visible = false
	call_deferred("_initialize_level")


func _initialize_level() -> void:
	if not is_instance_valid(gui):
		push_error("Level: GUI is not assigned")
		return

	gui.create_minimap(nav_grid_map)
