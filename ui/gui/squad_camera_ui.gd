
extends Control
class_name SquadCameraUI

@export var squad_controller: SquadController
@export var player_controller: PlayerController
@export var dead_camera_material: ShaderMaterial

@onready var main_camera: TextureRect = %MainCameraTexture

@onready var preview_cameras: Array[TextureRect] = [
	%CameraTexture2, %CameraTexture3, %CameraTexture4
]

@onready var preview_buttons: Array[BaseButton] = [
	%SelectBot1, %SelectBot2, %SelectBot3
]

@onready var main_camera_label: Label = %CameraLabel1

@onready var preview_labels: Array[Label] = [
	%CameraLabel2, %CameraLabel3, %CameraLabel4
]

@onready var hp_sprites: Array[Sprite2D] = [
	%HPCamera1,
	%HPCamera2,
	%HPCamera3,
	%HPCamera4
]

@onready var no_signal_labels: Array[Label] = [
%NoSignalLabel1, %NoSignalLabel2, %NoSignalLabel3, %NoSignalLabel4
]

var preview_members: Array[SquadMember] = []
var viewed_member: SquadMember


func _ready() -> void:
	for i in preview_buttons.size():
		if not preview_buttons[i].pressed.is_connected(
			_on_preview_pressed.bind(i)
		):
			preview_buttons[i].pressed.connect(
				_on_preview_pressed.bind(i)
			)

	if squad_controller != null and player_controller != null:
		initialize(squad_controller, player_controller)

func initialize(
	new_squad_controller: SquadController,
	new_player_controller: PlayerController
) -> void:
	squad_controller = new_squad_controller
	player_controller = new_player_controller

	if squad_controller == null or player_controller == null:
		push_error("SquadCameraUI: Dependencies are missing")
		return

	if not player_controller.viewed_member_changed.is_connected(
		_on_viewed_member_changed
	):
		player_controller.viewed_member_changed.connect(
			_on_viewed_member_changed
		)

	for member in squad_controller.get_members():
		if not member.died.is_connected(_on_member_died):
			member.died.connect(_on_member_died)

		if not member.health_changed.is_connected(_on_member_health_changed):
			member.health_changed.connect(_on_member_health_changed)

	if player_controller.viewed_member == null:
		var members := squad_controller.get_members()

		if not members.is_empty():
			player_controller.set_viewed_member(members[0])

	_on_viewed_member_changed(player_controller.viewed_member)

func _on_member_health_changed(
	_current_health: float,
	_max_health: float
) -> void:
	refresh_camera_views()


func refresh_hp_displays() -> void:
	if not is_instance_valid(viewed_member):
		return

	# Главная камера.
	update_hp_display(hp_sprites[0], viewed_member)

	# Превью.
	for i in range(preview_members.size()):
		update_hp_display(hp_sprites[i + 1], preview_members[i])


func update_hp_display(
	sprite: Sprite2D,
	member: SquadMember
) -> void:
	if not is_instance_valid(member):
		return

	if not member.is_alive:
		sprite.frame = 5
		return

	var ratio := float(member.current_health) / float(member.max_health)

	sprite.frame = clampi(
		int(floor((1.0 - ratio) * 5.0)),
		0,
		4
	)


func get_camera_name(member: SquadMember) -> String:
	var index := squad_controller.get_members().find(member)

	if index == -1:
		return "CAM-??"

	return "CAM-%02d" % (index + 1)


func _on_member_died(_member: GridActor) -> void:
	# Обновляем изображения, не меняя выбранную камеру.
	refresh_camera_views()


func _on_viewed_member_changed(member: SquadMember) -> void:
	if member != null:
		viewed_member = member

	if not is_instance_valid(viewed_member):
		return

	refresh_camera_views()


func refresh_camera_views() -> void:
	if not is_instance_valid(viewed_member):
		return

	# Формируем единый список отображаемых бойцов.
	var display_members: Array[SquadMember] = [viewed_member]

	for member in squad_controller.get_members():
		if member != viewed_member:
			display_members.append(member)

	# Главная камера.
	update_camera_display(main_camera, display_members[0])
	main_camera_label.text = get_camera_name(display_members[0])
	update_hp_display(hp_sprites[0], display_members[0])

	hp_sprites[0].visible = true
	no_signal_labels[0].visible = not display_members[0].is_alive

	# Камеры-превью и их HP.
	for i in range(preview_cameras.size()):
		var camera_texture := preview_cameras[i]
		var button := preview_buttons[i]
		var camera_label := preview_labels[i]
		var hp_sprite := hp_sprites[i + 1]
		var no_signal := no_signal_labels[i + 1]

		if i + 1 < display_members.size():
			var member := display_members[i + 1]

			update_camera_display(camera_texture, member)
			camera_label.text = get_camera_name(member)
			update_hp_display(hp_sprite, member)

			camera_texture.visible = true
			camera_label.visible = true
			hp_sprite.visible = true
			no_signal.visible = not member.is_alive

			button.visible = true
			button.disabled = false
		else:
			camera_texture.texture = null
			camera_texture.material = null

			camera_texture.visible = false
			camera_label.visible = false
			hp_sprite.visible = false
			no_signal.visible = false

			button.visible = false
			button.disabled = true

	# Сохраняем порядок для обработки нажатий.
	preview_members.clear()

	for i in range(1, display_members.size()):
		preview_members.append(display_members[i])


func update_camera_display(
	camera_texture: TextureRect,
	member: SquadMember
) -> void:
	camera_texture.texture = get_camera_texture(member)

	if member.is_alive:
		camera_texture.material = null
	else:
		camera_texture.material = dead_camera_material


func get_camera_texture(member: SquadMember) -> Texture2D:
	var viewport := member.get_node_or_null(
		"Head/SubViewport"
	) as SubViewport

	if viewport == null:
		push_warning(
			"Camera viewport not found for: " + member.name
		)
		return null

	return viewport.get_texture()


func _on_preview_pressed(index: int) -> void:
	if index >= preview_members.size():
		return

	player_controller.set_viewed_member(
		preview_members[index]
	)
