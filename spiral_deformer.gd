extends Node

const SPIRAL_CENTER := Vector2(40.0, 40.0)
const SPIRAL_STRENGTH := 0.10

var _wall_generator: Node
var _spiral_material: ShaderMaterial
var _active := false
var _mesh_records: Array = []
var _collision_records: Array = []
var _spin_visibility_records: Array = []


func configure(wall_generator: Node, material: ShaderMaterial) -> void:
	_wall_generator = wall_generator
	_spiral_material = material
	if _spiral_material:
		_spiral_material.set_shader_parameter("spiral_center", SPIRAL_CENTER)
		_spiral_material.set_shader_parameter("spiral_strength", SPIRAL_STRENGTH)
		_spiral_material.set_shader_parameter("spiral_amount", 0.0)


func set_active(active: bool) -> void:
	if active == _active or _wall_generator == null:
		return

	if active:
		_active = true
		_prepare_meshes()
		_deform_static_collisions()
		if _spiral_material:
			_spiral_material.set_shader_parameter("spiral_amount", 1.0)
		if _wall_generator.has_method("_create_liquid_floor"):
			_wall_generator.call("_create_liquid_floor")
	else:
		if _spiral_material:
			_spiral_material.set_shader_parameter("spiral_amount", 0.0)
		_restore_static_collisions()
		_restore_meshes()
		if _wall_generator.has_method("_remove_liquid_floor"):
			_wall_generator.call("_remove_liquid_floor")
		_active = false


func is_active() -> bool:
	return _active


func twist_angle_at(world_position: Vector3) -> float:
	var offset := Vector2(
		world_position.x - SPIRAL_CENTER.x,
		world_position.z - SPIRAL_CENTER.y
	)
	return offset.length() * SPIRAL_STRENGTH


func warp_position(world_position: Vector3) -> Vector3:
	return _rotate_position(world_position, twist_angle_at(world_position))


func unwarp_position(world_position: Vector3) -> Vector3:
	return _rotate_position(world_position, -twist_angle_at(world_position))


func rotate_horizontal_vector(value: Vector3, angle: float) -> Vector3:
	var c := cos(angle)
	var s := sin(angle)
	return Vector3(
		value.x * c - value.z * s,
		value.y,
		value.x * s + value.z * c
	)


func _rotate_position(world_position: Vector3, angle: float) -> Vector3:
	var offset := Vector2(
		world_position.x - SPIRAL_CENTER.x,
		world_position.z - SPIRAL_CENTER.y
	)
	var c := cos(angle)
	var s := sin(angle)
	var rotated := Vector2(
		offset.x * c - offset.y * s,
		offset.x * s + offset.y * c
	)
	return Vector3(
		SPIRAL_CENTER.x + rotated.x,
		world_position.y,
		SPIRAL_CENTER.y + rotated.y
	)


func _prepare_meshes() -> void:
	_mesh_records.clear()
	_spin_visibility_records.clear()
	_hide_duplicate_spin_meshes()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_wall_generator, meshes)

	for mesh_instance in meshes:
		if not is_instance_valid(mesh_instance) or mesh_instance.name == "LiquidFloor":
			continue

		_mesh_records.append({
			"node": mesh_instance,
			"mesh": mesh_instance.mesh,
			"material": mesh_instance.material_override,
			"custom_aabb": mesh_instance.custom_aabb
		})

		if mesh_instance.mesh is BoxMesh:
			var subdivided := (mesh_instance.mesh as BoxMesh).duplicate() as BoxMesh
			_set_box_subdivisions(subdivided)
			mesh_instance.mesh = subdivided

		mesh_instance.custom_aabb = AABB(Vector3(-128.0, -32.0, -128.0), Vector3(256.0, 64.0, 256.0))
		if _spiral_material:
			mesh_instance.material_override = _spiral_material


func _hide_duplicate_spin_meshes() -> void:
	var spin_walls = _wall_generator.get("spin_walls")
	if not (spin_walls is Array):
		return
	for entry in spin_walls:
		if entry is Dictionary and entry.has("mesh"):
			var spin_mesh = entry["mesh"] as MeshInstance3D
			if is_instance_valid(spin_mesh):
				_spin_visibility_records.append({"node": spin_mesh, "visible": spin_mesh.visible})
				spin_mesh.visible = false


func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			output.append(child)
		_collect_meshes(child, output)


func _restore_meshes() -> void:
	for record in _mesh_records:
		var mesh_instance: MeshInstance3D = record["node"]
		if is_instance_valid(mesh_instance):
			mesh_instance.mesh = record["mesh"]
			mesh_instance.material_override = record["material"]
			mesh_instance.custom_aabb = record["custom_aabb"]
	_mesh_records.clear()
	for record in _spin_visibility_records:
		var spin_mesh: MeshInstance3D = record["node"]
		if is_instance_valid(spin_mesh):
			spin_mesh.visible = record["visible"]
	_spin_visibility_records.clear()


func _deform_static_collisions() -> void:
	_collision_records.clear()
	var collision_shapes: Array[CollisionShape3D] = []
	_collect_collision_shapes(_wall_generator, collision_shapes)

	for collision in collision_shapes:
		if not is_instance_valid(collision):
			continue
		if not (collision.shape is BoxShape3D):
			continue

		var original_shape := collision.shape as BoxShape3D
		var source_transform := collision.global_transform
		var source_inverse := source_transform.affine_inverse()

		var collision_mesh := BoxMesh.new()
		collision_mesh.size = original_shape.size
		_set_box_subdivisions(collision_mesh)

		var arrays := collision_mesh.get_mesh_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var faces := PackedVector3Array()

		if indices.is_empty():
			for vertex in vertices:
				var world_vertex := source_transform * vertex
				faces.append(source_inverse * warp_position(world_vertex))
		else:
			for index in indices:
				var world_vertex := source_transform * vertices[index]
				faces.append(source_inverse * warp_position(world_vertex))

		if faces.size() < 3:
			continue

		var deformed_shape := ConcavePolygonShape3D.new()
		deformed_shape.backface_collision = true
		deformed_shape.set_faces(faces)

		_collision_records.append({
			"node": collision,
			"shape": original_shape
		})
		collision.shape = deformed_shape


func _collect_collision_shapes(node: Node, output: Array[CollisionShape3D]) -> void:
	for child in node.get_children():
		if child is CollisionShape3D:
			output.append(child)
		_collect_collision_shapes(child, output)


func _restore_static_collisions() -> void:
	for record in _collision_records:
		var collision: CollisionShape3D = record["node"]
		if is_instance_valid(collision):
			collision.shape = record["shape"]
	_collision_records.clear()


func _set_box_subdivisions(box: BoxMesh) -> void:
	box.subdivide_width = _subdivision_count(box.size.x)
	box.subdivide_height = _subdivision_count(box.size.y)
	box.subdivide_depth = _subdivision_count(box.size.z)


func _subdivision_count(length: float) -> int:
	return clampi(int(ceil(length / 0.75)), 1, 64)
