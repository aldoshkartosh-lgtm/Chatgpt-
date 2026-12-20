extends CharacterBody3D

signal inventory_changed(wood: int, stone: int)
signal feedback(message: String)

var world
var wood: int = 0
var stone: int = 0
var mobile_move := Vector2.ZERO
var jump_queued := false
var camera_pivot: Node3D
var camera: Camera3D
var visual_root: Node3D
var animated_arms: Array[MeshInstance3D] = []
var animated_legs: Array[MeshInstance3D] = []
var animation_clock := 0.0
var walk_speed := 6.0
var sprint_speed := 9.0
var sprint_enabled := false
var viewmodel_root: Node3D
var acceleration := 22.0
var gravity := 22.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 3
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(48.0)

	var capsule = CollisionShape3D.new()
	var capsule_shape = CapsuleShape3D.new()
	capsule_shape.radius = 0.42
	capsule_shape.height = 2.0
	capsule.shape = capsule_shape
	capsule.position.y = 1.0
	add_child(capsule)

	_build_character()
	_build_camera()


func _process(delta: float) -> void:
	var moving := Vector2(velocity.x, velocity.z).length() > 0.35
	if moving:
		animation_clock += delta * clampf(Vector2(velocity.x, velocity.z).length() * 1.4, 3.0, 12.0)
	else:
		animation_clock = lerpf(animation_clock, 0.0, delta * 2.0)
	for i in range(animated_arms.size()):
		animated_arms[i].rotation.x = sin(animation_clock + PI * float(i)) * (0.34 if moving else 0.035)
	for i in range(animated_legs.size()):
		animated_legs[i].rotation.x = sin(animation_clock + PI * float(i)) * (0.48 if moving else 0.015)


func _physics_process(delta: float) -> void:
	var input_vector = mobile_move
	if input_vector.length() < 0.08:
		input_vector = Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			input_vector.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			input_vector.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			input_vector.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			input_vector.y += 1.0
	input_vector = input_vector.limit_length(1.0)

	var direction = Vector3(input_vector.x, 0.0, input_vector.y)
	direction = direction.rotated(Vector3.UP, camera_pivot.rotation.y)
	var target_speed = sprint_speed if (sprint_enabled or Input.is_key_pressed(KEY_SHIFT)) else walk_speed
	if direction.length() > 0.05:
		direction = direction.normalized()
		velocity.x = move_toward(velocity.x, direction.x * target_speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, direction.z * target_speed, acceleration * delta)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(-direction.x, -direction.z), delta * 10.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)

	if is_on_floor():
		if jump_queued or Input.is_action_just_pressed("ui_accept"):
			velocity.y = 7.2
		elif velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	jump_queued = false
	move_and_slide()


func set_move_vector(value: Vector2) -> void:
	mobile_move = value.limit_length(1.0)


func set_sprint_enabled(value: bool) -> void:
	sprint_enabled = value


func add_look_input(delta_pixels: Vector2) -> void:
	camera_pivot.rotation.y -= delta_pixels.x * 0.0042
	camera_pivot.rotation.x = clampf(camera_pivot.rotation.x - delta_pixels.y * 0.0033, -1.35, 1.35)


func request_jump() -> void:
	jump_queued = true


func try_interact() -> void:
	var ray_start = camera.global_position
	var ray_end = ray_start - camera.global_basis.z * 6.0
	var query = PhysicsRayQueryParameters3D.create(ray_start, ray_end, 2)
	query.exclude = [get_rid()]
	var result = get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		feedback.emit("Подойди ближе к дереву или камню")
		return

	var target = result.get("collider")
	if not is_instance_valid(target) or not target.has_meta("resource_type"):
		feedback.emit("Здесь нечего добывать")
		return

	var kind: String = target.get_meta("resource_type")
	var visual = target.get_meta("visual")
	var instance_index = int(target.get_meta("instance_index"))
	if is_instance_valid(visual) and visual.multimesh != null:
		var transform = visual.multimesh.get_instance_transform(instance_index)
		transform.origin.y = -10000.0
		visual.multimesh.set_instance_transform(instance_index, transform)

	target.queue_free()
	if kind == "wood":
		wood += 3
		feedback.emit("Срублено дерево  •  +3 дерева")
	else:
		stone += 2
		feedback.emit("Добыт камень  •  +2 камня")
	inventory_changed.emit(wood, stone)



func place_wall() -> void:
	if wood < 4:
		feedback.emit("Для деревянной стены нужно 4 дерева")
		return
	if not is_instance_valid(world):
		return
	var forward := Vector3.FORWARD.rotated(Vector3.UP, camera_pivot.rotation.y)
	var spot := global_position + forward * 3.2
	world.place_wall(spot, camera_pivot.rotation.y)
	wood -= 4
	inventory_changed.emit(wood, stone)
	feedback.emit("Стена построена! Можно расширять базу")


func place_campfire() -> void:
	if wood < 4 or stone < 2:
		feedback.emit("Для костра нужно 4 дерева и 2 камня")
		return
	if not is_instance_valid(world):
		return

	var forward = Vector3.FORWARD.rotated(Vector3.UP, camera_pivot.rotation.y)
	var spot = global_position + forward * 3.0
	world.place_campfire(Vector3(spot.x, 0.0, spot.z))
	wood -= 4
	stone -= 2
	inventory_changed.emit(wood, stone)
	feedback.emit("Костёр установлен. Мир твой — строй дальше!")


func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "FirstPersonCameraPivot"
	camera_pivot.position = Vector3(0.0, 1.62, 0.0)
	camera_pivot.rotation.x = -0.08
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.name = "FirstPersonCamera"
	camera.fov = 82.0
	camera.near = 0.06
	camera.current = true
	camera_pivot.add_child(camera)
	_build_viewmodel()


func _build_viewmodel() -> void:
	viewmodel_root = Node3D.new()
	viewmodel_root.name = "FirstPersonHands"
	viewmodel_root.position = Vector3(0.0, -0.22, -0.48)
	camera.add_child(viewmodel_root)
	var sleeve_material := _material(Color(0.19, 0.27, 0.20), 0.96)
	var skin_material := _material(Color(0.66, 0.43, 0.29), 0.92)
	for side in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var arm_mesh := CapsuleMesh.new()
		arm_mesh.radius = 0.085
		arm_mesh.height = 0.52
		arm_mesh.radial_segments = 12
		arm_mesh.rings = 6
		arm.mesh = arm_mesh
		arm.position = Vector3(side * 0.31, -0.12, -0.02)
		arm.rotation.x = PI * 0.5
		arm.rotation.z = side * -0.13
		arm.material_override = sleeve_material
		viewmodel_root.add_child(arm)
		var cuff := MeshInstance3D.new()
		var cuff_mesh := CylinderMesh.new()
		cuff_mesh.top_radius = 0.088
		cuff_mesh.bottom_radius = 0.088
		cuff_mesh.height = 0.075
		cuff_mesh.radial_segments = 12
		cuff.mesh = cuff_mesh
		cuff.position = Vector3(side * 0.31, -0.12, -0.27)
		cuff.rotation.x = PI * 0.5
		cuff.material_override = sleeve_material
		viewmodel_root.add_child(cuff)
		var hand := MeshInstance3D.new()
		var hand_mesh := SphereMesh.new()
		hand_mesh.radius = 0.092
		hand_mesh.height = 0.18
		hand_mesh.radial_segments = 12
		hand_mesh.rings = 8
		hand.mesh = hand_mesh
		hand.position = Vector3(side * 0.31, -0.12, -0.36)
		hand.scale = Vector3(0.9, 0.82, 1.12)
		hand.material_override = skin_material
		viewmodel_root.add_child(hand)


func _build_character() -> void:
	visual_root = Node3D.new()
	visual_root.name = "HiddenThirdPersonBody"
	visual_root.visible = false
	add_child(visual_root)

func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
