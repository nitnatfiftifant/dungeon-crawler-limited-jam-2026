extends Node
class_name SquadController

var members: Array[SquadMember] = []
var orders: Dictionary = {}

var movement_system: MovementSystem


func _enter_tree() -> void:
	add_to_group("squad_controller")


func _ready() -> void:
	movement_system = (
		get_tree().get_first_node_in_group("movement_system")
		as MovementSystem
	)

	members.clear()

	for node in get_tree().get_nodes_in_group("squad_members"):
		var member := node as SquadMember

		if member:
			members.append(member)

	if movement_system == null:
		push_error("SquadController: MovementSystem not found")
		return

	for member in members:
		member.movement_system = movement_system
		movement_system.register_actor(member)


func cancel_order(member: SquadMember) -> void:
	orders.erase(member)


func get_members() -> Array[SquadMember]:
	return members


func is_member_registered(member: SquadMember) -> bool:
	return members.has(member)


func assign_route(member: SquadMember, route: Array[Vector3i]) -> void:
	if not is_member_registered(member) or route.is_empty():
		return

	orders[member] = {
		"type": "move",
		"route": route.duplicate(),
		"route_index": 0
	}


func assign_hold(member: SquadMember) -> void:
	if not is_member_registered(member):
		return

	orders[member] = {
		"type": "hold"
	}


func clear_order(member: SquadMember) -> void:
	orders.erase(member)


func get_order(member: SquadMember) -> Dictionary:
	return orders.get(member, {})


func has_order(member: SquadMember) -> bool:
	return orders.has(member)


func advance_route(member: SquadMember) -> void:
	if not orders.has(member):
		return

	var order: Dictionary = orders[member]

	if order["type"] != "move":
		return

	order["route_index"] += 1

	if order["route_index"] >= order["route"].size():
		clear_order(member)
	else:
		orders[member] = order
