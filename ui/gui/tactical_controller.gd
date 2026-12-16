extends Node
class_name TacticalController

signal selected_member_changed(member: SquadMember)
signal order_mode_changed(mode: String)

enum OrderMode {
	NONE,
	MOVE
}

@export var squad_controller: SquadController
@export var tactical_map: TacticalMap
@export var player_controller: PlayerController

var selected_member: SquadMember
var order_mode: OrderMode = OrderMode.NONE

var character_bars: Array[CharacterBar] = []


func _ready() -> void:
	if squad_controller == null:
		push_error("TacticalController: SquadController is not assigned")
		return

	if tactical_map == null:
		push_error("TacticalController: TacticalMap is not assigned")
		return

	tactical_map.cell_selected.connect(_on_map_cell_selected)

	var members := squad_controller.get_members()

	if not members.is_empty():
		select_member(members[0])


# --------------------------------------------------
# MEMBER SELECTION
# --------------------------------------------------

func release_selected_member_control() -> void:
	if player_controller == null:
		return

	if player_controller.controlled_member == selected_member:
		player_controller.release_control()

func select_member(member: SquadMember) -> void:
	if not is_instance_valid(member):
		return

	if not squad_controller.is_member_registered(member):
		return

	if selected_member == member:
		return

	selected_member = member
	selected_member_changed.emit(selected_member)


func get_selected_member() -> SquadMember:
	return selected_member


# --------------------------------------------------
# CHARACTER BAR REGISTRATION
# --------------------------------------------------

func register_character_bar(bar: CharacterBar) -> void:
	if character_bars.has(bar):
		return

	character_bars.append(bar)

	if not selected_member_changed.is_connected(
		bar._on_selected_member_changed
	):
		selected_member_changed.connect(
			bar._on_selected_member_changed
		)

	bar.set_selected(bar.member == selected_member)


func unregister_character_bar(bar: CharacterBar) -> void:
	character_bars.erase(bar)

	if selected_member_changed.is_connected(
		bar._on_selected_member_changed
	):
		selected_member_changed.disconnect(
			bar._on_selected_member_changed
	)


# --------------------------------------------------
# ORDER MODES
# --------------------------------------------------

func set_order_mode(mode: OrderMode) -> void:
	if order_mode == mode:
		return

	order_mode = mode
	order_mode_changed.emit(_get_mode_name())


func cancel_order_mode() -> void:
	set_order_mode(OrderMode.NONE)


func _get_mode_name() -> String:
	match order_mode:
		OrderMode.MOVE:
			return "move"
		_:
			return "none"


# --------------------------------------------------
# BUTTON ACTIONSв
# --------------------------------------------------

func _on_move_pressed() -> void:
	if selected_member == null:
		return

	set_order_mode(OrderMode.MOVE)


func _on_hold_pressed() -> void:
	if selected_member == null:
		return

	squad_controller.assign_hold(selected_member)
	tactical_map.clear_route()
	
	release_selected_member_control()
	cancel_order_mode()


func _on_cancel_pressed() -> void:
	if selected_member == null:
		return

	squad_controller.clear_order(selected_member)
	tactical_map.clear_route()
	cancel_order_mode()
	


# --------------------------------------------------
# MAP INTERACTION
# --------------------------------------------------

func _on_map_cell_selected(map_cell: Vector2i) -> void:
	if order_mode != OrderMode.MOVE:
		return

	if not is_instance_valid(selected_member):
		return

	var movement_system := squad_controller.movement_system

	var start_cell := movement_system.get_actor_cell(
		selected_member
	)

	# Тактическая карта отображает X и Z.
	# Высоту берём из текущей клетки бойца.
	var target_cell := Vector3i(
		map_cell.x,
		start_cell.y,
		map_cell.y
	)

	var route := movement_system.find_path(
		start_cell,
		target_cell
	)

	if route.is_empty():
		return

	squad_controller.assign_route(selected_member, route)
	tactical_map.show_route(start_cell, route)
	
	release_selected_member_control()
	cancel_order_mode()
