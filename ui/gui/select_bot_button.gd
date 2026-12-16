extends Button
class_name SelectBotButton

var index

func _on_pressed() -> void:
	var player_controller = get_tree().get_first_node_in_group(
		"player_controller"
	) as PlayerController

	if player_controller == null:
		push_error("BotSelection: PlayerController not found")
		return
	player_controller.select_member(index)
