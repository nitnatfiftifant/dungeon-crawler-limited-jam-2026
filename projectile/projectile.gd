extends Node3D
class_name Projectile

@export var speed := 25.0
@export var max_distance := 30.0

@export_group("Collision")
## Физические слои стен, окружения и персонажей, блокирующие снаряд.
@export_flags_3d_physics var collision_mask: int = 1
@onready var visual: Node3D = $Visual

var direction := Vector3.ZERO
@export var damage := 1
var shooter: GridActor
var movement_system: MovementSystem
var travelled_distance := 0.0
var muzzle: Node3D
var simulation_manager: SimulationManager

func launch(
	origin: Vector3,
	shot_direction: Vector3,
	source: GridActor,
	muzzle_node: Node3D
) -> void:
	global_position = origin
	direction = shot_direction.normalized()
	shooter = source
	damage = source.attack_damage
	movement_system = source.movement_system
	simulation_manager = (
		get_tree().get_first_node_in_group("simulation_manager")
		as SimulationManager
	)
	muzzle = muzzle_node

	if is_instance_valid(visual) and is_instance_valid(muzzle):
		visual.global_position = muzzle.global_position

func _process(_delta: float) -> void:
	if not is_instance_valid(visual):
		return

	visual.global_position = global_position - Vector3(0.0, 0.2, 0.0)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(movement_system):
		push_error("Projectile: MovementSystem is invalid")
		queue_free()
		return

	if not is_instance_valid(simulation_manager):
		push_error("Projectile: SimulationManager is invalid")
		queue_free()
		return

	if simulation_manager.time_scale <= 0.0:
		return

	var step := speed * delta * simulation_manager.time_scale
	var from := global_position
	var to := from + direction * step
	var steps := maxi(1, ceili(step / 0.05))

	var previous_cell := Vector3i(
		2147483647,
		2147483647,
		2147483647
	)

	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / steps)
		var cell := movement_system.world_to_cell(point)

		if cell != previous_cell:
			previous_cell = cell

		if not movement_system.is_walkable(cell):
			queue_free()
			return

		var actor := get_actor_at_cell(cell)

		if actor != null:
			actor.take_damage(damage, shooter)
			queue_free()
			return

	global_position = to
	travelled_distance += step

	if travelled_distance >= max_distance:
		queue_free()


func get_actor_at_cell(cell: Vector3i) -> GridActor:
	var actor := movement_system.occupants.get(cell) as GridActor

	if actor == null:
		return null

	if not actor.is_alive:
		return null

	# Сам стрелок не блокирует собственный снаряд.
	if actor == shooter:
		return null

	# Союзники блокируют выстрел, но не получают урон.
	if shooter is SquadMember and actor is SquadMember:
		queue_free()
		return null

	if shooter is Enemy and actor is Enemy:
		queue_free()
		return null

	return actor
