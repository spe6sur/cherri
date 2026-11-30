#!/usr/bin/env python3
"""Print the actions of a Cherri --debug plist one per line, so the compiled structure can be reviewed quickly.

Usage: python3 -I dump-plist.py "Name.plist" [--full]
"""
import json
import plistlib
import sys

if len(sys.argv) < 2:
    sys.exit(__doc__)

full = "--full" in sys.argv
with open(sys.argv[1], "rb") as handle:
    workflow = plistlib.load(handle)

header = {key: value for key, value in workflow.items() if key != "WFWorkflowActions"}
print("# " + json.dumps({key: header.get(key) for key in (
    "WFWorkflowClientVersion",
    "WFWorkflowMinimumClientVersion",
    "WFWorkflowTypes",
    "WFWorkflowInputContentItemClasses",
    "WFWorkflowOutputContentItemClasses",
    "WFWorkflowNoInputBehavior",
    "WFWorkflowTriggers",
)}, default=str, ensure_ascii=False))

actions = workflow["WFWorkflowActions"]
print(f"# {len(actions)} actions")
for index, action in enumerate(actions, 1):
    identifier = action["WFWorkflowActionIdentifier"].replace("is.workflow.actions.", "")
    params = {key: value for key, value in action.get("WFWorkflowActionParameters", {}).items()
              if key not in ("UUID", "GroupingIdentifier")}
    text = json.dumps(params, default=str, ensure_ascii=False)
    if not full and len(text) > 300:
        text = text[:300] + "…"
    print(f"{index:4} {identifier} {text}")
