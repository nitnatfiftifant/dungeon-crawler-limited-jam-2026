class_name MovementSystem
extends Node

@export var nav_grid_map: GridMap

# Персонаж -> текущая клетка
var actor_cells: Dictionary = {}

# Клетка -> персонаж
var occupants: Dictionary = {}

var astar := AStar3D.new()
var cell_to_id: Dictionary = {}
var id_to_cell: Dictionary = {}


func _enter_tree() -> void:
	add_to_group("movement_system")


func _ready() -> void:
	assert(nav_grid_map != null, "NavGridMap is not assigned")
	build_navigation()


func build_navigation() -> void:
	astar.clear()
	cell_to_id.clear()
	id_to_cell.clear()

	var cells := nav_grid_map.get_used_cells()

	for i in range(cells.size()):
		var cell: Vector3i = cells[i]

		if not is_walkable(cell):
			continue

		var point_id := i

		astar.add_point(
			point_id,
			Vector3(cell.x, cell.y, cell.z)
		)

		cell_to_id[cell] = point_id
		id_to_cell[point_id] = cell

	var directions := [
		Vector3i.RIGHT,
		Vector3i.LEFT,
		Vector3i.UP,
		Vector3i.DOWN,
		Vector3i(0, 0, 1),
		Vector3i(0, 0, -1)
	]

	for cell in cell_to_id:
		var point_id: int = cell_to_id[cell]

		for direction in directions:
			var neighbor: Vector3i = cell + direction

			if not cell_to_id.has(neighbor):
				continue

			var neighbor_id: int = cell_to_id[neighbor]

			if not astar.are_points_connected(point_id, neighbor_id):
				astar.connect_points(point_id, neighbor_id)


# --------------------------------------------------
# GRID CONVERSION
# --------------------------------------------------

func get_actor_cell(actor: GridActor) -> Vector3i:
	return actor_cells.get(actor, Vector3i.ZERO)


func world_to_cell(position: Vector3) -> Vector3i:
	var local_position := nav_grid_map.to_local(position)

	# Убираем микроскопические погрешности float,
	# которые могут переносить точку через границу клетки.
	local_position.x = snappedf(local_position.x, 0.0001)
	local_position.y = snappedf(local_position.y, 0.0001)
	local_position.z = snappedf(local_position.z, 0.0001)

	return nav_grid_map.local_to_map(local_position)


func cell_to_world(cell: Vector3i) -> Vector3:
	return nav_grid_map.to_global(
		nav_grid_map.map_to_local(cell)
	)

func debug_actor_registration() -> void:
	print("--- MOVEMENT SYSTEM CHECK ---")
	print("MovementSystem ID: ", get_instance_id())
	print("NavGridMap ID: ", nav_grid_map.get_instance_id())

	for actor in actor_cells:
		if not is_instance_valid(actor):
			continue

		var registered_cell: Vector3i = actor_cells[actor]
		var actual_cell := world_to_cell(actor.global_position)

		print(
			actor.name,
			" | registered: ", registered_cell,
			" | recalculated: ", actual_cell,
			" | world: ", actor.global_position,
			" | occupant: ", occupants.get(registered_cell) == actor
		)

# --------------------------------------------------
# ACTOR REGISTRATION
# --------------------------------------------------

func register_actor(actor: GridActor) -> void:
	if actor_cells.has(actor):
		return

	var cell := world_to_cell(actor.global_position)

	print("--- REGISTER ACTOR ---")
	print("Actor: ", actor.name)
	print("World position: ", actor.global_position)
	print("Calculated cell: ", cell)
	print("MovementSystem ID: ", get_instance_id())
	print("NavGridMap ID: ", nav_grid_map.get_instance_id())

	if occupants.has(cell):
		push_warning(
			"MovementSystem: Cell %s is already occupied by %s"
			% [cell, occupants[cell].name]
		)
		return

	actor_cells[actor] = cell
	occupants[cell] = actor

	print("Registered successfully: ", actor.name, " at ", cell)


func unregister_actor(actor: GridActor) -> void:
	if not actor_cells.has(actor):
		return

	var cell: Vector3i = actor_cells[actor]

	if occupants.get(cell) == actor:
		occupants.erase(cell)

	actor_cells.erase(actor)

	print(actor.name, " unregistered at ", cell)


# --------------------------------------------------
# GRID VALIDATION
# --------------------------------------------------

func is_walkable(cell: Vector3i) -> bool:
	return nav_grid_map.get_cell_item(cell) != GridMap.INVALID_CELL_ITEM


func is_occupied(cell: Vector3i) -> bool:
	return occupants.has(cell)


# --------------------------------------------------
# MOVEMENT
# --------------------------------------------------

func try_step(actor: GridActor, local_direction: Vector3) -> bool:
	if not actor_cells.has(actor):
		return false

	if not actor.is_alive:
		return false

	var world_direction := (
		actor.global_transform.basis * local_direction
	).normalized()

	var grid_direction := (
		nav_grid_map.global_transform.basis.inverse() * world_direction
	).normalized()

	var delta := Vector3i(
		roundi(grid_direction.x),
		roundi(grid_direction.y),
		roundi(grid_direction.z)
	)

	var current_cell: Vector3i = actor_cells[actor]
	var target_cell := current_cell + delta

	return try_move_to_cell(actor, target_cell)


func try_move_to_cell(actor: GridActor, target_cell: Vector3i) -> bool:
	if not actor_cells.has(actor):
		return false

	if not actor.is_alive:
		return false

	var current_cell: Vector3i = actor_cells[actor]

	# Разрешаем перемещение только на соседнюю клетку.
	if (
		absi(target_cell.x - current_cell.x)
		+ absi(target_cell.y - current_cell.y)
		+ absi(target_cell.z - current_cell.z)
	) != 1:
		return false

	if not is_walkable(target_cell):
		return false

	if is_occupied(target_cell):
		return false

	# Сохраняем старую логическую позицию для вычисления направления.
	var direction := Vector3(
		target_cell.x - current_cell.x,
		target_cell.y - current_cell.y,
		target_cell.z - current_cell.z
	)

	# Мгновенно обновляем логическое положение.
	occupants.erase(current_cell)
	occupants[target_cell] = actor
	actor_cells[actor] = target_cell

	# Вычисляем мировое направление.
	var world_direction := (
		nav_grid_map.global_transform.basis * direction
	).normalized()

	# Вычисляем направление относительно персонажа.
	var local_direction := (
		actor.global_transform.basis.inverse() * world_direction
	).normalized()

	# Запускаем только визуальное перемещение.
	if local_direction.z > 0.5:
		actor.move_to(cell_to_world(target_cell))
	else:
		actor.move_to_with_rotation(
			cell_to_world(target_cell),
			world_direction
		)

	return true


# --------------------------------------------------
# PATHFINDING
# --------------------------------------------------

func find_path(
	start_cell: Vector3i,
	target_cell: Vector3i
) -> Array[Vector3i]:

	if not cell_to_id.has(start_cell):
		return []

	if not cell_to_id.has(target_cell):
		return []

	var start_id: int = cell_to_id[start_cell]
	var target_id: int = cell_to_id[target_cell]

	var point_path := astar.get_id_path(start_id, target_id)

	var path: Array[Vector3i] = []

	for point_id in point_path:
		var cell: Vector3i = id_to_cell[point_id]

		if cell != start_cell:
			path.append(cell)

	return path
