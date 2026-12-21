extends Node3D
## The robot. It knows where it is on the grid and how to move.
## It does not talk: it only reports what happened, and main.gd decides what to say.

# The four directions on the grid: north, east, south, west
const DIRECTIONS = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIRECTION_NAMES = ["north", "east", "south", "west"]

var cell = Vector2i.ZERO   # the grid cell the robot is on (1 cell = 1 metre)
var direction = 0          # index in DIRECTIONS
var speed = 0.5            # metres per second
var angle = 0.0            # rotation around the vertical axis, in radians
var busy = false           # true while the robot is driving
var stop_requested = false # set to true by the "stop" command
var dancing = false        # true while dancing (the robot then changes its own light)

var room_size = Vector2i(10, 8)
var obstacles = {}         # cell -> name ("box", "table", ...), given by main.gd

const SIZE = 1.3           # the robot is drawn 30% bigger, so it is easy to see
const WHEEL_RADIUS = 0.09  # before SIZE is applied
var wheels_left = []       # wheel pivots on the left side
var wheels_right = []      # wheel pivots on the right side
var light_material         # the material of the status light on the antenna


func setup(start_cell: Vector2i, start_direction: int, size: Vector2i, obstacle_cells: Dictionary) -> void:
	cell = start_cell
	direction = start_direction
	room_size = size
	obstacles = obstacle_cells
	position = cell_to_world(cell)
	angle = -direction * PI / 2  # Godot looks along -Z; each right turn is -90 degrees
	rotation.y = angle
	scale = Vector3.ONE * SIZE
	build_body()


# ===================== The robot's body =====================

## Builds the robot from simple shapes. The front of the robot is -Z (where the eyes are).
func build_body() -> void:
	var white = Color(0.95, 0.95, 0.97)
	var eye_color = Color(0.2, 0.8, 1.0)
	add_part(cylinder(0.28, 0.12), Vector3(0, 0.13, 0), Color(0.25, 0.27, 0.3))   # base
	add_part(box(Vector3(0.42, 0.24, 0.38)), Vector3(0, 0.31, 0), white)          # body
	add_part(sphere(0.14), Vector3(0, 0.53, 0), white)                            # head
	add_part(sphere(0.035), Vector3(-0.055, 0.56, -0.12), eye_color, true)        # left eye
	add_part(sphere(0.035), Vector3(0.055, 0.56, -0.12), eye_color, true)         # right eye
	add_part(cylinder(0.012, 0.16), Vector3(0, 0.72, 0), Color(0.3, 0.3, 0.3))   # antenna
	light_material = add_part(sphere(0.045), Vector3(0, 0.82, 0), Color.GREEN, true).material_override

	for x in [-0.3, 0.3]:
		for z in [-0.17, 0.17]:
			var wheel = add_wheel(Vector3(x, WHEEL_RADIUS, z))
			if x < 0:
				wheels_left.append(wheel)
			else:
				wheels_right.append(wheel)


## A wheel is a pivot that spins around its X axis. It holds a black tyre and a light stripe,
## so you can see it turning.
func add_wheel(pos: Vector3) -> Node3D:
	var pivot = Node3D.new()
	pivot.position = pos
	add_child(pivot)
	var tyre = add_part(cylinder(WHEEL_RADIUS, 0.06), Vector3.ZERO, Color(0.1, 0.1, 0.1), false, pivot)
	tyre.rotation.z = PI / 2  # lay the cylinder on its side
	add_part(box(Vector3(0.065, 0.02, WHEEL_RADIUS * 1.6)), Vector3.ZERO, Color(0.85, 0.85, 0.85), false, pivot)
	return pivot


## Adds one part of the body. `glowing` parts give their own light (eyes, status light).
func add_part(mesh: Mesh, pos: Vector3, color: Color, glowing := false, parent: Node3D = self) -> MeshInstance3D:
	var part = MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	if glowing:
		material.emission_enabled = true
		material.emission = color
	part.material_override = material
	parent.add_child(part)
	return part


func box(size: Vector3) -> BoxMesh:
	var mesh = BoxMesh.new()
	mesh.size = size
	return mesh


func sphere(radius: float) -> SphereMesh:
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2
	return mesh


func cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return mesh


## Changes the colour of the status light (main.gd decides the colour).
func set_light(color: Color) -> void:
	light_material.albedo_color = color
	light_material.emission = color


# ===================== Grid and movement =====================


## The centre of a grid cell in 3D space.
static func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, 0.0, c.y + 0.5)


func is_inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < room_size.x and c.y < room_size.y


func is_free(c: Vector2i) -> bool:
	return is_inside(c) and not obstacles.has(c)


## How many metres the robot can drive straight before it reaches a wall (obstacles are not counted).
func distance_to_wall(backwards: bool) -> int:
	var step = DIRECTIONS[direction] * (-1 if backwards else 1)
	var count = 0
	while is_inside(cell + step * (count + 1)):
		count += 1
	return count


## Turns by quarter turns: 1 = right, -1 = left, 2 = turn around.
## The left and right wheels spin in opposite directions, like a real robot turning on the spot.
func turn(quarter_turns: int) -> void:
	direction = (direction + quarter_turns + 4) % 4
	angle -= quarter_turns * PI / 2
	var seconds = 0.4 * abs(quarter_turns)
	var spin = quarter_turns * (PI / 2) * 0.3 / WHEEL_RADIUS  # how far each wheel rolls (SIZE cancels out)
	var tween = create_tween()
	tween.tween_property(self, "rotation:y", angle, seconds)
	for wheel in wheels_left:
		tween.parallel().tween_property(wheel, "rotation:x", wheel.rotation.x - spin, seconds)
	for wheel in wheels_right:
		tween.parallel().tween_property(wheel, "rotation:x", wheel.rotation.x + spin, seconds)
	await tween.finished


## Turns to face one of the four directions, the short way round.
func face(new_direction: int) -> void:
	var difference = (new_direction - direction + 4) % 4
	if difference == 3:
		difference = -1
	if difference != 0:
		await turn(difference)


## Turns left and right, then all the way round, with a new light colour for every move.
## The turns add up to one full circle, so the robot ends facing the same way as before.
func dance() -> String:
	var turns = [1, -2, 2, -2, 1, 4]  # quarter turns: + is right, - is left
	var colors = [Color.RED, Color.YELLOW, Color.GREEN, Color.CYAN, Color.BLUE, Color.MAGENTA]
	busy = true
	dancing = true
	stop_requested = false
	var result = "done"
	for i in turns.size():
		if stop_requested:
			result = "stopped"
			break
		set_light(colors[i])
		await turn(turns[i])
	dancing = false
	busy = false
	return result


## Drives the robot to the next cell. It takes 1 metre / speed seconds.
## The wheels roll 1 metre: 1 / (wheel radius) radians (backwards when reversing).
func move_to_cell(next: Vector2i) -> void:
	var seconds = 1.0 / speed
	var going_forward = (next - cell) == DIRECTIONS[direction]
	var radius = WHEEL_RADIUS * SIZE
	var spin = -1.0 / radius if going_forward else 1.0 / radius
	var tween = create_tween()
	tween.tween_property(self, "position", cell_to_world(next), seconds)
	for wheel in wheels_left + wheels_right:
		tween.parallel().tween_property(wheel, "rotation:x", wheel.rotation.x + spin, seconds)
	await tween.finished
	cell = next


## Drives straight, one cell at a time, and stops in front of an obstacle.
## Returns {"result": "done"}, {"result": "stopped"}
## or {"result": "blocked", "obstacle": "box", "target": <the cell it wanted to reach>}.
func drive(steps: int, backwards: bool) -> Dictionary:
	var step = DIRECTIONS[direction] * (-1 if backwards else 1)
	var target = cell + step * steps
	busy = true
	stop_requested = false
	var result = {"result": "done"}
	for i in steps:
		var next = cell + step
		if obstacles.has(next):
			result = {"result": "blocked", "obstacle": obstacles[next], "target": target}
			break
		if stop_requested:
			result = {"result": "stopped"}
			break
		await move_to_cell(next)
	busy = false
	return result


## Follows a list of cells (from find_path), turning to face each step.
func follow_path(path: Array) -> String:
	busy = true
	stop_requested = false
	var result = "done"
	for next in path:
		if stop_requested:
			result = "stopped"
			break
		await face(DIRECTIONS.find(next - cell))
		await move_to_cell(next)
	busy = false
	return result


## Finds the shortest way through free cells from the robot to `goal` (breadth-first search).
## Returns the cells to visit, without the robot's own cell, or [] if there is no way.
func find_path(goal: Vector2i) -> Array:
	var came_from = {cell: cell}  # cell -> the cell we came from
	var queue = [cell]
	while queue.size() > 0:
		var current = queue.pop_front()
		if current == goal:
			break
		for d in DIRECTIONS:
			var next = current + d
			if is_free(next) and not came_from.has(next):
				came_from[next] = current
				queue.append(next)

	if goal == cell or not came_from.has(goal):
		return []

	# Walk back from the goal to the robot to build the path
	var path = []
	var current = goal
	while current != cell:
		path.push_front(current)
		current = came_from[current]
	return path
