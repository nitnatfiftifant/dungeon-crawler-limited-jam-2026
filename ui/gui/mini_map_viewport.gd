extends SubViewportContainer
class_name MiniMap

@export var nav_grid: GridMap
@export var squad_controller: SquadController
@export var map_tiles: TileMapLayer

const MARKER_SIZE := 5.0

const PLAYER_COLOR := Color.GREEN
const BOT_COLOR := Color.CYAN
const ENEMY_COLOR := Color.RED

const ZOOM_STEP := 1.2
const MIN_ZOOM := 0.5
const MAX_ZOOM := 4.0

@export var minimap_camera: Camera2D
var controlled_member: SquadMember
var markers: Dictionary = {}
var dragging := false
var viewed_member: SquadMember

func _enter_tree() -> void:
	add_to_group("minimap")
	get_tree().node_added.connect(_on_tree_node_added)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

	if nav_grid == null:
		push_error("MiniMap: NavGrid is not assigned")
		return

	if map_tiles == null:
		push_error("MiniMap: MapTiles is not assigned")
		return

	# Создаём маркеры союзников.
	if squad_controller:
		for member in squad_controller.get_members():
			register_entity(member, BOT_COLOR)

	# Создаём маркеры существующих врагов.
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is Node3D:
			register_entity(enemy, ENEMY_COLOR)

# --------------------------------------------------
# CAMERA CONTROL
# --------------------------------------------------

func _on_tree_node_added(node: Node) -> void:
	if not node is GridActor:
		return

	call_deferred("_register_dynamic_entity", node)


func _register_dynamic_entity(node: Node) -> void:
	if not is_instance_valid(node) or not node is GridActor:
		return

	var actor := node as GridActor

	if not actor.is_alive:
		return

	if actor is Enemy:
		register_entity(actor, ENEMY_COLOR)
	elif actor is SquadMember:
		register_entity(actor, BOT_COLOR)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				dragging = event.pressed
				accept_event()

			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					change_zoom(ZOOM_STEP)
					accept_event()

			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					change_zoom(1.0 / ZOOM_STEP)
					accept_event()

	elif event is InputEventMouseMotion and dragging:
		minimap_camera.position -= (
			event.relative / minimap_camera.zoom
		)
		accept_event()


func change_zoom(factor: float) -> void:
	var zoom_value := clampf(
		minimap_camera.zoom.x * factor,
		MIN_ZOOM,
		MAX_ZOOM
	)

	minimap_camera.zoom = Vector2.ONE * zoom_value


# --------------------------------------------------
# MARKERS
# --------------------------------------------------

func _process(_delta: float) -> void:
	if not dragging and is_instance_valid(viewed_member):
		center_on_member(viewed_member)

	for entity in markers.keys().duplicate():
		if not is_instance_valid(entity):
			unregister_entity(entity)
			continue

		update_marker(entity)


func register_entity(
	entity: Node3D,
	marker_color: Color
) -> void:
	if not is_instance_valid(entity):
		return

	if markers.has(entity):
		return

	if entity is GridActor and not entity.is_alive:
		return

	var marker := Polygon2D.new()

	marker.polygon = PackedVector2Array([
		Vector2(0, -MARKER_SIZE),
		Vector2(MARKER_SIZE, 0),
		Vector2(0, MARKER_SIZE),
		Vector2(-MARKER_SIZE, 0)
	])

	marker.color = marker_color
	marker.z_index = 10

	map_tiles.add_child(marker)

	markers[entity] = {
		"marker": marker
	}

	if entity is GridActor:
		if not entity.died.is_connected(_on_entity_died):
			entity.died.connect(_on_entity_died)

	update_marker(entity)


func _on_entity_died(actor: GridActor) -> void:
	unregister_entity(actor)

	if controlled_member == actor:
		controlled_member = null


func unregister_entity(entity: Node3D) -> void:
	if not markers.has(entity):
		return

	var marker: Polygon2D = markers[entity]["marker"]

	if is_instance_valid(marker):
		marker.queue_free()

	markers.erase(entity)


func update_marker(entity: Node3D) -> void:
	var cell := nav_grid.local_to_map(
		nav_grid.to_local(entity.global_position)
	)

	var map_position := map_tiles.map_to_local(
		Vector2i(cell.x, cell.z)
	)

	markers[entity]["marker"].position = map_position


# --------------------------------------------------
# PLAYER CONTROL
# --------------------------------------------------

func connect_player_controller(
	controller: PlayerController
) -> void:
	if not controller.controlled_member_changed.is_connected(
		set_controlled_member
	):
		controller.controlled_member_changed.connect(
			set_controlled_member
		)

	if not controller.viewed_member_changed.is_connected(
		set_viewed_member
	):
		controller.viewed_member_changed.connect(
			set_viewed_member
		)

	set_controlled_member(controller.controlled_member)
	set_viewed_member(controller.viewed_member)

func set_viewed_member(member: SquadMember) -> void:
	viewed_member = member

	if is_instance_valid(viewed_member):
		center_on_member(viewed_member)

func set_controlled_member(member: SquadMember) -> void:

	if controlled_member == member:
		return

	if controlled_member and markers.has(controlled_member):
		markers[controlled_member]["marker"].color = BOT_COLOR

	controlled_member = member

	if controlled_member:
		if not markers.has(controlled_member):
			register_entity(controlled_member, PLAYER_COLOR)
		else:
			markers[controlled_member]["marker"].color = PLAYER_COLOR

		center_on_member(controlled_member)


func center_on_member(member: SquadMember) -> void:
	if not is_instance_valid(member):
		return

	var cell := nav_grid.local_to_map(
		nav_grid.to_local(member.global_position)
	)

	var map_position := map_tiles.map_to_local(
		Vector2i(cell.x, cell.z)
	)

	var target := map_tiles.to_global(map_position)

	minimap_camera.global_position = target
