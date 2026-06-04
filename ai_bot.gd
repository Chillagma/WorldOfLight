extends CharacterBody3D

var move_dir = Vector3.RIGHT
var move_timer = 0.0
var speed = 6.0
var health = 3
var shoot_cooldown = 0.0
var aim_target = Vector3.ZERO

func _ready():
	randomize()
	pick_new_direction()

	var label = Label3D.new()
	label.name = "Label3D"
	label.text = "HP: 3"
	label.position = Vector3(0, 2.8, 0)
	label.font_size = 48
	label.outline_size = 6
	label.modulate = Color(1, 0, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.render_priority = 20
	add_child(label)

func _physics_process(delta):
	move_timer -= delta
	if move_timer <= 0:
		pick_new_direction()

	if is_on_wall():
		pick_new_direction()

	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed
	velocity.y -= 20.0 * delta

	move_and_slide()

	shoot_cooldown -= delta
	if shoot_cooldown <= 0:
		try_shoot(delta)

	_track_player(delta)

func _track_player(delta: float):
	var player = get_nearest_player()
	if not player:
		return

	var dist = position.distance_to(player.position)

	if aim_target == Vector3.ZERO:
		aim_target = player.position
	else:
		aim_target = aim_target.lerp(player.position, 2.0 * delta)

	var look_pos = Vector3(aim_target.x, position.y, aim_target.z)
	look_at(look_pos, Vector3.UP)

func try_shoot(delta: float):
	shoot_cooldown = randf_range(3.0, 5.0)
	var player = get_nearest_player()
	if not player:
		return

	var dist = position.distance_to(player.position)
	if dist > 18.0:
		return

	look_at(Vector3(player.position.x, position.y, player.position.z), Vector3.UP)

	var space = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.3, 0), player.global_position + Vector3(0, 1, 0))
	query.collision_mask = 11
	query.exclude = [self]
	var result = space.intersect_ray(query)
	var hit_player = result and result.collider == player

	_spawn_muzzle_flash()
	if hit_player:
		_spawn_tracer(dist)
		player.receive_damage()

func _spawn_muzzle_flash():
	var flash = MeshInstance3D.new()
	flash.mesh = SphereMesh.new()
	flash.mesh.radius = 0.15
	flash.mesh.height = 0.3
	flash.scale = Vector3(1.0, 1.0, 1.0)
	flash.position = $Gun.position + Vector3(0, 0, -0.4)
	var fm = StandardMaterial3D.new()
	fm.albedo_color = Color(1, 0.8, 0)
	fm.emission_enabled = true
	fm.emission = Color(1, 0.5, 0)
	fm.emission_energy_multiplier = 5.0
	flash.material_override = fm
	add_child(flash)

	var tween = create_tween()
	tween.tween_property(flash, "scale", Vector3.ZERO, 0.12)
	tween.tween_callback(flash.queue_free)

func _spawn_tracer(dist: float):
	var tracer = MeshInstance3D.new()
	tracer.mesh = BoxMesh.new()
	tracer.mesh.size = Vector3(0.04, 0.04, dist)
	tracer.position = $Gun.position + Vector3(0, 0, -dist * 0.5)
	tracer.rotation = $Gun.rotation
	var tm = StandardMaterial3D.new()
	tm.albedo_color = Color(1, 0.6, 0)
	tm.emission_enabled = true
	tm.emission = Color(1, 0.4, 0)
	tm.emission_energy_multiplier = 3.0
	tm.no_depth_test = true
	tracer.material_override = tm
	add_child(tracer)

	var tween = create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(tracer.queue_free)

func get_nearest_player():
	var world = get_parent()
	if not world:
		return null
	for child in world.get_children():
		if child is CharacterBody3D and child != self and child.has_method("play_shoot_effects"):
			return child
	return null

func pick_new_direction():
	var angle = randf() * PI * 2.0
	move_dir = Vector3(cos(angle), 0, sin(angle))
	move_timer = randf_range(1.5, 3.5)

@rpc("any_peer", "call_local")
func receive_damage():
	health -= 1
	if $Label3D:
		$Label3D.text = "HP: " + str(health)
	if health <= 0:
		explode()

func explode():
	collision_layer = 0
	collision_mask = 0
	speed = 0.0

	if $Label3D:
		$Label3D.visible = false

	var main_tween = create_tween()
	main_tween.tween_property(self, "scale", Vector3(3, 3, 3), 0.3)
	main_tween.tween_callback(queue_free)

	for i in range(8):
		var frag = MeshInstance3D.new()
		frag.mesh = BoxMesh.new()
		frag.mesh.size = Vector3(0.6, 0.6, 0.6)
		frag.position = Vector3(0, 1, 0)
		var m = StandardMaterial3D.new()
		m.albedo_color = Color(1, 0.2, 0)
		m.emission_enabled = true
		m.emission = Color(1, 0.3, 0)
		m.emission_energy_multiplier = 3.0
		m.no_depth_test = true
		frag.material_override = m
		add_child(frag)

		var dir = Vector3(randf_range(-1, 1), randf_range(0.5, 1.5), randf_range(-1, 1)).normalized()
		var dist = randf_range(2, 5)
		var t = create_tween()
		t.tween_property(frag, "position", frag.position + dir * dist, 0.5)
		t.parallel().tween_property(frag, "scale", Vector3(1.5, 1.5, 1.5), 0.5)
		t.tween_property(frag, "scale", Vector3.ZERO, 0.2)
		t.tween_callback(frag.queue_free)
