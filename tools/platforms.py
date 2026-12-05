"""Which OS variants the build, test and release tools produce.

Mutineer-eX runs on SpartaDOS X only.
"""
from __future__ import annotations

import os

KNOWN = ("sdx",)
DEFAULT = ("sdx",)


def enabled() -> tuple[str, ...]:
    raw = os.environ.get("MUTINEER_PLATFORMS", "")
    names = tuple(n.strip().lower() for n in raw.split(",") if n.strip())
    if not names:
        return DEFAULT
    unknown = [n for n in names if n not in KNOWN]
    if unknown:
        raise SystemExit("unknown MUTINEER_PLATFORMS value(s): " + ", ".join(unknown)
                         + " (only sdx is supported)")
    return tuple(n for n in KNOWN if n in names)
