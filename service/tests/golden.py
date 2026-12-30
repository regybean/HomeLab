"""Compare a live contract to its committed golden JSON file (contributr's helper)."""

import difflib
import json
from pathlib import Path


def dump(value: object):
    return json.dumps(value, indent=2, sort_keys=True) + "\n"


def write_golden(path: Path, value: object):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(dump(value), encoding="utf-8")


def assert_matches_golden(path: Path, live: object, regenerate: str):
    golden = path.read_text(encoding="utf-8") if path.exists() else ""
    current = dump(live)
    if current == golden:
        return
    diff = "".join(
        difflib.unified_diff(
            golden.splitlines(keepends=True),
            current.splitlines(keepends=True),
            fromfile=f"{path.name} (committed)",
            tofile=f"{path.name} (live)",
        )
    )
    raise AssertionError(f"{path.name} drifted. If intended, regenerate with `{regenerate}`.\n{diff}")
