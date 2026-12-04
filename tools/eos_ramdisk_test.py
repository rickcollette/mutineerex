#!/usr/bin/env python3
"""Prove cached WFCLOAD hands off to disk WFC under the bounded EOS policy."""
from __future__ import annotations

import os
import sys
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MUTINEER = Path(os.environ.get("MUTINEER_ROOT", r"D:\ATARI\atari-mutineer"))
sys.path.insert(0, str(MUTINEER / "tools"))
sys.path.insert(0, str(ROOT / "tools"))

import run_altirra_850  # type: ignore  # noqa: E402
from run_mutineer_telnet_test import stop_process_tree  # type: ignore  # noqa: E402
from altirra_debug import halt_execution, read_memory, read_screen  # noqa: E402

from exos_bbs_test import atascii_lines, labels, screen_to_text  # noqa: E402
import sdfs  # noqa: E402


CACHED = ("wfcload", "login", "mainbbs", "message", "msgsave", "mail", "fse", "files")
SCREENS = ("WELC", "BULL", "FUNC", "HELP", "MESGM", "FILEM", "NEWU")


def make_case(target: Path) -> None:
    version = (ROOT / "VERSION").read_text(encoding="ascii").strip()
    source = ROOT / "disk" / f"mutinrex-eos-v{version}.atr"
    volume = sdfs.Volume(str(source))
    entries = volume.check()
    if volume.errors:
        raise RuntimeError("release ATR is invalid: " + "; ".join(volume.errors))
    files = {
        name.lstrip("/"): entry["data"]
        for name, entry in entries
        if not entry["status"] & sdfs.ST_DIR
    }
    files["BBS.CFG"] = atascii_lines(
        "MUTINREX CFG 1", "SYSOP", "0", "1", "5", "15",
        "ATE0 Q0 V1 S2=255 S4=24 S7=15", "1024", "8",
        "D1:", "D1:", "D1:", "D1:", "0", "1", "1", "1", "1",
    )
    files["SYSTEM.MET"] = atascii_lines("1", "0", "0")
    files["BBSDATE.TXT"] = atascii_lines("11/23/2026")
    files["BBSTIME.TXT"] = atascii_lines("12:00:00")
    files["eossys.sys"] = atascii_lines(
        "SET PATH=CAR:;D1:", "DEVICE JIFFY", "DEVICE RAMDISK"
    )
    startup = [
        "SET PATH=CAR:;D1:",
        "FORMAT /QQ O:",
        "cp D1:BBS.CFG O:BBS.CFG",
    ]
    startup.extend(f"cp D1:{name}.com O:{name}.com" for name in CACHED)
    startup.extend(
        f"cp D1:{name}.{extension} O:{name}.{extension}"
        for name in SCREENS for extension in ("TXT", "ATA")
    )
    # Persist the volatile O: catalog on D1 so the host-side assertion can
    # prove that every requested cache file was created before WFC started.
    startup.append("DIR O: >>D1:RAMDIR.TXT")
    # Make a D1 fallback impossible after the cache has been populated.
    startup.extend(f"REN D1:{name}.com {name}.bak" for name in CACHED)
    startup.extend(("SET PATH=CAR:;O:;D1:", "D1:remms.com", "DO:wfcload.com"))
    files["eosauto.bat"] = atascii_lines(*startup)
    sdfs.build(str(target), 65535, 256, files,
               volname="MUTINREX", eosfs=True)


def main() -> int:
    run_altirra_850.validate_canonical_runtime()
    symbols = labels(ROOT / "build" / "WFC.lbl")
    work = ROOT / "tmp" / "mutinrex-eos-ramdisk-test"
    work.mkdir(parents=True, exist_ok=True)
    atr = work / "ramdisk.atr"
    profile = work / "ramdisk.ini"
    log = work / "ramdisk.log"
    make_case(atr)
    run_altirra_850.write_profile(profile, 7080, inbound=False)
    # Give EOS enough extended banks for the complete disposable cache.
    profile_text = profile.read_text(encoding="utf-8")
    profile.write_text(
        profile_text.replace('"Memory mode" = 4', '"Memory mode" = 6'),
        encoding="utf-8",
    )
    command = [
        str(run_altirra_850.ALTIRRA.resolve()),
        "/portablealt:" + str(profile.resolve()),
        "/cart", str((ROOT / "EOS.car").resolve()),
        "/debug",
        "/debugcmd", ".logopen " + str(log.resolve()),
        "/debugcmd", ".loadsym " + str((ROOT / "build" / "REMMS.lst").resolve()),
        "/debugcmd", "g",
        "/bootrw", str(atr.resolve()),
    ]
    proc = None
    failures: list[str] = []
    try:
        proc = run_altirra_850.launch_isolated(command, run_altirra_850.ALTIRRA.parent)
        deadline = time.monotonic() + 240
        while time.monotonic() < deadline:
            debugger = proc.debugger_text()
            if "REMMS WFC console ready" in debugger:
                break
            if "Illegal instruction hit" in debugger:
                raise RuntimeError("CPU stopped before WFC")
            time.sleep(0.1)
        else:
            tail = " | ".join(proc.debugger_text().splitlines()[-20:])
            raise RuntimeError("cached WFCLOAD did not reach disk WFC: " + tail)
        halt_execution(proc)
        # exBASIC stores a byte-array pointer in the two-byte variable slot;
        # the elements themselves are not inline beside the symbol.
        start_option = int.from_bytes(
            read_memory(proc, symbols["eb_var_STARTOPTION"], 2), "little"
        )
        ram_enabled = read_memory(proc, start_option + 2, 1)[0]
        module_image = int.from_bytes(
            read_memory(proc, symbols["eb_var_MODULEIMAGE"], 2), "little"
        )
        _, screen = read_screen(proc)
        screen_text = "\n".join(
            screen_to_text(screen[offset:offset + 40])
            for offset in range(0, len(screen), 40)
        )
        if ram_enabled != 1:
            failures.append(f"RAM cache flag fell back to {ram_enabled}")
        if module_image != 1:
            failures.append(f"running module was {module_image}, expected WFC (1)")
        if "MUTINEER-EX" not in screen_text.upper():
            failures.append("WFC dashboard was not visible")
        proc.flush_debug_log()
    except Exception as exc:
        failures.append(str(exc))
    finally:
        if proc is not None:
            stop_process_tree(proc)
    volume = sdfs.Volume(str(atr))
    entries = volume.check()
    names = {name.lower() for name, _ in entries}
    for name in CACHED:
        if f"/{name}.com" in names:
            failures.append(f"D1:{name}.com still exists; fallback was possible")
        if f"/{name}.bak" not in names:
            failures.append(f"D1:{name}.bak was not created")
    ramdir = next((entry["data"] for name, entry in entries
                   if name.lower() == "/ramdir.txt"), b"")
    catalog = ramdir.decode("latin-1", errors="replace").lower()
    if not catalog:
        failures.append("D1:RAMDIR.TXT was not written")
    if "/wfc.com" not in names:
        failures.append("D1:WFC.COM was not retained for the waiting module")
    for name in CACHED:
        if f"{name}.com" not in catalog:
            failures.append(f"O:{name}.com was not listed after copying")
    if "bbs.cfg" not in catalog:
        failures.append("O:BBS.CFG was not listed after copying")
    print("EOS RAMDISK: " + ("FAIL" if failures else "PASS"))
    for failure in failures:
        print("EOS RAMDISK: " + failure)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import platforms
    if "eos" not in platforms.enabled():
        print("EOS is disabled (set MUTINEER_PLATFORMS=eos,sdx); skipping "
              + Path(__file__).name)
        raise SystemExit(0)
    raise SystemExit(main())
