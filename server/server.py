"""
A small HTTP server. Godot sends the typed text here and gets the robot's decision back as JSON.

Start it with run_server.bat, or:
    .venv\\Scripts\\python -m uvicorn server:app --port 8000
"""
from fastapi import FastAPI
from pydantic import BaseModel

import brain

app = FastAPI()


class Command(BaseModel):
    """What Godot sends: the text, and whether the robot is waiting for a yes/no answer."""
    text: str
    waiting_for_answer: bool = False


@app.post("/command")
def command(cmd: Command):
    decision = brain.decide(cmd.text, cmd.waiting_for_answer)
    print(f"{cmd.text!r} -> {decision}")  # shows every request in the server window
    return decision
