extends Node3D
class_name Level

@onready var nav_grid_map: GridMap = $NavGridMap
@export var gui: GUI

func _ready() -> void:
	gui.create_minimap(nav_grid_map)
