extends Node3D
## Main scene: holds the room data, shows the chat, sends the operator's text
## to the Python server and tells the robot what to do with the answer.
## What the room looks like is built in room.gd, and the robot in robot.gd.

const SERVER_URL = "http://127.0.0.1:8000/command"
const RobotScript = preload("res://robot.gd")
const RoomScript = preload("res://room.gd")

# ---------- The room: a grid of 10 x 8 cells, 1 cell = 1 metre ----------
const ROOM_SIZE = Vector2i(10, 8)
const START_CELL = Vector2i(1, 4)
const START_DIRECTION = 1  # 0 north, 1 east, 2 south, 3 west

# Cells the robot cannot drive into, and what is there
var obstacles = {
	Vector2i(3, 3): "box", Vector2i(3, 4): "box",
	Vector2i(6, 1): "box", Vector2i(6, 6): "box",
	Vector2i(7, 0): "table", Vector2i(8, 0): "table",
	Vector2i(2, 0): "shelf",
	Vector2i(0, 7): "plant", Vector2i(9, 7): "plant",
}
# Places for "go to the ...": the floor cell the robot drives to
var places = {
	"table": Vector2i(7, 1),
	"door": Vector2i(9, 4),
	"charger": Vector2i(0, 0),
}

# Chat colours
const YOU_COLOR = Color(0.55, 0.75, 1.0)
const ROBOT_COLOR = Color(0.5, 0.95, 0.6)

var room
var robot
var http: HTTPRequest
var chat: RichTextLabel
var input: LineEdit
var status: Label

# The robot's open question, waiting for "yes". Empty = no question.
# Example: {"action": "follow_path", "params": {"path": [...]}}
var pending = {}


func _ready() -> void:
	room = RoomScript.new()
	add_child(room)
	room.build(ROOM_SIZE, obstacles, places, START_CELL)

	robot = RobotScript.new()
	add_child(robot)
	robot.setup(START_CELL, START_DIRECTION, ROOM_SIZE, obstacles)

	build_ui()
	http = HTTPRequest.new()
	http.timeout = 30.0
	add_child(http)
	http.request_completed.connect(_on_request_completed)
	say("Hi! I'm a wheeled robot. Try: 'move forward 2 metres', 'turn left' or 'go to the table'.")


func _process(_delta: float) -> void:
	status.text = "Position: (%d, %d)   Facing: %s   Speed: %.1f m/s" % [
		robot.cell.x, robot.cell.y, robot.DIRECTION_NAMES[robot.direction], robot.speed]

	# Status light: yellow = driving, red = waiting for the operator's answer, green = ready
	if robot.dancing:
		pass  # the robot changes its own light while it dances
	elif robot.busy:
		robot.set_light(Color.YELLOW)
	elif not pending.is_empty():
		robot.set_light(Color.RED)
	else:
		robot.set_light(Color.GREEN)


# ===================== Talking to the server =====================

func _on_text_submitted(text: String) -> void:
	text = text.strip_edges()
	if text == "":
		return
	input.clear()
	add_message("You", text, YOU_COLOR)
	var body = JSON.stringify({"text": text, "waiting_for_answer": not pending.is_empty()})
	var error = http.request(SERVER_URL, ["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
	if error != OK:
		say("Wait a moment, I'm still thinking about the last command.")


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		say("I can't reach my AI server. Start it with server/run_server.bat and try again.")
		return
	var answer = JSON.parse_string(body.get_string_from_utf8())
	handle_answer(answer)


## The dispatcher: decides what happens for each kind of answer from the server.
func handle_answer(answer: Dictionary) -> void:
	var outcome = answer["outcome"]

	# "yes" to the robot's question: do the action that was waiting
	# (the server only sends "yes" when Godot said it is waiting for an answer)
	if outcome == "yes" and not pending.is_empty():
		var task = pending
		pending = {}
		say("OK.")
		await run_action(task["action"], task["params"])
		return

	# Any other answer ("no", a new command, ...) closes the open question
	pending = {}
	room.clear_path()
	say(answer["text"])
	if outcome == "act":
		await run_action(answer["action"], answer["params"])
	elif outcome == "confirm":
		pending = {"action": answer["action"], "params": answer["params"]}


# ===================== Robot actions =====================

## Runs one action on the robot.
func run_action(action: String, params: Dictionary) -> void:
	if action == "stop":
		robot.stop_requested = true
		return
	if action == "help":
		return  # the answer from the server already lists the actions
	if robot.busy:
		say("I'm still moving. Say 'stop' first.")
		return

	match action:
		"move_forward":
			await drive(int(params["distance"]), false)
		"move_backward":
			await drive(int(params["distance"]), true)
		"turn_left":
			await robot.turn(-1)
		"turn_right":
			await robot.turn(1)
		"turn_around":
			await robot.turn(2)
		"set_speed":
			robot.speed = float(params["value"])
		"go_to":
			await go_to(places[params["target"]], params["target"])
		"return_to_start":
			await go_to(START_CELL, "start")
		"patrol":
			await patrol()
		"dance":
			var result = await robot.dance()
			say("Stopped." if result == "stopped" else "Done.")
		"follow_path":
			await follow(params["path"])


## Drives straight. Asks the operator when a wall or an obstacle is in the way.
func drive(distance: int, backwards: bool) -> void:
	var metres_to_wall = robot.distance_to_wall(backwards)
	if metres_to_wall == 0:
		say("I can't, I'm right next to the wall.")
		return
	if distance > metres_to_wall:
		say("I can't: the wall is only %d m away. Should I move %d m instead?" % [metres_to_wall, metres_to_wall])
		var same_action = "move_backward" if backwards else "move_forward"
		pending = {"action": same_action, "params": {"distance": metres_to_wall}}
		return

	var result = await robot.drive(distance, backwards)
	if result["result"] == "stopped":
		say("Stopped.")
	elif result["result"] == "blocked":
		var where = "behind" if backwards else "in front of"
		var path = robot.find_path(result["target"])
		if path.is_empty():
			say("There is a %s %s me and I can't get around it. I stopped here." % [result["obstacle"], where])
		else:
			say("There is a %s %s me. Should I go around it? (the yellow dots show the way)" % [result["obstacle"], where])
			pending = {"action": "follow_path", "params": {"path": path}}
			room.show_path(path)
	else:
		say("Done.")


## Drives to a cell along the shortest free path.
func go_to(goal: Vector2i, place: String) -> void:
	if robot.cell == goal:
		say("I'm already at the %s." % place)
		return
	var path = robot.find_path(goal)
	if path.is_empty():
		say("I can't reach the %s, the way is blocked." % place)
		return
	await follow(path)


## Visits every place in the room, one after another.
func patrol() -> void:
	for place in places:
		if robot.cell != places[place]:
			var path = robot.find_path(places[place])
			if path.is_empty():
				say("I can't reach the %s, the way is blocked." % place)
				continue  # try the next place
			room.show_path(path)
			var result = await robot.follow_path(path)
			room.clear_path()
			if result == "stopped":
				say("Stopped. The patrol is cancelled.")
				return
		say("I'm at the %s." % place)
	say("Patrol finished.")


## Follows a path and shows it with yellow dots while driving.
func follow(path: Array) -> void:
	room.show_path(path)
	var result = await robot.follow_path(path)
	room.clear_path()
	say("Stopped." if result == "stopped" else "Done.")


# ===================== The chat window =====================

func build_ui() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)

	# A dark, see-through panel with rounded corners
	var panel = PanelContainer.new()
	panel.position = Vector2(12, 12)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.12, 0.85)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	status = Label.new()
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
	column.add_child(status)

	chat = RichTextLabel.new()
	chat.custom_minimum_size = Vector2(440, 520)
	chat.scroll_following = true
	chat.add_theme_font_size_override("normal_font_size", 18)
	chat.add_theme_font_size_override("bold_font_size", 18)
	column.add_child(chat)

	input = LineEdit.new()
	input.placeholder_text = "Type a command and press Enter"
	input.add_theme_font_size_override("font_size", 18)
	input.text_submitted.connect(_on_text_submitted)
	column.add_child(input)
	input.call_deferred("grab_focus")


func add_message(who: String, text: String, color: Color) -> void:
	chat.push_color(color)
	chat.push_bold()
	chat.add_text(who + ": ")
	chat.pop()
	chat.pop()
	chat.add_text(text + "\n")


func say(text: String) -> void:
	add_message("Robot", text, ROBOT_COLOR)
