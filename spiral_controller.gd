extends Node

const SPIRAL_PITCH := 42.0
const SPIRAL_CLEAR_RADIUS := 4.0
const SPIRAL_FADE_WIDTH := 2.0
const SPIRAL_ROTATION_SPEED := 0.35

# Independent skybox controls.
const SKY_ROTATION_SPEED := 0.8

var _wall_generator: Node
var _spiral_material: ShaderMaterial
var _camera: Camera3D
var _player: Node3D

var _active := false
var _mesh_records: Dictionary = {}

var _phase: float = 0.0
var _sky_phase: float = 0.0

var _smooth_axis: Vector3 = Vector3(1.0, 0.0, 0.0)
var _target_axis: Vector3 = Vector3(1.0, 0.0, 0.0)

# Sky resources.
var _environment: Environment
var _spiral_sky: Sky
var _spiral_sky_material: ShaderMaterial

var _original_sky: Sky
var _original_sky_material: Material

var _original_background_mode: int
var _original_sky_process_mode: int
var _original_sky_radiance_size: int

var _created_camera_environment := false


func configure(
	wall_generator: Node,
	material: ShaderMaterial,
	camera: Camera3D
) -> void:
	print("SPIRAL CONTROLLER CONFIGURED")
	_wall_generator = wall_generator
	_spiral_material = material
	_camera = camera

	if _spiral_material:
		_spiral_material.shader = preload("res://spiral_level.gdshader")

		_spiral_material.set_shader_parameter("spiral_center", Vector3.ZERO)
		_spiral_material.set_shader_parameter("spiral_axis", Vector3(1, 0, 0))
		_spiral_material.set_shader_parameter("spiral_pitch", SPIRAL_PITCH)
		_spiral_material.set_shader_parameter("spiral_clear_radius", SPIRAL_CLEAR_RADIUS)
		_spiral_material.set_shader_parameter("spiral_fade_width", SPIRAL_FADE_WIDTH)
		_spiral_material.set_shader_parameter("spiral_phase", 0.0)
		_spiral_material.set_shader_parameter("spiral_amount", 0.0)

		_spiral_material.set_shader_parameter("spiral_albedo", Vector3(0.6, 0.6, 0.6))
		_spiral_material.set_shader_parameter("spiral_metallic", 1.0)
		_spiral_material.set_shader_parameter("spiral_roughness", 0.0)

	_setup_spiral_sky()


func _setup_spiral_sky() -> void:
	# Always prefer the camera currently rendering this viewport.
	# Camera3D environment takes priority over WorldEnvironment.
	var viewport_camera := get_viewport().get_camera_3d()

	if viewport_camera:
		_camera = viewport_camera

	if _camera == null or not is_instance_valid(_camera):
		return

	_environment = _camera.environment

	if _environment == null:
		var world := _camera.get_world_3d()

		if world:
			_environment = world.environment

	if _environment == null:
		push_error("SPIRAL SKY: No active Environment found.")
		return

	_original_background_mode = _environment.background_mode
	_original_sky = _environment.sky

	# Reuse the existing Sky resource when possible.
	if _original_sky:
		_spiral_sky = _original_sky
		_original_sky_material = _spiral_sky.sky_material
		_original_sky_process_mode = _spiral_sky.process_mode
		_original_sky_radiance_size = _spiral_sky.radiance_size
	else:
		_spiral_sky = Sky.new()
		_original_sky_material = null
		_original_sky_process_mode = _spiral_sky.process_mode
		_original_sky_radiance_size = _spiral_sky.radiance_size

	# Preserve a panorama from the original sky material.
	var panorama: Texture2D = null

	if _original_sky_material is PanoramaSkyMaterial:
		var panorama_material := _original_sky_material as PanoramaSkyMaterial
		panorama = panorama_material.panorama

	elif _original_sky_material is ShaderMaterial:
		var old_shader := _original_sky_material as ShaderMaterial
		var old_panorama: Variant = old_shader.get_shader_parameter("sky_panorama")

		if old_panorama is Texture2D:
			panorama = old_panorama

	# Create the independent spiral sky shader.
	_spiral_sky_material = ShaderMaterial.new()
	_spiral_sky_material.shader = preload("res://spiral_sky.gdshader")

	_spiral_sky_material.set_shader_parameter(
		"use_panorama",
		panorama != null
	)

	if panorama:
		_spiral_sky_material.set_shader_parameter(
			"sky_panorama",
			panorama
		)

	_spiral_sky_material.set_shader_parameter(
		"sky_spiral_axis",
		Vector3.UP
	)

	_spiral_sky_material.set_shader_parameter(
		"kaleidoscope_segments",
		2
	)

	_spiral_sky_material.set_shader_parameter(
		"sky_spiral_amount",
		1.0
	)


func set_player(player: Node3D) -> void:
	_player = player

	if _active:
		_lock_spiral_axis()


func _process(delta: float) -> void:
	if not _active:
		return

	if not _spiral_material:
		return

	# Independent continuous rotation.
	_phase = fposmod(
		_phase + delta * SPIRAL_ROTATION_SPEED,
		TAU
	)

	_sky_phase = fposmod(
		_sky_phase + delta * SKY_ROTATION_SPEED,
		TAU
	)

	# Update the skybox spiral independently.
	if _spiral_sky_material:
		_spiral_sky_material.set_shader_parameter(
			"sky_spiral_phase",
			_sky_phase
		)

	var center: Vector3

	if _player and is_instance_valid(_player):
		center = _player.global_position

	elif _camera and is_instance_valid(_camera):
		center = _camera.global_position

	else:
		return

	_spiral_material.set_shader_parameter("spiral_center", center)
	_spiral_material.set_shader_parameter("spiral_axis", _smooth_axis)
	_spiral_material.set_shader_parameter("spiral_phase", _phase)
	_spiral_material.set_shader_parameter("spiral_amount", 1.0)

	_apply_spiral_material(center)


func _lock_spiral_axis() -> void:
	var source: Node3D = null

	if _player and is_instance_valid(_player):
		source = _player

	elif _camera and is_instance_valid(_camera):
		source = _camera

	if source == null:
		return

	var forward: Vector3 = -source.global_basis.z.normalized()
	var horizontal_forward := Vector3(
		forward.x,
		0.0,
		forward.z
	)

	if horizontal_forward.length_squared() < 0.0001:
		horizontal_forward = Vector3(1.0, 0.0, 0.0)

	_target_axis = horizontal_forward.normalized()
	_smooth_axis = _target_axis


func _apply_spiral_material(center: Vector3) -> void:
	if _wall_generator == null or not is_instance_valid(_wall_generator):
		return

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_wall_generator, meshes)

	var wall_material = _wall_generator.get("wall_material")
	var spin_material = _wall_generator.get("spin_material")

	for mesh in meshes:
		if not is_instance_valid(mesh):
			continue

		if mesh.name == "LiquidFloor" or mesh.name == "Floor":
			continue

		if not _mesh_records.has(mesh):
			var original_material = mesh.material_override

			var is_target_material := (
				(wall_material != null and original_material == wall_material)
				or (spin_material != null and original_material == spin_material)
				or original_material == _spiral_material
			)

			if not is_target_material:
				continue

			_mesh_records[mesh] = original_material

		var dist: float = center.distance_to(mesh.global_position)

		if dist <= 200.0:
			mesh.material_override = _spiral_material


func set_active(active: bool) -> void:
	print("SPIRAL CONTROLLER SET ACTIVE: ", active)
	if active == _active:
		return

	_active = active

	if active:
		_phase = 0.0
		_sky_phase = 0.0
		_mesh_records.clear()

		_lock_spiral_axis()

		# Activate the spiral skybox.
		if _environment and _spiral_sky:
			_environment.background_mode = Environment.BG_SKY

			_environment.sky = _spiral_sky
			_spiral_sky.sky_material = _spiral_sky_material

			# Realtime radiance updates for moving reflections.
			_spiral_sky.process_mode = Sky.PROCESS_MODE_REALTIME
			_spiral_sky.radiance_size = Sky.RADIANCE_SIZE_256

			print("SPIRAL SKY ACTIVE")
			print("Environment: ", _environment)
			print("Sky: ", _environment.sky)
			print("Sky material: ", _environment.sky.sky_material)
			print("Background mode: ", _environment.background_mode)

		if _spiral_material:
			_spiral_material.set_shader_parameter("spiral_phase", 0.0)
			_spiral_material.set_shader_parameter("spiral_amount", 1.0)

	else:
		if _spiral_material:
			_spiral_material.set_shader_parameter("spiral_amount", 0.0)

		_restore_mesh_materials()
		_restore_spiral_sky()


func _restore_spiral_sky() -> void:
	if _spiral_sky:
		_spiral_sky.sky_material = _original_sky_material
		_spiral_sky.process_mode = _original_sky_process_mode
		_spiral_sky.radiance_size = _original_sky_radiance_size

	if _environment:
		_environment.sky = _original_sky
		_environment.background_mode = _original_background_mode

	if _created_camera_environment and _camera and is_instance_valid(_camera):
		_camera.environment = null
		_created_camera_environment = false


func _restore_mesh_materials() -> void:
	for mesh_variant in _mesh_records.keys():
		var mesh := mesh_variant as MeshInstance3D

		if is_instance_valid(mesh):
			mesh.material_override = _mesh_records[mesh_variant]

	_mesh_records.clear()


func is_active() -> bool:
	return _active


func unwarp_position(pos: Vector3) -> Vector3:
	return pos


func _collect_meshes(
	node: Node,
	output: Array[MeshInstance3D]
) -> void:
	if node == null or not is_instance_valid(node):
		return

	for child in node.get_children():
		if child is MeshInstance3D:
			output.append(child)

		_collect_meshes(child, output)


func _subdivision_count(length: float) -> int:
	return clampi(int(ceil(length / 0.75)), 1, 64)
