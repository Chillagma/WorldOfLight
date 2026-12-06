extends CharacterBody3D

signal health_changed(health_value)

@onready var camera = $Camera3D
@onready var anim_player = $AnimationPlayer
@onready var muzzle_flash = $Camera3D/Pistol/MuzzleFlash
@onready var raycast = $Camera3D/RayCast3D

var health = 10
var mouse_free = false

const SPEED = 10.0
const JUMP_VELOCITY = 10.0

var gravity = 20.0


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
		mat.albedo_color = Color(0, 0, 0)
		mat.metallic = 0.0
		mat.roughness = 1.0
		mat.specular = 0.0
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

func _physics_process(delta):
	if not is_multiplayer_authority(): return
	if mouse_free: return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var input_dir = Input.get_vector("left", "right", "up", "down")
	var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	if anim_player.current_animation == "shoot":
		pass
	elif input_dir != Vector2.ZERO and is_on_floor():
		anim_player.play("move")
	else:
		anim_player.play("idle")

	move_and_slide()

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
