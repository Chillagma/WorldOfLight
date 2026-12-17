extends CharacterBody3D

signal health_changed(health_value)

@onready var camera = $Camera3D
@onready var anim_player = $AnimationPlayer
@onready var muzzle_flash = $Camera3D/Pistol/MuzzleFlash
@onready var raycast = $Camera3D/RayCast3D

var health = 10
var mouse_free = false

const SPEED = 10.0
const JUMP_VELOCITY = 18.0
const MAX_SPEED = 50.0

var gravity = 35.0
var gravity_direction = Vector3(0, -1, 0)


func _enter_tree():
	set_multiplayer_authority(str(name).to_int())

func _ready():
	for child in find_children("*", "MeshInstance3D"):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.55, 0.6)
		mat.metallic = 1.0
		mat.roughness = 0.0
		child.material_override = mat

	if not is_multiplayer_authority(): return

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.current = true

	for child in $Camera3D/Pistol.find_children("*", "MeshInstance3D"):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.85, 0.9)
		mat.metallic = 0.0
		mat.roughness = 1.0
		mat.specular = 0.0
		mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission_albedo = Color(0.85, 0.85, 0.9)
		child.material_override = mat


func _unhandled_input(event):
	if not is_multiplayer_authority(): return
	if mouse_free: return

	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * .005)
		camera.rotate_x(-event.relative.y * .005)
		camera.rotation.x = clamp(camera.rotation.x, -PI/2, PI/2)

	if Input.is_action_just_pressed("shoot") \
			and anim_player.current_animation != "shoot":
		play_shoot_effects.rpc()
		if raycast.is_colliding():
			var hit_target = raycast.get_collider()
			if hit_target.has_method("receive_damage"):
				hit_target.receive_damage.rpc_id(hit_target.get_multiplayer_authority())
			else:
				var hit_position: Vector3 = raycast.get_collision_point()
				var deformer = get_parent().wall_gen.get_node_or_null("SpiralDeformer")
				if deformer and deformer.call("is_active"):
					hit_position = deformer.call("unwarp_position", hit_position)
				get_parent().wall_gen.unfreeze_wall_at_pos(hit_position)

	if Input.is_action_just_pressed("ui_accept"):
		# Spacebar = regular jump - check ground via raycast below player
		var ground_check = _is_on_ground()
		if ground_check:
			velocity += gravity_direction * -JUMP_VELOCITY


func _physics_process(delta):
	if not is_multiplayer_authority(): return
	if mouse_free: return

	# W/S + wall -> climb up; wall + no input -> stick; else normal gravity
	var wall_collision: bool = false
	for i in range(get_slide_collision_count()):
		var collision: KinematicCollision3D = get_slide_collision(i)
		if abs(collision.get_normal().y) < 0.7:
			wall_collision = true
			break

	if wall_collision:
		if Input.is_action_pressed("up") or Input.is_action_pressed("down"):
			gravity = -35.0
		else:
			gravity = 0.0
			velocity.y = 0.0
	else:
		gravity = 35.0

	# Apply gravity in gravity_direction
	var grav_speed: float = velocity.dot(gravity_direction)
	var new_grav: float = grav_speed + gravity * delta
	new_grav = clamp(new_grav, -60.0, 60.0)
	velocity = velocity - gravity_direction * grav_speed + gravity_direction * new_grav

	# Build movement basis perpendicular to gravity
	var up: Vector3 = -gravity_direction
	var cam_forward: Vector3 = -camera.global_basis.z.normalized()
	var move_forward: Vector3 = (cam_forward - up * cam_forward.dot(up)).normalized()
	var move_right: Vector3 = move_forward.cross(up).normalized()

	var input_dir: Vector2 = Input.get_vector("left", "right", "up", "down")
	var move_dir: Vector3 = (move_forward * -input_dir.y + move_right * input_dir.x).normalized()

	if move_dir.length() > 0:
		velocity = move_dir * SPEED + gravity_direction * velocity.dot(gravity_direction)
	else:
		var planar: Vector3 = velocity - gravity_direction * velocity.dot(gravity_direction)
		var friction_speed: float = SPEED * 8.0 * delta
		if planar.length() < friction_speed:
			planar = Vector3.ZERO
		else:
			planar = planar.move_toward(Vector3.ZERO, friction_speed)
		velocity = planar + gravity_direction * velocity.dot(gravity_direction)

	# Cap velocity
	if velocity.length() > MAX_SPEED:
		velocity = velocity.normalized() * MAX_SPEED

	# Keep player inside map bounds - clamp position FIRST
	var map_size: float = 80.0
	var margin: float = 1.0
	var pos: Vector3 = global_position
	pos.x = clamp(pos.x, margin, map_size - margin)
	pos.z = clamp(pos.z, margin, map_size - margin)
	global_position = pos

	if anim_player.current_animation == "shoot":
		pass
	elif input_dir != Vector2.ZERO and _is_on_ground():
		anim_player.play("move")
	else:
		anim_player.play("idle")

	# move_and_slide with NO automatic gravity (we handle it manually)
	move_and_slide()


# Raycast downward along gravity direction to check if touching ground
func _is_on_ground() -> bool:
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(global_position, global_position + gravity_direction * 1.5)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var result = space_state.intersect_ray(query)
	return result.has("collider")


@rpc("call_local")
func play_shoot_effects():
	anim_player.stop()
	anim_player.play("shoot")
	muzzle_flash.restart()
	muzzle_flash.emitting = true


@rpc("any_peer", "call_local")
func receive_damage():
	health -= 1
	if health <= 0:
		health = 10
		position = get_parent().get_random_spawn()
		health_changed.emit(health)
		if get_parent().has_method("update_health_bar"):
			get_parent().update_health_bar(health)


func _on_animation_player_animation_finished(anim_name):
	if anim_name == "shoot":
		anim_player.play("idle")
