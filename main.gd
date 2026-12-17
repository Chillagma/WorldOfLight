extends Node

@onready var main_menu = $CanvasLayer/MainMenu
@onready var hud = $CanvasLayer/HUD
@onready var health_bar = $CanvasLayer/HUD/HealthBar
@onready var proximity_label = $CanvasLayer/HUD/ProximityLabel
@onready var proximity_bar = $CanvasLayer/HUD/ProximityBar
@onready var wall_gen: Node = $WallGenerator
var local_player: Node3D = null
var pending_positions = {}
var kaleidoscope_active = false
var kaleidoscope_active_level = false
var spiral_active = false
var spiral_active_level = false
var spiral_material: ShaderMaterial
var kaleidoscope_level_material: ShaderMaterial
@onready var kaleidoscope_layer = $KaleidoscopeLayer
@onready var kaleidoscope_rect = $KaleidoscopeLayer/KaleidoscopeRect
var kal_material: ShaderMaterial
var spin_material: ShaderMaterial
var spiral_deformer = null

const Player = preload("res://player.tscn")
const SpiralDeformerScript = preload("res://spiral_deformer.gd")
const PORT = 9999
var enet_peer = ENetMultiplayerPeer.new()

# Camera-relative spiral variables
var _spiral_camera_initialized := false

func _ready():

	kal_material = ShaderMaterial.new()
	kal_material.shader = preload("res://kaleidoscope_camera.gdshader")
	spin_material = ShaderMaterial.new()
	spin_material.shader = preload("res://spiral_camera.gdshader")

	spiral_material = ShaderMaterial.new()
	spiral_material.shader = preload("res://spiral_level.gdshader")
	if wall_gen:
		wall_gen.spiral_material = spiral_material

	kaleidoscope_level_material = ShaderMaterial.new()
	kaleidoscope_level_material.shader = preload("res://kaleidoscope_level.gdshader")
	if wall_gen:
		wall_gen.kaleidoscope_level_material = kaleidoscope_level_material

	spiral_deformer = SpiralDeformerScript.new()
	spiral_deformer.name = "SpiralDeformer"
	wall_gen.add_child(spiral_deformer)
	spiral_deformer.configure(wall_gen, spiral_material, $Camera3D)

func _process(_delta):
	var env = $WorldEnvironment.environment
	if multiplayer.multiplayer_peer and multiplayer.multiplayer_peer.get_connection_status() == 2 and multiplayer.is_server() and local_player and wall_gen:
		wall_gen.player_pos = Vector2(local_player.position.x, local_player.position.z)

	if local_player and spiral_deformer:
		spiral_deformer.set_player(local_player)

	if spiral_active and kaleidoscope_rect.material == spin_material and local_player:
		kaleidoscope_rect.material.set_shader_parameter("cam_angle", local_player.rotation.y)

	if spiral_active_level and local_player and wall_gen:
		pass

	if kaleidoscope_active_level and local_player and kaleidoscope_level_material:
		kaleidoscope_level_material.set_shader_parameter("spiral_center", local_player.global_position)

	if kaleidoscope_active_level and local_player and wall_gen:

		var player_camera = local_player.get_node_or_null("Camera3D") as Camera3D

		if player_camera:

			wall_gen.update_kaleido_reflections(
				local_player.global_position,
				player_camera.global_position,
				_delta
			)

	if local_player and wall_gen:
		var lc = int(round(local_player.position.x / wall_gen.TILE_SIZE))
		var lr = int(round(local_player.position.z / wall_gen.TILE_SIZE))
		if lc >= 0 and lc < wall_gen.map[0].size() and lr >= 0 and lr < wall_gen.map.size():
			if not wall_gen.map[lr][lc] == 0:
				for dr in range(-1, 2):
					for dc in range(-1, 2):
						var nr = lr + dr
						var nc = lc + dc
						if nr >= 0 and nr < wall_gen.map.size() and nc >= 0 and nc < wall_gen.map[0].size():
							if wall_gen.map[nr][nc] == 0:
								lr = nr
								lc = nc
								break

		var nearest_steps = -1
		for child in get_children():
			if child is CharacterBody3D and child != local_player:
				var tc = int(round(child.position.x / wall_gen.TILE_SIZE))
				var tz = int(round(child.position.z / wall_gen.TILE_SIZE))
				var steps = _grid_path_steps(lc, lr, tc, tz)
				if steps >= 0 and (nearest_steps < 0 or steps < nearest_steps):
					nearest_steps = steps
		var pct = 0
		if nearest_steps >= 0:
			pct = int(clamp(100.0 - (float(nearest_steps) / 60.0) * 100.0, 0, 100))
		proximity_label.text = "Proximity: %d%%" % pct
		proximity_bar.value = pct

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_2:
			toggle_kaleidoscope_level()
		if event.keycode == KEY_4:
			wall_gen.toggle_kaleido_all_directions()
		if event.keycode == KEY_5:
			toggle_spiral_level()
		if event.keycode == KEY_3:
			toggle_spiral()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and local_player:
			wall_gen.spawn_cage(local_player.global_position)

func _unhandled_input(_event):
	if Input.is_action_just_pressed("quit"):
		get_tree().quit()

func _on_single_player_button_pressed():
	main_menu.hide()
	hud.show()
	enet_peer.create_server(PORT)
	multiplayer.multiplayer_peer = enet_peer
	add_player(1)

	for i in range(4):
		_spawn_bot()

func _spawn_bot():
	var bot = CharacterBody3D.new()
	bot.name = "Bot" + str(randi())
	bot.position = get_random_spawn()
	bot.collision_layer = 2
	bot.set_script(preload("res://ai_bot.gd"))

	var red_mat = StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.85, 0.15, 0.15)
	red_mat.metallic = 1.0
	red_mat.roughness = 0.0

	var dark_mat = StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.12, 0.12, 0.12)
	dark_mat.metallic = 1.0
	dark_mat.roughness = 0.2

	var body = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = BoxMesh.new()
	body.mesh.size = Vector3(0.7, 0.9, 0.5)
	body.position = Vector3(0, 1.2, 0)
	body.material_override = red_mat
	bot.add_child(body)

	var head = MeshInstance3D.new()
	head.name = "Head"
	head.mesh = BoxMesh.new()
	head.mesh.size = Vector3(0.4, 0.35, 0.35)
	head.position = Vector3(0, 1.85, 0)
	head.material_override = dark_mat
	bot.add_child(head)

	for ex in [-0.12, 0.12]:
		var eye = MeshInstance3D.new()
		eye.mesh = SphereMesh.new()
		eye.mesh.radius = 0.06
		eye.mesh.height = 0.12
		eye.position = Vector3(ex, 1.92, -0.18)
		var e_mat = StandardMaterial3D.new()
		e_mat.albedo_color = Color(1, 0, 0)
		e_mat.emission_enabled = true
		e_mat.emission = Color(1, 0, 0)
		e_mat.emission_energy_multiplier = 2.0
		eye.material_override = e_mat
		bot.add_child(eye)

	for lx in [-0.2, 0.2]:
		var leg = MeshInstance3D.new()
		leg.mesh = BoxMesh.new()
		leg.mesh.size = Vector3(0.2, 0.6, 0.2)
		leg.position = Vector3(lx, 0.45, 0)
		leg.material_override = dark_mat.duplicate()
		bot.add_child(leg)

	for ax in [-0.55, 0.55]:
		var arm = MeshInstance3D.new()
		arm.mesh = BoxMesh.new()
		arm.mesh.size = Vector3(0.15, 0.7, 0.15)
		arm.position = Vector3(ax, 1.25, 0)
		arm.material_override = dark_mat.duplicate()
		bot.add_child(arm)

	var gun = MeshInstance3D.new()
	gun.name = "Gun"
	gun.mesh = BoxMesh.new()
	gun.mesh.size = Vector3(0.1, 0.1, 0.5)
	gun.position = Vector3(0.55, 1.3, -0.35)
	var gun_mat = StandardMaterial3D.new()
	gun_mat.albedo_color = Color(0.85, 0.85, 0.9)
	gun_mat.metallic = 0.0
	gun_mat.roughness = 1.0
	gun_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	gun_mat.emission_enabled = true
	gun_mat.emission_albedo = Color(0.85, 0.85, 0.9)
	gun.material_override = gun_mat
	bot.add_child(gun)

	var shape = CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position = Vector3(0, 1.2, 0)
	bot.add_child(shape)

	add_child(bot)

func _on_host_button_pressed():
	main_menu.hide()
	hud.show()
	
	enet_peer.create_server(PORT)
	multiplayer.multiplayer_peer = enet_peer
	multiplayer.peer_connected.connect(add_player)
	multiplayer.peer_disconnected.connect(remove_player)
	
	add_player(multiplayer.get_unique_id())
	
	upnp_setup()

func _on_join_button_pressed():
	main_menu.hide()
	hud.show()
	
	enet_peer.create_client("127.0.0.1", PORT)
	multiplayer.multiplayer_peer = enet_peer
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func add_player(peer_id):
	var player = Player.instantiate()
	player.name = str(peer_id)
	player.position = get_random_spawn()
	add_child(player)
	if player.is_multiplayer_authority():
		player.health_changed.connect(update_health_bar)
		local_player = player
	else:
		rpc_id(peer_id, "_set_player_spawn_position", str(peer_id), player.position)

func _on_server_disconnected():
	hud.hide()
	main_menu.show()
	local_player = null

func toggle_kaleidoscope():
	kaleidoscope_active = !kaleidoscope_active
	spiral_active = false
	spiral_active_level = false
	if spiral_deformer:
		spiral_deformer.set_active(false)
	if wall_gen:
		wall_gen.set_spiral_level(false, null)
	if kaleidoscope_active:
		kaleidoscope_rect.material = kal_material
		$KaleidoscopeLayer.visible = true
	else:
		$KaleidoscopeLayer.visible = false

func toggle_spiral():
	spiral_active = !spiral_active
	if spiral_active:
		kaleidoscope_active = false
		kaleidoscope_rect.material = spin_material
		$KaleidoscopeLayer.visible = true
	else:
		$KaleidoscopeLayer.visible = false

func toggle_spiral_level():
	var active = not spiral_active_level
	spiral_active_level = active
	if wall_gen:
		var cam = local_player.get_node_or_null("Camera3D") as Camera3D
		wall_gen.set_kaleidoscope_level(false)
		wall_gen.set_spiral_level(active, cam)
	if spiral_deformer:
		spiral_deformer.set_active(active)

func toggle_kaleidoscope_level():

	if not is_instance_valid(local_player):
		push_warning("Kaleidoscope: No local player found.")
		return

	kaleidoscope_active_level = not kaleidoscope_active_level

	print("Kaleidoscope toggled: ", kaleidoscope_active_level)

	kaleidoscope_active = false
	spiral_active = false
	spiral_active_level = false

	if spiral_deformer:
		spiral_deformer.set_active(false)

	if wall_gen:

		var cam = local_player.get_node_or_null("Camera3D") as Camera3D

		wall_gen.set_spiral_level(false, cam)

		wall_gen.set_kaleidoscope_level(
			kaleidoscope_active_level,
			local_player.global_position
		)

		print(
			"GPU kaleidoscope sources: ",
			wall_gen.kaleido_sources.size()
		)

func remove_player(peer_id):
	var player = get_node_or_null(str(peer_id))
	if player:
		player.queue_free()

func get_random_spawn() -> Vector3:
	var empty_cells = []
	for row in range(wall_gen.map.size()):
		for col in range(wall_gen.map[row].size()):
			if wall_gen.map[row][col] == 0:
				empty_cells.append(Vector2(col, row))
	var cell = empty_cells[randi() % empty_cells.size()]
	var x = cell.x * wall_gen.TILE_SIZE
	var z = cell.y * wall_gen.TILE_SIZE
	return Vector3(x, 1, z)

func update_health_bar(health_value):
	health_bar.value = health_value

func _on_multiplayer_spawner_spawned(node):
	if node.is_multiplayer_authority():
		if pending_positions.has(node.name):
			node.position = pending_positions[node.name]
			pending_positions.erase(node.name)
		node.health_changed.connect(update_health_bar)
		local_player = node

@rpc("authority", "reliable")
func _set_player_spawn_position(peer_name: String, pos: Vector3):
	var player = get_node_or_null(peer_name)
	if player:
		player.position = pos
	else:
		pending_positions[peer_name] = pos

func _grid_path_steps(from_col: int, from_row: int, to_col: int, to_row: int) -> int:
	if from_col == to_col and from_row == to_row:
		return 0
	if not _is_open(from_col, from_row) or not _is_open(to_col, to_row):
		return -1

	var map_data = wall_gen.map
	var rows = map_data.size()
	var cols = map_data[0].size()
	var visited = {}
	var queue = [{col = from_col, row = from_row, dist = 0}]
	visited[str(from_col) + "," + str(from_row)] = true
	var dirs = [[0, -1], [0, 1], [-1, 0], [1, 0]]

	while queue.size() > 0:
		var curr = queue.pop_front()
		for d in dirs:
			var nc = curr.col + d[0]
			var nr = curr.row + d[1]
			if nc >= 0 and nc < cols and nr >= 0 and nr < rows:
				var key = str(nc) + "," + str(nr)
				if not visited.has(key) and _is_open(nc, nr):
					if nc == to_col and nr == to_row:
						return curr.dist + 1
					visited[key] = true
					queue.append({col = nc, row = nr, dist = curr.dist + 1})
	return -1

func _is_open(col: int, row: int) -> bool:
	if row < 0 or row >= wall_gen.map.size() or col < 0 or col >= wall_gen.map[0].size():
		return false
	return wall_gen.map[row][col] == 0

func upnp_setup():
	var upnp = UPNP.new()
	
	var discover_result = upnp.discover()
	assert(discover_result == UPNP.UPNP_RESULT_SUCCESS, \
		"UPNP Discover Failed! Error %s" % discover_result)

	assert(upnp.get_gateway() and upnp.get_gateway().is_valid_gateway(), \
		"UPNP Invalid Gateway!")

	var map_result = upnp.add_port_mapping(PORT)
	assert(map_result == UPNP.UPNP_RESULT_SUCCESS, \
		"UPNP Port Mapping Failed! Error %s" % map_result)
	
	print("Success! Join Address: %s" % upnp.query_external_address())
