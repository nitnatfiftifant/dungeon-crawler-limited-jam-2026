
extends Control
class_name GUI


@export var map_tiles: TileMapLayer
@export var tactical_map: TacticalMap


var squad_controller: SquadController


func _on_pause_button_pressed() -> void:
	if Global.pause_menu:
		Global.pause_menu.show()
		get_tree().paused = true


func create_minimap(logic_map: GridMap) -> void:
	if logic_map == null:
		push_error("GUI: LogicMap is not assigned")
		return

	if map_tiles == null:
		push_error("GUI: MapTiles is not assigned")
		return

	map_tiles.clear()

	for cell in logic_map.get_used_cells():
		var map_cell := Vector2i(cell.x, cell.z)
		map_tiles.set_cell(map_cell, 0, Vector2i(1, 1))


func _on_map_button_pressed() -> void:
	$PanelContainer.visible = not $PanelContainer.visible


func initialize_level_ui(
	logic_map: GridMap,
	new_squad_controller: SquadController,
	player_controller: PlayerController
) -> void:
	if logic_map == null:
		push_error("GUI: LogicMap is not assigned")
		return

	if new_squad_controller == null:
		push_error("GUI: SquadController is not assigned")
		return

	squad_controller = new_squad_controller

	var members := squad_controller.get_members()
	var enemies := get_tree().get_nodes_in_group("enemies")

	# --------------------------------------------------
	# MINIMAP
	# --------------------------------------------------

	var minimap := get_node_or_null(
		"PanelContainer2/NinePatchRect/MiniMapSubViewportContainer"
	) as MiniMap

	if minimap:
		minimap.nav_grid = logic_map
		minimap.squad_controller = squad_controller

		for member in members:
			minimap.register_entity(member, MiniMap.BOT_COLOR)

		for enemy in enemies:
			if enemy is Node3D:
				minimap.register_entity(enemy, MiniMap.ENEMY_COLOR)

		if player_controller:
			minimap.connect_player_controller(player_controller)
	else:
		push_error("GUI: MiniMap not found")

	# --------------------------------------------------
	# TACTICAL MAP
	# --------------------------------------------------

	if tactical_map:
		tactical_map.nav_grid = logic_map
		tactical_map.squad_controller = squad_controller

		tactical_map.generate_map(logic_map)

		for member in members:
			tactical_map.register_entity(
				member,
				TacticalMap.BOT_COLOR
			)

		for enemy in enemies:
			if enemy is Node3D:
				tactical_map.register_entity(
					enemy,
					TacticalMap.ENEMY_COLOR
				)

		if tactical_map.tile_cursor == null:
			tactical_map.setup_cursor()
	else:
		push_error("GUI: TacticalMap is not assigned")

	# --------------------------------------------------
	# TACTICAL CONTROLLER
	# --------------------------------------------------

	var tactical_controller := get_node_or_null(
		"PanelContainer/TacticalPanel/TacticalController"
	) as TacticalController

	if tactical_controller:
		tactical_controller.squad_controller = squad_controller
		tactical_controller.tactical_map = tactical_map
		tactical_controller.player_controller = player_controller

		if tactical_map:
			if not tactical_map.cell_selected.is_connected(
				tactical_controller._on_map_cell_selected
			):
				tactical_map.cell_selected.connect(
					tactical_controller._on_map_cell_selected
				)

		if not members.is_empty():
			tactical_controller.select_member(members[0])
	else:
		push_error("GUI: TacticalController not found")

	# --------------------------------------------------
	# SQUAD CAMERA UI
	# --------------------------------------------------

	var squad_camera_ui := get_node_or_null(
		"SquadCameraUI"
	) as SquadCameraUI

	if squad_camera_ui:
		squad_camera_ui.squad_controller = squad_controller
		squad_camera_ui.player_controller = player_controller

		if player_controller:
			if not player_controller.viewed_member_changed.is_connected(
				squad_camera_ui._on_viewed_member_changed
			):
				player_controller.viewed_member_changed.connect(
					squad_camera_ui._on_viewed_member_changed
				)

			if player_controller.viewed_member == null and not members.is_empty():
				player_controller.set_viewed_member(members[0])

			squad_camera_ui._on_viewed_member_changed(
				player_controller.viewed_member
			)

		for member in members:
			if not member.died.is_connected(
				squad_camera_ui._on_member_died
			):
				member.died.connect(
					squad_camera_ui._on_member_died
				)

			if not member.health_changed.is_connected(
				squad_camera_ui._on_member_health_changed
			):
				member.health_changed.connect(
					squad_camera_ui._on_member_health_changed
				)

		squad_camera_ui.refresh_hp_displays()
	else:
		push_error("GUI: SquadCameraUI not found")

	# --------------------------------------------------
	# MAP GEOMETRY
	# --------------------------------------------------

	create_minimap(logic_map)
