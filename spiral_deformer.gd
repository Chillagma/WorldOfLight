extends Node

const SPIRAL_STRENGTH := 0.15
const SPIRAL_CLEAR_RADIUS := 4.0

var _wall_generator: Node
var _spiral_material: ShaderMaterial
var _camera: Camera3D
var _player: Node3D
var _active := false
var _mesh_records: Array = []
var _phase: float = 0.0
var _smooth_axis: Vector3 = Vector3(1.0, 0.0, 0.0)
var _target_axis: Vector3 = Vector3(1.0, 0.0, 0.0)
var _last_player_pos: Vector3 = Vector3.ZERO


func configure(wall_generator: Node, material: ShaderMaterial, camera: Camera3D) -> void:
	_wall_generator = wall_generator
	_spiral_material = material
	_camera = camera
	if _spiral_material:
		_spiral_material.shader = preload("res://spiral_level.gdshader")
		_spiral_material.set_shader_parameter("spiral_center", Vector3(0, 0, 0))
		_spiral_material.set_shader_parameter("spiral_axis", Vector3(0, 1, 0))
		_spiral_material.set_shader_parameter("spiral_strength", SPIRAL_STRENGTH)
		_spiral_material.set_shader_parameter("spiral_clear_radius", SPIRAL_CLEAR_RADIUS)
		_spiral_material.set_shader_parameter("spiral_phase", 0.0)
		_spiral_material.set_shader_parameter("spiral_amount", 0.0)

func set_player(player: Node3D) -> void:
	_player = player


func _process(_delta: float) -> void:
	if not _active:
		return
	if not _spiral_material:
		return

	var center: Vector3
	var axis: Vector3

	var player_pos: Vector3 = Vector3.ZERO
	var has_player := false

	if _player and is_instance_valid(_player):
		player_pos = _player.global_position
		has_player = true

	if has_player:
		center = player_pos
	elif _camera and is_instance_valid(_camera):
		center = _camera.global_position
	else:
		return

	var forward: Vector3 = Vector3.ZERO
	var forward_source: Node3D = _player if has_player else (_camera if _camera and is_instance_valid(_camera) else null)
	if forward_source:
		forward = -forward_source.global_basis.z.normalized()
	else:
		forward = Vector3(1.0, 0.0, 0.0)
	if forward.length_squared() < 0.0001:
		forward = Vector3(1.0, 0.0, 0.0)
	else:
		forward = forward.normalized()
	var target_axis = Vector3(forward.x, forward.y, 0.0)
	if target_axis.length_squared() < 0.0001:
		target_axis = Vector3(1.0, 0.0, 0.0)
	target_axis = target_axis.normalized()

	if has_player:
		var movement = player_pos - _last_player_pos
		_last_player_pos = player_pos
		var right = -forward_source.global_basis.x.normalized()
		var move_fwd = movement.dot(forward)
		var move_right = movement.dot(right)
		if abs(move_fwd) > 0.01:
			_target_axis = forward
		else:
			_target_axis = Vector3(forward.x, forward.y, 0.0)
			if _target_axis.length_squared() < 0.0001:
				_target_axis = Vector3(1.0, 0.0, 0.0)
			_target_axis = _target_axis.normalized()
	_smooth_axis = _smooth_axis.lerp(_target_axis, 15.0 * _delta).normalized()

	_spiral_material.set_shader_parameter("spiral_center", center)
	_spiral_material.set_shader_parameter("spiral_axis", _smooth_axis)
	_spiral_material.set_shader_parameter("spiral_strength", SPIRAL_STRENGTH)
	_spiral_material.set_shader_parameter("spiral_clear_radius", SPIRAL_CLEAR_RADIUS)
	_spiral_material.set_shader_parameter("spiral_phase", _phase)
	_spiral_material.set_shader_parameter("spiral_amount", 1.0)
	_spiral_material.set_shader_parameter("spiral_albedo", Color(0.6, 0.6, 0.6))
	_spiral_material.set_shader_parameter("spiral_metallic", 1.0)
	_spiral_material.set_shader_parameter("spiral_roughness", 0.0)

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_wall_generator, meshes)

	for i in range(meshes.size()):
		var mesh: MeshInstance3D = meshes[i]
		if not is_instance_valid(mesh):
			continue
		if mesh.name == "LiquidFloor" or mesh.name == "Floor":
			continue

		var dist: float = center.distance_to(mesh.global_position)
		if dist <= 200.0 and (mesh.material_override == _wall_generator.wall_material or mesh.material_override == _wall_generator.spin_material or mesh.material_override == _spiral_material):
			mesh.material_override = _spiral_material


func set_active(active: bool) -> void:
	if active == _active:
		return

	_active = active

	if active:
		_phase = 0.0
		_smooth_axis = Vector3(1.0, 0.0, 0.0)
		if _player and is_instance_valid(_player):
			_last_player_pos = _player.global_position
		else:
			_last_player_pos = Vector3.ZERO
		_mesh_records.clear()


func is_active() -> bool:
	return _active


func unwarp_position(pos: Vector3) -> Vector3:
	return pos


func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			output.append(child)
		_collect_meshes(child, output)


func _subdivision_count(length: float) -> int:
	return clampi(int(ceil(length / 0.75)), 1, 64)
