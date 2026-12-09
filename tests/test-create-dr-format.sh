#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

python3 - "$REPO_ROOT" <<'PY'
from pathlib import Path
import sys

skill = (Path(sys.argv[1]) / "custom/skills/create-dr/SKILL.md").read_text()

def section(text, start_marker, end_marker):
    try:
        start = text.index(start_marker)
    except ValueError as exc:
        raise AssertionError(f"missing section marker {start_marker!r}") from exc
    try:
        end = text.index(end_marker, start + len(start_marker))
    except ValueError:
        end = len(text)
    return text[start:end]

def require(text, needle, label):
    if needle not in text:
        raise AssertionError(f"{label} missing {needle!r}")

render = section(skill, "## Step 6", "## Step 7")
require(render, "plain-language ticket context", "create-dr detail-header guidance")
require(render, "one sentence per bullet", "create-dr bullet style guidance")
require(render, "user-visible outcome", "create-dr bullet style guidance")
require(render, "Never name a reviewer", "create-dr review-status guidance")
require(render, "still in draft", "create-dr draft-reason guidance")
require(render, "the draft already says that", "create-dr draft-reason guidance")
require(render, "I implemented", "create-dr first-person example")
require(render, "so staff can see", "create-dr outcome-oriented example")

print("PASS: create-dr natural format guidance")
PY
