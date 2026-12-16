extends Node
class_name SimulationManager

signal simulation_tick(tick: int)
signal speed_changed(value: float)
signal pause_changed(is_paused: bool)

@export var tick_rate: float = 10.0
@export var max_ticks_per_frame: int = 4

var tick: int = 0
var time_scale: float = 1.0
var accumulator: float = 0.0


func _enter_tree() -> void:
	add_to_group("simulation_manager")


func _process(delta: float) -> void:
	if time_scale <= 0.0:
		return

	var interval := 1.0 / maxf(tick_rate, 0.001)
	accumulator += delta * time_scale

	var processed_ticks := 0

	while accumulator >= interval and processed_ticks < max_ticks_per_frame:
		accumulator -= interval
		_process_tick()
		processed_ticks += 1


func _process_tick() -> void:
	tick += 1
	simulation_tick.emit(tick)


func set_speed(value: float) -> void:
	time_scale = maxf(value, 0.0)

	if time_scale <= 0.0:
		accumulator = 0.0

	speed_changed.emit(time_scale)
	pause_changed.emit(time_scale == 0.0)


func pause() -> void:
	accumulator = 0.0
	set_speed(0.0)


func resume() -> void:
	set_speed(1.0)


func toggle_pause() -> void:
	if time_scale > 0.0:
		pause()
	else:
		resume()


func set_speed_multiplier(value: float) -> void:
	set_speed(value)
