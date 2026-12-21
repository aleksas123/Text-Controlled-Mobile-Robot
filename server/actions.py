"""
The robot's action catalogue.

Each action has:
  id                  - the name that the server and Godot both use
  description         - a short text, used when the robot is not sure what you meant
  say                 - what the robot answers when it accepts the command
  examples            - example sentences; the AI model compares your text with these
  params              - the values the action needs: "distance", "value" or "target"
  needs_confirmation  - if True, the robot asks "Are you sure?" before doing it
"""

ACTIONS = [
    {
        "id": "move_forward",
        "description": "move forward",
        "say": "OK, moving forward {distance} m.",
        "examples": [
            "move forward 2 metres",
            "go forward",
            "drive ahead 3 meters",
            "go straight",
            "move ahead one metre",
            "roll forward",
        ],
        "params": ["distance"],
        "needs_confirmation": False,
    },
    {
        "id": "move_backward",
        "description": "move backward",
        "say": "OK, moving backward {distance} m.",
        "examples": [
            "move back 2 metres",
            "go backwards",
            "reverse 1 meter",
            "back up",
            "drive backward three metres",
        ],
        "params": ["distance"],
        "needs_confirmation": False,
    },
    {
        "id": "turn_left",
        "description": "turn left",
        "say": "OK, turning left.",
        "examples": [
            "turn left",
            "rotate left",
            "turn to the left",
            "face left",
            "make a left turn",
        ],
        "params": [],
        "needs_confirmation": False,
    },
    {
        "id": "turn_right",
        "description": "turn right",
        "say": "OK, turning right.",
        "examples": [
            "turn right",
            "rotate right",
            "turn to the right",
            "face right",
            "make a right turn",
        ],
        "params": [],
        "needs_confirmation": False,
    },
    {
        "id": "go_to",
        "description": "go to a place",
        "say": "OK, going to the {target}.",
        "examples": [
            "go to the table",
            "drive to the door",
            "move to the charging station",
            "go to the charger",
            "navigate to the door",
            "head over to the table",
        ],
        "params": ["target"],
        "needs_confirmation": False,
    },
    {
        "id": "set_speed",
        "description": "change the speed",
        "say": "OK, my speed is now {value} m/s.",
        "examples": [
            "set the speed to 0.5",
            "change speed to 1 metre per second",
            "drive faster",
            "slow down",
            "speed 0.3",
        ],
        "params": ["value"],
        "needs_confirmation": False,
    },
    {
        "id": "stop",
        "description": "stop",
        "say": "Stopping.",
        "examples": [
            "stop",
            "halt",
            "stop moving",
            "freeze",
            "emergency stop",
        ],
        "params": [],
        "needs_confirmation": False,
    },
    {
        "id": "return_to_start",
        "description": "go back to the start",
        "say": "This will send me back to the start. Are you sure?",
        "examples": [
            "go back to the start",
            "return to the starting position",
            "go home",
            "reset your position",
            "return to start",
        ],
        "params": [],
        "needs_confirmation": True,
    },
    {
        "id": "turn_around",
        "description": "turn around",
        "say": "OK, turning around.",
        "examples": [
            "turn around",
            "rotate 180 degrees",
            "do a half turn",
            "look behind you",
            "turn to the opposite direction",
        ],
        "params": [],
        "needs_confirmation": False,
    },
    {
        "id": "patrol",
        "description": "patrol the room",
        "say": "I will visit the table, the door and the charger. Are you sure?",
        "examples": [
            "patrol the room",
            "start the patrol",
            "visit all the places",
            "make a tour of the room",
            "inspect the whole room",
        ],
        "params": [],
        "needs_confirmation": True,
    },
    {
        "id": "dance",
        "description": "dance",
        "say": "OK, watch me dance!",
        "examples": [
            "dance",
            "start dancing",
            "can you dance",
            "show me a dance",
        ],
        "params": [],
        "needs_confirmation": False,
    },
    {
        "id": "help",
        "description": "tell you what I can do",
        "say": "I can move forward or backward, turn left, right or around, go to the table, door or charger, "
               "change my speed, patrol the room, dance, go back to the start and stop.",
        "examples": [
            "what can you do",
            "help",
            "list your commands",
            "what are your actions",
        ],
        "params": [],
        "needs_confirmation": False,
    },
]

# Answers to a question the robot asked ("Should I go around it?")
YES_EXAMPLES = ["yes", "yes please", "sure", "ok", "okay do it", "yeah", "correct", "confirm", "go around it"]
NO_EXAMPLES = ["no", "no thanks", "don't", "do not do it", "cancel", "never mind", "nope", "stay there"]

# Things a wheeled robot cannot do
CANNOT_DO_EXAMPLES = [
    "fly",
    "fly up",
    "jump",
    "jump over it",
    "climb the wall",
    "pick up the box",
    "swim",
    "go up the stairs",
    "push the box away",
]
