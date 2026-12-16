
extends Node
class_name PlayerController

var squad_controller: SquadController
var minimap: MiniMap
var simulation_manager: SimulationManager

var controlled_member: SquadMember
var viewed_member: SquadMember

signal controlled_member_changed(member: SquadMember)
signal viewed_member_changed(member: SquadMember)


func _ready() -> void:
	call_deferred("_initialize")


func _initialize() -> void:
	squad_controller = (
		get_tree().get_first_node_in_group("squad_controller")
		as SquadController
	)

	simulation_manager = (
		get_tree().get_first_node_in_group("simulation_manager")
		as SimulationManager
	)

	minimap = (
		get_tree().get_first_node_in_group("minimap")
		as MiniMap
	)

	if squad_controller == null:
		push_error("PlayerController: SquadController not found")
		return

	var members := squad_controller.get_members()

	if not members.is_empty():
		set_viewed_member(members[0])
		take_control(members[0])

	if minimap:
		minimap.connect_player_controller(self)
	else:
		push_warning("PlayerController: Minimap not found")


func set_viewed_member(member: SquadMember) -> void:
	if squad_controller == null:
		return

	if not squad_controller.is_member_registered(member):
		return

	if viewed_member == member:
		return

	# Боец, на которого больше не смотрим, возвращается под управление ИИ.
	if controlled_member != member:
		release_control()

	viewed_member = member
	viewed_member_changed.emit(viewed_member)


func select_member(index: int) -> void:
	if squad_controller == null:
		return

	var members := squad_controller.get_members()

	if index < 0 or index >= members.size():
		return

	set_viewed_member(members[index])


func _unhandled_input(_event: InputEvent) -> void:
	if Input.is_action_just_pressed("toggle_tactical_pause"):
		if simulation_manager:
			simulation_manager.toggle_pause()
		return

	if simulation_manager == null or simulation_manager.time_scale <= 0.0:
		return

	if not is_instance_valid(viewed_member):
		return

	var member := viewed_member

	if Input.is_action_just_pressed("forward"):
		take_control(member)
		member.request_step(Vector3.FORWARD)

	if Input.is_action_just_pressed("back"):
		take_control(member)
		member.request_step(Vector3.BACK)

	if Input.is_action_just_pressed("rotate_left"):
		take_control(member)
		member.request_turn(PI / 2.0)

	if Input.is_action_just_pressed("rotate_right"):
		take_control(member)
		member.request_turn(-PI / 2.0)

	if Input.is_action_just_pressed("attack"):
		take_control(member)
		member.attack()
	
	if Input.is_action_just_pressed("change_squad_member_next"):
		switch_squad_member(1)

	if Input.is_action_just_pressed("change_squad_member_previous"):
		switch_squad_member(-1)

func switch_squad_member(direction: int) -> void:
	if squad_controller == null:
		return

	var members := squad_controller.get_members()

	if members.size() < 2:
		return

	var current_index := members.find(viewed_member)

	if current_index == -1:
		current_index = 0

	var next_index := posmod(
		current_index + direction,
		members.size()
	)

	# Только смотрим: приказ отменится, когда игрок начнёт управлять бойцом.
	set_viewed_member(members[next_index])

func take_control(member: SquadMember) -> void:
	if squad_controller == null:
		return

	if not squad_controller.is_member_registered(member):
		return

	set_viewed_member(member)

	if controlled_member == member:
		return

	# Перехват управления отменяет приказ этого бойца.
	squad_controller.cancel_order(member)

	if is_instance_valid(controlled_member):
		controlled_member.is_player_controlled = false

	controlled_member = member
	controlled_member.is_player_controlled = true

	controlled_member_changed.emit(controlled_member)


func release_control() -> void:
	if not is_instance_valid(controlled_member):
		return

	var previous_member := controlled_member

	previous_member.is_player_controlled = false
	controlled_member = null

	controlled_member_changed.emit(null)


func select_next_member() -> void:
	if squad_controller == null:
		return

	var members := squad_controller.get_members()

	if members.size() < 2:
		return

	var current_index := members.find(viewed_member)
	var next_index := (current_index + 1) % members.size()

	set_viewed_member(members[next_index])
