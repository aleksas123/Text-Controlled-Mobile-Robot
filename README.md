# Text-Controlled Mobile Robot

**Course:** Augmented and Virtual Reality (code 80459), University of Genoa, a.y. 2026/2027<br>
**Professor:** Prof. Gianni Vercelli<br>
**Proposal:** Gaia 1 – Voice-based AI-enhanced HRI<br>
**Student:** Aleksas Grinevičius<br>
**Platform:** Godot 4.7.2 + Python 3.12 (Windows 10/11)<br>
**AI model:** `sentence-transformers/all-MiniLM-L6-v2`, runs locally on the CPU

![The robot stopped in front of a box and asks the operator](docs/images/robot_asking.png)

## 1. Project Overview

A wheeled robot in a simulated 3D room is controlled with typed English commands such as
*"move forward 2 metres"* or *"go to the table"*. A local Python server understands each command with a small
sentence-embedding model, and the Godot application moves the robot.

The robot **does not guess**. It asks the operator when:
- an **obstacle** blocks its path: *"There is a box in front of me. Should I go around it?"*;
- a command is **impossible**: the wall is too close, a value is out of range, or it is something a wheeled robot cannot do (*"fly up"*);
- a command is **unclear** or a value is missing: *"How far should I move?"*;
- an action needs **confirmation**: *"This will send me back to the start. Are you sure?"*.

Requests that have nothing to do with the robot (*"what's the weather?"*) are refused.
Everything runs offline on an ordinary laptop: no cloud services, no GPU.

## 2. Getting Started

### 2.1 Requirements
- Windows 10/11
- [Python 3.12](https://www.python.org/downloads/)
- [Godot 4.7](https://godotengine.org/download) (standard version, not .NET)

### 2.2 Setup (first time only)
```
cd server
py -3.12 -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
```
The AI model (about 90 MB) is downloaded automatically the first time the server starts.

### 2.3 Run
1. Start the AI server: double-click `server/run_server.bat` and wait for `Application startup complete`.
2. Start the robot: double-click `run_robot.bat`, or open `godot/project.godot` in Godot and press **F5**.
3. Type commands in the chat, for example:
   `set the speed to 1` → `move forward 8 metres` → `yes` → `what can you do` → `patrol the room` → `yes` → `fly up` → `dance`

## 3. Project Structure

| Path | What it does |
|---|---|
| `server/actions.py` | Action catalogue: 12 actions with ids, parameters and example sentences; yes/no and "cannot do" examples |
| `server/brain.py` | `decide(text)`: embedding similarity, thresholds, direction words, parameter extraction → decision |
| `server/server.py` | FastAPI server with one endpoint, `POST /command` |
| `server/evaluate.py` | Runs `test_commands.csv` and prints the evaluation metrics |
| `server/test_commands.csv` | 51 test commands with the expected outcome |
| `godot/main.gd` | Room data, chat window, HTTP requests, dispatcher, operator questions, status light |
| `godot/room.gd` | Floor, walls, 3D models, labels, camera, light and the path dots |
| `godot/robot.gd` | Robot body (wheels, status light), movement on a 1 m grid, obstacle checks, BFS path finding |
| `godot/models/`, `godot/textures/` | CC0 3D models and floor texture from Poly Haven |

## 4. How It Works

```
Operator types text ──► Godot (main.gd) ──HTTP POST /command──► Python server (brain.py)
                                                                    │ compare with example sentences
                                                                    │ (all-MiniLM-L6-v2, cosine similarity)
Robot moves / asks ◄── dispatcher ◄────────── JSON decision ◄───────┘
```

The server answers every request with one **outcome**:

| Outcome | When | What happens in Godot |
|---|---|---|
| `act` | one action clearly matches and its values are valid | the robot does it |
| `clarify` | the match is uncertain or a value is missing | the robot asks a question |
| `impossible` | a value is out of range, or the robot cannot do it | the robot explains and asks what to do |
| `confirm` | the action needs the operator's decision | the robot asks "Are you sure?" |
| `refuse` | the request is out of scope | the robot refuses |
| `yes` / `no` | the operator answers the robot's question | the waiting action is done or cancelled |

**Actions:** `move_forward(distance)`, `move_backward(distance)`, `turn_left`, `turn_right`,
`turn_around`, `go_to(table | door | charger)`, `set_speed(value)`, `stop`, `return_to_start` (needs confirmation),
`patrol` (visits every place, needs confirmation), `dance`, `help` (lists what the robot can do).

The room is a grid of 10 × 8 cells of 1 m. Before every step the robot checks the next cell, so it stops in front
of obstacles and walls. A breadth-first search finds the way around an obstacle; the yellow dots show it.
The robot's status light shows its state: **green** ready, **yellow** driving, **red** waiting for the operator.

![The robot drives around the box](docs/images/robot_moving.png)

## 5. Evaluation

```
cd server
.venv\Scripts\python evaluate.py
```

| Metric | Result |
|---|---|
| Correct answers | 47 / 51 (92%) |
| Out-of-scope requests acted on | 0 / 6 |
| In-scope requests wrongly refused | 0 / 45 |
| Response time (CPU) | below 50 ms |

All four failures are safe: the robot asked for clarification instead of acting.
- *"can you drive to the exit"* → `clarify` (score 0.50): the word "exit" is not in the examples.
- *"make a U-turn"* → `clarify` (score 0.68): "turn right" is almost as similar as "turn around".
- *"face the other way"* → `clarify` (score 0.52): just below the limit of 0.55.
- *"play some music"* → `clarify` instead of `refuse` (score 0.48): the robot asks if "dance" was meant.

A finding for the report: the embedding model sees *"turn left"* and *"turn right"* (and *"move forward"* /
*"move back"*) as almost the same sentence, so the direction word in the text decides between them
(`fix_direction()` in `brain.py`).

## 6. Documents

- [Pitch Document (PDF)](docs/Pitch_Document.pdf)

## 7. Credits and AI Declaration

- 3D models and floor texture: [Poly Haven](https://polyhaven.com), CC0. See [CREDITS.md](CREDITS.md).
- Sentence embeddings: [sentence-transformers](https://www.sbert.net/), model `all-MiniLM-L6-v2`.
- AI coding assistant: Claude Code (Anthropic) was used during development, as declared to the course.
