
extends Node
class_name Game


@export var level_scene: PackedScene = preload("res://levels/test_1.tscn")

var current_level: Level


func _enter_tree() -> void:
	_load_level()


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

	if movement_system == null:
		push_error("Game: MovementSystem not found in level")
		level_instance.free()
		return

	if squad_controller == null:
		push_error("Game: SquadController not found in level")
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

	# Добавляем уровень только после настройки всех зависимостей.
	add_child(level_instance)

	current_level = level_instance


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


func _ready() -> void:
	get_tree().paused = true
