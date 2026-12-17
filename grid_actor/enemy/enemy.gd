extends GridActor
class_name Enemy


## Ссылка на контроллер отряда игрока.
@export var squad_controller: SquadController

@export_group("Мышление ИИ")

## Интервал между решениями ИИ в игровых тиках.
## При частоте 10 тиков в секунду значение 3 означает одно решение каждые 0.3 секунды.
@export_range(1, 100) var think_interval_ticks: int = 3

## Оставшееся количество тиков до следующего решения ИИ.
var think_cooldown_remaining := 0

var is_resolving_attack := false

@export_group("Обнаружение")

## Максимальное расстояние обнаружения бойцов в клетках.
@export var detection_range_cells: int = 6

## Если включено, враг может обнаруживать бойцов только при наличии прямой видимости.
@export var require_visibility_to_acquire_target: bool = true

## Если включено, враг каждый раз заново выбирает ближайшую доступную цель.
@export var retarget_each_tick: bool = false

## Если включено, для проверки видимости используется физический луч.
@export var use_line_of_sight: bool = true

## Слои физики, учитываемые при проверке прямой видимости.
@export_flags_3d_physics var sight_collision_mask: int = 1


@export_group("Угол обзора")

## Угол обзора врага в градусах.
@export_range(30.0, 180.0) var view_angle: float = 120.0


var target: SquadMember


func _ready() -> void:
	super._ready()

	if simulation_manager == null:
		simulation_manager = (
			get_tree().get_first_node_in_group("simulation_manager")
			as SimulationManager
		)

	if squad_controller == null:
		squad_controller = (
			get_tree().get_first_node_in_group("squad_controller")
			as SquadController
		)

	if simulation_manager:
		simulation_manager.simulation_tick.connect(_on_simulation_tick)
	else:
		push_error(name + ": SimulationManager is not assigned")

	if squad_controller == null:
		push_error(name + ": SquadController is not assigned")

	if movement_system:
		movement_system.register_actor(self)
	else:
		push_error(name + ": MovementSystem is not assigned")

	add_to_group("enemies")


func _exit_tree() -> void:
	if movement_system:
		movement_system.unregister_actor(self)


func take_damage(amount: float, _source: GridActor = null) -> void:
	super.take_damage(amount, _source)

	if not is_alive:
		return

	# Получение урона привлекает внимание только тогда,
	# когда у врага ещё нет действующей цели.
	if not is_valid_target():
		if _source is SquadMember and _source.is_alive:
			target = _source


# --------------------------------------------------
# AI
# --------------------------------------------------

func _on_simulation_tick(_tick: int) -> void:
	if not is_alive:
		return

	# Перезарядка оружия продолжает обновляться каждый тик.
	process_combat_tick()

	# Отсчёт интервала между решениями ИИ.
	if think_cooldown_remaining > 0:
		think_cooldown_remaining -= 1

		if think_cooldown_remaining > 0:
			return

	think()

	think_cooldown_remaining = maxi(think_interval_ticks, 1)


## Выполняет одно решение ИИ.
## Не зависит от состояния визуальных Tween или скелетных анимаций.
func think() -> void:
	if retarget_each_tick or not is_valid_target():
		target = find_nearest_target()

	if not is_valid_target():
		return

	var distance := get_grid_distance(target)

	if distance <= attack_range_cells:
		if is_member_in_front(target):
			if attack_cooldown_remaining <= 0:
				attack_target()
		else:
			face_direction(target.global_position - global_position)
	else:
		move_toward_target()


func is_valid_target() -> bool:
	return (
		is_instance_valid(target)
		and target.is_alive
	)


func find_nearest_target() -> SquadMember:
	if squad_controller == null or movement_system == null:
		return null

	var best_target: SquadMember = null
	var best_distance := 2147483647

	var current_cell := movement_system.get_actor_cell(self)

	for member in squad_controller.get_members():
		if not is_instance_valid(member):
			continue

		if not member.is_alive:
			continue

		if require_visibility_to_acquire_target and not can_see_member(member):
			continue

		var target_cell := movement_system.get_actor_cell(member)
		var path := movement_system.find_path(current_cell, target_cell)

		if path.is_empty():
			continue

		var distance := path.size()

		if distance < best_distance:
			best_distance = distance
			best_target = member

	return best_target


func get_grid_distance(member: SquadMember) -> int:
	var current_cell := movement_system.get_actor_cell(self)
	var target_cell := movement_system.get_actor_cell(member)

	return (
		absi(current_cell.x - target_cell.x)
		+ absi(current_cell.y - target_cell.y)
		+ absi(current_cell.z - target_cell.z)
	)


func is_member_in_front(member: SquadMember) -> bool:
	var forward := Vector3(get_forward_cell())
	var to_target := Vector3(
		movement_system.get_actor_cell(member)
		- movement_system.get_actor_cell(self)
	)

	forward.y = 0.0
	to_target.y = 0.0

	if forward.is_zero_approx() or to_target.is_zero_approx():
		return false

	forward = forward.normalized()
	to_target = to_target.normalized()

	var dot := forward.dot(to_target)
	var threshold := cos(deg_to_rad(view_angle * 0.5))

	return dot >= threshold


func can_see_member(member: SquadMember) -> bool:
	if get_grid_distance(member) > detection_range_cells:
		return false

	if not is_member_in_front(member):
		return false

	if not use_line_of_sight:
		return true

	var origin := global_position + Vector3.UP
	var destination := member.global_position + Vector3.UP

	var exclusions: Array[RID] = []

	for node in find_children("*", "CollisionObject3D", true, false):
		var collision_object := node as CollisionObject3D

		if collision_object:
			exclusions.append(collision_object.get_rid())

	var query := PhysicsRayQueryParameters3D.create(
		origin,
		destination,
		sight_collision_mask,
		exclusions
	)

	var result := get_world_3d().direct_space_state.intersect_ray(query)

	if result.is_empty():
		return true

	var collider := result.get("collider") as Node

	if collider == null:
		return false

	return collider == member or member.is_ancestor_of(collider)


# --------------------------------------------------
# ACTIONS
# --------------------------------------------------

func move_toward_target() -> void:
	if not is_valid_target():
		return

	var current_cell := movement_system.get_actor_cell(self)
	var target_cell := movement_system.get_actor_cell(target)

	var path := movement_system.find_path(current_cell, target_cell)

	if path.is_empty():
		return

	request_move_to_cell(path[0])





func attack_target() -> void:
	if is_resolving_attack:
		return

	if not is_valid_target():
		target = null
		return

	is_resolving_attack = true

	var attacked_member := target

	await resolve_attack_sequence(attacked_member)

	# Перезарядка начинается ПОСЛЕ разрешения атаки.
	attack_cooldown_remaining = attack_cooldown_ticks
	is_resolving_attack = false




func resolve_attack_sequence(attacked_member: SquadMember) -> void:
	if not is_instance_valid(attacked_member) or not attacked_member.is_alive:
		return

	if not is_alive:
		return

	var can_counterattack := (
		attacked_member.attack_type == GridActor.AttackType.MELEE
		and attacked_member.get_grid_distance_to(self) == 1
		and attacked_member.is_target_in_front(self)
	)

	print(
		"[COMBAT] ", name,
		" attacks ", attacked_member.name,
		" | Enemy HP: ", current_health,
		" | Target HP: ", attacked_member.current_health,
		" | Counterattack available: ", can_counterattack
	)

	if can_counterattack:
		# Дожидаемся завершения уже запущенной атаки кошки.
		while (
			is_instance_valid(attacked_member)
			and attacked_member.is_alive
			and attacked_member.is_attacking
		):
			await get_tree().process_frame

		if not is_alive:
			return

		if not is_instance_valid(attacked_member) or not attacked_member.is_alive:
			return

		print("[COMBAT] ", attacked_member.name, " performs counterattack")

		var strike_started: bool = (
			await attacked_member.perform_opening_melee_strike(self)
		)

		print(
			"[COMBAT] Counterattack finished: ", strike_started,
			" | Enemy HP: ", current_health,
			" | Target HP: ", attacked_member.current_health
		)

		if not is_alive:
			print("[COMBAT] Enemy died from counterattack")
			return

		if not is_instance_valid(attacked_member) or not attacked_member.is_alive:
			return

		if not strike_started:
			print("[COMBAT] Counterattack failed, enemy hits normally")
			attacked_member.take_damage(attack_damage, self)
			return

	# Обычный ответный удар врага.
	if is_alive and attacked_member.is_alive:
		print(
			"[COMBAT] COUNTERATTACK: ", name,
			" -> ", attacked_member.name,
			" | Damage: ", attack_damage,
			" | Target HP before: ", attacked_member.current_health
		)

		attacked_member.take_damage(attack_damage, self)

		print(
			"[COMBAT] Target HP after: ",
			attacked_member.current_health
		)
	else:
		print("[COMBAT] No enemy counterattack: one side is dead")



func _on_death_finished() -> void:
	queue_free()
