#!/usr/bin/env python3
"""Build exmodem-altirra.exe: the eX/MODEM Pico W firmware run on Windows as
the device server for exmodem.atdevice.

The firmware is compiled from its own tree, unmodified:
  python tools/exmodem_altirra/build.py [--firmware DIR] [--cc gcc]
DIR defaults to $EXMODEM_FIRMWARE, then the pico-w-rmodem checkout in
Downloads. Output: build/exmodem/exmodem-altirra.exe (with the .atdevice)."""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DEFAULT_FIRMWARE = Path(os.environ.get(
    "EXMODEM_FIRMWARE",
    r"D:\Users\rcoll\Downloads\Atari-Pico-W-R-Modem-Firmware\pico-w-rmodem"))
HEAP_BYTES = 163840


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--firmware", type=Path, default=DEFAULT_FIRMWARE)
    ap.add_argument("--cc", default=os.environ.get("CC", "gcc"))
    ap.add_argument("--out", type=Path, default=ROOT / "build" / "exmodem")
    args = ap.parse_args()

    src = args.firmware / "src"
    if not (src / "main.c").is_file():
        sys.exit(f"eX/MODEM firmware not found: {src / 'main.c'} (use --firmware)")
    args.out.mkdir(parents=True, exist_ok=True)
    exe = args.out / "exmodem-altirra.exe"
    shim = HERE / "shim"
    cmd = [
        args.cc, "-std=gnu11", "-O2", "-g", "-Wall",
        "-Wno-unused-function", "-Wno-misleading-indentation",
        "-include", str(shim / "host_prelude.h"),
        "-I", str(shim / "include"), "-I", str(shim), "-I", str(src),
        "-DMODEM_USB_TEST=0", "-DMOTOR_ACTIVE_HIGH=1",
        str(shim / "main_host.c"), str(src / "core.c"),
        str(shim / "host_shim.c"), str(shim / "host_stubs.c"),
        "-o", str(exe),
        f"-Wl,--defsym,host_heap_hi=host_heap_lo+{HEAP_BYTES}",
        "-Wl,--defsym,host_flash_binary_end=host_flash_store",
        "-lws2_32", "-lwinmm",
    ]
    print(" ".join(cmd))
    result = subprocess.run(cmd)
    if result.returncode:
        return result.returncode
    shutil.copy2(HERE / "exmodem.atdevice", args.out / "exmodem.atdevice")
    version = (src / "version.h").read_text(encoding="ascii", errors="replace")
    fw = next((line.split('"')[1] for line in version.splitlines()
               if "FW_VERSION" in line and '"' in line), "?")
    print(f"built {exe} (firmware {fw} from {args.firmware})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
