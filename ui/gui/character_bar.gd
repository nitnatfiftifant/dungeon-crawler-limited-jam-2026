
extends PanelContainer
class_name CharacterBar

signal selected(member: SquadMember)

@export var member: SquadMember
@export var tactical_controller: TacticalController

@onready var portrait: TextureRect = $NinePatchRect2/TextureRect
@onready var hp_sprite: Sprite2D = %HPCamera1

@onready var select_character_button: Button = $SelectCharacterButton

@onready var no_signal_label: Label = $NoSignalLabel

var is_selected := false


func _ready() -> void:
	if tactical_controller:
		tactical_controller.register_character_bar(self)

	if is_instance_valid(member):
		set_member(member)

	update_display()


func _exit_tree() -> void:
	if tactical_controller:
		tactical_controller.unregister_character_bar(self)

	if is_instance_valid(member):
		if member.health_changed.is_connected(_on_health_changed):
			member.health_changed.disconnect(_on_health_changed)

		if member.died.is_connected(_on_member_died):
			member.died.disconnect(_on_member_died)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			select()


func select() -> void:
	if not is_instance_valid(member) or tactical_controller == null:
		return

	tactical_controller.select_member(member)
	selected.emit(member)


func set_selected(value: bool) -> void:
	is_selected = value


func _on_selected_member_changed(selected_member: SquadMember) -> void:
	set_selected(selected_member == member)


func _on_health_changed(
	_current_health: float,
	_max_health: float
) -> void:
	update_hp_display()


func _on_member_died(_actor: GridActor) -> void:
	update_hp_display()


func update_display() -> void:
	if not is_instance_valid(member):
		return

	update_hp_display()


func update_hp_display() -> void:
	if not is_instance_valid(member):
		hp_sprite.visible = false
		no_signal_label.visible = false
		return

	hp_sprite.visible = true
	no_signal_label.visible = not member.is_alive

	if not member.is_alive:
		hp_sprite.frame = 5
		return

	var ratio := float(member.current_health) / float(member.max_health)

	hp_sprite.frame = clampi(
		int(floor((1.0 - ratio) * 5.0)),
		0,
		4
	)

func set_member(new_member: SquadMember) -> void:
	if member == new_member:
		update_display()
		return

	if is_instance_valid(member):
		if member.health_changed.is_connected(_on_health_changed):
			member.health_changed.disconnect(_on_health_changed)

		if member.died.is_connected(_on_member_died):
			member.died.disconnect(_on_member_died)

	member = new_member

	if is_instance_valid(member):
		if not member.health_changed.is_connected(_on_health_changed):
			member.health_changed.connect(_on_health_changed)

		if not member.died.is_connected(_on_member_died):
			member.died.connect(_on_member_died)

	update_display()
