extends Node3D

const CHUNK_SIZE := 72.0
const CHUNK_RESOLUTION := 48
const LOAD_RADIUS := 1
const GRASS_PER_CHUNK := 950
const TREE_MIN := 12
const TREE_MAX := 24

var world_seed: int = 731942
var height_noise: FastNoiseLite
var detail_noise: FastNoiseLite
var biome_noise: FastNoiseLite
var moisture_noise: FastNoiseLite
var chunks: Dictionary = {}
var current_center := Vector2i(999999, 999999)
var terrain_material: ShaderMaterial
var tree_mesh: ArrayMesh
var grass_mesh: ArrayMesh
var bush_mesh: SphereMesh
var rock_mesh: SphereMesh
var placed_campfires: Array[Vector3] = []
var placed_walls: Array[Vector4] = []

func _ready() -> void:
	height_noise = _noise(world_seed, 0.0018, 5)
	detail_noise = _noise(world_seed + 981, 0.012, 3)
	biome_noise = _noise(world_seed + 4421, 0.00072, 3)
	moisture_noise = _noise(world_seed + 8821, 0.0011, 3)
	_create_materials()
	_refresh_chunks(Vector2i.ZERO)

func _noise(seed_value: int, frequency_value: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = frequency_value
	n.fractal_octaves = octaves
	n.fractal_lacunarity = 2.05
	n.fractal_gain = 0.48
	return n

func height_at(x: float, z: float) -> float:
	var broad := height_noise.get_noise_2d(x, z)
	var detail := detail_noise.get_noise_2d(x, z)
	var ridge := 1.0 - absf(height_noise.get_noise_2d(x * 0.55 + 310.0, z * 0.55 - 190.0))
	var valley := absf(biome_noise.get_noise_2d(x * 0.65, z * 0.65))
	return 9.0 + broad * 19.0 + detail * 1.8 + pow(maxf(ridge, 0.0), 2.2) * 5.0 - valley * 2.5

func biome_at(x: float, z: float) -> int:
	var climate := biome_noise.get_noise_2d(x, z)
	var moisture := moisture_noise.get_noise_2d(x, z)
	if height_at(x, z) > 25.0:
		return 3
	if climate < -0.28 and moisture < 0.0:
		return 2
	if moisture > 0.20:
		return 1
	return 0

func update_streaming(player_position: Vector3) -> void:
	var center := Vector2i(floori(player_position.x / CHUNK_SIZE), floori(player_position.z / CHUNK_SIZE))
	if center != current_center:
		_refresh_chunks(center)

func _refresh_chunks(center: Vector2i) -> void:
	current_center = center
	for z in range(center.y - LOAD_RADIUS, center.y + LOAD_RADIUS + 1):
		for x in range(center.x - LOAD_RADIUS, center.x + LOAD_RADIUS + 1):
			var key := Vector2i(x, z)
			if not chunks.has(key):
				var chunk := _build_chunk(key)
				add_child(chunk)
				chunks[key] = chunk
	for key in chunks.keys():
		if absi(key.x - center.x) > LOAD_RADIUS or absi(key.y - center.y) > LOAD_RADIUS:
			(chunks[key] as Node3D).queue_free()
			chunks.erase(key)

func _create_materials() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
varying vec3 world_pos;
float hash21(vec2 p) { p = fract(p * vec2(123.34,456.21)); p += dot(p,p+45.32); return fract(p.x*p.y); }
float noise2(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}
void vertex(){ world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
 vec2 p=world_pos.xz;
 float macro=noise2(p*0.035), mid=noise2(p*0.55), grain=noise2(p*5.5), micro=noise2(p*22.0);
 float slope=1.0-dot(normalize(NORMAL),vec3(0.0,1.0,0.0));
 vec3 deep=vec3(0.075,0.19,0.055), grass=vec3(0.19,0.34,0.095), sunlit=vec3(0.34,0.43,0.16);
 vec3 soil=vec3(0.25,0.16,0.085), dry=vec3(0.42,0.32,0.17), rock=vec3(0.36,0.37,0.34);
 vec3 base=mix(deep,grass,smoothstep(0.12,0.78,mid));
 base=mix(base,sunlit,macro*0.28);
 base=mix(base,soil,smoothstep(0.30,0.66,grain)*0.35);
 base=mix(base,dry,smoothstep(0.68,0.88,macro)*0.65);
 base=mix(base,rock,smoothstep(0.34,0.72,slope));
 base*=mix(0.82,1.12,micro);
 ALBEDO=base; ROUGHNESS=0.97; METALLIC=0.0;
}
"""
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	tree_mesh = _make_tree_mesh()
	grass_mesh = _make_grass_mesh()
	bush_mesh = SphereMesh.new()
	bush_mesh.radius = 0.8
	bush_mesh.height = 1.1
	bush_mesh.radial_segments = 8
	bush_mesh.rings = 5
	var bush_mat := StandardMaterial3D.new()
	bush_mat.albedo_color = Color(0.12, 0.27, 0.075)
	bush_mat.roughness = 1.0
	bush_mesh.material = bush_mat
	rock_mesh = SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.5
	rock_mesh.radial_segments = 10
	rock_mesh.rings = 5
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.39, 0.41, 0.38)
	rock_mat.roughness = 0.96
	rock_mesh.material = rock_mat

func _build_chunk(coordinate: Vector2i) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [coordinate.x, coordinate.y]
	chunk.position = Vector3(coordinate.x * CHUNK_SIZE, 0.0, coordinate.y * CHUNK_SIZE)
	_build_terrain(chunk, coordinate)
	_build_vegetation(chunk, coordinate)
	return chunk

func _build_terrain(chunk: Node3D, coordinate: Vector2i) -> void:
	var ox := coordinate.x * CHUNK_SIZE
	var oz := coordinate.y * CHUNK_SIZE
	var step := CHUNK_SIZE / float(CHUNK_RESOLUTION)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(CHUNK_RESOLUTION):
		for x in range(CHUNK_RESOLUTION):
			var x0 := x * step
			var x1 := (x + 1) * step
			var z0 := z * step
			var z1 := (z + 1) * step
			var a := Vector3(x0, height_at(ox+x0, oz+z0), z0)
			var b := Vector3(x1, height_at(ox+x1, oz+z0), z0)
			var c := Vector3(x0, height_at(ox+x0, oz+z1), z1)
			var d := Vector3(x1, height_at(ox+x1, oz+z1), z1)
			# Godot front faces are clockwise seen from above; the old order was reversed.
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
			st.add_vertex(b); st.add_vertex(d); st.add_vertex(c)
	st.generate_normals()
	var terrain := MeshInstance3D.new()
	terrain.name = "DetailedTerrain"
	terrain.mesh = st.commit()
	terrain.material_override = terrain_material
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(terrain)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var collision := CollisionShape3D.new()
	var terrain_shape: ConcavePolygonShape3D = terrain.mesh.create_trimesh_shape()
	terrain_shape.backface_collision = true
	collision.shape = terrain_shape
	body.add_child(collision)
	chunk.add_child(body)

func _build_vegetation(chunk: Node3D, coordinate: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash(coordinate) + world_seed)
	var ox := coordinate.x * CHUNK_SIZE
	var oz := coordinate.y * CHUNK_SIZE
	var tree_data: Array[Dictionary] = []
	var rock_data: Array[Dictionary] = []
	var bush_data: Array[Transform3D] = []
	for i in range(rng.randi_range(TREE_MIN, TREE_MAX)):
		var px := rng.randf_range(4.0, CHUNK_SIZE-4.0)
		var pz := rng.randf_range(4.0, CHUNK_SIZE-4.0)
		var wx := ox + px
		var wz := oz + pz
		if Vector2(wx, wz).length() < 23.0:
			continue
		var biome := biome_at(wx, wz)
		if biome == 2 or biome_noise.get_noise_2d(wx, wz) < -0.30:
			continue
		var ground := height_at(wx, wz)
		tree_data.append({"p":Vector3(px,ground,pz),"s":rng.randf_range(0.78,1.42),"r":rng.randf_range(0.0,TAU),"biome":biome})
	for i in range(rng.randi_range(12,22)):
		var px := rng.randf_range(2.0,CHUNK_SIZE-2.0)
		var pz := rng.randf_range(2.0,CHUNK_SIZE-2.0)
		var ground := height_at(ox+px,oz+pz)
		if Vector2(ox+px,oz+pz).length() < 20.0:
			continue
		rock_data.append({"p":Vector3(px,ground+0.3,pz),"s":Vector3(rng.randf_range(0.55,1.5),rng.randf_range(0.45,1.0),rng.randf_range(0.6,1.4)),"r":rng.randf_range(0.0,TAU)})
	for i in range(180):
		var px := rng.randf_range(1.0,CHUNK_SIZE-1.0)
		var pz := rng.randf_range(1.0,CHUNK_SIZE-1.0)
		var wx := ox+px
		var wz := oz+pz
		if Vector2(wx,wz).length() < 20.0 or biome_at(wx,wz) == 3:
			continue
		var ground := height_at(wx,wz)
		var basis := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3.ONE*rng.randf_range(0.55,1.35))
		bush_data.append(Transform3D(basis,Vector3(px,ground+0.35,pz)))
	_add_multimesh(chunk,"Trees",tree_mesh,tree_data,true)
	_add_multimesh(chunk,"RockFormations",rock_mesh,rock_data,true)
	if not bush_data.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bush_mesh
		mm.instance_count = bush_data.size()
		for i in range(bush_data.size()):
			mm.set_instance_transform(i,bush_data[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Shrubs"
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(mi)
	_add_grass(chunk,coordinate)

func _add_multimesh(chunk: Node3D, label: String, mesh: Mesh, items: Array[Dictionary], shadows: bool) -> void:
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	var visual := MultiMeshInstance3D.new()
	visual.name = label
	visual.multimesh = mm
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(visual)
	for i in range(items.size()):
		var item: Dictionary = items[i]
		var scale_value: Variant = item["s"]
		var scale_vec: Vector3 = scale_value if scale_value is Vector3 else Vector3.ONE * float(scale_value)
		var basis := Basis(Vector3.UP,float(item["r"])).scaled(scale_vec)
		var p: Vector3 = item["p"]
		mm.set_instance_transform(i,Transform3D(basis,p))
		if label == "Trees":
			_add_resource_body(chunk,p,"wood",visual,i)
		elif label == "RockFormations":
			_add_resource_body(chunk,p,"stone",visual,i)

func _add_grass(chunk: Node3D, coordinate: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash(coordinate) + world_seed + 90017)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = grass_mesh
	var transforms: Array[Transform3D] = []
	var ox := coordinate.x * CHUNK_SIZE
	var oz := coordinate.y * CHUNK_SIZE
	for i in range(GRASS_PER_CHUNK):
		var px := rng.randf_range(0.5,CHUNK_SIZE-0.5)
		var pz := rng.randf_range(0.5,CHUNK_SIZE-0.5)
		var wx := ox+px
		var wz := oz+pz
		if Vector2(wx,wz).length() < 18.0 or biome_at(wx,wz) == 3:
			continue
		if rng.randf() < 0.22:
			continue
		var scale_value := rng.randf_range(0.55,1.55)
		var basis := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3(scale_value,scale_value,scale_value))
		transforms.append(Transform3D(basis,Vector3(px,height_at(wx,wz),pz)))
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i,transforms[i])
	var visual := MultiMeshInstance3D.new()
	visual.name = "GroundCover"
	visual.multimesh = mm
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(visual)

func _make_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color(0.28,0.43,0.12)
	for blade in range(3):
		var angle := float(blade)*PI/3.0
		var side := Vector3(cos(angle),0.0,sin(angle))*0.10
		var lean := Vector3(cos(angle+0.8),0.0,sin(angle+0.8))*0.12
		var a := -side
		var b := side
		var c := lean+Vector3(0.0,0.48,0.0)
		st.set_color(green); st.add_vertex(a)
		st.set_color(green.lightened(0.18)); st.add_vertex(b)
		st.set_color(green); st.add_vertex(c)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	return mesh

func _make_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cylinder(st,Vector3(0,2.0,0),0.34,4.0,9,Color(0.25,0.15,0.075))
	_add_branch(st,Vector3(0,2.0,0),Vector3(0.9,3.2,0.2),0.12)
	_add_branch(st,Vector3(0,2.4,0),Vector3(-0.8,3.6,0.35),0.11)
	_add_branch(st,Vector3(0,2.6,0),Vector3(0.2,3.7,-0.9),0.10)
	_add_canopy(st,Vector3(0,4.4,0),Vector3(1.65,2.0,1.55),Color(0.075,0.25,0.095))
	_add_canopy(st,Vector3(0.72,3.7,0.25),Vector3(1.05,1.35,1.12),Color(0.11,0.32,0.12))
	_add_canopy(st,Vector3(-0.72,4.0,-0.25),Vector3(1.12,1.45,1.1),Color(0.06,0.21,0.075))
	_add_canopy(st,Vector3(0.0,5.65,0.0),Vector3(0.95,1.15,0.92),Color(0.16,0.36,0.13))
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mesh.surface_set_material(0,mat)
	return mesh

func _add_canopy(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 10
	sphere.rings = 6
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0,indices.size(),3):
		st.set_color(color)
		st.add_vertex(center+vertices[indices[i]]*size)
		st.set_color(color.lightened(0.07))
		st.add_vertex(center+vertices[indices[i+1]]*size)
		st.set_color(color.darkened(0.08))
		st.add_vertex(center+vertices[indices[i+2]]*size)

func _add_cylinder(st: SurfaceTool, center: Vector3, radius: float, height: float, sides: int, color: Color) -> void:
	for i in range(sides):
		var a0 := TAU*float(i)/float(sides)
		var a1 := TAU*float(i+1)/float(sides)
		var p0 := Vector3(cos(a0)*radius,center.y-height*0.5,sin(a0)*radius)
		var p1 := Vector3(cos(a1)*radius,center.y-height*0.5,sin(a1)*radius)
		var p2 := Vector3(cos(a1)*radius,center.y+height*0.5,sin(a1)*radius)
		var p3 := Vector3(cos(a0)*radius,center.y+height*0.5,sin(a0)*radius)
		_tri(st,p0,p1,p2,color); _tri(st,p0,p2,p3,color)

func _add_branch(st: SurfaceTool, start: Vector3, finish: Vector3, radius: float) -> void:
	var direction := (finish-start).normalized()
	var side := direction.cross(Vector3.UP).normalized()*radius
	var up := direction.cross(side).normalized()*radius
	var c := Color(0.27,0.16,0.08)
	_tri(st,start-side-up,start+side-up,finish+side+up,c)
	_tri(st,start-side-up,finish+side+up,finish-side+up,c)
	_tri(st,start+side-up,start-side+up,finish-side-up,c)
	_tri(st,start+side-up,finish-side-up,finish+side-up,c)

func _tri(st: SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color) -> void:
	st.set_color(color); st.add_vertex(a)
	st.set_color(color); st.add_vertex(b)
	st.set_color(color); st.add_vertex(c)

func _add_resource_body(chunk: Node3D, p: Vector3, kind: String, visual: MultiMeshInstance3D, index: int) -> void:
	var body := StaticBody3D.new()
	body.position = p + (Vector3(0,2.1,0) if kind == "wood" else Vector3(0,0.5,0))
	body.collision_layer = 2
	var collision := CollisionShape3D.new()
	if kind == "wood":
		var shape := CapsuleShape3D.new()
		shape.radius = 0.7
		shape.height = 5.4
		collision.shape = shape
	else:
		var shape := SphereShape3D.new()
		shape.radius = 1.0
		collision.shape = shape
	body.add_child(collision)
	body.set_meta("resource_type",kind)
	body.set_meta("visual",visual)
	body.set_meta("instance_index",index)
	chunk.add_child(body)

func place_campfire(world_position: Vector3) -> void:
	var grounded := Vector3(world_position.x,height_at(world_position.x,world_position.z),world_position.z)
	placed_campfires.append(grounded)
	_create_campfire_visual(grounded)

func place_wall(world_position: Vector3,yaw: float) -> void:
	var grounded := Vector3(world_position.x,height_at(world_position.x,world_position.z),world_position.z)
	placed_walls.append(Vector4(grounded.x,grounded.y,grounded.z,yaw))
	_create_wall_visual(grounded,yaw)

func restore_walls(saved_walls: Array) -> void:
	for saved_wall in saved_walls:
		if saved_wall is Vector4:
			var p := Vector3(saved_wall.x,height_at(saved_wall.x,saved_wall.z),saved_wall.z)
			placed_walls.append(Vector4(p.x,p.y,p.z,saved_wall.w))
			_create_wall_visual(p,saved_wall.w)

func _create_wall_visual(p:Vector3,yaw:float) -> void:
	var wall := StaticBody3D.new()
	wall.position = p+Vector3(0,1.25,0)
	wall.rotation.y = yaw
	wall.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = Vector3(4,2.5,0.28)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	visual.mesh = mesh
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.34,0.20,0.10)
	wood.roughness = 0.94
	visual.material_override = wood
	wall.add_child(visual)
	add_child(wall)

func restore_campfires(saved_positions: Array) -> void:
	for saved_position in saved_positions:
		if saved_position is Vector3:
			var p := Vector3(saved_position.x,height_at(saved_position.x,saved_position.z),saved_position.z)
			placed_campfires.append(p)
			_create_campfire_visual(p)

func _create_campfire_visual(p:Vector3) -> void:
	var fire := Node3D.new()
	fire.name = "PlayerCampfire"
	fire.position = p
	add_child(fire)
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius=0.15
	log_mesh.bottom_radius=0.19
	log_mesh.height=2.1
	log_mesh.radial_segments=8
	var log_mat := StandardMaterial3D.new()
	log_mat.albedo_color=Color(0.30,0.17,0.09)
	for i in range(3):
		var log := MeshInstance3D.new()
		log.mesh=log_mesh
		log.material_override=log_mat
		log.position.y=0.22
		log.rotation=Vector3(0,float(i)*1.05,PI*0.5 if i%2==0 else 0.0)
		fire.add_child(log)
	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius=0.0
	flame_mesh.bottom_radius=0.42
	flame_mesh.height=1.35
	flame_mesh.radial_segments=9
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color=Color(1.0,0.32,0.055)
	flame_mat.emission_enabled=true
	flame_mat.emission=Color(1.0,0.16,0.025)
	flame_mat.emission_energy_multiplier=1.7
	var flame := MeshInstance3D.new()
	flame.mesh=flame_mesh
	flame.material_override=flame_mat
	flame.position.y=0.93
	fire.add_child(flame)
	var glow := OmniLight3D.new()
	glow.position.y=1.05
	glow.light_color=Color(1.0,0.46,0.18)
	glow.light_energy=2.1
	glow.omni_range=10.0
	fire.add_child(glow)
