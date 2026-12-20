extends Node3D

const WorldScript = preload("res://scripts/world.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HudScript = preload("res://scripts/hud.gd")

var world
var player
var sun_light: DirectionalLight3D
var save_timer := 0.0
var world_clock := 0.0

func _ready() -> void:
	Engine.max_fps = 60
	_create_atmosphere()
	world = WorldScript.new()
	world.name = "InfiniteWorld"
	add_child(world)
	var saved_game := _load_save()
	world.restore_campfires(saved_game.get("campfires", []))
	world.restore_walls(saved_game.get("walls", []))
	player = PlayerScript.new()
	player.name = "Explorer"
	player.world = world
	var sx := 0.0
	var sz := 0.0
	var spawn_y: float = world.height_at(sx,sz)
	# Spawn well above the ground; CharacterBody3D settles onto terrain after physics starts.
	var spawn_position := Vector3(sx,spawn_y+12.0,sz)
	var saved_position: Vector3 = saved_game.get("player_position",spawn_position)
	var safe_ground: float = world.height_at(saved_position.x,saved_position.z)
	if saved_position.y < safe_ground+2.2 or saved_position.y > safe_ground+80.0:
		saved_position = spawn_position
	player.position = saved_position
	player.wood = int(saved_game.get("wood",0))
	player.stone = int(saved_game.get("stone",0))
	add_child(player)
	# Wait until terrain collision shapes enter the physics world, then snap the
	# player to the actual collider surface instead of trusting generated height.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ray_from := Vector3(player.global_position.x, player.global_position.y + 100.0, player.global_position.z)
	var ray_to := Vector3(player.global_position.x, player.global_position.y - 180.0, player.global_position.z)
	var spawn_query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)
	spawn_query.collide_with_areas = false
	var spawn_hit := get_world_3d().direct_space_state.intersect_ray(spawn_query)
	if not spawn_hit.is_empty():
		player.global_position = spawn_hit.position + Vector3.UP * 1.12
		player.velocity = Vector3.ZERO
	else:
		# Deterministic safe fallback above the generated terrain.
		player.global_position = Vector3(sx, world.height_at(sx,sz) + 14.0, sz)
	var hud = HudScript.new()
	hud.name = "MobileHUD"
	add_child(hud)
	hud.bind_player(player)
	player.inventory_changed.emit(player.wood,player.stone)

func _process(delta: float) -> void:
	if is_instance_valid(world) and is_instance_valid(player):
		world.update_streaming(player.global_position)
		save_timer += delta
		world_clock = fmod(world_clock+delta,240.0)
		if save_timer >= 15.0:
			save_timer = 0.0
			_save_game()
	if is_instance_valid(sun_light):
		var daylight := 0.5+0.5*sin(world_clock/240.0*TAU-PI*0.5)
		sun_light.light_energy = lerpf(0.18,1.35,daylight)
		sun_light.rotation.x = deg_to_rad(-10.0-daylight*66.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_game()

func _load_save() -> Dictionary:
	var config := ConfigFile.new()
	if config.load("user://wildlands_save.cfg") != OK:
		return {}
	var fires: Array = []
	var walls: Array = []
	for p in config.get_value("world","campfires",PackedVector3Array()):
		fires.append(p)
	for w in config.get_value("world","walls",PackedVector4Array()):
		walls.append(w)
	var result := {"wood":config.get_value("player","wood",0),"stone":config.get_value("player","stone",0),"campfires":fires,"walls":walls}
	if config.has_section_key("player","position"):
		result["player_position"] = config.get_value("player","position")
	return result

func _save_game() -> void:
	if not is_instance_valid(player) or not is_instance_valid(world):
		return
	var config := ConfigFile.new()
	config.set_value("player","position",player.global_position)
	config.set_value("player","wood",player.wood)
	config.set_value("player","stone",player.stone)
	var fires := PackedVector3Array()
	for p in world.placed_campfires:
		fires.append(p)
	config.set_value("world","campfires",fires)
	var walls := PackedVector4Array()
	for w in world.placed_walls:
		walls.append(w)
	config.set_value("world","walls",walls)
	config.save("user://wildlands_save.cfg")

func _create_atmosphere() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.035,0.12,0.22)
	sky_mat.sky_horizon_color = Color(0.66,0.72,0.68)
	sky_mat.ground_bottom_color = Color(0.035,0.065,0.045)
	sky_mat.ground_horizon_color = Color(0.28,0.38,0.27)
	sky_mat.energy_multiplier = 0.85
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.62
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.9
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.55,0.63,0.58)
	environment.fog_density = 0.00042
	environment.ssr_enabled = false
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	sun_light = DirectionalLight3D.new()
	sun_light.name = "Sun"
	sun_light.rotation_degrees = Vector3(-46,-28,0)
	sun_light.light_color = Color(1.0,0.91,0.78)
	sun_light.light_energy = 1.25
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 85.0
	sun_light.shadow_bias = 0.045
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun_light)
