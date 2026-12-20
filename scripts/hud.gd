extends CanvasLayer

const JoystickScript = preload("res://scripts/virtual_joystick.gd")

var player
var stats_label: Label
var coordinate_label: Label
var feedback_label: Label
var refresh_time := 0.0
var feedback_time := 0.0


func _ready() -> void:
	var root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)

	var camera_area = Control.new()
	camera_area.name = "CameraTouchArea"
	camera_area.anchor_left = 0.42
	camera_area.anchor_right = 1.0
	camera_area.anchor_top = 0.0
	camera_area.anchor_bottom = 1.0
	camera_area.mouse_filter = Control.MOUSE_FILTER_STOP
	camera_area.gui_input.connect(_on_camera_input)
	root.add_child(camera_area)

	_build_top_panel(root)
	_build_crosshair(root)
	_build_controls(root)


func bind_player(value) -> void:
	player = value
	player.inventory_changed.connect(_on_inventory_changed)
	player.feedback.connect(_on_feedback)
	_on_inventory_changed(player.wood, player.stone)


func _process(delta: float) -> void:
	refresh_time -= delta
	feedback_time -= delta
	if feedback_time <= 0.0 and is_instance_valid(feedback_label):
		feedback_label.visible = false
	if refresh_time <= 0.0 and is_instance_valid(player):
		refresh_time = 0.18
		coordinate_label.text = "X  %d     Z  %d" % [roundi(player.global_position.x), roundi(player.global_position.z)]


func _build_top_panel(root: Control) -> void:
	var panel = _panel()
	panel.position = Vector2(26.0, 22.0)
	panel.size = Vector2(420.0, 110.0)
	root.add_child(panel)

	var stack = VBoxContainer.new()
	stack.add_theme_constant_override("separation", 3)
	panel.add_child(stack)

	var title = Label.new()
	title.text = "WILDLANDS   /   БЕСКОНЕЧНЫЙ МИР"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.88, 0.96, 0.88))
	stack.add_child(title)

	var subtitle = Label.new()
	subtitle.text = "ПЕСОЧНИЦА  •  ИССЛЕДУЙ  •  СОБИРАЙ  •  СТРОЙ"
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color(0.56, 0.76, 0.69))
	stack.add_child(subtitle)

	stats_label = Label.new()
	stats_label.text = "ДЕРЕВО  00     КАМЕНЬ  00"
	stats_label.add_theme_font_size_override("font_size", 17)
	stats_label.add_theme_color_override("font_color", Color(0.99, 0.87, 0.63))
	stack.add_child(stats_label)

	var coords_panel = _panel()
	coords_panel.anchor_left = 1.0
	coords_panel.anchor_right = 1.0
	coords_panel.position = Vector2(-260.0, 24.0)
	coords_panel.size = Vector2(236.0, 58.0)
	root.add_child(coords_panel)

	coordinate_label = Label.new()
	coordinate_label.text = "X  0     Z  0"
	coordinate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coordinate_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coordinate_label.add_theme_font_size_override("font_size", 17)
	coordinate_label.add_theme_color_override("font_color", Color(0.85, 0.94, 0.89))
	coords_panel.add_child(coordinate_label)

	feedback_label = Label.new()
	feedback_label.anchor_left = 0.5
	feedback_label.anchor_right = 0.5
	feedback_label.anchor_top = 1.0
	feedback_label.anchor_bottom = 1.0
	feedback_label.position = Vector2(-250.0, -250.0)
	feedback_label.size = Vector2(500.0, 42.0)
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	feedback_label.add_theme_font_size_override("font_size", 18)
	feedback_label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.70))
	feedback_label.visible = false
	root.add_child(feedback_label)


func _build_crosshair(root: Control) -> void:
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.anchor_left = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.position = Vector2(-12.0, -22.0)
	crosshair.size = Vector2(24.0, 44.0)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.add_theme_font_size_override("font_size", 30)
	crosshair.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.9))
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair)


func _build_controls(root: Control) -> void:
	var joystick = JoystickScript.new()
	joystick.name = "MoveJoystick"
	joystick.anchor_left = 0.0
	joystick.anchor_right = 0.0
	joystick.anchor_top = 1.0
	joystick.anchor_bottom = 1.0
	joystick.position = Vector2(30.0, -210.0)
	joystick.size = Vector2(184.0, 184.0)
	joystick.changed.connect(_on_move_changed)
	root.add_child(joystick)

	var sprint = _button("БЕГ", Vector2(-385.0, -176.0), Vector2(150.0, 52.0), root)
	sprint.toggle_mode = true
	sprint.toggled.connect(_on_sprint_toggled)

	var gather = _button("ДОБЫТЬ / УДАР", Vector2(-196.0, -152.0), Vector2(168.0, 58.0), root)
	gather.pressed.connect(_on_gather_pressed)

	var wall = _button("СТЕНА  ·  4 ДЕРЕВА", Vector2(-196.0, -222.0), Vector2(168.0, 52.0), root)
	wall.pressed.connect(_on_wall_pressed)

	var campfire = _button("КОСТЁР  ·  4+2", Vector2(-196.0, -82.0), Vector2(168.0, 52.0), root)
	campfire.pressed.connect(_on_campfire_pressed)

	var jump = _button("ПРЫЖОК", Vector2(-385.0, -105.0), Vector2(150.0, 58.0), root)
	jump.pressed.connect(_on_jump_pressed)

	var hint = Label.new()
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.position = Vector2(-195.0, -48.0)
	hint.size = Vector2(390.0, 28.0)
	hint.text = "ЛЕВЫЙ СТИК — ДВИЖЕНИЕ   •   СПРАВА — ОБЗОР"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.76, 0.86, 0.81, 0.82))
	root.add_child(hint)


func _panel() -> PanelContainer:
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.065, 0.075, 0.82)
	style.border_color = Color(0.28, 0.62, 0.53, 0.62)
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _button(text_value: String, offset: Vector2, button_size: Vector2, parent: Control) -> Button:
	var button = Button.new()
	button.text = text_value
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.position = offset
	button.size = button_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color(0.92, 0.98, 0.92))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	var normal = StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.17, 0.17, 0.90)
	normal.border_color = Color(0.32, 0.74, 0.61, 0.90)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(15)
	var pressed = normal.duplicate()
	pressed.bg_color = Color(0.10, 0.34, 0.29, 0.98)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", pressed)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	parent.add_child(button)
	return button


func _on_camera_input(event: InputEvent) -> void:
	if not is_instance_valid(player):
		return
	if event is InputEventScreenDrag:
		player.add_look_input(event.relative)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		player.add_look_input(event.relative)


func _on_move_changed(value: Vector2) -> void:
	if is_instance_valid(player):
		player.set_move_vector(value)


func _on_sprint_toggled(enabled: bool) -> void:
	if is_instance_valid(player):
		player.set_sprint_enabled(enabled)


func _on_gather_pressed() -> void:
	if is_instance_valid(player):
		player.try_interact()



func _on_wall_pressed() -> void:
	if is_instance_valid(player):
		player.place_wall()


func _on_campfire_pressed() -> void:
	if is_instance_valid(player):
		player.place_campfire()


func _on_jump_pressed() -> void:
	if is_instance_valid(player):
		player.request_jump()


func _on_inventory_changed(wood: int, stone: int) -> void:
	if is_instance_valid(stats_label):
		stats_label.text = "ДЕРЕВО  %02d     КАМЕНЬ  %02d" % [wood, stone]


func _on_feedback(message: String) -> void:
	if is_instance_valid(feedback_label):
		feedback_label.text = message
		feedback_label.visible = true
		feedback_time = 2.8
