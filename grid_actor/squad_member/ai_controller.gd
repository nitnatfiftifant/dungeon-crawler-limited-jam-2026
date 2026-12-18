class_name AIController
extends Node


@export_group("Detection")
@export var detection_range_cells: int = 4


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

	if simulation_manager:
		simulation_manager.simulation_tick.connect(_on_simulation_tick)


func _on_simulation_tick(_tick: int) -> void:
	if member == null or squad_controller == null:
		return

	# Перезарядка идёт и у бойца под управлением игрока.
	member.process_combat_tick()

	if not member.is_alive or member.is_player_controlled:
		return

	if member.is_busy():
		return

	var enemy := find_nearest_enemy()

	# Есть враг на линии огня: бой важнее приказа.
	if enemy:
		if member.is_target_in_front(enemy):
			if member.attack_type != GridActor.AttackType.MELEE:
				member.try_attack(enemy)
		else:
			member.face_direction(
				enemy.global_position - member.global_position
			)

		return

	execute_order()


## Ближайший враг, по которому можно выстрелить по прямой.
func find_nearest_enemy() -> Enemy:
	var nearest: Enemy = null
	var shortest_distance := 2147483647

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy

		if enemy == null or not can_see_enemy(enemy):
			continue

		var distance := member.get_grid_distance_to(enemy)

		if distance < shortest_distance:
			shortest_distance = distance
			nearest = enemy

	return nearest


func can_see_enemy(enemy: Enemy) -> bool:
	if not is_instance_valid(enemy) or not enemy.is_alive:
		return false

	if member.get_grid_distance_to(enemy) > detection_range_cells:
		return false

	return has_clear_shot(enemy)


## Цель на одной линии по X или Z, между нами только свободные клетки.
func has_clear_shot(target: Enemy) -> bool:
	var movement_system := member.movement_system

	if movement_system == null:
		return false

	var start_cell := movement_system.get_actor_cell(member)
	var delta := movement_system.get_actor_cell(target) - start_cell

	if delta.y != 0 or (delta.x != 0 and delta.z != 0):
		return false

	var step := delta.sign()

	for i in range(1, maxi(absi(delta.x), absi(delta.z))):
		var cell := start_cell + step * i

		if not movement_system.is_walkable(cell):
			return false

		if movement_system.is_occupied(cell):
			return false

	return true


func execute_order() -> void:
	var order := squad_controller.get_order(member)

	if order.get("type", "") != "move":
		return

	var movement_system := member.movement_system

	if movement_system == null:
		return

	var current_cell := movement_system.get_actor_cell(member)

	var route: Array[Vector3i] = order.get("route", [])
	var route_index: int = order.get("route_index", 0)

	# Пропускаем клетки, на которых боец уже находится.
	while route_index < route.size() and route[route_index] == current_cell:
		squad_controller.advance_route(member)

		order = squad_controller.get_order(member)

		if order.is_empty():
			return

		route = order.get("route", [])
		route_index = order.get("route_index", 0)

	if route_index >= route.size():
		squad_controller.clear_order(member)
		return

	var next_cell := route[route_index]
	var offset := next_cell - current_cell

	# Проверяем, что следующая клетка действительно соседняя.
	if (
		absi(offset.x)
		+ absi(offset.y)
		+ absi(offset.z)
	) != 1:
		var destination = route.back()

		var new_route := movement_system.find_path(
			current_cell,
			destination
		)

		if new_route.is_empty():
			squad_controller.clear_order(member)
		else:
			squad_controller.assign_route(member, new_route)

		return
	# Определяем направление движения в мировых координатах.
	var move_direction := (
		movement_system.cell_to_world(next_cell)
		- movement_system.cell_to_world(current_cell)
	)

	# Сначала разворачиваем персонажа, потом двигаемся.
	var desired_facing := member.facing_from(move_direction)

	if desired_facing != member.facing:
		member.face_direction(move_direction)
		return

	# Если клетка временно занята, приказ сохраняется.
	# ИИ попробует выполнить его на следующем тике.
	member.request_move_to_cell(next_cell)
