extends Node3D
class_name EnemySpawner


signal enemy_spawned(enemy: Enemy)
signal spawn_blocked(cell: Vector3i)
signal spawning_finished


enum ActivationMode {
	AUTOMATIC,
	MANUAL
}

enum BlockedCellPolicy {
	WAIT,
	SKIP
}


@export_group("References")

## Сцена противника, которая будет создаваться спавнером.
@export var enemy_scene: PackedScene

## Система перемещения. Если не назначена, спавнер попытается найти её автоматически.
@export var movement_system: MovementSystem

## Узел, в который будут добавляться созданные противники.
## Если не назначен, используется корень текущей сцены.
@export var spawn_parent: Node3D

## Контроллер отряда, необходимый противникам для обнаружения и выбора целей.
## Если не назначен, спавнер попытается найти его автоматически.
@export var squad_controller: SquadController

## Менеджер игровой симуляции, отвечающий за такты ИИ.
## Если не назначен, спавнер попытается найти его автоматически.
@export var simulation_manager: SimulationManager


@export_group("Activation")

## Режим запуска спавнера.
## AUTOMATIC — запуск при старте сцены.
## MANUAL — запуск только через вызов activate().
@export var activation_mode: ActivationMode = ActivationMode.AUTOMATIC

## Задержка перед первой попыткой создания противника, в секундах.
@export var initial_delay: float = 1.0


@export_group("Spawning")

## Максимальное общее количество созданных противников.
## Значение 0 отключает ограничение.
@export_range(0, 1000) var spawn_limit: int = 5

## Максимальное количество одновременно живых противников.
## Учитываются только противники, созданные этим спавнером.
## Значение 0 отключает ограничение.
@export_range(0, 100) var max_alive: int = 3

## Интервал между успешными созданиями противников, в секундах.
@export_range(0.0, 60.0) var spawn_interval: float = 2.0

## Интервал между повторными проверками условий спавна,
## например при достижении лимита одновременно живых противников.
@export_range(0.05, 10.0) var retry_interval: float = 0.5


@export_group("Occupied Cell")

## Поведение спавнера, если его клетка занята или зарезервирована.
## WAIT — ждать освобождения клетки и повторять попытку.
## SKIP — пропустить текущую попытку и подождать обычный интервал.
@export var blocked_cell_policy: BlockedCellPolicy = BlockedCellPolicy.WAIT


var is_active := false
var loop_running := false

var total_spawned := 0
var spawned_enemies: Array[Enemy] = []
var spawn_cooldown_ticks := 0

func _ready() -> void:
	if movement_system == null:
		movement_system = get_tree().get_first_node_in_group(
			"movement_system"
		) as MovementSystem

	if squad_controller == null:
		squad_controller = get_tree().get_first_node_in_group(
			"squad_controller"
		) as SquadController

	if simulation_manager == null:
		simulation_manager = get_tree().get_first_node_in_group(
			"simulation_manager"
		) as SimulationManager

	if movement_system == null:
		push_error(name + ": MovementSystem not found")
		return

	if squad_controller == null:
		push_error(name + ": SquadController not found")
		return

	if simulation_manager == null:
		push_error(name + ": SimulationManager not found")
		return

	if enemy_scene == null:
		push_error(name + ": Enemy scene is not assigned")
		return

	simulation_manager.simulation_tick.connect(_on_simulation_tick)

	if activation_mode == ActivationMode.AUTOMATIC:
		activate()


func activate() -> void:
	if is_active:
		return

	is_active = true
	loop_running = true
	spawn_cooldown_ticks = _seconds_to_ticks(initial_delay)


func deactivate() -> void:
	is_active = false
	loop_running = false


func reset_spawner() -> void:
	deactivate()
	total_spawned = 0
	spawned_enemies.clear()
	spawn_cooldown_ticks = 0


# --------------------------------------------------
# CREATE ENEMY
# --------------------------------------------------

func _spawn_enemy(cell: Vector3i) -> bool:
	var enemy := enemy_scene.instantiate() as Enemy

	if enemy == null:
		push_error(name + ": Enemy scene root must inherit Enemy")
		return false

	# Передаём зависимости до _ready().
	enemy.movement_system = movement_system
	enemy.squad_controller = squad_controller
	enemy.simulation_manager = simulation_manager

	# Выбираем родителя.
	var parent: Node = spawn_parent

	if not is_instance_valid(parent):
		parent = get_tree().current_scene

	if parent == null:
		push_error(name + ": No valid spawn parent or current scene")
		enemy.free()
		return false

	# Позиция в мировых координатах.
	var spawn_transform := global_transform
	spawn_transform.origin = movement_system.cell_to_world(cell)

	# Учитываем трансформ родителя, если он Node3D.
	if parent is Node3D:
		enemy.transform = (
			(parent as Node3D).global_transform.affine_inverse()
			* spawn_transform
		)
	else:
		enemy.global_transform = spawn_transform

	enemy.died.connect(_on_spawned_enemy_died)
	spawned_enemies.append(enemy)

	parent.add_child(enemy)

	total_spawned += 1

	print(name, ": spawned ", enemy.name, " at ", cell)

	enemy_spawned.emit(enemy)
	
	print(
	"SPAWN CHECK | ",
	enemy.name,
	" | position: ", enemy.global_position,
	" | cell: ", movement_system.world_to_cell(enemy.global_position),
	" | group: ", enemy.is_in_group("grid_actors"),
	" | registered: ", movement_system.actor_cells.has(enemy)
)

	return true


# --------------------------------------------------
# TRACKING
# --------------------------------------------------

func _on_spawned_enemy_died(enemy: GridActor) -> void:
	var index := spawned_enemies.find(enemy)

	if index != -1:
		spawned_enemies.remove_at(index)


func _cleanup_spawned_enemies() -> void:
	for i in range(spawned_enemies.size() - 1, -1, -1):
		var enemy := spawned_enemies[i]

		if not is_instance_valid(enemy) or not enemy.is_alive:
			spawned_enemies.remove_at(i)


func _seconds_to_ticks(seconds: float) -> int:
	if simulation_manager == null:
		return 0

	return ceili(
		maxf(seconds, 0.0) * simulation_manager.tick_rate
	)


func _on_simulation_tick(_tick: int) -> void:
	if not is_active:
		return

	if spawn_cooldown_ticks > 0:
		spawn_cooldown_ticks -= 1
		return

	if spawn_limit > 0 and total_spawned >= spawn_limit:
		deactivate()
		spawning_finished.emit()
		return

	_cleanup_spawned_enemies()

	if max_alive > 0 and spawned_enemies.size() >= max_alive:
		spawn_cooldown_ticks = _seconds_to_ticks(retry_interval)
		return

	var cell := movement_system.world_to_cell(global_position)

	if not movement_system.is_walkable(cell):
		push_warning(
			name + ": Spawner is not on a walkable cell: " + str(cell)
		)
		deactivate()
		return

	if movement_system.is_occupied(cell):
		spawn_blocked.emit(cell)

		if blocked_cell_policy == BlockedCellPolicy.WAIT:
			spawn_cooldown_ticks = _seconds_to_ticks(retry_interval)
		else:
			spawn_cooldown_ticks = _seconds_to_ticks(spawn_interval)

		return

	if not _spawn_enemy(cell):
		deactivate()
		return

	spawn_cooldown_ticks = _seconds_to_ticks(spawn_interval)

	if spawn_limit > 0 and total_spawned >= spawn_limit:
		deactivate()
		spawning_finished.emit()
