
class_name AIController
extends Node


var is_interrupted := false
var waiting_for_order_step := false

@export_group("Detection")
@export var detection_range_cells: int = 4

@export_group("Targeting")

@export_range(1, 30) var lost_sight_grace_ticks := 5

var lost_sight_ticks := 0

var combat_target: Enemy

var member: SquadMember
var squad_controller: SquadController
var simulation_manager: SimulationManager


func _ready() -> void:
	member = get_parent() as SquadMember

	squad_controller = (
		get_tree().get_first_node_in_group("squad_controller")
		as SquadController
	)

	simulation_manager = (
		get_tree().get_first_node_in_group("simulation_manager")
		as SimulationManager
	)

	if member:
		member.movement_finished.connect(_on_movement_finished)

	if simulation_manager:
		simulation_manager.simulation_tick.connect(_on_simulation_tick)

func has_clear_shot(target: Enemy) -> bool:
	if not is_instance_valid(target):
		return false

	var movement_system := member.movement_system
	if movement_system == null:
		return false

	var start_cell := movement_system.get_actor_cell(member)
	var target_cell := movement_system.get_actor_cell(target)

	var delta := target_cell - start_cell
	var steps := maxi(abs(delta.x), abs(delta.z))

	if steps <= 1:
		return true

	for i in range(1, steps):
		var t := float(i) / float(steps)

		var cell := Vector3i(
			roundi(lerpf(start_cell.x, target_cell.x, t)),
			start_cell.y,
			roundi(lerpf(start_cell.z, target_cell.z, t))
		)

		if not movement_system.nav_grid_map.get_used_cells().has(cell):
			return false

		var actor := movement_system.occupants.get(cell) as GridActor

		if actor != null and actor != member and actor != target:
			if actor.is_alive:
				return false

	return true

func can_see_enemy(enemy: Enemy) -> bool:
	if not is_instance_valid(enemy) or not enemy.is_alive:
		return false

	if member.get_grid_distance_to(enemy) > detection_range_cells:
		return false

	return has_clear_shot(enemy)

func update_combat() -> void:
	if is_instance_valid(combat_target):
		if not combat_target.is_alive:
			combat_target = null
			lost_sight_ticks = 0

		elif can_see_enemy(combat_target):
			lost_sight_ticks = 0
			return

		else:
			lost_sight_ticks += 1

			if lost_sight_ticks < lost_sight_grace_ticks:
				return

			combat_target = null
			lost_sight_ticks = 0

	combat_target = find_nearest_enemy()

	if combat_target:
		is_interrupted = true


func find_nearest_enemy() -> Enemy:
	var nearest: Enemy = null
	var shortest_distance := 2147483647

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy

		if enemy == null or not enemy.is_alive:
			continue

		var distance := member.get_grid_distance_to(enemy)

		if distance > detection_range_cells:
			continue

		# Проверяем видимость ДО выбора цели.
		if not can_see_enemy(enemy):
			continue

		if distance < shortest_distance:
			shortest_distance = distance
			nearest = enemy

	return nearest

func _on_simulation_tick(_tick: int) -> void:
	if member == null or squad_controller == null:
		return

	member.process_combat_tick()

	if member.is_player_controlled:
		return

	# Не меняем цель, пока выполняется поворот.
	if member.is_turning:
		return

	update_combat()

	if is_instance_valid(combat_target):
		if member.is_moving:
			return

		if member.is_target_in_front(combat_target):
			if has_clear_shot(combat_target):
				member.try_attack(combat_target)
		else:
			member.face_direction(
				combat_target.global_position - member.global_position
			)

		return

	if member.is_moving:
		return

	execute_order()


func execute_order() -> void:
	var order := squad_controller.get_order(member)

	if order.is_empty():
		return

	match order.get("type", ""):
		"move":
			execute_move_order(order)

		"hold":
			pass


func execute_move_order(order: Dictionary) -> void:
	var route: Array = order.get("route", [])
	var route_index: int = order.get("route_index", 0)

	if route_index >= route.size():
		return

	var target_cell: Vector3i = route[route_index]

	if member.request_move_to_cell(target_cell):
		waiting_for_order_step = true


func _on_movement_finished() -> void:
	if not waiting_for_order_step:
		return

	waiting_for_order_step = false

	var order := squad_controller.get_order(member)

	if order.get("type", "") == "move":
		squad_controller.advance_route(member)


func interrupt_for_combat() -> void:
	is_interrupted = true


func resume_orders() -> void:
	is_interrupted = false
