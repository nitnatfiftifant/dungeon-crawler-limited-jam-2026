extends SubViewportContainer
class_name TacticalMap

signal cell_selected(cell: Vector2i)

const MARKER_SIZE := 5.0

const PLAYER_COLOR := Color.GREEN
const BOT_COLOR := Color.CYAN
const ENEMY_COLOR := Color.RED

const ZOOM_STEP := 1.2
const MIN_ZOOM := 0.5
const MAX_ZOOM := 4.0

@export var nav_grid: GridMap
@export var squad_controller: SquadController
@export var map_tiles: TileMapLayer
@export var minimap_camera: Camera2D
@export var indicator_atlas: AtlasTexture
@export var cursor_atlas: Texture2D
@export var fog_radius := 3
@export var fog_color := Color(0.0, 0.0, 0.0, 1.0)
@export var route_layer: Node2D

var controlled_member: SquadMember
var markers: Dictionary = {}
var dragging := false

var drag_origin := Vector2.ZERO
var drag_moved := false

var route_sprites: Array[Sprite2D] = []

var tile_cursor: AnimatedSprite2D

var fog_layer: Node2D
var fog_cells: Dictionary = {}
var explored_cells: Dictionary = {}
var last_member_cells: Dictionary = {}

var all_map_cells: Dictionary = {}

func _ready() -> void:
	get_tree().node_added.connect(_on_tree_node_added)
	
	mouse_filter = Control.MOUSE_FILTER_STOP

	if nav_grid != null and squad_controller != null:
		initialize(nav_grid, squad_controller)
	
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
	
	setup_cursor()

func initialize(
	logic_map: GridMap,
	new_squad_controller: SquadController
) -> void:
	nav_grid = logic_map
	squad_controller = new_squad_controller

	if nav_grid == null or squad_controller == null:
		push_error("TacticalMap: Initialization dependencies are missing")
		return

	if map_tiles == null:
		push_error("TacticalMap: MapTiles is not assigned")
		return

	if not get_tree().node_added.is_connected(_on_tree_node_added):
		get_tree().node_added.connect(_on_tree_node_added)

	generate_map(logic_map)

	if tile_cursor == null:
		setup_cursor()

	for member in squad_controller.get_members():
		register_entity(member, BOT_COLOR)

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is Node3D:
			register_entity(enemy, ENEMY_COLOR)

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

	if actor is Enemy or actor is SquadMember:
		register_entity(actor, ENEMY_COLOR if actor is Enemy else BOT_COLOR)

func setup_fog() -> void:
	if fog_layer:
		fog_layer.queue_free()

	fog_layer = Node2D.new()
	fog_layer.name = "FogLayer"
	fog_layer.z_index = 25
	map_tiles.add_child(fog_layer)

	fog_cells.clear()
	explored_cells.clear()
	last_member_cells.clear()

	var tile_size := Vector2(map_tiles.tile_set.tile_size)
	var half_size := tile_size * 0.5

	var polygon := PackedVector2Array([
		Vector2(-half_size.x, -half_size.y),
		Vector2(half_size.x, -half_size.y),
		Vector2(half_size.x, half_size.y),
		Vector2(-half_size.x, half_size.y)
	])

	for cell in map_tiles.get_used_cells():
		var fog := Polygon2D.new()
		fog.polygon = polygon
		fog.color = fog_color
		fog.position = map_tiles.map_to_local(cell)

		fog_layer.add_child(fog)
		fog_cells[cell] = fog


func generate_map(logic_map: GridMap) -> void:
	if logic_map == null:
		return

	nav_grid = logic_map
	map_tiles.clear()
	all_map_cells.clear()
	explored_cells.clear()
	last_member_cells.clear()

	for cell in logic_map.get_used_cells():
		var map_cell := Vector2i(cell.x, cell.z)
		all_map_cells[map_cell] = true

	update_fog()

func update_fog() -> void:
	if squad_controller == null or nav_grid == null:
		return

	for member in squad_controller.get_members():
		if not is_instance_valid(member) or not member.is_alive:
			continue

		var grid_cell := nav_grid.local_to_map(
			nav_grid.to_local(member.global_position)
		)

		var center := Vector2i(grid_cell.x, grid_cell.z)

		if last_member_cells.get(member) == center:
			continue

		last_member_cells[member] = center
		reveal_area(center)


func reveal_area(center: Vector2i) -> void:
	for x in range(-fog_radius, fog_radius + 1):
		for y in range(-fog_radius, fog_radius + 1):
			if x * x + y * y > fog_radius * fog_radius:
				continue

			var cell := center + Vector2i(x, y)

			if explored_cells.has(cell) or not all_map_cells.has(cell):
				continue

			explored_cells[cell] = true
			map_tiles.set_cell(cell, 0, Vector2i.ZERO)

func setup_cursor() -> void:
	if cursor_atlas == null:
		push_error("TacticalMap: Cursor atlas is not assigned")
		return

	var sprite_frames := SpriteFrames.new()
	sprite_frames.add_animation("idle")
	sprite_frames.set_animation_speed("idle", 8.0)
	sprite_frames.set_animation_loop("idle", true)

	for i in range(4):
		var texture := AtlasTexture.new()
		texture.atlas = cursor_atlas
		texture.region = Rect2(
			i * 16,
			48,
			16,
			16
		)

		sprite_frames.add_frame("idle", texture)

	tile_cursor = AnimatedSprite2D.new()
	tile_cursor.sprite_frames = sprite_frames
	tile_cursor.animation = "idle"
	tile_cursor.z_index = 30
	tile_cursor.visible = false
	tile_cursor.centered = true

	map_tiles.add_child(tile_cursor)
	tile_cursor.play("idle")

func update_cursor() -> void:
	if tile_cursor == null:
		return

	var mouse_position := map_tiles.get_local_mouse_position()
	var cell := map_tiles.local_to_map(mouse_position)

	var has_tile := map_tiles.get_cell_source_id(cell) != -1

	# Курсор показывается только над картой.
	var mouse_inside := get_global_rect().has_point(
		get_global_mouse_position()
	)

	tile_cursor.visible = mouse_inside and has_tile

	if tile_cursor.visible:
		tile_cursor.position = map_tiles.map_to_local(cell)

func clear_route() -> void:
	for sprite in route_sprites:
		sprite.queue_free()

	route_sprites.clear()


func show_route(
	start_cell: Vector3i,
	route: Array[Vector3i]
) -> void:
	clear_route()

	if indicator_atlas == null or route.is_empty():
		return

	if route_layer.get_parent() != map_tiles:
		push_error("RouteLayer and MapTiles are not the same map!")
		return

	var cells: Array[Vector2i] = [
		Vector2i(start_cell.x, start_cell.z)
	]

	for cell in route:
		cells.append(Vector2i(cell.x, cell.z))

	for i in range(1, cells.size()):
		var sprite := Sprite2D.new()

		var region := Rect2(48, 0, 16, 16)
		var incoming := cells[i] - cells[i - 1]

		if i == cells.size() - 1:
			region.position = Vector2(48, 16)
		else:
			var outgoing := cells[i + 1] - cells[i]

			if incoming != outgoing:
				region.position = Vector2(48, 32)

				var cross := (
					incoming.x * outgoing.y
					- incoming.y * outgoing.x
				)

				sprite.flip_h = cross > 0

		var atlas_texture := AtlasTexture.new()
		atlas_texture.atlas = indicator_atlas.atlas
		atlas_texture.region = region
		atlas_texture.filter_clip = true

		sprite.texture = atlas_texture

		sprite.rotation = atan2(
			float(incoming.x),
			float(-incoming.y)
		)

		var world_position := map_tiles.to_global(
			map_tiles.map_to_local(cells[i])
		)

		sprite.position = route_layer.to_local(world_position)
		sprite.z_index = 20

		route_layer.add_child(sprite)
		route_sprites.append(sprite)



# --------------------------------------------------
# CAMERA CONTROL
# --------------------------------------------------




func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					dragging = true
					drag_origin = event.position
					drag_moved = false
				else:
					if dragging and not drag_moved:
						var local_mouse := map_tiles.get_local_mouse_position()
						var cell := map_tiles.local_to_map(local_mouse)

						cell_selected.emit(cell)

					dragging = false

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
		if event.position.distance_to(drag_origin) > 5.0:
			drag_moved = true

		if drag_moved:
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
	update_cursor()
	update_fog()

	for entity in markers.keys():
		if not is_instance_valid(entity):
			markers[entity]["marker"].queue_free()
			markers.erase(entity)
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

	var sprite := Sprite2D.new()
	var is_enemy := marker_color == ENEMY_COLOR
	sprite.texture = get_indicator_texture(is_enemy)

	sprite.centered = true
	sprite.z_index = 10

	map_tiles.add_child(sprite)
	
	markers[entity] = {
		"marker": sprite,
		"color": marker_color
	}
	
	if entity is GridActor:
		if not entity.died.is_connected(_on_entity_died):
			entity.died.connect(_on_entity_died)
	
	update_marker(entity)

func _on_entity_died(actor: GridActor) -> void:
	unregister_entity(actor)

	if controlled_member == actor:
		controlled_member = null

func get_indicator_texture(is_enemy: bool) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = indicator_atlas.atlas

	if is_enemy:
		texture.region = Rect2(32, 0, 16, 16)
	else:
		texture.region = Rect2(16, 0, 16, 16)

	return texture

func unregister_entity(entity: Node3D) -> void:
	if not markers.has(entity):
		return

	markers[entity]["marker"].queue_free()
	markers.erase(entity)


func update_marker(entity: Node3D) -> void:
	if not markers.has(entity):
		return

	var cell := nav_grid.local_to_map(nav_grid.to_local(entity.global_position))
	var map_cell := Vector2i(cell.x, cell.z)

	var marker: Sprite2D = markers[entity]["marker"]
	var should_be_visible := explored_cells.has(map_cell)

	marker.set_deferred("visible", should_be_visible)

	if marker.visible:
		marker.position = map_tiles.map_to_local(map_cell)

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

	set_controlled_member(controller.controlled_member)


func set_controlled_member(member: SquadMember) -> void:
	if controlled_member == member:
		return

	if controlled_member and markers.has(controlled_member):
		markers[controlled_member]["marker"].modulate = Color.WHITE

	controlled_member = member

	if controlled_member:
		if not markers.has(controlled_member):
			register_entity(controlled_member, PLAYER_COLOR)

		markers[controlled_member]["marker"].modulate = Color.GREEN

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

	minimap_camera.global_position = map_tiles.to_global(map_position)
