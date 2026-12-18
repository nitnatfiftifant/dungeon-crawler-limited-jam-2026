
class_name GridActor
extends Node3D

signal movement_finished
signal health_changed(current_health: float, max_health: float)
signal died(actor: GridActor)

## Направления взгляда в клетках: 0 - вперёд (-Z), 1 - влево, 2 - назад, 3 - вправо.
## GridMap уровня не должен быть повёрнут.
const FACING_CELLS: Array[Vector3i] = [
	Vector3i(0, 0, -1),
	Vector3i(-1, 0, 0),
	Vector3i(0, 0, 1),
	Vector3i(1, 0, 0),
]

enum AttackType {
	PROJECTILE,
	MELEE,
}

@export_group("Боевая система")

@export var attack_type: AttackType = AttackType.PROJECTILE

## Задержка до нанесения ближнего урона.
@export_range(0.0, 2.0, 0.01) var melee_hit_delay := 0.12

## Урон, наносимый одной атакой.
@export_range(1, 10) var attack_damage: int = 1

## Максимальная дистанция атаки в клетках.
@export var attack_range_cells: int = 1

## Количество игровых тиков между атаками.
@export var attack_cooldown_ticks: int = 5

## Задержка между началом атаки и появлением снаряда в секундах.
@export var projectile_spawn_delay := 0.15

## Сцена снаряда, используемого для атаки.
@export var projectile_scene: PackedScene

## Точка появления снаряда.
@export var muzzle: Marker3D
@export var model : Node3D

## Текущее оставшееся время перезарядки в игровых тиках.
var attack_cooldown_remaining := 0

## Сколько тиков персонаж ещё занят шагом или поворотом.
var action_cooldown_remaining := 0

## Логическое направление взгляда (индекс в FACING_CELLS).
var facing := 0

@export_group("Здоровье")

## Максимальное количество очков здоровья.
@export_range(1, 10) var max_health: int = 10

## Текущее количество очков здоровья.
var current_health: int


@export_group("Визуализация движения")

## Продолжительность визуальной анимации перемещения между клетками.
@export_range(0.01, 5.0, 0.01) var travel_time := 0.3

## Продолжительность визуальной анимации поворота.
@export_range(0.01, 5.0, 0.01) var turn_time := 0.2


@export_group("Визуальные эффекты")

## Шейдер, используемый для отображения получения урона.
@export var damage_shader: Shader

## Слой визуальной модели, исключаемый из камеры самого персонажа.
@export_range(1, 20) var camera_layer: int = 2


@onready var anim_camera: AnimationPlayer = get_node_or_null(
	"AnimationPlayerCamera"
) as AnimationPlayer
@onready var anim_model: AnimationPlayer = find_model_animator()


var movement_system: MovementSystem
var simulation_manager: SimulationManager

## Эти флаги описывают только состояние визуальных анимаций.
## Они не должны использоваться для блокировки игровых действий.
var is_moving := false
var is_turning := false

var movement_tween: Tween
var rotation_tween: Tween

var death_processed := false

var damage_material: ShaderMaterial
var damage_tween: Tween

var is_attacking := false

## Возвращает true, если персонаж жив.
var is_alive: bool:
	get:
		return current_health > 0


func _enter_tree() -> void:
	add_to_group("grid_actors")


func _ready() -> void:
	if movement_system == null:
		movement_system = (
			get_tree().get_first_node_in_group("movement_system")
			as MovementSystem
		)

	if simulation_manager == null:
		simulation_manager = (
			get_tree().get_first_node_in_group("simulation_manager")
			as SimulationManager
		)

	facing = posmod(roundi(global_rotation.y / (PI / 2.0)), 4)
	global_rotation.y = facing * PI / 2.0

	current_health = max_health

	if simulation_manager:
		simulation_manager.pause_changed.connect(
			_on_simulation_pause_changed
		)

	setup_damage_overlay()
	play_idle()
	setup_camera_culling()

func _on_simulation_pause_changed(is_paused: bool) -> void:
	if movement_tween and movement_tween.is_valid():
		if is_paused:
			movement_tween.pause()
		else:
			movement_tween.play()

	if rotation_tween and rotation_tween.is_valid():
		if is_paused:
			rotation_tween.pause()
		else:
			rotation_tween.play()
	
	var anim_speed := 0.0 if is_paused else 1.0

	if anim_camera:
		anim_camera.speed_scale = anim_speed

	if anim_model:
		anim_model.speed_scale = anim_speed

# --------------------------------------------------
# VISUAL SETUP
# --------------------------------------------------

func setup_camera_culling() -> void:
	var camera := get_node_or_null("Head/SubViewport/Camera3D") as Camera3D

	if camera == null or model == null:
		return

	set_visual_layer_recursive(model, camera_layer)

	camera.cull_mask = 0xFFFFFFFF
	camera.set_cull_mask_value(camera_layer, false)


func set_visual_layer_recursive(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = 1 << (layer - 1)

	for child in node.get_children():
		set_visual_layer_recursive(child, layer)


func setup_damage_overlay() -> void:
	if damage_shader == null:
		push_warning(name + ": Damage shader not assigned")
		return

	damage_material = ShaderMaterial.new()
	damage_material.shader = damage_shader

	var meshes := find_children(
		"*",
		"MeshInstance3D",
		true,
		false
	)

	for node in meshes:
		var mesh := node as MeshInstance3D
		mesh.material_overlay = damage_material


func play_damage_flash() -> void:
	if damage_material == null:
		return

	if damage_tween and damage_tween.is_running():
		damage_tween.kill()

	damage_material.set_shader_parameter(
		"flash_color",
		Color(1.0, 0.025, 0.015, 1.0)
	)

	damage_material.set_shader_parameter("flash_amount", 1.0)

	damage_tween = create_tween()
	damage_tween.tween_property(
		damage_material,
		"shader_parameter/flash_amount",
		0.0,
		0.16
	).set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)


func play_death_flash() -> void:
	if damage_material == null:
		return

	if damage_tween and damage_tween.is_running():
		damage_tween.kill()

	damage_material.set_shader_parameter(
		"flash_color",
		Color(1.0, 0.9, 0.7, 1.0)
	)

	damage_material.set_shader_parameter("flash_amount", 1.0)

	damage_tween = create_tween()
	damage_tween.tween_property(
		damage_material,
		"shader_parameter/flash_amount",
		0.0,
		0.22
	).set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)


func find_model_animator() -> AnimationPlayer:
	if model == null:
		return null

	var player := model.find_child(
		"AnimationPlayer",
		true,
		false
	) as AnimationPlayer

	if player == null:
		push_warning(name + ": Model AnimationPlayer not found")
		
	return player


# --------------------------------------------------
# MOVEMENT
# --------------------------------------------------

## Занят ли персонаж предыдущим шагом или поворотом.
func is_busy() -> bool:
	return (
		action_cooldown_remaining > 0
		or is_moving
		or is_turning
		or is_attacking
	)


## Блокирует следующий шаг/поворот на время анимации (в тиках симуляции).
func start_action(duration: float) -> void:
	if simulation_manager == null:
		return

	action_cooldown_remaining = maxi(
		1,
		roundi(duration * simulation_manager.tick_rate)
	)


## Запрашивает шаг вперёд (Vector3.FORWARD) или назад (Vector3.BACK).
func request_step(local_direction: Vector3) -> void:
	if movement_system == null or not is_alive:
		return

	movement_system.try_step(self, local_direction)


## Запрашивает логическое перемещение к клетке.
func request_move_to_cell(target_cell: Vector3i) -> bool:
	if movement_system == null or not is_alive:
		return false

	return movement_system.try_move_to_cell(self, target_cell)


## Поворот на 90 градусов: положительный угол - влево.
func request_turn(angle: float) -> void:
	if not is_alive or is_busy():
		return

	set_facing(facing + roundi(angle / (PI / 2.0)))
	start_action(turn_time)


## Поворачивает персонажа в сторону заданного направления в мире.
func face_direction(direction: Vector3) -> void:
	if direction.is_zero_approx() or not is_alive or is_busy():
		return

	var new_facing := facing_from(direction)

	if new_facing == facing:
		return

	set_facing(new_facing)
	start_action(turn_time)


## Ближайшее из четырёх направлений для вектора.
func facing_from(direction: Vector3) -> int:
	if absf(direction.x) > absf(direction.z):
		return 1 if direction.x < 0.0 else 3

	return 0 if direction.z < 0.0 else 2


func get_forward_cell() -> Vector3i:
	return FACING_CELLS[facing]


## Меняет логическое направление сразу, анимация догоняет.
func set_facing(value: int) -> void:
	facing = posmod(value, 4)

	if rotation_tween and rotation_tween.is_valid():
		rotation_tween.kill()

	var difference := wrapf(
		facing * PI / 2.0 - global_rotation.y,
		-PI,
		PI
	)

	if is_zero_approx(difference):
		is_turning = false
		return

	is_turning = true

	var new_tween := create_tween()
	rotation_tween = new_tween

	new_tween.tween_property(
		self,
		"global_rotation:y",
		global_rotation.y + difference,
		turn_time
	)

	new_tween.finished.connect(func():
		if rotation_tween == new_tween:
			is_turning = false
	)


## Запускает или заменяет визуальную анимацию перемещения.
func move_to(target_position: Vector3) -> void:
	if movement_tween and movement_tween.is_running():
		movement_tween.kill()

	is_moving = true
	update_model_animation()

	var new_tween := create_tween()
	movement_tween = new_tween

	new_tween.set_trans(Tween.TRANS_LINEAR)
	new_tween.set_ease(Tween.EASE_IN_OUT)

	new_tween.tween_property(
		self,
		"global_position",
		target_position,
		travel_time
	)

	new_tween.finished.connect(func():
		if movement_tween == new_tween:
			is_moving = false
			update_model_animation()
			movement_finished.emit()
	)


# --------------------------------------------------
# HEALTH
# --------------------------------------------------

func take_damage(amount: float, _source: GridActor = null) -> void:
	if not is_alive or death_processed:
		return

	current_health = maxi(current_health - roundi(amount), 0)

	health_changed.emit(current_health, max_health)
	play_damage_flash()

	if current_health <= 0:
		die()


func heal(amount: float) -> void:
	if not is_alive:
		return

	current_health = mini(
		current_health + roundi(amount),
		max_health
	)

	health_changed.emit(current_health, max_health)


func disable_camera() -> void:
	var camera := get_node_or_null(
		"Head/SubViewport/Camera3D"
	) as Camera3D

	if camera:
		camera.current = false

	var viewport := get_node_or_null(
		"Head/SubViewport"
	) as SubViewport

	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func die() -> void:
	if death_processed:
		return

	death_processed = true
	current_health = 0

	if movement_tween and movement_tween.is_running():
		movement_tween.kill()

	if rotation_tween and rotation_tween.is_running():
		rotation_tween.kill()

	is_moving = false
	is_turning = false
	is_attacking = false

	if anim_model:
		anim_model.stop()

	health_changed.emit(current_health, max_health)

	if movement_system:
		movement_system.unregister_actor(self)

	play_death_flash()

	died.emit(self)

	await get_tree().create_timer(0.22).timeout

	disable_camera()
	visible = false

	set_process(false)
	set_physics_process(false)

	_on_death_finished()


## Вызывается после вспышки смерти.
func _on_death_finished() -> void:
	pass


# --------------------------------------------------
# COMBAT
# --------------------------------------------------

## Уменьшает перезарядку оружия и действия на один игровой тик.
func process_combat_tick() -> void:
	if action_cooldown_remaining > 0:
		action_cooldown_remaining -= 1

	if attack_cooldown_remaining > 0:
		attack_cooldown_remaining -= 1


## Возвращает расстояние до цели в клетках.
func get_grid_distance_to(target: GridActor) -> int:
	if not is_instance_valid(target):
		return 2147483647

	var current_cell := movement_system.get_actor_cell(self)
	var target_cell := movement_system.get_actor_cell(target)

	return (
		absi(current_cell.x - target_cell.x)
		+ absi(current_cell.y - target_cell.y)
		+ absi(current_cell.z - target_cell.z)
	)


## Проверяет, находится ли цель непосредственно перед персонажем.
func is_target_in_front(target: GridActor) -> bool:
	if not is_instance_valid(target):
		return false

	var current_cell := movement_system.get_actor_cell(self)
	var target_cell := movement_system.get_actor_cell(target)

	var difference := target_cell - current_cell

	var distance := (
		absi(difference.x)
		+ absi(difference.y)
		+ absi(difference.z)
	)

	if distance == 0:
		return false

	return difference == get_forward_cell() * distance


## Начинает атаку, если персонаж готов стрелять.
func attack(target: GridActor = null) -> bool:
	if is_attacking:
		return false

	if not is_alive or attack_cooldown_remaining > 0:
		return false

	if attack_type == AttackType.PROJECTILE:
		if projectile_scene == null or muzzle == null:
			return false
	else:
		if target == null:
			target = get_melee_target_in_front()

		if not is_valid_melee_target(target):
			return false

	attack_cooldown_remaining = attack_cooldown_ticks
	play_attack_animation()

	if attack_type == AttackType.PROJECTILE:
		spawn_projectile_after_delay()
	else:
		apply_melee_damage_after_delay(target)

	return true

func get_melee_target_in_front() -> GridActor:
	if movement_system == null:
		return null

	var target_cell := (
		movement_system.get_actor_cell(self)
		+ get_forward_cell()
	)

	return movement_system.occupants.get(target_cell) as GridActor


func is_valid_melee_target(target: GridActor) -> bool:
	if not is_instance_valid(target) or not target.is_alive:
		return false

	if movement_system == null:
		return false

	if not is_target_in_front(target):
		return false

	return get_grid_distance_to(target) <= attack_range_cells



func apply_melee_damage_after_delay(target: GridActor) -> void:
	if simulation_manager == null:
		push_error(name + ": SimulationManager not found")
		return

	var delay_ticks := ceili(
		melee_hit_delay * simulation_manager.tick_rate
	)

	for i in range(delay_ticks):
		await simulation_manager.simulation_tick

		if not is_inside_tree() or not is_alive:
			return

	if not is_inside_tree() or not is_alive:
		return

	if not is_valid_melee_target(target):
		return

	print(
		"[MELEE] ", name,
		" hits ", target.name,
		" | Target HP before: ", target.current_health,
		" | Damage: ", attack_damage
	)

	target.take_damage(attack_damage, self)

	print(
		"[MELEE] ", target.name,
		" HP after: ", target.current_health
	)


## Создаёт снаряд после установленной задержки.
func spawn_projectile_after_delay() -> void:
	if simulation_manager == null:
		push_error(name + ": SimulationManager not found")
		return

	var delay_ticks := ceili(
		projectile_spawn_delay * simulation_manager.tick_rate
	)

	for i in range(delay_ticks):
		await simulation_manager.simulation_tick

		if not is_inside_tree() or not is_alive:
			return

	if not is_inside_tree() or not is_alive:
		return

	var projectile := projectile_scene.instantiate() as Projectile

	if projectile == null:
		return

	var projectile_parent := get_parent()

	if projectile_parent == null:
		projectile_parent = get_tree().current_scene

	projectile_parent.add_child(projectile)

	var origin := movement_system.cell_to_world(
		movement_system.get_actor_cell(self)
	)

	projectile.launch(
		origin,
		Vector3(get_forward_cell()),
		self,
		muzzle
	)


func perform_opening_melee_strike(target: GridActor) -> bool:
	if attack_type != AttackType.MELEE:
		return false

	if not is_alive or is_attacking:
		return false

	if not is_instance_valid(target) or not target.is_alive:
		return false

	if movement_system == null:
		return false

	# Только противник в соседней клетке прямо перед кошкой.
	if get_grid_distance_to(target) != 1:
		return false

	if not is_target_in_front(target):
		return false

	# Первый удар не зависит от обычной перезарядки.
	attack_cooldown_remaining = attack_cooldown_ticks

	play_attack_animation()
	print(
	"[MELEE] ", name,
	" starts opening strike against ", target.name,
	" | Damage: ", attack_damage
	)
	await apply_melee_damage_after_delay(target)

	return true

## Проверяет возможность атаки цели и запускает её.
func try_attack(target: GridActor) -> bool:
	if not is_instance_valid(target) or not target.is_alive:
		return false

	if not is_target_in_front(target):
		return false

	if attack_type == AttackType.MELEE:
		if not is_valid_melee_target(target):
			return false

	return attack(target)


# --------------------------------------------------
# ANIMATIONS
# --------------------------------------------------


func update_model_animation() -> void:
	if anim_model == null or is_attacking:
		return

	if is_moving:
		play_walk()
	else:
		play_idle()


func play_idle() -> void:
	if anim_model == null:
		return

	if anim_model.has_animation("Idle"):
		if anim_model.current_animation != "Idle":
			anim_model.play("Idle")


func play_walk() -> void:
	if anim_model == null:
		return

	if anim_model.has_animation("Walk"):
		var animation := anim_model.get_animation("Walk")
		anim_model.speed_scale = animation.length / travel_time

		if anim_model.current_animation != "Walk":
			anim_model.play("Walk")


func play_attack_animation() -> void:
	if anim_model == null:
		push_warning(name + ": AnimationPlayer not found")
		return

	if not anim_model.has_animation("Attack"):
		push_warning(
			name + ": Attack animation not found. Available animations: "
			+ str(anim_model.get_animation_list())
		)
		return

	is_attacking = true
	anim_model.play("Attack")

	await anim_model.animation_finished

	if not is_inside_tree():
		return

	is_attacking = false
	update_model_animation()
