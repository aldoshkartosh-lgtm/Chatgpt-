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

	_create_water()
	var saved_game := _load_save()
	world.restore_campfires(saved_game.get("campfires", []))
	world.restore_walls(saved_game.get("walls", []))

	player = PlayerScript.new()
	player.name = "Explorer"
	player.world = world
	var spawn_position := Vector3(0.0, world.height_at(0.0, 0.0) + 0.25, 0.0)
	var saved_position: Vector3 = saved_game.get("player_position", spawn_position)
	# Old builds could save the player below the terrain. Never restore an underground position.
	var terrain_y: float = world.height_at(saved_position.x, saved_position.z)
	if saved_position.y < terrain_y + 0.15:
		saved_position.y = terrain_y + 0.25
	player.position = saved_position
	player.wood = int(saved_game.get("wood", 0))
	player.stone = int(saved_game.get("stone", 0))
	add_child(player)

	var hud = HudScript.new()
	hud.name = "MobileHUD"
	add_child(hud)
	hud.bind_player(player)
	player.inventory_changed.emit(player.wood, player.stone)


func _process(delta: float) -> void:
	if is_instance_valid(world) and is_instance_valid(player):
		world.update_streaming(player.global_position)
		save_timer += delta
		world_clock = fmod(world_clock + delta, 240.0)
		if save_timer >= 15.0:
			save_timer = 0.0
			_save_game()
	if is_instance_valid(sun_light):
		var daylight := 0.5 + 0.5 * sin(world_clock / 240.0 * TAU - PI * 0.5)
		sun_light.light_energy = lerpf(0.12, 1.15, daylight)
		sun_light.rotation.x = deg_to_rad(-12.0 - daylight * 62.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_game()


func _load_save() -> Dictionary:
	var config := ConfigFile.new()
	if config.load("user://wildlands_save.cfg") != OK:
		return {}
	var saved_campfires: Array = []
	var saved_walls: Array = []
	var packed_positions: PackedVector3Array = config.get_value("world", "campfires", PackedVector3Array())
	for saved_position in packed_positions:
		saved_campfires.append(saved_position)
	var packed_walls: PackedVector4Array = config.get_value("world", "walls", PackedVector4Array())
	for saved_wall in packed_walls:
		saved_walls.append(saved_wall)
	var result := {
		"wood": config.get_value("player", "wood", 0),
		"stone": config.get_value("player", "stone", 0),
		"campfires": saved_campfires,
		"walls": saved_walls
	}
	if config.has_section_key("player", "position"):
		result["player_position"] = config.get_value("player", "position")
	return result


func _save_game() -> void:
	if not is_instance_valid(player) or not is_instance_valid(world):
		return
	var config := ConfigFile.new()
	config.set_value("player", "position", player.global_position)
	config.set_value("player", "wood", player.wood)
	config.set_value("player", "stone", player.stone)
	var saved_positions := PackedVector3Array()
	for campfire_position in world.placed_campfires:
		saved_positions.append(campfire_position)
	config.set_value("world", "campfires", saved_positions)
	var saved_walls := PackedVector4Array()
	for wall_data in world.placed_walls:
		saved_walls.append(wall_data)
	config.set_value("world", "walls", saved_walls)
	config.save("user://wildlands_save.cfg")


func _create_atmosphere() -> void:
	var environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.055, 0.19, 0.29)
	sky_material.sky_horizon_color = Color(0.78, 0.76, 0.62)
	sky_material.ground_bottom_color = Color(0.045, 0.10, 0.065)
	sky_material.ground_horizon_color = Color(0.43, 0.52, 0.39)
	sky_material.energy_multiplier = 0.9
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.34, 0.43, 0.31)
	environment.ambient_light_energy = 0.48
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.48, 0.57, 0.42)
	environment.fog_density = 0.00075
	var world_environment = WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "GoldenHourSun"
	sun_light.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun_light.light_color = Color(1.0, 0.91, 0.76)
	sun_light.light_energy = 1.05
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 75.0
	sun_light.shadow_bias = 0.055
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun_light)


func _create_water() -> void:
	var water = MeshInstance3D.new()
	water.name = "DistantWater"
	var plane = PlaneMesh.new()
	plane.size = Vector2(2400.0, 2400.0)
	water.mesh = plane
	water.position.y = -1.4
	var material = StandardMaterial3D.new()
	material.albedo_color = Color(0.09, 0.30, 0.34, 0.82)
	material.roughness = 0.24
	material.metallic = 0.08
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.material_override = material
	add_child(water)
