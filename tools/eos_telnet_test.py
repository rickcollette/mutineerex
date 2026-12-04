#!/usr/bin/env python3
"""Run the NHAND/FujiNet caller and RAM-disk module journey under EOS."""
from __future__ import annotations

import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import sdx_telnet_test as test  # noqa: E402


test.IMAGE_PLATFORM = "eos"
test.CART = ROOT / "EOS.car"
test.CALLER_NAME = "EOSN"
test.TRANSPORT = "fujinet"
test.DRIVER_NAME = "NHAND"
test.DRIVER_NUMBER = 4
test.USE_RAMDISK = True
# EOS reads a high-speed-capable D1 with its own $D2 SIO, which Altirra puts on
# the emulated bus and so through the NetSIO bridge. The next FujiNet command
# after such a burst is lost, NHAND reports the line dead and REMMS correctly
# hangs up. A standard-speed 810 keeps disk SIO off the bridge (patched SIO).
# Real hardware has no bridge; set MUTINEER_DISKEMU=generic to reproduce.
test.DISK_EMULATION = "810"


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import platforms
    if "eos" not in platforms.enabled():
        print("EOS is disabled (set MUTINEER_PLATFORMS=eos,sdx); skipping "
              + Path(__file__).name)
        raise SystemExit(0)
    raise SystemExit(test.main())
