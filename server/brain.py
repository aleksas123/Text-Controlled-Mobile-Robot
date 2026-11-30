"""
The robot's "brain": turns a typed sentence into a decision.

decide(text, waiting_for_answer) returns a dictionary:
  outcome  - "act", "confirm", "clarify", "impossible", "refuse", "yes" or "no"
  text     - the sentence the robot says
  action   - the action id (only for "act" and "confirm")
  params   - the action's values, e.g. {"distance": 2}
  score    - how similar the text was to the best example (0 to 1)
"""
import re

from sentence_transformers import SentenceTransformer, util

from actions import ACTIONS, CANNOT_DO_EXAMPLES, NO_EXAMPLES, YES_EXAMPLES

# Similarity thresholds (0 = unrelated meaning, 1 = the same meaning)
LOW = 0.35     # best score below this -> not about the robot -> refuse
HIGH = 0.55    # best score below this -> not sure -> ask for clarification
MARGIN = 0.05  # two different groups closer than this -> not sure -> ask

# Limits of the robot
MAX_DISTANCE = 10            # metres in one command
MIN_SPEED, MAX_SPEED = 0.2, 1.0  # metres per second

NUMBER_WORDS = {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
                "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10}
TARGET_WORDS = {
    "table": ["table", "desk"],
    "door": ["door", "exit"],
    "charger": ["charger", "charging", "station", "dock"],
}

ACTIONS_BY_ID = {action["id"]: action for action in ACTIONS}

# The AI model hears "turn left" and "turn right" (or "move forward" and "move back")
# as almost the same sentence. For these pairs, a direction word in the text decides.
OPPOSITES = {
    "turn_left": "turn_right", "turn_right": "turn_left",
    "move_forward": "move_backward", "move_backward": "move_forward",
}
DIRECTION_WORDS = {
    "turn_left": ["left"],
    "turn_right": ["right"],
    "move_forward": ["forward", "forwards", "ahead", "straight"],
    "move_backward": ["back", "backward", "backwards", "reverse"],
}

# --- Load the AI model once, when the server starts (downloads ~90 MB the first time) ---
model = SentenceTransformer("sentence-transformers/all-MiniLM-L6-v2")

# Put all example sentences in one list and remember which group each one belongs to.
# A group is an action id, or "yes", "no" or "cannot_do".
groups = []
sentences = []
for action in ACTIONS:
    for example in action["examples"]:
        groups.append(action["id"])
        sentences.append(example)
for group, examples in [("yes", YES_EXAMPLES), ("no", NO_EXAMPLES), ("cannot_do", CANNOT_DO_EXAMPLES)]:
    for example in examples:
        groups.append(group)
        sentences.append(example)

# Turn every example into a vector (a list of numbers that describes its meaning)
example_vectors = model.encode(sentences, normalize_embeddings=True)


def rank_groups(text, waiting_for_answer):
    """Compares the text with all examples. Returns [(group, best score), ...], best first."""
    vector = model.encode(text, normalize_embeddings=True)
    similarities = util.cos_sim(vector, example_vectors)[0].tolist()

    best = {}
    for group, score in zip(groups, similarities):
        if group in ("yes", "no") and not waiting_for_answer:
            continue  # "yes"/"no" only make sense when the robot asked a question
        best[group] = max(score, best.get(group, -1.0))
    return sorted(best.items(), key=lambda item: item[1], reverse=True)


def fix_direction(ranking, text):
    """If the best group is one of a left/right or forward/back pair,
    let the direction word in the text choose, and drop the other one of the pair."""
    best_group, best_score = ranking[0]
    if best_group not in OPPOSITES:
        return ranking

    words = re.findall(r"[a-z]+", text.lower())
    for group in (best_group, OPPOSITES[best_group]):
        if any(word in DIRECTION_WORDS[group] for word in words):
            best_group = group
            break

    pair = (best_group, OPPOSITES[best_group])
    rest = [(group, score) for group, score in ranking if group not in pair]
    return [(best_group, best_score)] + rest


def find_number(text):
    """Finds the first number in the text, as digits ("2", "0.5") or as a word ("two")."""
    match = re.search(r"\d+(\.\d+)?", text)
    if match:
        return float(match.group())
    for word in re.findall(r"[a-z]+", text.lower()):
        if word in NUMBER_WORDS:
            return NUMBER_WORDS[word]
    return None


def find_target(text):
    """Finds a known place in the text: "table", "door" or "charger"."""
    text = text.lower()
    for target, keywords in TARGET_WORDS.items():
        for keyword in keywords:
            if keyword in text:
                return target
    return None


def reply(outcome, text, action=None, params=None, score=0.0):
    return {"outcome": outcome, "text": text, "action": action,
            "params": params or {}, "score": round(score, 2)}


def read_params(action, text):
    """Reads the values the action needs from the text.
    Returns (params, None) if everything is fine, or (None, problem reply) if not."""
    params = {}

    if "distance" in action["params"]:
        distance = find_number(text)
        if distance is None:
            return None, reply("clarify", "How far should I move? Tell me the distance in metres.")
        if distance < 1 or distance > MAX_DISTANCE:
            return None, reply("impossible", f"I can only move between 1 and {MAX_DISTANCE} m at once. How far should I move?")
        params["distance"] = int(round(distance))  # the room is a grid of 1 m cells

    if "value" in action["params"]:
        speed = find_number(text)
        if speed is None:
            return None, reply("clarify", f"What speed should I use? Between {MIN_SPEED} and {MAX_SPEED} m/s.")
        if speed < MIN_SPEED or speed > MAX_SPEED:
            return None, reply("impossible", f"My speed can only be between {MIN_SPEED} and {MAX_SPEED} m/s. What speed should I use?")
        params["value"] = speed

    if "target" in action["params"]:
        target = find_target(text)
        if target is None:
            return None, reply("clarify", "Where should I go? I know the table, the door and the charger.")
        params["target"] = target

    return params, None


def decide(text, waiting_for_answer=False):
    """Main function: decides what to do with the operator's text."""
    ranking = rank_groups(text, waiting_for_answer)
    ranking = fix_direction(ranking, text)
    best_group, best_score = ranking[0]
    second_score = ranking[1][1]

    # 1. Nothing is similar enough: the request is not about the robot
    if best_score < LOW:
        return reply("refuse", "Sorry, I can only drive around this room. Try for example: 'move forward 2 metres'.",
                     score=best_score)

    # 2. Similar, but not similar enough, or two groups are almost equal: ask
    if best_score < HIGH or best_score - second_score < MARGIN:
        if best_group in ACTIONS_BY_ID:
            question = f"I'm not sure. Did you mean '{ACTIONS_BY_ID[best_group]['description']}'? Please say it more clearly."
        else:
            question = "I'm not sure what you mean. Please say it more clearly."
        return reply("clarify", question, score=best_score)

    # 3. An answer to the robot's question
    if best_group == "yes":
        return reply("yes", "OK.", score=best_score)
    if best_group == "no":
        return reply("no", "OK, I won't do it.", score=best_score)

    # 4. Something a wheeled robot cannot do
    if best_group == "cannot_do":
        return reply("impossible", "I'm a wheeled robot, I can only drive and turn. What should I do instead?",
                     score=best_score)

    # 5. A real action: read its values (distance, speed, place)
    action = ACTIONS_BY_ID[best_group]
    params, problem = read_params(action, text)
    if problem:
        problem["score"] = round(best_score, 2)
        return problem

    outcome = "confirm" if action["needs_confirmation"] else "act"
    return reply(outcome, action["say"].format(**params), action["id"], params, best_score)
