#!/usr/bin/env python3
"""Register a caller, chain modules and XMODEM-download a binary file on SDX,
through NHAND/FujiNet by default or (MUTINEER_TRANSPORT=rverter|850)
through an Altirra serial backend and emulated modem, or (exmodem) through
RVRFULL and the eX/MODEM Pico W firmware run by tools/exmodem_altirra."""
from __future__ import annotations

import os
import random
import shutil
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MUTINEER = Path(os.environ.get("MUTINEER_ROOT", r"D:\ATARI\atari-mutineer"))
SDX_CART = Path(os.environ.get("SDX_CART", r"D:\ALTIRRA\SDX450_maxflash8.car"))
FUJINET = Path(os.environ.get("FUJINET_EXE", r"D:\ATARI\fujinet-pc\fujinet.exe"))
FUJINET_SD = Path(os.environ.get("FUJINET_SD", r"D:\ATARI\fujinet-pc\SD"))
NETSIOHUB = Path(os.environ.get(
    "NETSIOHUB_ROOT",
    r"D:\ATARI\fujinet-emulator-bridge\fujinet-bridge",
))
sys.path.insert(0, str(MUTINEER / "tools"))
sys.path.insert(0, str(ROOT / "tools"))

import run_altirra_850  # type: ignore  # noqa: E402
from run_mutineer_telnet_test import stop_process_tree  # type: ignore  # noqa: E402
from altirra_debug import (  # noqa: E402
    halt_execution, read_memory, read_screen, send_debugger_command,
)

from sdx_test_support import atascii_lines, screen_to_text  # noqa: E402
import sdfs  # noqa: E402


IMAGE_PLATFORM = "sdx"
CART = SDX_CART
# MUTINEER_TRANSPORT picks the R: backend: fujinet (NHAND), rverter (RVRFULL,
# fixed 19200 baud) or 850 (RHND850, fixed 9600 baud). The serial transports
# answer through Altirra's emulated modem on PORT.
TRANSPORT = os.environ.get("MUTINEER_TRANSPORT", "fujinet").lower()
# Altirra drive emulation for D1 (its /diskemu: mode). None keeps Altirra's
# default high-speed-capable drive. MUTINEER_DISKEMU overrides either way.
DISK_EMULATION = None
_BACKENDS = {
    "fujinet": ("NHAND", 4, 6507, "SDXN"),
    "rverter": ("RVRFULL", 2, 6793, "SDXR"),
    "850": ("RHND850", 1, 6793, "SDX8"),
    "exmodem": ("RVRFULL", 2, 6400, "SDXM"),
}
if TRANSPORT not in _BACKENDS:
    raise SystemExit(f"unknown MUTINEER_TRANSPORT {TRANSPORT!r}")
DRIVER_NAME, DRIVER_NUMBER, PORT, CALLER_NAME = _BACKENDS[TRANSPORT]
if TRANSPORT == "rverter":
    os.environ.setdefault("MUTINEER_CONNECT_RATE", "19200")
# eX/MODEM: the firmware runs in exmodem-altirra.exe, served to Altirra as a
# custom device (built by tools/exmodem_altirra/build.py).
EXMODEM_DIR = ROOT / "build" / "exmodem"
EXMODEM_EXE = EXMODEM_DIR / "exmodem-altirra.exe"
if TRANSPORT == "exmodem":
    os.environ["MUTINEER_FUJINET_DEVICE"] = str(EXMODEM_DIR / "exmodem.atdevice")
# Binary download payload: every byte value, not a multiple of 128, and long
# enough that the transfer overlay reads the disk (and re-arms POKEY) twice.
DOWNLOAD_NAME = "TEST.GB1"
DOWNLOAD_DATA = random.Random(0x5EED).randbytes(3000)
# Uploaded with XMODEM-CRC, then downloaded again to prove what reached disk.
UPLOAD_NAME = "UPLD.GB1"
UPLOAD_DATA = random.Random(0xC0FFEE).randbytes(2000)


def module_label(module: str, label: str) -> int:
    """Address of an exBASIC symbol in a module built with -g."""
    text = (ROOT / "build" / f"{module}.lbl").read_text(encoding="ascii")
    for line in text.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[2] == "." + label:
            return int(parts[1], 16)
    raise RuntimeError(f"{label} not found in build/{module}.lbl")


def grant_file_moderator(proc) -> None:
    """Uploads need level 8+, and remote registration is level 1 (the sysop
    name is reserved remotely). Raise the running FILES module's UserLevel
    through the debugger, test-only, and verify the write landed."""
    address = module_label("FILES", "eb_var_USERLEVEL")
    halt_execution(proc)
    send_debugger_command(proc, f"e ${address:04X} $09 $00")
    value = read_memory(proc, address, 2)
    send_debugger_command(proc, "g")
    if value != b"\x09\x00":
        raise RuntimeError(f"could not set FILES UserLevel: {value.hex(' ')}")
# Run modules from an SDX RAM disk (DO:) as a cache-enabled board does.
USE_RAMDISK = os.environ.get("MUTINEER_RAMDISK", "1" if TRANSPORT == "exmodem" else "0") == "1"
# Log off with G at the end and require the BBS to hang up (exmodem).
# After the calls, WFC must be back on its GRAPHICS 0 dashboard, white on
# black with the inverse ATASCII frame. Set MUTINEER_WFC_SHOT to a .png path
# to also save Altirra's own frame of it.
CHECK_WFC_SCREEN = os.environ.get(
    "MUTINEER_WFC_CHECK", "1" if TRANSPORT == "exmodem" else "0") == "1"
WFC_SHOT = os.environ.get("MUTINEER_WFC_SHOT", "")
LOGOFF = os.environ.get("MUTINEER_LOGOFF", "1" if TRANSPORT == "exmodem" else "0") == "1"
POISON_PAGE3_ON_MAIN_LOAD = False
CALL_READY_TIMEOUT = 240.0
# After the session, drop the line and call again (default on for exmodem).
RECALL = os.environ.get(
    "MUTINEER_RECALL", "1" if TRANSPORT == "exmodem" else "0") == "1"
# Drop the line while an XMODEM upload waits for the caller to start sending.
DROP_IN_UPLOAD = os.environ.get("MUTINEER_DROP_IN_UPLOAD") == "1"
# Seconds the emulated eX/MODEM ignores the Atari at startup, as a slow Pico
# would: WFC must keep retrying the modem until it answers.
EXMODEM_DEAF = os.environ.get("MUTINEER_EXMODEM_DEAF", "0")
# The BBS.CFG modem init string (e.g. add S0=1 to test a self-answering modem).
MODEM_INIT = os.environ.get("MUTINEER_MODEM_INIT", "ATE0 Q0 V1 S2=255 S4=24 S7=15")
PROGRAMS = ("wfcload", "login", "mainbbs", "message", "msgsave", "mail", "fse", "files")
CORE = PROGRAMS
SCREENS = ("WELC", "BULL", "FUNC", "HELP", "MESGM", "FILEM", "NEWU")


def prepend_xex_segment(data: bytes, address: int, payload: bytes) -> bytes:
    """Add one absolute segment before a normal Atari load file."""
    if not data.startswith(b"\xff\xff"):
        raise RuntimeError("module is not an absolute Atari load file")
    segment = struct.pack("<HH", address, address + len(payload) - 1) + payload
    return b"\xff\xff" + segment + data[2:]


class Wire:
    def __init__(self, sock: socket.socket):
        self.sock = sock
        self.data = bytearray()

    def expect(self, marker: bytes, timeout: float, start: int = 0) -> None:
        deadline = time.monotonic() + timeout
        while marker.lower() not in self.data[start:].lower():
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError(
                    f"timeout waiting for {marker!r}; received {bytes(self.data[-300:])!r}"
                )
            self.sock.settimeout(min(2.0, remaining))
            try:
                chunk = self.sock.recv(4096)
            except socket.timeout:
                continue
            if not chunk:
                raise ConnectionError(f"socket closed waiting for {marker!r}")
            self.data.extend(chunk)

    def send_line(self, value: str) -> None:
        time.sleep(0.8)
        for byte in value.encode("ascii"):
            self.sock.sendall(bytes((byte,)))
            time.sleep(0.01)
        self.sock.sendall(b"\r")


def xmodem_crc(data: bytes) -> int:
    crc = 0
    for byte in data:
        crc ^= byte << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) if crc & 0x8000 else crc << 1
            crc &= 0xFFFF
    return crc


class RawLink:
    """Binary bytes of one transfer, kept out of wire.data so the transcript
    checks only see text; whatever follows is handed back by finish()."""

    def __init__(self, wire: Wire, start: int, timeout: float):
        self.wire = wire
        self.pending = bytearray(wire.data[start:])
        del wire.data[start:]
        self.deadline = time.monotonic() + timeout

    def read(self, count: int, wait: float) -> bytes:
        limit = min(self.deadline, time.monotonic() + wait)
        while len(self.pending) < count:
            remaining = limit - time.monotonic()
            if remaining <= 0:
                raise TimeoutError(
                    f"XMODEM read timed out ({len(self.pending)}/{count})")
            self.wire.sock.settimeout(min(1.0, remaining))
            try:
                chunk = self.wire.sock.recv(4096)
            except socket.timeout:
                continue
            if not chunk:
                raise ConnectionError("socket closed during XMODEM")
            self.pending.extend(chunk)
        out = bytes(self.pending[:count])
        del self.pending[:count]
        return out

    def read_one_of(self, wanted: bytes, wait: float) -> int | None:
        """Skip other bytes (prompt CR/LF); None if none arrives in time."""
        window = time.monotonic() + wait
        while time.monotonic() < window:
            try:
                byte = self.read(1, max(0.1, window - time.monotonic()))[0]
            except TimeoutError:
                return None
            if byte in wanted:
                return byte
        return None

    def send(self, data: bytes) -> None:
        self.wire.sock.sendall(data)

    def finish(self) -> None:
        self.wire.data.extend(self.pending)


def receive_xmodem(wire: Wire, start: int, timeout: float = 180.0) -> bytes:
    """Receive one XMODEM-CRC/1K file, as a terminal program would."""
    link = RawLink(wire, start, timeout)
    received = bytearray()
    expected = 1
    header = None
    for _attempt in range(20):
        # Ask for CRC mode every 3 seconds, for up to a minute.
        link.send(b"C")
        header = link.read_one_of(b"\x01\x02\x04\x18", 3.0)
        if header is not None:
            break
    if header is None:
        raise TimeoutError("no XMODEM block after 20 requests")
    while True:
        if header == 0x04:
            link.send(b"\x06")
            break
        if header == 0x18:
            raise RuntimeError("sender cancelled the XMODEM transfer")
        if header not in (0x01, 0x02):
            raise RuntimeError(f"unexpected XMODEM header ${header:02X}")
        size = 128 if header == 0x01 else 1024
        number, complement = link.read(2, 10.0)
        payload = link.read(size, 30.0)
        crc = int.from_bytes(link.read(2, 10.0), "big")
        if number ^ complement != 0xFF or crc != xmodem_crc(payload):
            link.send(b"\x15")
        else:
            if number == expected & 0xFF:
                received.extend(payload)
                expected += 1
            elif number != (expected - 1) & 0xFF:
                raise RuntimeError(f"XMODEM block {number} out of sequence")
            link.send(b"\x06")
        # Match a real XMODEM receiver: ignore non-control lead bytes between
        # frames and resynchronize on SOH/STX/EOT/CAN.  FujiNet/N: can
        # occasionally surface one stale transport byte here; packet CRC and
        # the final byte-for-byte comparison still detect actual corruption.
        header = link.read_one_of(b"\x01\x02\x04\x18", 30.0)
        if header is None:
            raise TimeoutError("no XMODEM header after acknowledged block")
    link.finish()
    return bytes(received)


def send_xmodem(wire: Wire, start: int, data: bytes,
                timeout: float = 240.0) -> bool:
    """Send data as 128-byte XMODEM blocks, as a terminal program would:
    CRC-16 when the receiver asks with "C", 8-bit checksum when it NAKs.
    Returns True for CRC mode."""
    link = RawLink(wire, start, timeout)
    request = link.read_one_of(b"C\x15", 60.0)
    if request is None:
        raise TimeoutError("receiver never requested the XMODEM upload")
    crc_mode = request == ord("C")
    blocks = [data[i:i + 128].ljust(128, b"\x1a")
              for i in range(0, len(data), 128)]
    for number, payload in enumerate(blocks, 1):
        trailer = (xmodem_crc(payload).to_bytes(2, "big") if crc_mode
                   else bytes((sum(payload) & 0xFF,)))
        frame = (bytes((0x01, number & 0xFF, 0xFF - (number & 0xFF)))
                 + payload + trailer)
        for _try in range(10):
            link.send(frame)
            # A late 'C' is a repeated start request: resend the block.
            reply = link.read_one_of(b"\x06\x15\x18C", 20.0)
            if reply == 0x06:
                break
            if reply == 0x18:
                raise RuntimeError(f"receiver cancelled at block {number}")
        else:
            raise RuntimeError(f"XMODEM block {number} was never acknowledged")
    for _try in range(10):
        link.send(b"\x04")
        if link.read_one_of(b"\x06\x15", 20.0) == 0x06:
            break
    else:
        raise RuntimeError("XMODEM EOT was never acknowledged")
    link.finish()
    return crc_mode


def xmodem_download(wire: Wire, name: str) -> bytes:
    """From the FILE > prompt, download name with XMODEM-CRC and wait for
    the prompt to return."""
    start = len(wire.data)
    wire.send_line("D")
    wire.expect(b"File NAME.CTL >", 30.0, start)
    wire.send_line(name)
    wire.expect(b"(T)EXT >", 30.0, start)
    time.sleep(0.8)
    wire.sock.sendall(b"X")
    wire.expect(b"START XMODEM-CRC", 45.0, start)
    marker = wire.data.lower().rfind(b"start xmodem-crc")
    received = receive_xmodem(wire, marker + len(b"start xmodem-crc"))
    wire.expect(b"FILE >", 60.0, marker)
    return received


def check_transfer(failures: list[str], what: str, received: bytes,
                   expected: bytes) -> None:
    """XMODEM pads the last block with $1A; everything before must match."""
    size = len(expected)
    padded = -(-size // 128) * 128
    if received[:size] != expected:
        bad = next((i for i, (a, b) in enumerate(zip(received, expected))
                    if a != b), min(len(received), size))
        failures.append(f"XMODEM {what} differs at byte {bad} "
                        f"(received {len(received)} of {size})")
    elif len(received) != padded or received[size:].strip(b"\x1a"):
        failures.append(f"XMODEM {what} length/padding wrong: "
                        f"{len(received)} bytes, expected {padded}")


def connect(timeout: float = 180.0) -> socket.socket:
    deadline = time.monotonic() + timeout
    last_error: OSError | None = None
    while time.monotonic() < deadline:
        try:
            return socket.create_connection(("127.0.0.1", PORT), timeout=3.0)
        except OSError as exc:
            last_error = exc
            time.sleep(0.5)
    raise TimeoutError(f"port {PORT} did not accept a connection: {last_error}")


def wait_for_log(path: Path, marker: bytes, process: subprocess.Popen,
                 timeout: float, restart=None) -> subprocess.Popen:
    """Wait until FujiNet and the Atari have completed a specific handshake."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if process.poll() is not None:
            if restart is None:
                raise RuntimeError("FujiNet exited during startup")
            time.sleep(0.5)
            process = restart()
        try:
            if marker in path.read_bytes():
                return process
        except OSError:
            pass
        time.sleep(0.1)
    raise TimeoutError(f"FujiNet log did not contain {marker!r}")


def write_fujinet_config(path: Path) -> None:
    path.write_text(
        """[General]
devicename=MutineerSDXE2E
hsioindex=8
rotationsounds=0
configenabled=0
boot_mode=0
status_wait_enabled=1
printer_enabled=0

[WiFi]
enabled=1
SSID=Mutineer Test
passphrase=

[Network]
sntpserver=pool.ntp.org

[Modem]
modem_enabled=0
sniffer_enabled=0

[ENABLE]
enable_device_slot_1=0
enable_device_slot_2=0
enable_device_slot_3=0
enable_device_slot_4=0
enable_device_slot_5=0
enable_device_slot_6=0
enable_device_slot_7=0
enable_device_slot_8=0
enable_apetime=1
enable_pclink=0

[BOIP]
enabled=1
host=localhost
port=

[Serial]
port=
""",
        encoding="utf-8",
    )


def make_case(target: Path) -> None:
    version = (ROOT / "VERSION").read_text(encoding="ascii").strip()
    source = ROOT / "disk" / f"mutinrex-{IMAGE_PLATFORM}-v{version}.atr"
    volume = sdfs.Volume(str(source))
    entries = volume.check()
    if volume.errors:
        raise RuntimeError("release ATR is invalid: " + "; ".join(volume.errors))
    files = {
        name.lstrip("/"): entry["data"]
        for name, entry in entries
        if not entry["status"] & sdfs.ST_DIR
    }
    if POISON_PAGE3_ON_MAIN_LOAD:
        # Reproduce a DOS/PBI loader using page-three workspace. Modules must
        # remain independent of this unprotected memory.
        files["MAINBBS.COM"] = prepend_xex_segment(
            files["MAINBBS.COM"], 0x03E8, bytes(16)
        )
    files["BBS.CFG"] = atascii_lines(
        "MUTINREX CFG 1", "SYSOP", "0", "1", "5", "15",
        MODEM_INIT, "1024", "8",
        "D1:", "D1:", "D1:", "D1:", str(DRIVER_NUMBER), "1",
        "0", "1",
        "1" if USE_RAMDISK else "0",
    )
    files["SYSTEM.MET"] = atascii_lines("1", "0", "0")
    files[DOWNLOAD_NAME] = DOWNLOAD_DATA
    files["USERS.DAT"] = atascii_lines("MUTINREX USERS 2", "*") + bytes(4096)
    files["CALLERS.DAT"] = b"*\x9b" + bytes(4096)
    area_lines = ["MUTINREX AREAS 1"]
    area_lines.extend(f"F|{number}|D1:" for number in range(6))
    area_lines.append("M|A|1|D1:")
    if USE_RAMDISK:
        # The RAM-disk variants also prove recovery from a malformed live
        # registry while the known-good backup remains authoritative.
        files["AREAS.CFG"] = atascii_lines("BROKEN AREA REGISTRY")
        files["AREAS.BAK"] = atascii_lines(*area_lines)
    else:
        files["AREAS.CFG"] = atascii_lines(*area_lines)
    files["MESSAGE.DA1"] = bytes(1250)
    files["MESSAGE.IA1"] = b""
    files["MESSAGE.MA1"] = atascii_lines(
        "GENERAL", "General discussion", "0", "0", "0", "0"
    )
    files["BBSDATE.TXT"] = atascii_lines("11/23/2026")
    files["BBSTIME.TXT"] = atascii_lines("12:00:00")
    startup = []
    if USE_RAMDISK:
        startup.extend(
            f"COPY D1:{name}.COM O:{name}.COM" for name in PROGRAMS
        )
        startup.extend(
            f"COPY D1:{name}.{extension} O:{name}.{extension}"
            for name in SCREENS for extension in ("TXT", "ATA")
        )
        # A successful caller journey cannot use a hidden D1 fallback.
        startup.extend(f"RENAME D1:{name}.COM {name}.BAK" for name in CORE)
    startup.extend((
        f"D1:{DRIVER_NAME}.COM",
        "D1:REMMS.COM",
        "O:WFCLOAD.COM" if USE_RAMDISK else "D1:WFCLOAD.COM",
    ))
    files["AUTOEXEC.BAT"] = atascii_lines(*startup)
    sdfs.build(str(target), 65535, 256, files, volname="MUTINREX")


def main() -> int:
    run_altirra_850.validate_canonical_runtime()
    required = [CART]
    if TRANSPORT == "fujinet":
        required.extend((FUJINET, FUJINET_SD, NETSIOHUB / "netsiohub"))
    if TRANSPORT == "exmodem":
        required.extend((EXMODEM_EXE, EXMODEM_DIR / "exmodem.atdevice"))
    missing = [str(path) for path in required if not path.exists()]
    if missing:
        raise SystemExit("missing required path(s): " + ", ".join(missing))
    work = ROOT / "tmp" / f"mutinrex-{IMAGE_PLATFORM}-telnet-test"
    work.mkdir(parents=True, exist_ok=True)
    atr = work / "nhand.atr"
    profile = work / "Altirra.ini"
    debug_log = work / "altirra.log"
    transcript = work / "transcript.bin"
    fujinet_config = work / "fujinet.ini"
    fujinet_log_path = work / "fujinet.log"
    hub_log_path = work / "netsiohub.log"
    make_case(atr)
    if TRANSPORT == "fujinet":
        write_fujinet_config(fujinet_config)
    run_altirra_850.write_profile(
        profile, PORT, inbound=True,
        serial_device="fujinet" if TRANSPORT == "exmodem" else TRANSPORT,
    )
    if USE_RAMDISK:
        profile.write_text(
            profile.read_text(encoding="utf-8").replace(
                '"Memory mode" = 4', '"Memory mode" = 6'
            ),
            encoding="utf-8",
        )
    global_ini = run_altirra_850.ALTIRRA_INI
    saved_ini = global_ini.read_bytes() if global_ini.exists() else None
    shutil.copy2(profile, global_ini)
    command = [
        str(run_altirra_850.ALTIRRA.resolve()),
        "/portable",
        "/cart", str(CART.resolve()),
        "/debug",
        "/debugcmd", ".logopen " + str(debug_log.resolve()),
        "/debugcmd", "g",
        "/bootrw", str(atr.resolve()),
    ]
    disk_emulation = os.environ.get("MUTINEER_DISKEMU", DISK_EMULATION)
    if disk_emulation:
        command[-2:-2] = ["/diskemu:" + disk_emulation]
    if os.environ.get("MUTINEER_SERIAL_DIAG") == "1":
        # Log Altirra's emulated modem and its TCP side into altirra.log.
        at = command.index("/debugcmd") + 2
        command[at:at] = ["/debugcmd", "lfe modem", "/debugcmd", "lfe modemtcp",
                          "/debugcmd", ".tracecio on"]
        # REMMS loads at a fixed address; its MADS listing gives Altirra the
        # symbols and activates the ;##TRACE lifecycle lines in altirra.log.
        remms_lst = ROOT / "build" / "REMMS.lst"
        if remms_lst.is_file():
            command[at:at] = ["/debugcmd", ".loadsym " + str(remms_lst.resolve()),
                                "/debugcmd", ".loadsym " + str(remms_lst.with_suffix(".lab").resolve())]
    proc = None
    fujinet_proc = None
    hub_proc = None
    fujinet_log = None
    hub_log = None
    exmodem_proc = None
    exmodem_log = None
    wire = None
    failures: list[str] = []
    low_snapshot = None
    try:
        if TRANSPORT == "fujinet":
            hub_log = hub_log_path.open("wb")
            hub_proc = subprocess.Popen(
                [sys.executable, "-m", "netsiohub"],
                cwd=NETSIOHUB,
                stdout=hub_log,
                stderr=subprocess.STDOUT,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
            time.sleep(1.0)
            if hub_proc.poll() is not None:
                raise RuntimeError("NetSIO hub exited during startup")
        if TRANSPORT == "exmodem":
            # A fresh settings sector each run: first boot joins "Wi-Fi" at
            # 19200, as a configured modem would.
            (work / "exmodem-flash.bin").unlink(missing_ok=True)
            exmodem_log = (work / "exmodem.log").open("wb")
            exmodem_proc = subprocess.Popen(
                [str(EXMODEM_EXE), "--flash", str(work / "exmodem-flash.bin"),
                 "--deaf-secs", EXMODEM_DEAF, "-v"],
                stdout=exmodem_log,
                stderr=subprocess.STDOUT,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
            time.sleep(1.0)
            if exmodem_proc.poll() is not None:
                raise RuntimeError("exmodem-altirra exited during startup")
        proc = run_altirra_850.launch_isolated(command, run_altirra_850.ALTIRRA.parent)
        if TRANSPORT == "fujinet":
            fujinet_log = fujinet_log_path.open("wb")
            def start_fujinet():
                return subprocess.Popen(
                    [str(FUJINET), "-c", str(fujinet_config), "-s", str(FUJINET_SD)],
                    cwd=FUJINET.parent,
                    stdout=fujinet_log,
                    stderr=subprocess.STDOUT,
                    creationflags=subprocess.CREATE_NO_WINDOW,
                )

            fujinet_proc = start_fujinet()
            # Connecting on NHAND's first network STATUS can queue RING while
            # REMMS is still clearing its startup state.  Wait for the first
            # confirmed idle listener poll, then introduce the caller.
            fujinet_proc = wait_for_log(
                fujinet_log_path,
                b"sio_status_channel() - BW: 0 C: 0",
                fujinet_proc,
                240.0,
                restart=start_fujinet,
            )
            deadline = time.monotonic() + 240.0
            last_error: OSError | None = None
            while True:
                if fujinet_proc.poll() is not None:
                    fujinet_proc = start_fujinet()
                try:
                    sock = socket.create_connection(("127.0.0.1", PORT), timeout=3.0)
                    break
                except OSError as exc:
                    last_error = exc
                if time.monotonic() >= deadline:
                    raise TimeoutError(
                        f"port {PORT} did not accept a connection: {last_error}"
                    )
                time.sleep(0.5)
        else:
            sock = connect(timeout=240.0)
        ready_deadline = time.monotonic() + CALL_READY_TIMEOUT
        while True:
            candidate = Wire(sock)
            try:
                # NHAND's inbound listener is single-shot.  Keep the first
                # accepted connection while the BBS finishes booting; closing
                # it merely because the prompt took 30 seconds leaves no
                # listener for a reconnect.
                candidate.expect(
                    b"HIT <RETURN>",
                    max(1.0, ready_deadline - time.monotonic()),
                )
                wire = candidate
                break
            except ConnectionError:
                sock.close()
                if time.monotonic() >= ready_deadline:
                    raise
                sock = connect(timeout=ready_deadline - time.monotonic())
        with sock:
            # Real terminals may send negotiation bytes, escape sequences, or
            # an accidental key before RETURN.  Terminal detection must ignore
            # them without repainting and flooding the caller's screen.
            # SyncTERM's telnet opening includes IAC DO ($FD), which once
            # dropped the caller back to WFC without a hangup.
            wire.sock.sendall(
                b"\xff\xfd\x03\xff\xfb\x18\xff\xfb\x1f\xff\xfd\x01"
                b"\xff\xfb\x00\xff\xfd\x00"
            )
            wire.sock.sendall(b"xyz")
            wire.send_line("")
            wire.expect(b"Do you require Line Feeds", 30.0)
            prompt_count = wire.data.upper().count(b"HIT <RETURN>")
            if prompt_count != 1:
                failures.append(
                    f"terminal detection printed HIT <RETURN> {prompt_count} times"
                )
            wire.send_line("N")
            wire.expect(b"Or NEW to register >", 30.0)
            # NEW at the handle prompt registers: it asks for the handle.
            wire.send_line("new")
            wire.expect(b"Choose a handle >", 45.0)
            wire.send_line(CALLER_NAME)
            wire.expect(b"First and Last Name >", 45.0)
            wire.send_line("TEST CALLER")
            wire.expect(b"From City,State >", 45.0)
            wire.send_line("CHI")
            wire.expect(b"CORRECT", 45.0)
            wire.send_line("Y")
            wire.expect(b"Choose a 4-12 character password >", 45.0)
            wire.send_line("T123")
            wire.expect(b"Type it again >", 45.0)
            wire.send_line("T123")
            # Registration writes USERS.DAT, saves the caller, prints the
            # bulletin and new-user text, and loads MAINBBS. Over emulated FujiNet every
            # output byte is its own SIO command (1-2 frames each), so this
            # step measured 55-60 s; 60 s failed intermittently.
            # NEWU is 23 lines: the pager stops at --More-- after 22.
            more_start = len(wire.data)
            wire.expect(b"--More--", 120.0, more_start)
            wire.send_line("")
            wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 120.0)
            # HELP is 61 lines.  C at --More-- shows the rest without
            # stopping again; X at --More-- quits at once.
            help_start = len(wire.data)
            wire.send_line("H")
            wire.expect(b"--More--", 60.0, help_start)
            time.sleep(0.5)
            wire.sock.sendall(b"C")
            wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 120.0, help_start)
            if wire.data[help_start:].count(b"--More--") != 1:
                failures.append("pager stopped again after C (nonstop)")
            help_start = len(wire.data)
            wire.send_line("H")
            wire.expect(b"--More--", 60.0, help_start)
            time.sleep(0.5)
            wire.sock.sendall(b"X")
            wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 60.0, help_start)
            if b"Interrupted" not in wire.data[help_start:]:
                failures.append("X at --More-- did not stop the text file")
            if b"Welcome to this Mutineer-eX board." not in wire.data:
                failures.append("WELC text was not shown during login")
            if b"SYSTEM BULLETIN" not in wire.data:
                failures.append("BULL text was not shown after authentication")
            if b"The SysOp approves higher access." not in wire.data:
                failures.append("NEWU text was truncated before its final line")
            toggle_start = len(wire.data)
            wire.send_line("L")
            wire.expect(b"LINE-FEED ON\r\n", 30.0, toggle_start)
            wire.expect(
                b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 30.0, toggle_start
            )
            menu_start = len(wire.data)
            wire.send_line("?")
            wire.expect(b"CTRL<X>=QUIT.\r\n", 30.0, menu_start)
            wire.expect(b"MAIN MENU", 30.0, menu_start)
            # CTRL-S must be owned by the raw resident pager, not discarded
            # by translated command input or echoed back as terminal XOFF.
            # The next ordinary key resumes and is consumed by the pager.
            pause_deadline = time.monotonic() + 1.0
            wire.sock.sendall(b"\x13")
            time.sleep(max(0.0, pause_deadline - time.monotonic()))
            halt_execution(proc)
            locator = read_memory(proc, 0x3EB0, 16)
            session = locator[12] | locator[13] << 8
            pager_state = read_memory(proc, session + 134, 1)[0]
            # Known-good images of the low resident area (R: drivers below
            # REMMS) and the page-3/4 buffer REMMS lends R:, diffed on failure.
            low_snapshot = (read_memory(proc, 0x0300, 0x0200),
                            read_memory(proc, 0x1000, 0x0E00))
            send_debugger_command(proc, "g")
            if pager_state != 3:
                raise RuntimeError(
                    f"CTRL-S did not enter REMMS PAUSED state (state={pager_state})"
                )
            wire.sock.sendall(b"R")
            wire.expect(b"[?] This Menu\r\n", 60.0, menu_start)
            wire.expect(
                b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 60.0, menu_start
            )
            menu_body = wire.data[menu_start:]
            if menu_body.upper().count(b"MAIN MENU") != 1:
                failures.append("main-menu text was emitted more than once")
            wire.send_line("M")
            wire.expect(b"Loading MESSAGE module...", 45.0)
            wire.expect(b"MESSAGE >", 120.0)
            jump_start = len(wire.data)
            wire.send_line("J")
            wire.expect(b"Base A-Z, RETURN=keep >", 45.0, jump_start)
            wire.send_line("")
            wire.expect(b"MESSAGE >", 45.0, jump_start)
            exit_start = len(wire.data)
            wire.send_line("X")
            wire.expect(b"Loading MAINBBS module...", 45.0, exit_start)
            wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 60.0, exit_start)
            mail_start = len(wire.data)
            wire.send_line("E")
            wire.expect(b"Loading E-MAIL module...", 45.0, mail_start)
            wire.expect(b"NO E-MAIL", 120.0, mail_start)
            wire.expect(b"E-MAIL: (L)IST (R)EAD (S)END (D)ELETE (X)EXIT >", 30.0, mail_start)
            wire.send_line("S")
            wire.expect(b"SEND TO USER >", 30.0)
            wire.send_line(CALLER_NAME)
            wire.expect(b"SUBJECT >", 30.0)
            wire.send_line("SELF TEST")
            wire.expect(b"ENTER TEXT, BLANK LINE ENDS", 30.0)
            wire.send_line("PRIVATE MAIL BODY")
            wire.send_line("")
            wire.expect(b"SEND THIS E-MAIL", 30.0)
            wire.send_line("Y")
            wire.expect(b"E-MAIL SENT AS #1", 45.0)
            list_start = len(wire.data)
            wire.send_line("L")
            wire.expect(b"+0001 FROM:" + CALLER_NAME.encode("ascii"), 45.0,
                        list_start)
            wire.expect(b"1 MESSAGE(S), 1 UNREAD", 45.0, list_start)
            wire.expect(b"E-MAIL: (L)IST (R)EAD (S)END (D)ELETE (X)EXIT >",
                        45.0, list_start)
            read_start = len(wire.data)
            wire.send_line("R")
            wire.expect(b"READ E-MAIL # >", 30.0, read_start)
            wire.send_line("1")
            wire.expect(b"PRIVATE MAIL BODY", 45.0, read_start)
            wire.expect(b"E-MAIL: (L)IST (R)EAD (S)END (D)ELETE (X)EXIT >",
                        45.0, read_start)
            delete_start = len(wire.data)
            wire.send_line("D")
            wire.expect(b"DELETE E-MAIL # >", 30.0, delete_start)
            wire.send_line("1")
            wire.expect(b"DELETE E-MAIL 1", 30.0, delete_start)
            wire.send_line("Y")
            wire.expect(b"E-MAIL DELETED", 45.0, delete_start)
            empty_start = len(wire.data)
            wire.send_line("L")
            wire.expect(b"NO E-MAIL", 45.0, empty_start)
            wire.expect(b"E-MAIL: (L)IST (R)EAD (S)END (D)ELETE (X)EXIT >",
                        45.0, empty_start)
            mail_exit_start = len(wire.data)
            wire.send_line("X")
            wire.expect(b"Loading MAINBBS module...", 45.0,
                        mail_exit_start)
            wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 60.0,
                        mail_exit_start)
            # Binary transfers through the native XMODEM overlays. On the 850
            # and R-Verter they release R: around disk access and rebuild it
            # before modem I/O; a lost stream stalls or corrupts them.
            files_start = len(wire.data)
            wire.send_line("F")
            wire.expect(b"FILE >", 120.0, files_start)
            received = xmodem_download(wire, DOWNLOAD_NAME)
            check_transfer(failures, "download", received, DOWNLOAD_DATA)
            grant_file_moderator(proc)
            upload_start = len(wire.data)
            wire.send_line("U")
            wire.expect(b"File NAME.CTL >", 30.0, upload_start)
            wire.send_line(UPLOAD_NAME)
            wire.expect(b"(T)EXT >", 30.0, upload_start)
            time.sleep(0.8)
            wire.sock.sendall(b"X")
            wire.expect(b"READY TO RECEIVE XMODEM-CRC", 60.0, upload_start)
            if DROP_IN_UPLOAD:
                # The caller never starts sending and drops the line while
                # the XMODEM receiver waits (RECALL then calls again).
                wire.expect(b"TO ABORT\r\n", 15.0, upload_start)
                wire.expect(b"C", 30.0, wire.data.rfind(b"TO ABORT\r\n") + 10)
            else:
                marker = wire.data.lower().rfind(b"xmodem-crc")
                if not send_xmodem(wire, marker + len(b"xmodem-crc"), UPLOAD_DATA):
                    failures.append("upload offered XMODEM-CRC but requested checksum")
                describe_start = len(wire.data)
                wire.expect(b"DESCRIPTION (70 CHARACTERS) >", 60.0, describe_start)
                wire.send_line("HARNESS UPLOAD")
                wire.expect(b"FILE >", 60.0, describe_start)
                received = xmodem_download(wire, UPLOAD_NAME)
                check_transfer(failures, "upload round trip", received, UPLOAD_DATA)
                after_transfers = len(wire.data)
                wire.send_line("X")
                wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 120.0,
                            after_transfers)
            if b"\x00" in wire.data:
                failures.append("remote transcript contained NUL bytes")
            # $4F $40 is an SIO poll command frame (device $4F, command $40):
            # SIO traffic leaking through the modem while MOTOR is raised.
            if b"\x4f\x40\x4f" in wire.data:
                failures.append("SIO poll frames reached the caller")
            if wire.data.startswith(b"ATA"):
                failures.append("the BBS's ATA reached the caller (modem had already answered)")
            if LOGOFF and not DROP_IN_UPLOAD:
                logoff_start = len(wire.data)
                wire.send_line("G")
                wire.expect(b"<Y/N>", 30.0, logoff_start)
                wire.send_line("N")
                try:
                    wire.expect(b"\x00never\x00", 90.0, logoff_start)
                    failures.append("unexpected marker after logoff")
                except ConnectionError:
                    pass   # the BBS hung up
                except TimeoutError:
                    failures.append("BBS did not hang up after G (Goodbye)")
                if b"AT\r" in wire.data[logoff_start:]:
                    failures.append("modem commands reached the caller after logoff: "
                                    + repr(bytes(wire.data[logoff_start:])[-120:]))
        if RECALL:
            # The caller drops the line without logging off. The BBS must see
            # carrier loss, return to wait-for-call with the modem still
            # online to REMMS, and answer the next call.
            # A modem that is not ready refuses the call; dial again.
            time.sleep(20.0)
            recall_deadline = time.monotonic() + CALL_READY_TIMEOUT
            while True:
                sock = connect(timeout=max(1.0, recall_deadline - time.monotonic()))
                second = Wire(sock)
                try:
                    with sock:
                        second.expect(b"HIT <RETURN>",
                                      max(1.0, recall_deadline - time.monotonic()))
                    break
                except ConnectionError:
                    if time.monotonic() >= recall_deadline:
                        raise
                    time.sleep(1.0)
                finally:
                    wire.data.extend(b"\r\n--- second call ---\r\n" + second.data)
        if CHECK_WFC_SCREEN or WFC_SHOT:
            # The caller is gone; give WFCLOAD and WFC time to come back.
            time.sleep(30.0)
            if WFC_SHOT:
                import altirra_frame  # noqa: E402
                print("WFC frame: %s" % altirra_frame.save_frame(proc, Path(WFC_SHOT)))
            if CHECK_WFC_SCREEN:
                halt_execution(proc)
                colors = read_memory(proc, 0x02C5, 4)
                savmsc = int.from_bytes(read_memory(proc, 0x0058, 2), "little")
                cells = read_memory(proc, savmsc, 42)
                corner = cells[:2]
                # COLOR1 luminance 14 on COLOR2 0, border 0; the top row starts
                # with the ATASCII corner and bar ({11}{12}, screen $51 $52)
                # and the title band (row 1) is inverse.
                if (colors[0] & 0x0F != 0x0E or colors[1] != 0 or colors[3] != 0
                        or corner != bytes((0x51, 0x52))
                        or not cells[41] & 0x80):
                    failures.append(
                        "WFC dashboard is not white on black in its ATASCII "
                        "frame: COLOR1-4 " + colors.hex(" ")
                        + ", top-left cells " + corner.hex(" "))
                send_debugger_command(proc, "g")
    except Exception as exc:
        failures.append(f"{type(exc).__name__}: {exc}")
        if proc is not None:
            try:
                halt_execution(proc)
                _, screen = read_screen(proc)
                screen_text = "\n".join(
                    screen_to_text(screen[offset:offset + 40])
                    for offset in range(0, len(screen), 40)
                ).strip()
                failures.append("console at failure: " + " | ".join(
                    line.rstrip() for line in screen_text.splitlines()
                    if line.strip()
                ))
                hatabs = read_memory(proc, 0x031A, 36)
                devices = []
                for offset in range(0, len(hatabs), 3):
                    if hatabs[offset]:
                        address = hatabs[offset + 1] | hatabs[offset + 2] << 8
                        devices.append(f"{chr(hatabs[offset])}:${address:04X}")
                failures.append("HATABS at failure: " + ", ".join(devices))
                if low_snapshot is not None:
                    changed = []
                    for base, before in ((0x0300, low_snapshot[0]),
                                         (0x1000, low_snapshot[1])):
                        after = read_memory(proc, base, len(before))
                        run = None
                        for i, (x, y) in enumerate(zip(before, after)):
                            if x != y and run is None:
                                run = i
                            elif x == y and run is not None:
                                changed.append(f"${base + run:04X}-${base + i - 1:04X}")
                                run = None
                        if run is not None:
                            changed.append(f"${base + run:04X}-${base + len(before) - 1:04X}")
                    failures.append("low memory changed since main menu: "
                                    + (", ".join(changed[:60]) or "none"))
                # Where the CPU is, plus a short trail of stack bytes (return
                # addresses) to place it in REMMS, a handler, or BASIC.
                mark = len(proc.debugger_text())
                send_debugger_command(proc, "r")
                time.sleep(0.3)
                regs = [line.strip() for line in proc.debugger_text()[mark:].splitlines()
                        if "A=" in line and "S=" in line]
                if regs:
                    sp = int(regs[-1].split("S=")[1][:2], 16)
                    stack = read_memory(proc, 0x0100 + sp + 1, min(24, 0xFF - sp))
                    failures.append(f"CPU at failure: {regs[-1]} stack={stack.hex(' ')}")
                locator = read_memory(proc, 0x3EB0, 16)
                public = locator[10] | locator[11] << 8
                session = locator[12] | locator[13] << 8
                public_state = read_memory(proc, public, 12)
                session_state = read_memory(proc, session, 352)
                basic_top = int.from_bytes(read_memory(proc, 0x009C, 2), "little")
                memlo = int.from_bytes(read_memory(proc, 0x02E7, 2), "little")
                memtop = int.from_bytes(read_memory(proc, 0x02E5, 2), "little")
                failures.append(
                    "REMMS at failure: "
                    f"public={public_state.hex(' ')}; "
                    f"app={session_state[102]} "
                    f"online={session_state[87]} "
                    f"physical={session_state[139]} "
                    f"connection={session_state[140]} "
                    f"event={session_state[141]}/{session_state[142]} "
                    f"cio={session_state[143]} "
                    f"wfc={session_state[154]} "
                    f"profile={session_state[157]} "
                    f"rings={session_state[160]}/{session_state[159]} "
                    f"stage={session_state[339]} "
                    f"run={session_state[348]}->{session_state[349]} "
                    f"run_status={session_state[347]} "
                    f"stage_detail={session_state[351]} "
                    f"BASIC_TOP=${basic_top:04X} MEMLO=${memlo:04X} "
                    f"MEMTOP=${memtop:04X}"
                )
                # If a module handoff stalls, retain the source module's
                # resolved RUN pathname and exBASIC I/O status.  String
                # variables contain a pointer to their length-prefixed value.
                current_app = session_state[102]
                source_module = {
                    1: "WFC", 2: "LOGIN", 3: "MAINBBS", 4: "MESSAGE",
                    14: "MSGOPS", 15: "MBASE",
                }.get(current_app)
                if source_module:
                    filename_var = module_label(source_module, "eb_str_FILENAME")
                    filename_ref = read_memory(proc, filename_var, 2)
                    filename_ptr = filename_ref[0] | filename_ref[1] << 8
                    filename_value = read_memory(proc, filename_ptr, 80)
                    ioerror_addr = module_label(source_module, "IOERROR")
                    ioerror = read_memory(proc, ioerror_addr, 1)[0]
                    failures.append(
                        f"handoff at failure: source={source_module} "
                        f"filename@${filename_ptr:04X}={filename_value.hex(' ')} "
                        f"IOERROR={ioerror}"
                    )
                # XFR1 control block (session+163): magic, version, direction,
                # protocol, flags, state, error class/detail/DOS, then path.
                xfr = read_memory(proc, session + 163, 30)
                overlay = read_memory(proc, 0x8900, 16)
                labels = {}
                # Header byte 6 is the overlay direction: 1 send, 2 receive.
                receiving = overlay[:4] == b"MXP1" and overlay[6] == 2
                lab = ROOT / "build" / ("XMRECV.lab" if receiving else "XMSEND.lab")
                if lab.exists():
                    for line in lab.read_text(encoding="ascii").splitlines():
                        parts = line.split()
                        if len(parts) == 3:
                            labels[parts[2]] = int(parts[1], 16)
                opened = b""
                if "DISK_PATH" in labels:
                    opened = read_memory(proc, labels["DISK_PATH"], 66)
                # +100 FIFO head, +111 R: caps, +112 raw_ready,
                # +113 input_paused, +114 FIFO tail, +115 FIFO count.
                failures.append(
                    f"XFR at failure: {xfr.hex(' ')}; "
                    f"overlay header={overlay.hex(' ')}; "
                    f"{lab.stem} disk_path={opened.rstrip(bytes(1))!r}; "
                    f"session+100..115={session_state[100:116].hex(' ')}"
                )
                if receiving and "PACKET_BUFFER" in labels:
                    state = {name: read_memory(proc, labels[name], 1)[0]
                             for name in ("BLOCK_NO", "PACKET_BLOCK", "RETRY_COUNT",
                                          "USE_CRC", "RECV_CRC_HI", "RECV_CRC_LO",
                                          "CRC_HI", "CRC_LO") if name in labels}
                    packet = read_memory(proc, labels["PACKET_BUFFER"], 32)
                    failures.append(
                        f"XMRECV state={state}; packet[0:32]={packet.hex(' ')}; "
                        f"sent[0:32]={UPLOAD_DATA[:32].hex(' ')}"
                    )
                if os.environ.get("MUTINEER_SERIAL_DIAG") == "1":
                    # Serial receive path: vectors, IRQ shadow, SKCTL shadow,
                    # the REMMS concurrent buffer, and Altirra's POKEY view.
                    vectors = read_memory(proc, 0x020A, 6)
                    shadows = read_memory(proc, 0x0010, 1) + read_memory(proc, 0x0232, 1)
                    concurrent = read_memory(proc, 0x03FD, 16)
                    mark = len(proc.debugger_text())
                    send_debugger_command(proc, ".pokey")
                    send_debugger_command(proc, ".pia")
                    send_debugger_command(proc, "r")
                    time.sleep(0.5)
                    failures.append(
                        f"SERIAL DIAG vectors={vectors.hex(' ')} "
                        f"POKMSK/SSKCTL={shadows.hex(' ')} "
                        f"buffer={concurrent.hex(' ')} | "
                        + " | ".join(proc.debugger_text()[mark:].splitlines()[-30:])
                    )

                    # Is the overlay's 10 s wait counting down, and is the
                    # backend receiving? Sample, run 2 s, sample again.
                    def probe() -> str:
                        parts = [f"jiffy={read_memory(proc, 0x14, 1).hex()}"]
                        if "WAIT_LO" in labels:
                            parts.append("wait=" + read_memory(
                                proc, labels["WAIT_LO"], 2).hex(' '))
                        if TRANSPORT == "rverter":
                            # RVRFULL relocated at $1002: mode, concurrent,
                            # io_on, capacity, head, tail, count, overflow.
                            parts.append("rvr=" + read_memory(proc, 0x1014, 8).hex(' '))
                        parts.append("session+111..115=" + read_memory(
                            proc, session + 111, 5).hex(' '))
                        for name, size in (("BLOCK_NO", 2), ("RETRY_COUNT", 1),
                                           ("USE_CRC", 1), ("BYTE_COUNT0", 4),
                                           ("XFER_SUSPENDED", 1)):
                            if name in labels:
                                parts.append(f"{name.lower()}=" + read_memory(
                                    proc, labels[name], size).hex(' '))
                        mark = len(proc.debugger_text())
                        send_debugger_command(proc, "r")
                        time.sleep(0.3)
                        regs = [line for line in proc.debugger_text()[mark:].splitlines()
                                if "A=" in line]
                        if regs:
                            parts.append("cpu=" + regs[-1].strip())
                        return " ".join(parts)
                    first = probe()
                    send_debugger_command(proc, "g")
                    time.sleep(2.0)
                    halt_execution(proc)
                    failures.append(f"TIMER DIAG before: {first} | after: {probe()}")
            except Exception as debug_exc:
                failures.append(f"could not read failure console: {debug_exc}")
    finally:
        if wire is not None:
            transcript.write_bytes(wire.data)
        if proc is not None:
            try:
                stop_process_tree(proc)
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    try:
                        proc.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait(timeout=5)
        if fujinet_proc is not None:
            fujinet_proc.terminate()
            try:
                fujinet_proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                fujinet_proc.kill()
        if exmodem_proc is not None:
            exmodem_proc.terminate()
            try:
                exmodem_proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                exmodem_proc.kill()
        if exmodem_log is not None:
            exmodem_log.close()
        if hub_proc is not None:
            hub_proc.terminate()
            try:
                hub_proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                hub_proc.kill()
        if fujinet_log is not None:
            fujinet_log.close()
        if hub_log is not None:
            hub_log.close()
        if saved_ini is None:
            global_ini.unlink(missing_ok=True)
        else:
            global_ini.write_bytes(saved_ini)
    label = IMAGE_PLATFORM.upper() + " " + DRIVER_NAME + " TELNET"
    print(label + ": " + ("FAIL" if failures else "PASS"))
    if wire is not None:
        print(f"{label}: received {len(wire.data)} bytes; NUL={b'\x00' in wire.data}")
    for failure in failures:
        print(label + ": " + failure)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
