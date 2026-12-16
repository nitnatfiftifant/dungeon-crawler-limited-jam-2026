extends Node
class_name Game


@export var level_scene: PackedScene

var current_level: Level


func _enter_tree() -> void:
	_load_level()


func _ready() -> void:
	get_tree().paused = true


func _load_level() -> void:
	var gui := get_node_or_null(
		"SubViewportContainer/SubViewport/GUI"
	) as GUI

	var simulation_manager := get_node_or_null(
		"SimulationManager"
	) as SimulationManager

	if level_scene == null:
		push_error("Game: Level scene is not assigned")
		return

	if gui == null:
		push_error("Game: GUI not found")
		return

	if simulation_manager == null:
		push_error("Game: SimulationManager not found")
		return

	var level_instance := level_scene.instantiate() as Level

	if level_instance == null:
		push_error("Game: Scene root must inherit Level")
		return

	level_instance.name = "Level"
	level_instance.gui = gui

	var movement_system := level_instance.get_node_or_null(
		"Systems/MovementSystem"
	) as MovementSystem

	var squad_controller := level_instance.get_node_or_null(
		"Controllers/SquadController"
	) as SquadController

	var player_controller := level_instance.get_node_or_null(
		"Controllers/PlayerController"
	) as PlayerController

	if movement_system == null:
		push_error("Game: MovementSystem not found in level")
		level_instance.free()
		return

	if squad_controller == null:
		push_error("Game: SquadController not found in level")
		level_instance.free()
		return

	if player_controller == null:
		push_error("Game: PlayerController not found in level")
		level_instance.free()
		return

	squad_controller.movement_system = movement_system

	var enemy_container := level_instance.get_node_or_null(
		"Enemies"
	) as Node3D

	if enemy_container == null:
		enemy_container = level_instance

	var member_index: Array[int] = [0]

	_inject_level_dependencies(
		level_instance,
		movement_system,
		squad_controller,
		simulation_manager,
		enemy_container,
		member_index
	)

	_inject_gui_dependencies(
		gui,
		movement_system,
		squad_controller,
		player_controller
	)

	add_child(level_instance)
	current_level = level_instance
	call_deferred("_initialize_loaded_level_ui")



func _inject_gui_dependencies(
	gui: GUI,
	movement_system: MovementSystem,
	squad_controller: SquadController,
	player_controller: PlayerController
) -> void:
	var nav_grid := movement_system.nav_grid_map

	# GUI
	gui.squad_controller = squad_controller

	# Камеры отряда
	var squad_camera_ui := gui.get_node_or_null(
		"SquadCameraUI"
	) as SquadCameraUI

	if squad_camera_ui:
		squad_camera_ui.squad_controller = squad_controller
		squad_camera_ui.player_controller = player_controller
	else:
		push_error("Game: SquadCameraUI not found")

	# Обычная миникарта
	var minimap := gui.get_node_or_null(
		"PanelContainer2/NinePatchRect/MiniMapSubViewportContainer"
	) as MiniMap

	if minimap:
		minimap.nav_grid = nav_grid
		minimap.squad_controller = squad_controller
	else:
		push_error("Game: MiniMap not found")

	# Тактическая карта
	var tactical_map := gui.get_node_or_null(
		"PanelContainer/TacticalPanel/HBoxContainer/NinePatchRect2/TacticalMapSubViewportContainer"
	) as TacticalMap

	if tactical_map:
		tactical_map.nav_grid = nav_grid
		tactical_map.squad_controller = squad_controller
	else:
		push_error("Game: TacticalMap not found")

	# Контроллер тактического интерфейса
	var tactical_controller := gui.get_node_or_null(
		"PanelContainer/TacticalPanel/TacticalController"
	) as TacticalController

	if tactical_controller:
		tactical_controller.squad_controller = squad_controller
		tactical_controller.player_controller = player_controller
		tactical_controller.tactical_map = tactical_map
	else:
		push_error("Game: TacticalController not found")



func _inject_level_dependencies(
	root: Node,
	movement_system: MovementSystem,
	squad_controller: SquadController,
	simulation_manager: SimulationManager,
	enemy_container: Node3D,
	member_index: Array[int]
) -> void:
	for child in root.get_children():

		if child is GridActor:
			var actor := child as GridActor

			actor.movement_system = movement_system
			actor.simulation_manager = simulation_manager

			if actor is Enemy:
				(actor as Enemy).squad_controller = squad_controller

			if actor is SquadMember:
				actor.camera_layer = member_index[0] + 2
				member_index[0] += 1

		elif child is EnemySpawner:
			var spawner := child as EnemySpawner

			spawner.movement_system = movement_system
			spawner.squad_controller = squad_controller
			spawner.simulation_manager = simulation_manager
			spawner.spawn_parent = enemy_container

		_inject_level_dependencies(
			child,
			movement_system,
			squad_controller,
			simulation_manager,
			enemy_container,
			member_index
		)


func _initialize_loaded_level_ui() -> void:
	if not is_instance_valid(current_level):
		return

	var gui := get_node_or_null(
		"SubViewportContainer/SubViewport/GUI"
	) as GUI

	var movement_system := current_level.get_node_or_null(
		"Systems/MovementSystem"
	) as MovementSystem

	var squad_controller := current_level.get_node_or_null(
		"Controllers/SquadController"
	) as SquadController

	var player_controller := current_level.get_node_or_null(
		"Controllers/PlayerController"
	) as PlayerController

	if gui == null:
		push_error("Game: GUI not found during UI initialization")
		return

	if movement_system == null or squad_controller == null:
		push_error("Game: Level dependencies are missing")
		return

	if player_controller == null:
		push_error("Game: PlayerController is missing")
		return

	_inject_gui_dependencies(
		gui,
		movement_system,
		squad_controller,
		player_controller
	)

	gui.initialize_level_ui(
		movement_system.nav_grid_map,
		squad_controller,
		player_controller
	)
