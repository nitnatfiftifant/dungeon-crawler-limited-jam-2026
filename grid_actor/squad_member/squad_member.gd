class_name SquadMember
extends GridActor

var is_player_controlled := false

func _enter_tree() -> void:
	super._enter_tree()
	add_to_group("squad_members")
