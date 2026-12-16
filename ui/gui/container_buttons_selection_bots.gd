extends GridContainer

@onready var buttons: Array[BaseButton] = [
	$SelectBot1,
	$SelectBot2,
	$SelectBot3,
	$SelectBot4
]

var player_controller: PlayerController


func _ready() -> void:
	player_controller = get_tree().get_first_node_in_group(
		"player_controller"
	) as PlayerController

	if player_controller == null:
		push_error("BotSelection: PlayerController not found")
		return

	for i in buttons.size():
		buttons[i].pressed.connect(
			_on_bot_selected.bind(i)
		)


func _on_bot_selected(index: int) -> void:
	player_controller.select_member(index)
