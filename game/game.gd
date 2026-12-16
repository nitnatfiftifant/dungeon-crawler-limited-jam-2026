extends Node
class_name Game

const LEVEL_1 = preload("uid://bh8v5s3wf3r7c")
@onready var sub_viewport: SubViewport = $SubViewportContainer/SubViewport

var level:Level

func _ready() -> void:
	get_tree().paused = true
	print_tree_pretty()

#func load_level(level_packed:PackedScene):
#	if level:
#		level.queue_free()
#	
#	level = level_packed.instantiate() as Level
#	if not level:
#		push_error("ЗАГРУЗКА УРОВНЯ: ОШИБКА. НЕПРАВИЛЬНЫЙ ПУТЬ")
#		return
#	sub_viewport.add_child(level)
