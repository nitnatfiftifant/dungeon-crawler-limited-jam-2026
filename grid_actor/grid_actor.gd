
class_name GridActor
extends Node3D

signal movement_finished
signal health_changed(current_health: float, max_health: float)
signal died(actor: GridActor)


@export_group("Боевая система")

## Урон, наносимый одной атакой.
@export var attack_damage: int = 30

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

## Текущее оставшееся время перезарядки в игровых тиках.
var attack_cooldown_remaining := 0

var rotation_target_angle := 0.0

@export_group("Здоровье")

## Максимальное количество очков здоровья.
@export_range(1, 1000) var max_health: int = 100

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


@onready var anim_camera: AnimationPlayer = $AnimationPlayerCamera
@onready var anim_model: AnimationPlayer = find_model_animator()


var movement_system: MovementSystem

## Эти флаги описывают только состояние визуальных анимаций.
## Они не должны использоваться для блокировки игровых действий.
var is_moving := false
var is_turning := false

var movement_tween: Tween
var rotation_tween: Tween

var death_processed := false

var damage_material: ShaderMaterial
var damage_tween: Tween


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
		if movement_system:
			print("Найдено!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!")
	
	current_health = max_health

	var simulation_manager := (
		get_tree().get_first_node_in_group("simulation_manager")
		as SimulationManager
	)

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

# --------------------------------------------------
# VISUAL SETUP
# --------------------------------------------------

func setup_camera_culling() -> void:
	var camera := get_node_or_null("Head/SubViewport/Camera3D") as Camera3D
	var model := get_node_or_null("Head/girl1") as Node3D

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

	print(name, " damage overlay meshes: ", meshes.size())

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
	var viewport := get_node_or_null("Head")

	if viewport == null:
		push_warning(name + ": SubViewport not found")
		return null

	var player := viewport.find_child(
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

## Запрашивает логический шаг. Состояние Tween не блокирует запрос.
func request_step(local_direction: Vector3) -> void:
	print(name, " REQUEST STEP: ", local_direction)

	if movement_system == null or not is_alive:
		return

	movement_system.try_step(self, local_direction)


## Запрашивает логическое перемещение к клетке.
func request_move_to_cell(target_cell: Vector3i) -> bool:
	if movement_system == null or not is_alive:
		return false

	return movement_system.try_move_to_cell(self, target_cell)


## Запускает только визуальную анимацию поворота.
func request_turn(angle: float) -> void:
	if not is_alive:
		return

	animate_rotation_to(global_rotation.y + angle)


## Поворачивает персонажа в сторону заданного направления.
func face_direction(direction: Vector3) -> void:
	if direction.is_zero_approx() or movement_system == null:
		return

	var grid_direction := (
		movement_system.nav_grid_map.global_transform.basis.inverse()
		* direction
	)

	var target_direction: Vector3

	if absf(grid_direction.x) > absf(grid_direction.z):
		target_direction = Vector3(signf(grid_direction.x), 0.0, 0.0)
	else:
		target_direction = Vector3(0.0, 0.0, signf(grid_direction.z))

	var world_direction := (
		movement_system.nav_grid_map.global_transform.basis
		* target_direction
	).normalized()

	var target_angle := atan2(-world_direction.x, -world_direction.z)

	var angle_difference := wrapf(
		target_angle - global_rotation.y,
		-PI,
		PI
	)

	if is_zero_approx(angle_difference):
		return

	animate_rotation_to(global_rotation.y + angle_difference)


## Запускает или заменяет визуальную анимацию поворота.
func animate_rotation_to(target_angle: float) -> void:
	# Если уже поворачиваемся практически к тому же углу,
	# не перезапускаем Tween.
	if rotation_tween and rotation_tween.is_running():
		var difference := wrapf(
			target_angle - rotation_target_angle,
			-PI,
			PI
		)

		if absf(difference) < 0.01:
			return

		rotation_tween.kill()

	rotation_target_angle = target_angle
	is_turning = true

	var new_tween := create_tween()
	rotation_tween = new_tween

	new_tween.set_trans(Tween.TRANS_LINEAR)
	new_tween.set_ease(Tween.EASE_IN_OUT)

	new_tween.tween_property(
		self,
		"global_rotation:y",
		target_angle,
		turn_time
	)

	new_tween.finished.connect(func():
		if rotation_tween == new_tween:
			is_turning = false
	)


## Запускает визуальный поворот и перемещение независимо друг от друга.
func move_to_with_rotation(
	target_position: Vector3,
	direction: Vector3
) -> void:
	if direction.is_zero_approx():
		move_to(target_position)
		return

	var target_angle := atan2(
		-direction.x,
		-direction.z
	)

	var angle_difference := wrapf(
		target_angle - global_rotation.y,
		-PI,
		PI
	)

	animate_rotation_to(global_rotation.y + angle_difference)
	move_to(target_position)


## Запускает или заменяет визуальную анимацию перемещения.
func move_to(target_position: Vector3) -> void:
	if movement_tween and movement_tween.is_running():
		movement_tween.kill()

	is_moving = true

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
			movement_finished.emit()
	)


# --------------------------------------------------
# HEALTH
# --------------------------------------------------

func take_damage(amount: float, source: GridActor = null) -> void:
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

	print(name, " died")


# --------------------------------------------------
# COMBAT
# --------------------------------------------------

## Уменьшает оставшуюся перезарядку на один игровой тик.
func process_combat_tick() -> void:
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

	var forward := -global_transform.basis.z

	var grid_forward := (
		movement_system.nav_grid_map.global_transform.basis.inverse()
		* forward
	).normalized()

	var forward_cell := Vector3i(
		roundi(grid_forward.x),
		roundi(grid_forward.y),
		roundi(grid_forward.z)
	)

	var distance := (
		absi(difference.x)
		+ absi(difference.y)
		+ absi(difference.z)
	)

	if distance == 0:
		return false

	return difference == forward_cell * distance


## Начинает атаку, если персонаж готов стрелять.
func attack() -> bool:
	if not is_alive or attack_cooldown_remaining > 0:
		return false

	if projectile_scene == null or muzzle == null:
		return false

	attack_cooldown_remaining = attack_cooldown_ticks

	play_shoot()
	spawn_projectile_after_delay()

	return true


## Создаёт снаряд после установленной задержки.
func spawn_projectile_after_delay() -> void:
	var simulation_manager := (
		get_tree().get_first_node_in_group("simulation_manager")
		as SimulationManager
	)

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

	get_tree().current_scene.add_child(projectile)

	var direction := -global_transform.basis.z

	projectile.launch(
		global_position,
		direction,
		self,
		muzzle
	)


## Проверяет возможность атаки цели и запускает её.
func try_attack(target: GridActor) -> bool:
	if not is_instance_valid(target) or not target.is_alive:
		return false

	if not is_target_in_front(target):
		return false

	return attack()


# --------------------------------------------------
# ANIMATIONS
# --------------------------------------------------

func play_idle() -> void:
	if anim_model and anim_model.has_animation("Idle"):
		anim_model.play("Idle")


func play_shoot() -> void:
	if anim_model == null:
		return

	if not anim_model.has_animation("Shoot"):
		return

	anim_model.play("Shoot")
	await anim_model.animation_finished

	if is_inside_tree():
		play_idle()
