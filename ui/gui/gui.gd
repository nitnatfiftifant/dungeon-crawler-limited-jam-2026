extends Control
class_name GUI

@export var map_tiles: TileMapLayer
@export var tactical_map: TacticalMap


var squad_controller: SquadController



func _ready() -> void:
	squad_controller = (
		get_tree().get_first_node_in_group("squad_controller")
		as SquadController
	)

	if squad_controller == null:
		push_warning("GUI: SquadController not found")
		return


func _on_pause_button_pressed() -> void:
	if Global.pause_menu:
		Global.pause_menu.show()
		get_tree().paused = true


func create_minimap(logic_map: GridMap) -> void:
	if logic_map == null:
		push_error("GUI: LogicMap is not assigned")
		return

	map_tiles.clear()

	for cell in logic_map.get_used_cells():
		var map_cell := Vector2i(cell.x, cell.z)
		map_tiles.set_cell(map_cell, 0, Vector2i(1, 1))

	tactical_map.generate_map(logic_map)


func _on_map_button_pressed() -> void:
	if $PanelContainer.visible == false:
		$PanelContainer.show()
	else:
		$PanelContainer.hide()
