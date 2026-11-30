"""
Tests the robot's brain with every command in test_commands.csv and prints the results.

Run:  .venv\\Scripts\\python evaluate.py
"""
import csv
import time

import brain

with open("test_commands.csv", encoding="utf-8") as file:
    rows = list(csv.DictReader(file))

correct = 0
out_of_scope_acted = 0   # out-of-scope requests that the robot wrongly carried out
in_scope_refused = 0     # real robot commands that the robot wrongly refused
times = []
failures = []

for row in rows:
    start = time.perf_counter()
    answer = brain.decide(row["text"], row["waiting_for_answer"] == "yes")
    times.append(time.perf_counter() - start)

    expected = row["expected_outcome"]
    got = answer["outcome"]
    # The action id only matters when the robot is going to do something
    if got in ("act", "confirm"):
        ok = got == expected and answer["action"] == row["expected_action"]
    else:
        ok = got == expected

    if ok:
        correct += 1
    else:
        failures.append(f"  {row['text']!r}: expected {expected} {row['expected_action']}, "
                        f"got {got} {answer['action'] or ''} (score {answer['score']})")
    if expected == "refuse" and got in ("act", "confirm"):
        out_of_scope_acted += 1
    if expected != "refuse" and got == "refuse":
        in_scope_refused += 1

total = len(rows)
out_of_scope_total = sum(1 for row in rows if row["expected_outcome"] == "refuse")
print(f"Correct answers:                     {correct}/{total} ({100 * correct / total:.0f}%)")
print(f"Out-of-scope requests acted on:      {out_of_scope_acted}/{out_of_scope_total}")
print(f"In-scope requests wrongly refused:   {in_scope_refused}/{total - out_of_scope_total}")
print(f"Average response time:               {1000 * sum(times) / total:.0f} ms")
print(f"Slowest response:                    {1000 * max(times):.0f} ms")
print("Failures:" if failures else "Failures: none")
for line in failures:
    print(line)
