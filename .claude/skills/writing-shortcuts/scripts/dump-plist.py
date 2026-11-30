#!/usr/bin/env python3
"""Print the actions of a Cherri --debug plist one per line, so the compiled structure can be reviewed quickly.

Usage: python3 -I dump-plist.py "Name.plist" [--full] [--normalize]

--full       do not shorten long parameter lists
--normalize  full output with sorted keys, every UUID written as UUID and the client version
             left out, so plists from two compilers can be diffed. References still carry
             their OutputName, so a reference to the wrong action still shows up.
"""
import json
import plistlib
import re
import sys

if len(sys.argv) < 2:
    sys.exit(__doc__)

normalize = "--normalize" in sys.argv
full = normalize or "--full" in sys.argv
with open(sys.argv[1], "rb") as handle:
    workflow = plistlib.load(handle)

uuid_pattern = re.compile(r"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}")


def stable(text):
    # Numbering UUIDs would shift every later placeholder after one extra UUID and bury real differences.
    return uuid_pattern.sub("UUID", text) if normalize else text


def encode(value):
    return stable(json.dumps(value, default=str, ensure_ascii=False, sort_keys=normalize))


header_keys = [
    "WFWorkflowClientVersion",
    "WFWorkflowMinimumClientVersion",
    "WFWorkflowTypes",
    "WFWorkflowInputContentItemClasses",
    "WFWorkflowOutputContentItemClasses",
    "WFWorkflowNoInputBehavior",
    "WFWorkflowImportQuestions",
    "WFWorkflowTriggers",
]
if normalize:
    header_keys.remove("WFWorkflowClientVersion")
print("# " + encode({key: workflow.get(key) for key in header_keys}))

actions = workflow["WFWorkflowActions"]
print(f"# {len(actions)} actions")
for index, action in enumerate(actions, 1):
    identifier = action["WFWorkflowActionIdentifier"].replace("is.workflow.actions.", "")
    params = {key: value for key, value in action.get("WFWorkflowActionParameters", {}).items()
              if key not in ("UUID", "GroupingIdentifier")}
    text = encode(params)
    if not full and len(text) > 300:
        text = text[:300] + "…"
    print(f"{index:4} {identifier} {text}")
