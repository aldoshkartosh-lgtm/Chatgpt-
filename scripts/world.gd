extends Node3D

const CHUNK_SIZE := 72.0
const CHUNK_RESOLUTION := 32
const LOAD_RADIUS := 1

var world_seed: int = 731942
var height_noise: FastNoiseLite
var detail_noise: FastNoiseLite
var biome_noise: FastNoiseLite
var chunks: Dictionary = {}
var current_center := Vector2i(999999, 999999)
var terrain_material: ShaderMaterial
var tree_material: StandardMaterial3D
var rock_material: StandardMaterial3D
var tree_mesh: ArrayMesh
var rock_mesh: SphereMesh
var placed_campfires: Array[Vector3] = []
var placed_walls: Array[Vector4] = []


func _ready() -> void:
	height_noise = FastNoiseLite.new()
	height_noise.seed = world_seed
	height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	height_noise.frequency = 0.0028
	height_noise.fractal_octaves = 4
	height_noise.fractal_lacunarity = 2.1
	height_noise.fractal_gain = 0.48

	detail_noise = FastNoiseLite.new()
	detail_noise.seed = world_seed + 981
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail_noise.frequency = 0.015
	detail_noise.fractal_octaves = 3

	biome_noise = FastNoiseLite.new()
	biome_noise.seed = world_seed + 4421
	biome_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	biome_noise.frequency = 0.00115
	biome_noise.fractal_octaves = 3

	_create_materials()
	_refresh_chunks(Vector2i.ZERO)


func height_at(x: float, z: float) -> float:
	var broad = height_noise.get_noise_2d(x, z)
	var detail = detail_noise.get_noise_2d(x, z)
	var ridges = absf(height_noise.get_noise_2d(x * 0.42 + 240.0, z * 0.42 - 180.0))
	var rolling = sin(x * 0.012 + broad * 3.0) * cos(z * 0.010 + broad * 2.0)
	return 7.0 + broad * 17.0 + detail * 2.8 + ridges * 3.8 + rolling * 2.2


func update_streaming(player_position: Vector3) -> void:
	var center := Vector2i(
		floori(player_position.x / CHUNK_SIZE),
		floori(player_position.z / CHUNK_SIZE)
	)
	if center != current_center:
		_refresh_chunks(center)


func _refresh_chunks(center: Vector2i) -> void:
	current_center = center
	for z in range(center.y - LOAD_RADIUS, center.y + LOAD_RADIUS + 1):
		for x in range(center.x - LOAD_RADIUS, center.x + LOAD_RADIUS + 1):
			var key := Vector2i(x, z)
			if not chunks.has(key):
				var chunk = _build_chunk(key)
				add_child(chunk)
				chunks[key] = chunk

	for key in chunks.keys():
		if absi(key.x - center.x) > LOAD_RADIUS or absi(key.y - center.y) > LOAD_RADIUS:
			var old_chunk = chunks[key]
			old_chunk.queue_free()
			chunks.erase(key)


func _create_materials() -> void:
	var terrain_shader := Shader.new()
	terrain_shader.code = "shader_type spatial;\nvarying vec3 world_position;\nfloat hash21(vec2 p) {\n\tp = fract(p * vec2(123.34, 456.21));\n\tp += dot(p, p + 45.32);\n\treturn fract(p.x * p.y);\n}\nfloat noise2(vec2 p) {\n\tvec2 i = floor(p);\n\tvec2 f = fract(p);\n\tf = f * f * (3.0 - 2.0 * f);\n\treturn mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),\n\t\tmix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);\n}\nvoid vertex() {\n\tworld_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n}\nvoid fragment() {\n\tvec2 uv = world_position.xz;\n\tfloat broad = noise2(uv * 0.22);\n\tfloat fine = noise2(uv * 2.8);\n\tfloat flecks = noise2(uv * 13.0);\n\tfloat slope = 1.0 - dot(normalize(NORMAL), vec3(0.0, 1.0, 0.0));\n\tvec3 grass_a = vec3(0.12, 0.29, 0.075);\n\tvec3 grass_b = vec3(0.22, 0.39, 0.11);\n\tvec3 dirt = vec3(0.27, 0.19, 0.105);\n\tvec3 stone = vec3(0.34, 0.34, 0.30);\n\tvec3 grass = mix(grass_a, grass_b, broad * 0.65 + fine * 0.25);\n\tgrass *= mix(0.82, 1.12, flecks);\n\tvec3 ground = mix(dirt, grass, smoothstep(0.22, 0.62, fine));\n\tground = mix(ground, stone, smoothstep(0.36, 0.72, slope));\n\tALBEDO = ground;\n\tROUGHNESS = 0.96;\n\tMETALLIC = 0.0;\n}"
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = terrain_shader

	tree_material = StandardMaterial3D.new()
	tree_material.vertex_color_use_as_albedo = true
	tree_material.roughness = 0.96
	tree_material.metallic = 0.0

	rock_material = StandardMaterial3D.new()
	rock_material.albedo_color = Color(0.43, 0.46, 0.42)
	rock_material.roughness = 0.96

	tree_mesh = _build_tree_mesh()
	rock_mesh = SphereMesh.new()
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 4
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.55
	rock_mesh.material = rock_material


func _build_chunk(coordinate: Vector2i) -> Node3D:
	var chunk = Node3D.new()
	chunk.name = "Chunk_%d_%d" % [coordinate.x, coordinate.y]
	chunk.position = Vector3(coordinate.x * CHUNK_SIZE, 0.0, coordinate.y * CHUNK_SIZE)
	_build_terrain(chunk, coordinate)
	_build_vegetation(chunk, coordinate)
	return chunk


func _build_terrain(chunk: Node3D, coordinate: Vector2i) -> void:
	var origin_x = coordinate.x * CHUNK_SIZE
	var origin_z = coordinate.y * CHUNK_SIZE
	var step = CHUNK_SIZE / float(CHUNK_RESOLUTION)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for z in range(CHUNK_RESOLUTION):
		for x in range(CHUNK_RESOLUTION):
			var x0 = x * step
			var x1 = (x + 1) * step
			var z0 = z * step
			var z1 = (z + 1) * step
			var p00 = Vector3(x0, height_at(origin_x + x0, origin_z + z0), z0)
			var p10 = Vector3(x1, height_at(origin_x + x1, origin_z + z0), z0)
			var p01 = Vector3(x0, height_at(origin_x + x0, origin_z + z1), z1)
			var p11 = Vector3(x1, height_at(origin_x + x1, origin_z + z1), z1)
			_push_triangle(st, p00, p01, p10)
			_push_triangle(st, p10, p01, p11)

	st.generate_normals()
	var mesh = st.commit()
	var terrain = MeshInstance3D.new()
	terrain.name = "Land"
	terrain.mesh = mesh
	terrain.material_override = terrain_material
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(terrain)

	var ground_body = StaticBody3D.new()
	ground_body.name = "GroundCollision"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var collision = CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	ground_body.add_child(collision)
	chunk.add_child(ground_body)


func _push_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_color(_ground_color(a.y))
	st.add_vertex(a)
	st.set_color(_ground_color(b.y))
	st.add_vertex(b)
	st.set_color(_ground_color(c.y))
	st.add_vertex(c)


func _ground_color(height: float) -> Color:
	if height < 1.5:
		return Color(0.12, 0.25, 0.12)
	if height < 7.0:
		return Color(0.18, 0.34, 0.15)
	if height < 13.0:
		return Color(0.27, 0.42, 0.18)
	if height < 18.0:
		return Color(0.39, 0.43, 0.27)
	return Color(0.49, 0.46, 0.36)


func _build_vegetation(chunk: Node3D, coordinate: Vector2i) -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = int(hash(coordinate) + world_seed)

	var trees: Array[Dictionary] = []
	var rocks: Array[Dictionary] = []
	var origin_x = coordinate.x * CHUNK_SIZE
	var origin_z = coordinate.y * CHUNK_SIZE

	for i in range(rng.randi_range(52, 68)):
		var local_x = rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var local_z = rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var wx = origin_x + local_x
		var wz = origin_z + local_z
		if Vector2(wx, wz).length() < 15.0:
			continue
		var forest_patch: float = biome_noise.get_noise_2d(wx, wz)
		if forest_patch < -0.34:
			continue
		var h = height_at(wx, wz)
		if h < 0.8:
			continue
		trees.append({
			"position": Vector3(local_x, h, local_z),
			"scale": rng.randf_range(0.82, 1.28),
			"yaw": rng.randf_range(0.0, TAU)
		})

	for i in range(rng.randi_range(10, 16)):
		var local_x = rng.randf_range(2.0, CHUNK_SIZE - 2.0)
		var local_z = rng.randf_range(2.0, CHUNK_SIZE - 2.0)
		var wx = origin_x + local_x
		var wz = origin_z + local_z
		var h = height_at(wx, wz)
		if h < 0.4 or Vector2(wx, wz).length() < 11.0:
			continue
		rocks.append({
			"position": Vector3(local_x, h, local_z),
			"scale": Vector3(rng.randf_range(0.65, 1.35), rng.randf_range(0.55, 0.95), rng.randf_range(0.7, 1.4)),
			"yaw": rng.randf_range(0.0, TAU)
		})

	if not trees.is_empty():
		var tree_mm = MultiMesh.new()
		tree_mm.transform_format = MultiMesh.TRANSFORM_3D
		tree_mm.mesh = tree_mesh
		tree_mm.instance_count = trees.size()
		var tree_visual = MultiMeshInstance3D.new()
		tree_visual.name = "PineForest"
		tree_visual.multimesh = tree_mm
		tree_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		chunk.add_child(tree_visual)
		for i in range(trees.size()):
			var data = trees[i]
			var scale_value: float = data["scale"]
			var basis = Basis(Vector3.UP, data["yaw"]).scaled(Vector3(scale_value, scale_value, scale_value))
			tree_mm.set_instance_transform(i, Transform3D(basis, data["position"]))
			_add_resource_body(chunk, data["position"], "wood", tree_visual, i)

	if not rocks.is_empty():
		var rock_mm = MultiMesh.new()
		rock_mm.transform_format = MultiMesh.TRANSFORM_3D
		rock_mm.mesh = rock_mesh
		rock_mm.instance_count = rocks.size()
		var rock_visual = MultiMeshInstance3D.new()
		rock_visual.name = "StoneOutcrops"
		rock_visual.multimesh = rock_mm
		rock_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		chunk.add_child(rock_visual)
		for i in range(rocks.size()):
			var data = rocks[i]
			var basis = Basis(Vector3.UP, data["yaw"]).scaled(data["scale"])
			var visual_position: Vector3 = data["position"] + Vector3(0.0, 0.35, 0.0)
			rock_mm.set_instance_transform(i, Transform3D(basis, visual_position))
			_add_resource_body(chunk, visual_position, "stone", rock_visual, i)


func _add_resource_body(chunk: Node3D, local_position: Vector3, kind: String, visual: MultiMeshInstance3D, instance_index: int) -> void:
	var body = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = local_position
	var collision = CollisionShape3D.new()
	if kind == "wood":
		var shape = CapsuleShape3D.new()
		shape.radius = 0.58
		shape.height = 4.7
		collision.shape = shape
		body.position += Vector3(0.0, 2.25, 0.0)
	else:
		var shape = SphereShape3D.new()
		shape.radius = 0.95
		collision.shape = shape
		body.position += Vector3(0.0, 0.55, 0.0)
	body.add_child(collision)
	body.set_meta("resource_type", kind)
	body.set_meta("visual", visual)
	body.set_meta("instance_index", instance_index)
	chunk.add_child(body)


func _build_tree_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cylinder(st, Vector3(0.0, 1.45, 0.0), 0.31, 2.9, 8, Color(0.29, 0.18, 0.10))
	_add_cone(st, 1.85, 2.15, 3.35, Color(0.055, 0.22, 0.095))
	_add_cone(st, 3.05, 1.82, 3.55, Color(0.075, 0.29, 0.12))
	_add_cone(st, 4.35, 1.42, 3.0, Color(0.11, 0.34, 0.15))
	st.generate_normals()
	var mesh = st.commit()
	mesh.surface_set_material(0, tree_material)
	return mesh


func _add_cylinder(st: SurfaceTool, center: Vector3, radius: float, height: float, sides: int, color: Color) -> void:
	var bottom_y = center.y - height * 0.5
	var top_y = center.y + height * 0.5
	for i in range(sides):
		var a0 = TAU * float(i) / float(sides)
		var a1 = TAU * float(i + 1) / float(sides)
		var p0 = Vector3(cos(a0) * radius, bottom_y, sin(a0) * radius)
		var p1 = Vector3(cos(a1) * radius, bottom_y, sin(a1) * radius)
		var p2 = Vector3(cos(a1) * radius, top_y, sin(a1) * radius)
		var p3 = Vector3(cos(a0) * radius, top_y, sin(a0) * radius)
		_push_colored_triangle(st, p0, p1, p2, color)
		_push_colored_triangle(st, p0, p2, p3, color)
		_push_colored_triangle(st, Vector3(0.0, bottom_y, 0.0), p1, p0, color)
		_push_colored_triangle(st, Vector3(0.0, top_y, 0.0), p3, p2, color)


func _add_cone(st: SurfaceTool, base_y: float, radius: float, height: float, color: Color) -> void:
	var sides = 9
	var tip = Vector3(0.0, base_y + height, 0.0)
	for i in range(sides):
		var a0 = TAU * float(i) / float(sides)
		var a1 = TAU * float(i + 1) / float(sides)
		var p0 = Vector3(cos(a0) * radius, base_y, sin(a0) * radius)
		var p1 = Vector3(cos(a1) * radius, base_y, sin(a1) * radius)
		_push_colored_triangle(st, p0, p1, tip, color)
		_push_colored_triangle(st, Vector3.ZERO, p1, p0, color.darkened(0.10))


func _push_colored_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func place_campfire(world_position: Vector3) -> void:
	var grounded := Vector3(world_position.x, height_at(world_position.x, world_position.z), world_position.z)
	placed_campfires.append(grounded)
	_create_campfire_visual(grounded)



func place_wall(world_position: Vector3, yaw: float) -> void:
	var grounded := Vector3(world_position.x, height_at(world_position.x, world_position.z), world_position.z)
	placed_walls.append(Vector4(grounded.x, grounded.y, grounded.z, yaw))
	_create_wall_visual(grounded, yaw)


func restore_walls(saved_walls: Array) -> void:
	for saved_wall in saved_walls:
		if saved_wall is Vector4:
			var grounded := Vector3(saved_wall.x, height_at(saved_wall.x, saved_wall.z), saved_wall.z)
			placed_walls.append(Vector4(grounded.x, grounded.y, grounded.z, saved_wall.w))
			_create_wall_visual(grounded, saved_wall.w)


func _create_wall_visual(grounded: Vector3, yaw: float) -> void:
	var wall := StaticBody3D.new()
	wall.name = "PlayerBuiltWoodWall"
	wall.position = grounded + Vector3(0.0, 1.25, 0.0)
	wall.rotation.y = yaw
	wall.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 2.5, 0.28)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	mesh_instance.mesh = mesh
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.34, 0.20, 0.10)
	wood.roughness = 0.94
	mesh_instance.material_override = wood
	wall.add_child(mesh_instance)
	add_child(wall)


func restore_campfires(saved_positions: Array) -> void:
	for saved_position in saved_positions:
		if saved_position is Vector3:
			var grounded := Vector3(saved_position.x, height_at(saved_position.x, saved_position.z), saved_position.z)
			placed_campfires.append(grounded)
			_create_campfire_visual(grounded)


func _create_campfire_visual(grounded_position: Vector3) -> void:
	var fire = Node3D.new()
	fire.name = "PlayerCampfire"
	fire.position = grounded_position
	add_child(fire)

	var log_mesh = CylinderMesh.new()
	log_mesh.top_radius = 0.15
	log_mesh.bottom_radius = 0.19
	log_mesh.height = 2.1
	log_mesh.radial_segments = 7
	var log_material = StandardMaterial3D.new()
	log_material.albedo_color = Color(0.30, 0.17, 0.09)
	log_material.roughness = 1.0
	for i in range(3):
		var log = MeshInstance3D.new()
		log.mesh = log_mesh
		log.material_override = log_material
		log.position.y = 0.22
		log.rotation = Vector3(0.0, float(i) * 1.05, PI * 0.5 if i % 2 == 0 else 0.0)
		fire.add_child(log)

	var flame_mesh = CylinderMesh.new()
	flame_mesh.top_radius = 0.0
	flame_mesh.bottom_radius = 0.42
	flame_mesh.height = 1.35
	flame_mesh.radial_segments = 7
	var flame_material = StandardMaterial3D.new()
	flame_material.albedo_color = Color(1.0, 0.32, 0.055)
	flame_material.emission_enabled = true
	flame_material.emission = Color(1.0, 0.16, 0.025)
	flame_material.emission_energy_multiplier = 1.7
	var flame = MeshInstance3D.new()
	flame.mesh = flame_mesh
	flame.material_override = flame_material
	flame.position.y = 0.93
	fire.add_child(flame)

	var glow = OmniLight3D.new()
	glow.position.y = 1.05
	glow.light_color = Color(1.0, 0.46, 0.18)
	glow.light_energy = 2.1
	glow.omni_range = 10.0
	glow.shadow_enabled = false
	fire.add_child(glow)
