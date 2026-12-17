extends Node

const TILE_SIZE = 4.0
const WALL_HEIGHT = 8.0
const ANGLE_LERP = 2.0
const POS_LERP = 16.0

var wall_material: ShaderMaterial
var spin_material: ShaderMaterial
var spiral_material: ShaderMaterial
var kaleidoscope_level_material: ShaderMaterial
var kaleido_duplicates: Array = []
var player_pos = Vector2.ZERO
var movement_frequency = 0.05
var spin_walls = []
var fw = 0.0
var fd = 0.0
var wall_collision_shapes = []
var static_grid = {}
var current_angle = 0.0
var server_angle = 0.0

var kaleido_sources: Array[MeshInstance3D] = []
var kaleido_hidden_sources: Array[MeshInstance3D] = []
var kaleido_source_visibility = {}

var kaleido_active = false

var kaleido_gpu_instance: MultiMeshInstance3D
var kaleido_gpu_multimesh: MultiMesh
var kaleido_sky_instance: MultiMeshInstance3D
var kaleido_sky_multimesh: MultiMesh
var kaleido_gpu_material: ShaderMaterial

var kaleido_last_source_transforms: Dictionary = {}

var kaleido_smoothed_center: Vector3 = Vector3.ZERO
var kaleido_previous_player_position: Vector3 = Vector3.ZERO

const KALEIDO_CENTER_SMOOTHING = 0.15
const KALEIDO_MOVEMENT_SENSITIVITY = 0.5

var kaleido_phase: float = 0.0
var kaleido_previous_actor_positions: Dictionary = {}

const KALEIDO_PHASE_STRENGTH = 0.015

# Sky kaleidoscope resources.
var kaleido_sky_material: ShaderMaterial
var kaleido_environment: Environment
var kaleido_original_sky: Sky
var kaleido_original_sky_material: Material
var kaleido_original_background_mode: int
var kaleido_original_sky_process_mode: int
var kaleido_original_sky_radiance_size: int

var floor_mesh: MeshInstance3D = null

const KALEIDO_DEFAULT_SECTOR_COUNT := 6
const KALEIDO_ALL_DIRECTIONS_SECTOR_COUNT := 8
const KALEIDO_VERTICAL_COUNT := 2

var kaleido_sector_count := KALEIDO_DEFAULT_SECTOR_COUNT
var kaleido_all_directions_enabled := false
var kaleido_3d_words: Array[PackedInt32Array] = []
var kaleido_last_camera_position := Vector3.ZERO

var fps_canvas: CanvasLayer
var fps_label: Label
var fps_time = 0.0
var fps_frames = 0

var map = [
	[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],
	[1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1],
	[1,1,0,0,0,1,0,1,0,1,0,1,0,0,0,1,0,0,0,1],
	[1,0,0,1,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,1],
	[1,0,1,0,1,0,1,0,0,0,1,0,1,0,1,0,1,0,1,1],
	[1,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,1],
	[1,0,0,1,0,0,0,1,0,1,0,0,0,1,0,0,0,0,0,1],
	[1,0,0,0,0,1,0,0,0,0,0,1,0,0,0,0,0,0,0,1],
	[1,1,0,0,0,1,0,0,0,0,0,1,0,0,0,1,0,1,0,1],
	[1,0,0,1,0,0,0,0,0,1,0,0,0,1,0,0,0,0,0,1],
	[1,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,1],
	[1,0,0,0,0,1,0,0,0,0,0,1,0,0,0,0,0,1,0,1],
	[1,0,0,0,0,1,0,0,0,0,0,1,0,0,0,0,0,0,0,1],
	[1,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,1],
	[1,1,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,1],
	[1,0,0,1,0,0,0,0,0,0,0,1,0,0,0,1,0,0,0,1],
	[1,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,1,0,0,1],
	[1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1],
	[1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,1],
	[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],
]

func _ready():
	generate()
	_create_sky_kaleidoscope()

	var canvas = CanvasLayer.new()
	canvas.layer = 9999
	add_child(canvas)
	fps_canvas = canvas

	fps_label = Label.new()
	fps_label.position = Vector2(10, 10)
	fps_label.add_theme_font_size_override("font_size", 24)
	fps_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	canvas.add_child(fps_label)

func generate():
	_env_node = get_parent().get_node_or_null("WorldEnvironment")
	if _env_node:
		_original_env_brightness = _env_node.environment.tonemap_exposure

	for child in get_children():
		if child == fps_canvas:
			continue
		child.queue_free()
	spin_walls.clear()
	static_grid.clear()
	frozen_walls.clear()
	_original_materials.clear()
	_original_meshes.clear()

	wall_material = ShaderMaterial.new()
	wall_material.shader = preload("res://wall_warp.gdshader")

	spin_material = ShaderMaterial.new()
	spin_material.shader = preload("res://wall_spin.gdshader")

	for row in range(map.size()):
		for col in range(map[row].size()):
			if map[row][col] == 1:
				var pos = Vector3(col * TILE_SIZE, WALL_HEIGHT * 0.5, row * TILE_SIZE)
				var m = MeshInstance3D.new()
				m.mesh = create_wall_mesh()
				m.name = "KaleidoBaseWall"
				m.add_to_group("kaleido_base_walls")
				m.position = pos
				m.material_override = wall_material
				add_child(m)

				var m2 = MeshInstance3D.new()
				m2.mesh = create_wall_mesh()
				m2.name = "KaleidoSpinWall"
				m2.add_to_group("kaleido_spin_walls")
				m2.position = pos
				m2.material_override = spin_material
				add_child(m2)
				spin_walls.append({mesh = m2, grid_col = col, grid_row = row})

				var wall_body = StaticBody3D.new()
				wall_body.position = pos
				var wall_shape = CollisionShape3D.new()
				var wall_box = BoxShape3D.new()
				wall_box.size = Vector3(TILE_SIZE, WALL_HEIGHT, TILE_SIZE)
				wall_shape.shape = wall_box
				wall_body.add_child(wall_shape)
				add_child(wall_body)
				wall_collision_shapes.append(wall_shape)

				static_grid[str(col) + "," + str(row)] = true

	fw = map[0].size() * TILE_SIZE
	fd = map.size() * TILE_SIZE
	var floor_pos = Vector3(fw * 0.5, -0.25, fd * 0.5)
	floor_mesh = create_floor_mesh(fw, fd, floor_pos)
	var floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.05, 0.08, 0.18)
	floor_mat.metallic = 0.0
	floor_mat.roughness = 1.0
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)

	var floor_body = StaticBody3D.new()
	floor_body.position = floor_pos
	var floor_shape = CollisionShape3D.new()
	var floor_box = BoxShape3D.new()
	floor_box.size = Vector3(fw, 0.5, fd)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	add_child(floor_body)

	var plat_mat = StandardMaterial3D.new()
	plat_mat.albedo_color = Color(0.1, 0.1, 0.15)
	plat_mat.metallic = 1.0
	plat_mat.roughness = 0.0

	var stair_mat = StandardMaterial3D.new()
	stair_mat.albedo_color = Color(0.15, 0.12, 0.08)
	stair_mat.metallic = 0.8
	stair_mat.roughness = 0.3

	var open_cells = []
	for row in range(1, map.size() - 1):
		for col in range(1, map[row].size() - 1):
			if map[row][col] == 0:
				open_cells.append(Vector2(col, row))

	open_cells.shuffle()

	var platform_count = 4
	var used_cells = {}
	for i in range(platform_count):
		var cell = null
		for c in open_cells:
			var key = str(c.x) + "," + str(c.y)
			if not used_cells.has(key):
				cell = c
				used_cells[key] = true
				break
		if not cell:
			break
		var cx = cell.x * TILE_SIZE
		var cz = cell.y * TILE_SIZE
		var height = WALL_HEIGHT

		var plat = StaticBody3D.new()
		plat.position = Vector3(cx, height, cz)
		var plat_mesh = MeshInstance3D.new()
		var plat_box = BoxMesh.new()
		plat_box.size = Vector3(TILE_SIZE * 0.8, 0.3, TILE_SIZE * 0.8)
		plat_mesh.mesh = plat_box
		plat_mesh.material_override = plat_mat
		plat.add_child(plat_mesh)

		var plat_shape = CollisionShape3D.new()
		var pbox = BoxShape3D.new()
		pbox.size = Vector3(TILE_SIZE * 0.8, 0.3, TILE_SIZE * 0.8)
		plat_shape.shape = pbox
		plat.add_child(plat_shape)
		add_child(plat)

		var dirs = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
		var valid_dirs = []
		for d in dirs:
			var blocked = false
			for s in range(1, 4):
				var check_col = int(round((cx + d.x * TILE_SIZE * s) / TILE_SIZE))
				var check_row = int(round((cz + d.z * TILE_SIZE * s) / TILE_SIZE))
				if check_row < 0 or check_row >= map.size() or check_col < 0 or check_col >= map[0].size():
					blocked = true
					break
				if map[check_row][check_col] == 1:
					blocked = true
					break
			if not blocked:
				valid_dirs.append(d)

		if valid_dirs.is_empty():
			continue
		var stair_dir = valid_dirs[randi() % valid_dirs.size()]

		for q in range(1, 4):
			var sc = int(round((cx + stair_dir.x * TILE_SIZE * q) / TILE_SIZE))
			var sr = int(round((cz + stair_dir.z * TILE_SIZE * q) / TILE_SIZE))
			used_cells[str(sc) + "," + str(sr)] = true

		var step_count = 20
		for s in range(step_count):
			var t = float(s + 1) / step_count
			var sy = TILE_SIZE * 0.3 + height * t
			var offset = stair_dir * TILE_SIZE * 3.0 * t

			var step = StaticBody3D.new()
			step.position = Vector3(cx, sy, cz) + offset
			var step_mesh = MeshInstance3D.new()
			var sbox = BoxMesh.new()
			sbox.size = Vector3(TILE_SIZE * 0.7, 0.35, TILE_SIZE * 0.7)
			step_mesh.mesh = sbox
			step_mesh.material_override = stair_mat
			step.add_child(step_mesh)

			var sshape = CollisionShape3D.new()
			var sbox_shape = BoxShape3D.new()
			sbox_shape.size = Vector3(TILE_SIZE * 0.7, 0.35, TILE_SIZE * 0.7)
			sshape.shape = sbox_shape
			step.add_child(sshape)
			add_child(step)

func _process(delta):
	fps_frames += 1
	fps_time += delta
	if fps_time >= 1.0:
		fps_label.text = "FPS: " + str(fps_frames)
		fps_time = 0.0
		fps_frames = 0

	if spin_walls.size() == 0:
		return

	if spiral_active or kaleido_active:
		return

	var total = 0.0
	for p in get_parent().get_children():
		if p is CharacterBody3D:
			total += p.position.x + p.position.z
	var raw_angle = total * movement_frequency

	if server_angle == 0.0 and raw_angle != 0.0:
		server_angle = raw_angle
		current_angle = raw_angle
	else:
		server_angle = lerp(server_angle, raw_angle, ANGLE_LERP * delta)

	if multiplayer.multiplayer_peer and multiplayer.multiplayer_peer.get_connection_status() == 2 and multiplayer.is_server():
		rpc("_sync_angle", server_angle)

	current_angle = lerp(current_angle, server_angle, ANGLE_LERP * delta)

	var center = Vector2(40.0, 40.0)
	var c = cos(current_angle)
	var s = sin(current_angle)

	for sw in spin_walls:
		if sw.has("frozen") and sw.frozen:
			continue
		var gx = sw.grid_col * TILE_SIZE
		var gz = sw.grid_row * TILE_SIZE
		var off = Vector2(gx, gz) - center
		var rot = Vector2(off.x * c - off.y * s, off.x * s + off.y * c)
		var target_pos = center + rot

		var target = Vector3(target_pos.x, WALL_HEIGHT * 0.5, target_pos.y)
		sw.mesh.position = sw.mesh.position.lerp(target, POS_LERP * delta)

		var sx = 1.0 + sin(total * 0.04 + sw.grid_col * 1.7) * 0.5 + cos(total * 0.025 + sw.grid_row * 2.3) * 0.2
		var sz = 1.0 + sin(total * 0.035 + sw.grid_row * 1.9) * 0.45 + cos(total * 0.04 + sw.grid_col * 1.1) * 0.3
		sw.mesh.scale = Vector3(sx, 1.0, sz)

@rpc("authority", "call_local", "unreliable")
func _sync_angle(angle: float):
	server_angle = angle

func _freeze_spin_walls():
	for sw in spin_walls:
		sw.frozen = true

func _unfreeze_spin_walls():
	for sw in spin_walls:
		if sw.has("frozen"):
			sw.frozen = false

func _set_wall_collisions(enabled: bool):
	for shape in wall_collision_shapes:
		if is_instance_valid(shape):
			shape.disabled = not enabled

func create_wall_mesh() -> BoxMesh:
	var m = BoxMesh.new()
	m.size = Vector3(TILE_SIZE, WALL_HEIGHT, TILE_SIZE)
	return m

func create_floor_mesh(w, d, pos) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	m.name = "Floor"
	var mesh = BoxMesh.new()
	mesh.size = Vector3(w, 0.5, d)
	m.mesh = mesh
	m.position = pos
	return m

func get_wall_material() -> ShaderMaterial:
	if not wall_material:
		wall_material = ShaderMaterial.new()
		wall_material.shader = preload("res://wall_warp.gdshader")
	return wall_material

var frozen_walls = []

func spawn_cage(origin: Vector3):
	var cage_radius = TILE_SIZE * 1.3
	var count = 8

	var ring = MeshInstance3D.new()
	ring.mesh = CylinderMesh.new()
	ring.mesh.top_radius = cage_radius - 0.2
	ring.mesh.bottom_radius = cage_radius - 0.2
	ring.mesh.height = 0.2
	ring.position = origin + Vector3(0, 0.5, 0)
	ring.scale = Vector3(0.3, 1, 0.3)
	var rmat = StandardMaterial3D.new()
	rmat.albedo_color = Color(0.2, 0.5, 1)
	rmat.emission_enabled = true
	rmat.emission = Color(0.1, 0.4, 1)
	rmat.emission_energy_multiplier = 8.0
	rmat.no_depth_test = true
	ring.material_override = rmat
	add_child(ring)
	var t = create_tween()
	t.tween_property(ring, "scale", Vector3(1.5, 1, 1.5), 0.4)
	t.parallel().tween_property(rmat, "emission_energy_multiplier", 0.0, 0.4)
	t.tween_callback(ring.queue_free)

	for i in range(count):
		var angle = float(i) / count * PI * 2.0
		var pos = origin + Vector3(cos(angle), 0, sin(angle)) * cage_radius
		pos.y = WALL_HEIGHT * 0.5

		var frozen = StaticBody3D.new()
		frozen.name = "FrozenWall"
		frozen.position = pos
		frozen.collision_layer = 1

		var fm = MeshInstance3D.new()
		fm.mesh = create_wall_mesh()
		fm.mesh.size = Vector3(TILE_SIZE, WALL_HEIGHT * 2.0, TILE_SIZE)
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.8, 0.9, 1.0)
		mat.metallic = 1.0
		mat.roughness = 0.0
		mat.emission_enabled = true
		mat.emission = Color(0.05, 0.2, 0.6)
		mat.emission_energy_multiplier = 1.5
		fm.material_override = mat
		frozen.add_child(fm)

		var shape = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(TILE_SIZE, WALL_HEIGHT * 2.0, TILE_SIZE)
		shape.shape = box
		frozen.add_child(shape)

		add_child(frozen)
		frozen_walls.append({node = frozen, grid_col = -1, grid_row = -1})

func unfreeze_nearby(origin: Vector3, radius: float):
	for i in range(frozen_walls.size() - 1, -1, -1):
		var fw = frozen_walls[i]
		var fdx = fw.node.position.x - origin.x
		var fdz = fw.node.position.z - origin.z
		if fdx * fdx + fdz * fdz > radius * radius:
			continue
		var col = fw.grid_col
		var row = fw.grid_row
		fw.node.queue_free()
		frozen_walls.remove_at(i)

		for sw in spin_walls:
			if sw.grid_col == col and sw.grid_row == row and sw.has("frozen") and sw.frozen:
				sw.frozen = false
				sw.mesh.visible = true
				break

	for sw in spin_walls:
		if sw.has("frozen") and sw.frozen:
			var sdx = sw.mesh.position.x - origin.x
			var sdz = sw.mesh.position.z - origin.z
			if sdx * sdx + sdz * sdz < radius * radius:
				sw.frozen = false
				sw.mesh.visible = true

func unfreeze_wall_at_pos(hit_pos: Vector3) -> bool:
	for fw in frozen_walls:
		if fw.node.position.distance_to(hit_pos) < TILE_SIZE * 5.0:
			var col = fw.grid_col
			var row = fw.grid_row
			fw.node.queue_free()
			frozen_walls.erase(fw)

			for sw in spin_walls:
				if sw.grid_col == col and sw.grid_row == row and sw.has("frozen") and sw.frozen:
					sw.frozen = false
					sw.mesh.visible = true
					return true

	for sw in spin_walls:
		if sw.has("frozen") and sw.frozen:
			if sw.mesh.position.distance_to(hit_pos) < TILE_SIZE * 5.0:
				sw.frozen = false
				sw.mesh.visible = true
				return true
	return false

func freeze_wall_at_pos(hit_pos: Vector3) -> bool:
	var nearest_sw = null
	var nearest_dist = TILE_SIZE * 3.0

	for sw in spin_walls:
		if sw.has("frozen") and sw.frozen:
			continue
		var d = sw.mesh.position.distance_to(hit_pos)
		if d < nearest_dist:
			nearest_dist = d
			nearest_sw = sw

	if nearest_sw:
		var pos = nearest_sw.mesh.position
		var col = nearest_sw.grid_col
		var row = nearest_sw.grid_row

		var too_close = false
		for child in get_parent().get_children():
			if child is CharacterBody3D:
				if child.global_position.distance_to(pos) < TILE_SIZE * 2.0:
					too_close = true
					break

		if too_close:
			return false

		nearest_sw.frozen = true
		nearest_sw.mesh.visible = false

		var frozen = StaticBody3D.new()
		frozen.name = "FrozenWall"
		frozen.position = pos
		frozen.collision_layer = 1

		var fm = MeshInstance3D.new()
		fm.mesh = create_wall_mesh()
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.8, 0.9, 1.0)
		mat.metallic = 1.0
		mat.roughness = 0.0
		mat.emission_enabled = true
		mat.emission = Color(0.05, 0.2, 0.6)
		mat.emission_energy_multiplier = 1.5
		fm.material_override = mat
		frozen.add_child(fm)

		var shape = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(TILE_SIZE, WALL_HEIGHT, TILE_SIZE)
		shape.shape = box
		frozen.add_child(shape)

		add_child(frozen)
		frozen_walls.append({node = frozen, grid_col = col, grid_row = row})
		return true

	for fw in frozen_walls:
		if fw.node.position.distance_to(hit_pos) < TILE_SIZE * 5.0:
			var col = fw.grid_col
			var row = fw.grid_row
			fw.node.queue_free()
			frozen_walls.erase(fw)

			for sw in spin_walls:
				if sw.grid_col == col and sw.grid_row == row and sw.has("frozen") and sw.frozen:
					sw.frozen = false
					sw.mesh.visible = true
					return true

	for sw in spin_walls:
		if sw.has("frozen") and sw.frozen:
			if sw.mesh.position.distance_to(hit_pos) < TILE_SIZE * 5.0:
				sw.frozen = false
				sw.mesh.visible = true
				return true

	return false

var _original_materials = {}
var _original_meshes = {}
var hidden_walls = {}
var spiral_active = false
var liquid_plane: MeshInstance3D = null
var liquid_material: ShaderMaterial
var _env_node: Node = null
var _original_env_brightness: float = 1.0

func set_spiral_level(active: bool, cam: Camera3D = null):
	spiral_active = active
	if active:
		_save_originals(self)
		#_apply_spiral_visuals(self)
		_freeze_spin_walls()
		_set_wall_collisions(false)
		var floor = get_node_or_null("Floor")
		if floor:
			floor.visible = true
		# Floor is not dark blue in spiral mode.
		if floor_mesh:
			var fmat = floor_mesh.material_override
			if fmat:
				fmat.albedo_color = Color(0.6, 0.6, 0.6)
			#var plain_mat = StandardMaterial3D.new()
			#plain_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			#plain_mat.metallic = 1.0
			#plain_mat.roughness = 1.0
			#floor.material_override = plain_mat
		if _env_node:
			_env_node.environment.tonemap_exposure = 0.15
			_env_node.environment.background_energy_multiplier = 12.0
	elif not active:
		
		_restore_all_materials()
		_show_all_hidden_walls()
		_remove_liquid_floor()
		_unfreeze_spin_walls()
		_set_wall_collisions(true)
		
		if _env_node:
			_env_node.environment.tonemap_exposure = _original_env_brightness
			_env_node.environment.background_energy_multiplier = 12.0

func _make_mirror_basis(normal: Vector3) -> Basis:

	var n = normal.normalized()

	return Basis(
		Vector3(1, 0, 0) - 2.0 * n.x * n,
		Vector3(0, 1, 0) - 2.0 * n.y * n,
		Vector3(0, 0, 1) - 2.0 * n.z * n
	)


func _same_basis(a: Basis, b: Basis) -> bool:

	return (
		a.x.distance_to(b.x) < 0.0001 and
		a.y.distance_to(b.y) < 0.0001 and
		a.z.distance_to(b.z) < 0.0001
	)


func _build_kaleido_3d_group():

	# Three coordinated mirror-plane normals.
	var normals: Array[Vector3] = [
		Vector3(0, 0, 1),
		Vector3(0.5, 0.5, -sqrt(0.5)),
		Vector3(0, -1, 0)
	]

	var generators: Array[Basis] = []

	for normal in normals:
		generators.append(_make_mirror_basis(normal))

	var bases: Array[Basis] = []
	var words: Array[PackedInt32Array] = []

	bases.append(Basis())
	words.append(PackedInt32Array())

	var cursor = 0

	# Generate the complete reflection group.
	while cursor < bases.size() and bases.size() < 49:

		for generator_index in range(3):

			var candidate: Basis = (
				generators[generator_index] * bases[cursor]
			)

			var found = false

			for existing in bases:

				if _same_basis(candidate, existing):
					found = true
					break

			if not found:

				var next_word: PackedInt32Array = (
					words[cursor].duplicate()
				)

				next_word.append(generator_index)

				bases.append(candidate)
				words.append(next_word)

		cursor += 1

	if bases.size() != 48:

		push_error(
			"3D kaleidoscope group generation failed: %d transformations"
			% bases.size()
		)

		return

	kaleido_3d_words = words

	print("3D kaleidoscope transformations: ", bases.size())


func _encode_kaleido_word(word: PackedInt32Array) -> Color:

	# Three small base-3 values encode up to nine reflections.
	var chunks = [0, 0, 0]
	var multipliers = [1, 1, 1]

	for i in range(word.size()):

		var slot = int(floor(float(i) / 3.0))

		chunks[slot] += word[i] * multipliers[slot]
		multipliers[slot] *= 3

	return Color(
		float(chunks[0]),
		float(chunks[1]),
		float(chunks[2]),
		float(word.size())
	)


func toggle_kaleido_all_directions() -> void:

	kaleido_all_directions_enabled = !kaleido_all_directions_enabled

	if kaleido_all_directions_enabled:

		kaleido_sector_count = KALEIDO_ALL_DIRECTIONS_SECTOR_COUNT

		_build_kaleido_3d_group()

		if kaleido_3d_words.size() != 48:
			kaleido_all_directions_enabled = false
			kaleido_sector_count = KALEIDO_DEFAULT_SECTOR_COUNT
			return

	else:

		kaleido_sector_count = KALEIDO_DEFAULT_SECTOR_COUNT

	print("All reflection directions: ", kaleido_all_directions_enabled)

	if not kaleido_active:
		return

	_clear_kaleido_reflections()

	_create_gpu_kaleidoscope()

	update_kaleido_reflections(
		kaleido_smoothed_center,
		kaleido_last_camera_position
	)


func set_kaleidoscope_level(active: bool, player_position: Vector3 = Vector3.ZERO):

	if active:

		if kaleido_active:
			return

		kaleido_active = true

		# Initialize kaleidoscope phase animation.
		kaleido_phase = 0.0
		kaleido_smoothed_center = player_position

		if kaleido_all_directions_enabled:
			kaleido_smoothed_center.y = WALL_HEIGHT

		kaleido_last_camera_position = player_position
		kaleido_previous_player_position = player_position
		kaleido_previous_actor_positions.clear()

		for actor in get_parent().get_children():
			if actor is CharacterBody3D:
				kaleido_previous_actor_positions[actor.get_instance_id()] = actor.global_position

		# Restore the original wall arrangement.
		for sw in spin_walls:
			if is_instance_valid(sw.mesh):
				sw.mesh.position = Vector3(
					sw.grid_col * TILE_SIZE,
					WALL_HEIGHT * 0.5,
					sw.grid_row * TILE_SIZE
				)
				sw.mesh.rotation = Vector3.ZERO
				sw.mesh.scale = Vector3.ONE

		_collect_kaleido_sources(self)

		if kaleido_sources.is_empty():
			push_warning("No kaleidoscope wall sources found.")
			kaleido_active = false
			_restore_kaleido_source_visibility()
			return

		_set_wall_collisions(false)

		_create_gpu_kaleidoscope()

		update_kaleido_reflections(player_position, player_position)

		# Install cyan kaleidoscope skybox.
		_set_sky_kaleidoscope()

		# Floor is not dark blue in kaleidoscope mode.
		if floor_mesh:
			var fmat = floor_mesh.material_override
			if fmat:
				fmat.albedo_color = Color(0.6, 0.6, 0.6)

	else:
		kaleido_active = false

		_restore_kaleido_source_visibility()

		_clear_kaleido_reflections()

		_show_all_hidden_walls()

		_set_wall_collisions(true)

		# Restore dark blue skybox (with radiance) for original level.
		_set_sky_dark_blue()

		# Floor is dark blue again in original level.
		if floor_mesh:
			var fmat = floor_mesh.material_override
			if fmat:
				fmat.albedo_color = Color(0.05, 0.08, 0.18)

func _collect_kaleido_sources(node: Node):

	for child in node.get_children():

		if child is MeshInstance3D:

			var source := child as MeshInstance3D

			var is_base = source.is_in_group("kaleido_base_walls")
			var is_spin = source.is_in_group("kaleido_spin_walls")

			if (is_base or is_spin) and source.mesh != null:

				if source.visible:

					var id = source.get_instance_id()

					kaleido_source_visibility[id] = source.visible
					kaleido_hidden_sources.append(source)

					source.visible = false

					if is_spin:
						kaleido_sources.append(source)

		_collect_kaleido_sources(child)


func _restore_kaleido_source_visibility():

	for source in kaleido_hidden_sources:

		if is_instance_valid(source):

			var id = source.get_instance_id()

			source.visible = bool(
				kaleido_source_visibility.get(id, true)
			)

	kaleido_hidden_sources.clear()
	kaleido_source_visibility.clear()
	kaleido_sources.clear()


func _save_originals(node: Node):
	for child in node.get_children():
		if child is MeshInstance3D:
			var id = child.get_instance_id()
			if not _original_materials.has(id):
				_original_materials[id] = child.material_override
				_original_meshes[id] = child.mesh
		_save_originals(child)

func _apply_spiral_visuals(node: Node):
	for child in node.get_children():
		if child is MeshInstance3D:
			if child.mesh is BoxMesh:
				var curved_mesh := (child.mesh as BoxMesh).duplicate() as BoxMesh
				curved_mesh.subdivide_width = _spiral_subdivisions(curved_mesh.size.x)
				curved_mesh.subdivide_height = _spiral_subdivisions(curved_mesh.size.y)
				curved_mesh.subdivide_depth = _spiral_subdivisions(curved_mesh.size.z)
				child.mesh = curved_mesh

			child.material_override = spiral_material

		_apply_spiral_visuals(child)

func _collect_and_override_kaleidoscope(node: Node):
	for child in node.get_children():
		if child is MeshInstance3D:
			var id = child.get_instance_id()
			_original_materials[id] = child.material_override
			_original_meshes[id] = child.mesh

			# No subdivisions needed for triangle clipping.
			child.material_override = kaleidoscope_level_material

		_collect_and_override_kaleidoscope(child)

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			output.append(child)
		_collect_meshes(child, output)

func _create_gpu_kaleidoscope():
	var box = BoxMesh.new()
	box.size = Vector3(TILE_SIZE, WALL_HEIGHT, TILE_SIZE)
	box.subdivide_width = 8
	box.subdivide_height = 16
	box.subdivide_depth = 8

	if kaleido_all_directions_enabled and kaleido_3d_words.is_empty():
		_build_kaleido_3d_group()

	var transform_count = (
		kaleido_3d_words.size()
		if kaleido_all_directions_enabled
		else kaleido_sector_count
	)

	var total_instances = kaleido_sources.size() * transform_count

	# GROUND MULTIMESH
	kaleido_gpu_multimesh = MultiMesh.new()
	kaleido_gpu_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	kaleido_gpu_multimesh.use_custom_data = true
	kaleido_gpu_multimesh.mesh = box
	kaleido_gpu_multimesh.instance_count = total_instances
	kaleido_gpu_multimesh.visible_instance_count = total_instances
	kaleido_gpu_multimesh.custom_aabb = AABB(
		Vector3(-512, -512, -512),
		Vector3(1024, 1024, 1024)
	)

	# SKY MULTIMESH
	kaleido_sky_multimesh = MultiMesh.new()
	kaleido_sky_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	kaleido_sky_multimesh.use_custom_data = true
	kaleido_sky_multimesh.mesh = box
	var sky_count = 0 if kaleido_all_directions_enabled else total_instances

	kaleido_sky_multimesh.instance_count = sky_count
	kaleido_sky_multimesh.visible_instance_count = sky_count
	kaleido_sky_multimesh.custom_aabb = AABB(
		Vector3(-512, -512, -512),
		Vector3(1024, 1024, 1024)
	)

	# GROUND INSTANCE
	kaleido_gpu_instance = MultiMeshInstance3D.new()
	kaleido_gpu_instance.name = "KaleidoGroundGPU"
	kaleido_gpu_instance.multimesh = kaleido_gpu_multimesh
	kaleido_gpu_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(kaleido_gpu_instance)
	kaleido_gpu_instance.visible = true

	# SKY INSTANCE
	kaleido_sky_instance = MultiMeshInstance3D.new()
	kaleido_sky_instance.name = "KaleidoSkyGPU"
	kaleido_sky_instance.multimesh = kaleido_sky_multimesh
	kaleido_sky_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(kaleido_sky_instance)
	kaleido_sky_instance.visible = not kaleido_all_directions_enabled

	# SHARED SHADER MATERIAL
	kaleido_gpu_material = ShaderMaterial.new()
	kaleido_gpu_material.shader = preload("res://kaleidoscope_geometry_gpu.gdshader")

	kaleido_gpu_instance.material_override = kaleido_gpu_material
	kaleido_sky_instance.material_override = kaleido_gpu_material

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_3d_mode",
		kaleido_all_directions_enabled
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_wall_top_y",
		8.0
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_clear_radius",
		3.0
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_emission",
		0.15
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_slice",
		TAU / float(kaleido_sector_count)
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_center",
		kaleido_smoothed_center
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_camera_position",
		kaleido_last_camera_position
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_phase",
		kaleido_phase
	)

	kaleido_last_source_transforms.clear()

func _create_sky_kaleidoscope():
	var cam := get_parent().get_node_or_null("Camera3D")
	if cam:
		kaleido_environment = cam.environment
		if not kaleido_environment:
			var w: World3D = cam.get_world_3d()
			if w:
				kaleido_environment = w.environment

		if kaleido_environment:
			kaleido_original_background_mode = kaleido_environment.background_mode
			kaleido_original_sky = kaleido_environment.sky

			if kaleido_original_sky:
				kaleido_original_sky_material = kaleido_original_sky.sky_material
				kaleido_original_sky_process_mode = kaleido_original_sky.process_mode
				kaleido_original_sky_radiance_size = kaleido_original_sky.radiance_size
			else:
				kaleido_original_sky_material = null

			# Create sky kaleidoscope material (not installed yet).
			kaleido_sky_material = ShaderMaterial.new()
			kaleido_sky_material.shader = preload("res://spiral_sky.gdshader")

			kaleido_sky_material.set_shader_parameter("use_panorama", false)
			kaleido_sky_material.set_shader_parameter("sky_spiral_axis", Vector3.UP)
			kaleido_sky_material.set_shader_parameter("kaleidoscope_segments", 2)
			kaleido_sky_material.set_shader_parameter("sky_spiral_amount", 1.0)

			# Install dark blue sky (kaleidoscope sky material tinted dark blue) for original level.
			_set_sky_dark_blue()

func _set_sky_dark_blue():
	if not kaleido_environment:
		return

	# Dark blue sky for original level — radiates for cube reflections.
	kaleido_environment.background_mode = Environment.BG_SKY
	kaleido_environment.background_energy_multiplier = 12.0

	if not kaleido_sky_material:
		return

	kaleido_sky_material.set_shader_parameter("sky_color", Color(0.05, 0.08, 0.18))

	if kaleido_original_sky:
		# Only swap the material — never reassign the Sky resource.
		kaleido_environment.sky.sky_material = kaleido_sky_material
	else:
		var new_sky = Sky.new()
		new_sky.sky_material = kaleido_sky_material
		new_sky.process_mode = Sky.PROCESS_MODE_REALTIME
		new_sky.radiance_size = Sky.RADIANCE_SIZE_256
		kaleido_environment.sky = new_sky

	if kaleido_environment.sky:
		kaleido_environment.sky.process_mode = Sky.PROCESS_MODE_REALTIME
		kaleido_environment.sky.radiance_size = Sky.RADIANCE_SIZE_256

func _set_sky_kaleidoscope():
	if not kaleido_environment:
		return

	kaleido_environment.background_mode = Environment.BG_SKY
	kaleido_environment.background_energy_multiplier = 1.0

	if not kaleido_sky_material:
		return

	kaleido_sky_material.set_shader_parameter("sky_color", Color(1.0, 1.0, 1.0))

	if kaleido_original_sky:
		# Only swap the material — never reassign the Sky resource.
		kaleido_environment.sky.sky_material = kaleido_sky_material
	else:
		var new_sky = Sky.new()
		new_sky.sky_material = kaleido_sky_material
		new_sky.process_mode = Sky.PROCESS_MODE_REALTIME
		new_sky.radiance_size = Sky.RADIANCE_SIZE_256
		kaleido_environment.sky = new_sky

	if kaleido_environment.sky:
		kaleido_environment.sky.process_mode = Sky.PROCESS_MODE_REALTIME
		kaleido_environment.sky.radiance_size = Sky.RADIANCE_SIZE_256

func update_kaleido_reflections(
	player_position: Vector3,
	camera_position: Vector3,
	delta: float = 0.016
):

	if not kaleido_active:
		return

	if not kaleido_gpu_instance or not kaleido_sky_instance:
		return

	# Keep the reflection centre following the actual player.
	var center_target = player_position

	if kaleido_all_directions_enabled:
		center_target.y = WALL_HEIGHT

	var center_weight = 1.0 - exp(-10.0 * delta)

	kaleido_smoothed_center = kaleido_smoothed_center.lerp(
		center_target,
		center_weight
	)

	# Track last camera position for clearance.
	kaleido_last_camera_position = camera_position

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_slice",
		TAU / float(kaleido_sector_count)
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_center",
		kaleido_smoothed_center
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_camera_position",
		kaleido_last_camera_position
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_phase",
		kaleido_phase
	)

	# Collect movement from the player AND all AI bots.
	var total_actor_movement = 0.0

	for actor in get_parent().get_children():

		if actor is CharacterBody3D:

			var actor_id = actor.get_instance_id()
			var current_position = actor.global_position

			if kaleido_previous_actor_positions.has(actor_id):

				var previous_position: Vector3 = kaleido_previous_actor_positions[actor_id]

				var movement_distance = Vector2(
					current_position.x - previous_position.x,
					current_position.z - previous_position.z
				).length()

				total_actor_movement += movement_distance

			kaleido_previous_actor_positions[actor_id] = current_position

	# Movement drives the kaleidoscope continuously.
	kaleido_phase = fposmod(
		kaleido_phase + total_actor_movement * 0.03,
		TAU
	)

	kaleido_gpu_material.set_shader_parameter(
		"kaleido_phase",
		kaleido_phase
	)

	# Drive sky kaleidoscope with the same accumulated phase.
	if kaleido_sky_material:
		kaleido_sky_material.set_shader_parameter("sky_spiral_phase", kaleido_phase)

	var ground_inverse = kaleido_gpu_instance.global_transform.affine_inverse()
	var sky_inverse = kaleido_sky_instance.global_transform.affine_inverse()

	for source_index in range(kaleido_sources.size()):

		var source = kaleido_sources[source_index]

		if not is_instance_valid(source):
			continue

		var source_transform = source.global_transform
		var source_id = source.get_instance_id()

		if kaleido_last_source_transforms.has(source_id):
			if kaleido_last_source_transforms[source_id] == source_transform:
				continue

		kaleido_last_source_transforms[source_id] = source_transform

		var ground_transform = ground_inverse * source_transform
		var sky_transform = sky_inverse * source_transform

		var transform_count = (
			kaleido_3d_words.size()
			if kaleido_all_directions_enabled
			else kaleido_sector_count
		)

		for sector in range(transform_count):

			var instance_index = (
				source_index * transform_count + sector
			)

			if kaleido_all_directions_enabled:

				# Each instance receives one complete 3D reflection sequence.
				var word = kaleido_3d_words[sector]

				kaleido_gpu_multimesh.set_instance_transform(
					instance_index,
					ground_transform
				)

				kaleido_gpu_multimesh.set_instance_custom_data(
					instance_index,
					_encode_kaleido_word(word)
				)

				continue

			# ORIGINAL SIX-SECTOR MODE.
			var slice_angle = TAU / float(kaleido_sector_count)

			var is_mirror = (sector % 2) == 1

			var plane_angle: float

			if is_mirror:
				# Reflection plane for odd-numbered wedges.
				plane_angle = float(sector + 1) * slice_angle * 0.5
			else:
				# Rotation angle for even-numbered wedges.
				plane_angle = float(sector) * slice_angle

			var reflection_flag = 1.0 if is_mirror else 0.0

			var ground_data = Color(
				plane_angle,
				reflection_flag,
				0.0,
				float(sector)
			)

			kaleido_gpu_multimesh.set_instance_transform(
				instance_index,
				ground_transform
			)

			kaleido_gpu_multimesh.set_instance_custom_data(
				instance_index,
				ground_data
			)

			var sky_data = Color(
				plane_angle,
				reflection_flag,
				1.0,
				float(sector)
			)

			kaleido_sky_multimesh.set_instance_transform(
				instance_index,
				sky_transform
			)

			kaleido_sky_multimesh.set_instance_custom_data(
				instance_index,
				sky_data
			)


func _clear_kaleido_reflections():

	if is_instance_valid(kaleido_gpu_instance):
		kaleido_gpu_instance.queue_free()

	if is_instance_valid(kaleido_sky_instance):
		kaleido_sky_instance.queue_free()

	kaleido_gpu_instance = null
	kaleido_gpu_multimesh = null
	kaleido_sky_instance = null
	kaleido_sky_multimesh = null

	kaleido_gpu_material = null
	kaleido_last_source_transforms.clear()

func _spiral_subdivisions(length: float) -> int:
	return clampi(int(ceil(length / 0.25)), 1, 96)

func _restore_all_materials():
	_restore_recursive(self)
	_original_materials.clear()
	_original_meshes.clear()

func _restore_recursive(node: Node):
	for child in node.get_children():
		if child is MeshInstance3D and _original_materials.has(child.get_instance_id()):
			var id = child.get_instance_id()
			child.material_override = _original_materials[id]
			if _original_meshes.has(id):
				child.mesh = _original_meshes[id]
		_restore_recursive(child)

func _create_liquid_floor():
	var floor = get_node_or_null("Floor")
	if floor:
		floor.visible = true

func _remove_liquid_floor():
	if liquid_plane:
		liquid_plane.queue_free()
		liquid_plane = null
		liquid_material = null
	var floor = get_node_or_null("Floor")
	if floor:
		floor.visible = true

func _hide_walls_in_front(cam: Camera3D):
	_show_all_hidden_walls()
	hidden_walls.clear()
	var candidates = []
	_collect_walls_in_front(self, cam, candidates)
	var cam_pos = cam.global_position
	var cam_forward = -cam.global_basis.z.normalized()
	var hide_radius = 20.0
	var close_radius = 5.0
	for c in candidates:
		var wall = c[0]
		var dist = c[1]
		if dist > hide_radius:
			continue
		var to_wall = (wall.global_position - cam_pos).normalized()
		var alignment = to_wall.dot(cam_forward)
		if alignment > 0.4 or dist < close_radius:
			wall.visible = false
			hidden_walls[wall.get_instance_id()] = wall

func _collect_walls_in_front(node: Node, cam: Camera3D, candidates: Array):
	for child in node.get_children():
		if child is MeshInstance3D:
			var to_wall = (child.global_position - cam.global_position).normalized()
			var alignment = to_wall.dot(-cam.global_basis.z.normalized())
			var dist = child.global_position.distance_to(cam.global_position)
			if alignment > 0.65:
				candidates.append([child, dist])
		_collect_walls_in_front(child, cam, candidates)

func _show_all_hidden_walls():
	for dw in hidden_walls.values():
		dw.visible = true
	hidden_walls.clear()
