@echo off
rem Starts the robot's AI server on http://127.0.0.1:8000
cd /d %~dp0
.venv\Scripts\python -m uvicorn server:app --host 127.0.0.1 --port 8000
pause
