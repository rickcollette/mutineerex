"""Which OS variants the build, test and release tools produce.

EOS work is paused: by default only the SpartaDOS X image is built and only
the SDX suites run. Set MUTINEER_PLATFORMS=eos,sdx to restore both variants.
The programs themselves still compile against the mapped-EOS.car ceiling,
so re-enabling EOS needs no source changes.
"""
from __future__ import annotations

import os

KNOWN = ("eos", "sdx")
DEFAULT = ("sdx",)


def enabled() -> tuple[str, ...]:
    raw = os.environ.get("MUTINEER_PLATFORMS", "")
    names = tuple(n.strip().lower() for n in raw.split(",") if n.strip())
    if not names:
        return DEFAULT
    unknown = [n for n in names if n not in KNOWN]
    if unknown:
        raise SystemExit("unknown MUTINEER_PLATFORMS value(s): " + ", ".join(unknown))
    return tuple(n for n in KNOWN if n in names)
