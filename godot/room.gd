extends Node3D
## Everything you can see in the room except the robot and the chat:
## floor, walls, furniture (3D models), name labels, light, camera and the path dots.
## The 3D models are free CC0 models from Poly Haven (see CREDITS.md).

const Robot = preload("res://robot.gd")
const MODELS = "res://models/"
const WALL_HEIGHT = 1.6
const DOOR_SCALE = 0.65  # the door model is 1.08 m wide and 2.4 m tall; smaller fits the low walls

var path_dots = []  # the yellow dots that show the robot's planned path


## Builds the whole room from the data in main.gd.
func build(room_size: Vector2i, obstacles: Dictionary, places: Dictionary, start_cell: Vector2i) -> void:
	build_floor(room_size)
	build_walls(room_size, places["door"])
	build_obstacles(obstacles)
	build_places(places, start_cell)
	build_camera_and_light()


# ===================== Helpers =====================

## Loads a 3D model (a .gltf file) and puts it in the room.
func add_model(file: String, pos: Vector3, model_scale: float, turn: float = 0.0) -> Node3D:
	var model = load(MODELS + file).instantiate()
	model.position = pos
	model.scale = Vector3.ONE * model_scale
	model.rotation.y = turn
	add_child(model)
	return model


## Adds a simple coloured box (used for walls and floor lines).
func add_box(size: Vector3, pos: Vector3, color: Color) -> void:
	var box = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	box.mesh = mesh
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	box.material_override = material
	box.position = pos
	add_child(box)


## A material that glows a little (for the charger pad and the path dots).
func glow_material(color: Color) -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	return material


## Adds a name that floats above a place and always faces the camera.
func add_label(text: String, pos: Vector3) -> void:
	var label = Label3D.new()
	label.text = text
	label.position = pos
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 56
	label.outline_size = 16
	add_child(label)


# ===================== The room =====================

func build_floor(room_size: Vector2i) -> void:
	# A concrete floor (one texture, repeated every 2 metres)
	var floor_mesh = MeshInstance3D.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(room_size.x, room_size.y)
	floor_mesh.mesh = plane
	var material = StandardMaterial3D.new()
	material.albedo_texture = load("res://textures/concrete_floor_03_diff_1k.jpg")
	material.uv1_scale = Vector3(room_size.x / 2.0, room_size.y / 2.0, 1)
	material.albedo_color = Color(0.8, 0.85, 0.95)  # a cooler tint, so the floor looks grey, not brown
	floor_mesh.material_override = material
	floor_mesh.position = Vector3(room_size.x / 2.0, 0, room_size.y / 2.0)
	add_child(floor_mesh)

	# Thin lines every metre, so you can still count the grid cells
	var line_color = Color(0.3, 0.3, 0.3)
	for x in range(1, room_size.x):
		add_box(Vector3(0.02, 0.004, room_size.y), Vector3(x, 0.002, room_size.y / 2.0), line_color)
	for y in range(1, room_size.y):
		add_box(Vector3(room_size.x, 0.004, 0.02), Vector3(room_size.x / 2.0, 0.002, y), line_color)


func build_walls(room_size: Vector2i, door: Vector2i) -> void:
	var w = room_size.x
	var h = room_size.y
	var color = Color(0.9, 0.88, 0.84)
	add_box(Vector3(w + 0.2, WALL_HEIGHT, 0.1), Vector3(w / 2.0, WALL_HEIGHT / 2, -0.05), color)  # north (back)
	add_box(Vector3(0.1, WALL_HEIGHT, h), Vector3(-0.05, WALL_HEIGHT / 2, h / 2.0), color)         # west (left)
	add_box(Vector3(w + 0.2, 0.15, 0.1), Vector3(w / 2.0, 0.075, h + 0.05), color)                # south: low, so the camera sees in

	# East wall (right) in two parts, with a gap for the door
	var half_door = 0.54 * DOOR_SCALE
	var gap_start = door.y + 0.5 - half_door
	var gap_end = door.y + 0.5 + half_door
	add_box(Vector3(0.1, WALL_HEIGHT, gap_start), Vector3(w + 0.05, WALL_HEIGHT / 2, gap_start / 2), color)
	add_box(Vector3(0.1, WALL_HEIGHT, h - gap_end), Vector3(w + 0.05, WALL_HEIGHT / 2, (gap_end + h) / 2), color)

	# The door model, turned to sit in the east wall
	var door_model = add_model("rollershutter_door/rollershutter_door_1k.gltf", Vector3(w, 0, door.y + 0.5), DOOR_SCALE, PI / 2)
	door_model.find_child("rollershutter_door_graffiti", true, false).visible = false  # the file has a 2nd copy of the door


func build_obstacles(obstacles: Dictionary) -> void:
	var table_cells = []
	for c in obstacles:
		var pos = Robot.cell_to_world(c)
		match obstacles[c]:
			"box":
				var twist = 0.2 if (c.x + c.y) % 2 == 0 else -0.15  # boxes are not perfectly straight
				add_model("cardboard_box_01/cardboard_box_01_1k.gltf", pos, 1.6, twist)
			"plant":
				add_model("potted_plant_01/potted_plant_01_1k.gltf", pos, 1.0)
			"shelf":
				# The shelf stands against the north wall (its back is at the cell's north edge)
				add_model("Shelf_01/Shelf_01_1k.gltf", Vector3(pos.x, 0, c.y), 0.75)
			"table":
				table_cells.append(pos)

	# The table covers several cells: put one table in the middle of them
	if table_cells.size() > 0:
		var middle = Vector3.ZERO
		for p in table_cells:
			middle += p
		add_model("WoodenTable_01/WoodenTable_01_1k.gltf", middle / table_cells.size(), 1.0)


func build_places(places: Dictionary, start_cell: Vector2i) -> void:
	# The charger: a glowing green pad on the floor and a power box on the west wall
	var charger = Robot.cell_to_world(places["charger"])
	var pad = MeshInstance3D.new()
	var pad_mesh = BoxMesh.new()
	pad_mesh.size = Vector3(0.8, 0.02, 0.8)
	pad.mesh = pad_mesh
	pad.material_override = glow_material(Color(0.2, 0.8, 0.35))
	pad.position = charger + Vector3(0, 0.01, 0)
	add_child(pad)
	add_model("power_box_01/power_box_01_1k.gltf", Vector3(0.0, 0.9, charger.z), 1.0, PI / 2)

	# Names above the places
	for place in places:
		add_label(place, Robot.cell_to_world(places[place]) + Vector3(0, 1.5, 0))
	add_label("start", Robot.cell_to_world(start_cell) + Vector3(0, 1.5, 0))


func build_camera_and_light() -> void:
	var environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.13, 0.15, 0.19)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	var world_environment = WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	# Sunlight from the front (south), so the walls' shadows fall outside the room
	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, -15, 0)
	light.shadow_enabled = true
	add_child(light)

	var camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(2.4, 8.2, 8.9)
	camera.look_at(Vector3(2.4, 0.0, 3.9))


# ===================== Path dots =====================

## Shows yellow dots on the cells of a path.
func show_path(path: Array) -> void:
	clear_path()
	for c in path:
		var dot = MeshInstance3D.new()
		var disc = CylinderMesh.new()
		disc.top_radius = 0.1
		disc.bottom_radius = 0.1
		disc.height = 0.02
		dot.mesh = disc
		dot.material_override = glow_material(Color(1.0, 0.8, 0.1))
		dot.position = Robot.cell_to_world(c) + Vector3(0, 0.02, 0)
		add_child(dot)
		path_dots.append(dot)


func clear_path() -> void:
	for dot in path_dots:
		dot.queue_free()
	path_dots.clear()
