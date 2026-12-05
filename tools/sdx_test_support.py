"""Helpers shared by the SDX acceptance tests (symbols, BBS.CFG lines, screen
text, the booted-dashboard checks)."""
from __future__ import annotations

import re
from pathlib import Path

from altirra_debug import read_memory as alt_read_memory  # noqa: E402


def labels(path: Path) -> dict[str, int]:
    result: dict[str, int] = {}
    for line in path.read_text(encoding="ascii", errors="replace").splitlines():
        match = re.match(r"^al\s+([0-9A-Fa-f]{6})\s+\.([^\s]+)$", line)
        if match:
            result[match.group(2)] = int(match.group(1), 16)
            continue
        match = re.match(
            r"^\S+\s+([0-9A-Fa-f]{4})\s+([A-Za-z_][A-Za-z0-9_]*)$", line
        )
        if match:
            result[match.group(2)] = int(match.group(1), 16)
    return result


def atascii_lines(*values: str) -> bytes:
    return ("\x9b".join(values) + "\x9b").encode("latin-1")


def screen_to_text(data: bytes) -> str:
    """Screen RAM as text.

    GRAPHICS 0 codes $00-$3F are ATASCII $20-$5F and $60-$7F are lowercase.
    $40-$5F are the ATASCII graphics characters (WFC's box frame) and read
    back as "+"; the inverse bit 7 is ignored.
    """
    result = []
    for value in data:
        value &= 0x7F
        if value < 0x40:
            result.append(chr(value + 0x20))
        elif value >= 0x60:
            result.append(chr(value))
        else:
            result.append("+")
    return "".join(result)


def validate_state(driver: str, driver_number: int, cfg_status: int,
                   serial_ready: int, configured: int,
                   basic_top: int, memtop: int, installed: int,
                   hatabs: bytes, screen_text: str) -> list[str]:
    failures: list[str] = []
    r_count = sum(hatabs[offset] == ord("R") for offset in range(0, 36, 3))
    if cfg_status != 1:
        failures.append(f"BBS.CFG status was {cfg_status}, expected 1")
    if configured != driver_number:
        failures.append(f"RDriver was {configured}, expected {driver_number}")
    expected_serial = int(driver != "NONE")
    if serial_ready != expected_serial:
        failures.append(f"SerialReady was {serial_ready}, expected {expected_serial}")
    if installed != expected_serial:
        failures.append(f"REMMS installed flag was {installed}, expected {expected_serial}")
    if r_count != expected_serial:
        failures.append(f"R: handler count was {r_count}, expected {expected_serial}")
    if basic_top > memtop:
        failures.append(f"BASIC top ${basic_top:04X} exceeds MEMTOP ${memtop:04X}")
    if "MUTINEER-EX" not in screen_text.upper():
        failures.append("Mutineer-eX dashboard branding was not in screen memory")
    return failures


def alt_number(proc, symbols: dict[str, int], name: str) -> int:
    return int.from_bytes(alt_read_memory(proc, symbols[name], 2), "little")
