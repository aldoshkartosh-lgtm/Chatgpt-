extends Node3D

const WorldScript = preload("res://scripts/world.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HudScript = preload("res://scripts/hud.gd")

var world
var player

func _ready() -> void:
	Engine.max_fps = 60
	_create_atmosphere()

	world = WorldScript.new()
	world.name = "InfiniteWorld"
	add_child(world)

	_create_water()

	player = PlayerScript.new()
	player.name = "Explorer"
	player.world = world
	player.position = Vector3(0.0, world.height_at(0.0, 0.0) + 1.2, 0.0)
	add_child(player)

	var hud = HudScript.new()
	hud.name = "MobileHUD"
	add_child(hud)
	hud.bind_player(player)


func _process(_delta: float) -> void:
	if is_instance_valid(world) and is_instance_valid(player):
		world.update_streaming(player.global_position)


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

	var sun = DirectionalLight3D.new()
	sun.name = "GoldenHourSun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.91, 0.76)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	sun.shadow_bias = 0.055
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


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
