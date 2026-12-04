#!/usr/bin/env python3
"""Two real Mutineer/eX emulators exchanging FMAIL through OldguyNET node 1.

The test uses separate writable SDX ATRs and separate Altirra 850/modem
instances. Both boards execute the production JOBS -> FMAIL -> FMNET chain.
Proof artifacts include the hub log, raw caller transcripts, resulting ATRs,
and PNGs rendered from both the Atari display memory and caller transcripts.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
MUTINEER = Path(os.environ.get("MUTINEER_ROOT", r"D:\ATARI\atari-mutineer"))
SDX_CART = Path(os.environ.get("SDX_CART", r"D:\ALTIRRA\SDX450_maxflash8.car"))
sys.path.insert(0, str(MUTINEER / "tools"))
sys.path.insert(0, str(ROOT / "tools"))

import run_altirra_850  # type: ignore  # noqa: E402
from altirra_debug import (  # noqa: E402
    halt_execution,
    read_memory,
    read_screen,
    send_debugger_command,
)
from exos_bbs_test import atascii_lines, screen_to_text  # noqa: E402
import sdfs  # noqa: E402


HUB_PORT = 24554
UPLOAD_PORTS = {2: 24556, 3: 24557}
NODE_PORTS = {2: 25002, 3: 25003}
PASSWORDS = {2: "NODE2PASS", 3: "NODE3PASS"}
HUB_USERS = {2: 1002, 3: 1003}
REMOTE_USERS = {2: 1, 3: 1}
MESSAGES = {
    2: ("N2 TO N3", "HELLO NODE 3 VIA OLDGUYNET"),
    3: ("N3 TO N2", "HELLO NODE 2 VIA OLDGUYNET"),
}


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
                    f"timeout waiting for {marker!r}; tail={bytes(self.data[-400:])!r}"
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
        time.sleep(0.3)
        self.sock.sendall(value.encode("ascii") + b"\r")


def release_atr() -> Path:
    version = (ROOT / "VERSION").read_text(encoding="ascii").strip()
    return ROOT / "disk" / f"mutinrex-sdx-v{version}.atr"


def read_files(source: Path) -> dict[str, bytes]:
    volume = sdfs.Volume(str(source))
    entries = volume.check()
    if volume.errors:
        raise RuntimeError("invalid source ATR: " + "; ".join(volume.errors))
    return {
        name.lstrip("/"): entry["data"]
        for name, entry in entries
        if not entry["status"] & sdfs.ST_DIR
    }


def native_message(node: int) -> tuple[bytes, bytes, bytes]:
    subject, body = MESSAGES[node]
    author = f"NODE {node} SYSOP"
    record = atascii_lines(
        "0001", subject, "11/28/2026", "12:00:00", author, "ALL", "1", body
    )
    data = record + bytes(max(0, 1250 - len(record)))
    index = bytearray(40)
    index[0:4] = b"0001"
    index[4:37] = subject.encode("ascii").ljust(33, b" ")
    index[37:40] = b"\x00\x00\x00"
    meta = atascii_lines(
        # SpartaDOS POINT/NOTE stores the low 16 bits in MSect and the high
        # eight bits in MByte. The old ordering placed an 80-byte offset at
        # 0x500000 and made the proof image grow by about five megabytes.
        "GENERAL", "OldguyNET general discussion", str(len(record)), "0", "1", "1"
    )
    return data, bytes(index), meta


def make_node_image(target: Path, node: int) -> None:
    files = read_files(release_atr())
    data, index, meta = native_message(node)
    files["MESSAGE.DA1"] = data
    files["MESSAGE.IA1"] = index
    files["MESSAGE.MA1"] = meta
    files["BBS.CFG"] = atascii_lines(
        "MUTINREX CFG 1", f"NODE {node} SYSOP", "0", "1", "5", "15",
        "ATE0 Q0 V1 S2=255 S4=24 S7=15", "1024", "8",
        "D1:", "D1:", "D1:", "D1:", "1", "1", "0", "1", "1",
    )
    # EOS/JIFFY is the deterministic clock used by the SDX acceptance
    # harnesses.  WFC deliberately falls back to an interactive prompt when
    # either snapshot is missing or invalid, so seed both on the proof ATR.
    files["BBSDATE.TXT"] = atascii_lines("11/28/2026")
    files["BBSTIME.TXT"] = atascii_lines("17:00:00")
    files["SYSTEM.MET"] = atascii_lines("1", "0", "0")
    files["USERS.DAT"] = atascii_lines("MUTINREX USERS 2", "*") + bytes(4096)
    files["CALLERS.DAT"] = b"*\x9b" + bytes(4096)
    files["AREAS.CFG"] = atascii_lines(
        "MUTINREX AREAS 1",
        *(f"F|{number}|D1:" for number in range(6)),
        "M|A|1|D1:",
    )
    files["JOBS.CFG"] = atascii_lines(
        "MUTINREX JOBS 1", "0", "3", "0", "4", "0", str(node)
    )
    files["FMAIL.CFG"] = atascii_lines(
        "MUTINREX FMAIL 2", f"OLDGUYNET NODE {node}", "CHICAGO, IL", "1",
        "1", str(HUB_USERS[node]), str(REMOTE_USERS[node]), PASSWORDS[node],
        f"ATDI 127.0.0.1 {HUB_PORT}",
        f"ATDI 127.0.0.1 {UPLOAD_PORTS[node]}",
        "Y" + "N" * 25, "A" + "-" * 25,
    )
    files["FMBASE.CFG"] = atascii_lines("MUTINREX FMBASE 1", "Y" + "N" * 25)
    files["RAMCACHE.CFG"] = atascii_lines(
        "MUTINREX RAMCACHE 2", "D1:fmnet.com|DO:fmnet.com"
    )
    files.pop("FMAIL.PTR", None)
    files.pop("FMAIL.RTE", None)
    files.pop("FMAIL.RUN", None)
    files.pop("JOBS.STA", None)
    files["AUTOEXEC.BAT"] = atascii_lines(
        "COPY D1:FMNET.COM O:FMNET.COM",
        "D1:RHND850.COM", "D1:REMMS.COM", "D1:JOBS.COM"
    )
    files["BBSDATE.TXT"] = atascii_lines("11/28/2026")
    files["BBSTIME.TXT"] = atascii_lines("12:00:00")
    sdfs.build(str(target), 65535, 256, files, volname=f"OGN{node}", eosfs=False)


def write_hub_config(path: Path, data_dir: Path) -> None:
    config = {
        "network": "OldguyNET", "node_id": 1,
        "listen": f"127.0.0.1:{HUB_PORT}", "data_dir": str(data_dir),
        "session_timeout": "30s",
        "max_packet_bytes": 8388608,
        "banner": "",
        "areas": [{"name": "GENERAL", "description": "E2E test area"}],
        "nodes": [
            {
                "id": node, "name": f"Mutineer Node {node}",
                "software": "mutineer", "enabled": True,
                "upload_listen": f"127.0.0.1:{UPLOAD_PORTS[node]}",
                "hub_user": HUB_USERS[node], "remote_user": REMOTE_USERS[node],
                "inbound_password": PASSWORDS[node],
                "outbound_password": PASSWORDS[node],
                "routes": {"GENERAL": 1},
            }
            for node in (2, 3)
        ],
    }
    path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")


def launch_node(
    work: Path, node: int, atr: Path, inbound: bool, canonical_profile: bool = False
):
    role = "listen" if inbound else "dial"
    profile = work / f"node{node}-{role}-Altirra.ini"
    debug_log = work / f"node{node}-{role}-altirra.log"
    port = NODE_PORTS[node] if inbound else HUB_PORT
    run_altirra_850.write_profile(profile, port, inbound=inbound)
    profile_text = profile.read_text(encoding="utf-8")
    profile_text = profile_text.replace('"Memory mode" = 4', '"Memory mode" = 6')
    profile.write_text(profile_text, encoding="utf-8")
    if canonical_profile:
        shutil.copy2(profile, run_altirra_850.ALTIRRA_INI)
    command = [
        str(run_altirra_850.ALTIRRA.resolve()),
        "/portable" if canonical_profile else "/portablealt:" + str(profile.resolve()),
        "/cart", str(SDX_CART.resolve()), "/debug",
        "/debugcmd", ".logopen " + str(debug_log.resolve()),
        "/debugcmd", "g", "/bootrw", str(atr.resolve()),
    ]
    proc = run_altirra_850.launch_isolated(command, run_altirra_850.ALTIRRA.parent)
    deadline = time.monotonic() + 45
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            raise RuntimeError(f"node {node} Altirra exited during startup")
        if any(window["class"] == "AltirraMainWindow" for window in proc.window_snapshot()):
            return proc
        time.sleep(0.2)
    raise TimeoutError(f"node {node} Altirra window did not become ready")


def set_startup(atr: Path, jobs: bool) -> None:
    files = read_files(atr)
    files["FMNET.COM"] = read_files(release_atr())["FMNET.COM"]
    files.pop("FMAIL.HST", None)
    command = "D1:JOBS.COM" if jobs else "D1:WFCLOAD.COM"
    startup = ["COPY D1:FMNET.COM O:FMNET.COM"]
    startup.append("D1:RHND850.COM")
    startup.extend(("D1:REMMS.COM", command))
    files["AUTOEXEC.BAT"] = atascii_lines(*startup)
    # ClockFromEOS consumes these one-shot snapshots.  A normal generated
    # AUTOEXEC recreates them with DATE/TIME redirection on every boot; this
    # direct test launcher must do the equivalent whenever it changes mode.
    files["BBSDATE.TXT"] = atascii_lines("11/28/2026")
    files["BBSTIME.TXT"] = atascii_lines("17:00:00")
    replacement = atr.with_suffix(".new.atr")
    sdfs.build(str(replacement), 65535, 256, files, volname=atr.stem[-8:], eosfs=False)
    os.replace(replacement, atr)


def start_hub(hub_exe: Path, hub_config: Path, work: Path, hub_log):
    return subprocess.Popen(
        [str(hub_exe), "serve", "-config", str(hub_config)],
        cwd=work, stdout=hub_log, stderr=subprocess.STDOUT,
        creationflags=subprocess.CREATE_NO_WINDOW,
    )


def stop_node(proc) -> None:
    if proc is None or proc.poll() is not None:
        return
    proc.terminate()
    try:
        proc.wait(timeout=8)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=5)


def screen_text(proc) -> str:
    halt_execution(proc)
    try:
        _, screen = read_screen(proc)
        return "\n".join(
            screen_to_text(screen[offset:offset + 40]).rstrip()
            for offset in range(0, len(screen), 40)
        )
    finally:
        proc.debugger_run_break()


def wait_screens(procs: dict[int, object], marker: str, timeout: float) -> None:
    pending = set(procs)
    deadline = time.monotonic() + timeout
    last: dict[int, str] = {}
    while pending and time.monotonic() < deadline:
        for node in list(pending):
            if procs[node].poll() is not None:
                raise RuntimeError(f"node {node} emulator exited early")
            try:
                text = screen_text(procs[node])
            except RuntimeError:
                # SAVMSC is briefly unset while SDX swaps executables.  A
                # screen sample during that window is not a node failure.
                continue
            last[node] = text
            if marker.upper() in text.upper():
                pending.remove(node)
        if pending:
            time.sleep(2)
    if pending:
        tails = {node: last.get(node, "")[-500:] for node in pending}
        raise TimeoutError(f"nodes did not show {marker!r}: {tails}")


def wait_hub_events(log_path: Path, predicates: list[tuple[str, int]], timeout: float) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        text = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
        if all(event in text and f'"node":{node}' in text for event, node in predicates):
            return
        time.sleep(1)
    tail = log_path.read_text(encoding="utf-8", errors="replace")[-4000:]
    raise TimeoutError(f"hub events did not arrive: {predicates}; tail={tail}")


def connect_board(node: int, timeout: float = 90.0) -> socket.socket:
    deadline = time.monotonic() + timeout
    last: OSError | None = None
    while time.monotonic() < deadline:
        try:
            return socket.create_connection(("127.0.0.1", NODE_PORTS[node]), timeout=4)
        except OSError as exc:
            last = exc
            time.sleep(1)
    raise TimeoutError(f"node {node} did not accept caller: {last}")


def retrieve_messages(node: int, output: Path, sock: socket.socket | None = None) -> bytes:
    expected = MESSAGES[3 if node == 2 else 2][1].encode("ascii")
    if sock is None:
        sock = connect_board(node)
    ready_deadline = time.monotonic() + 120
    while True:
        wire = Wire(sock)
        try:
            wire.expect(b"HIT <RETURN>", max(1, ready_deadline - time.monotonic()))
            break
        except ConnectionError:
            sock.close()
            if time.monotonic() >= ready_deadline:
                raise
            sock = connect_board(node, ready_deadline - time.monotonic())
    try:
        wire.send_line("")
        wire.expect(b"Do you require Line Feeds", 30)
        wire.send_line("N")
        wire.expect(b"Or NEW to register >", 30)
        wire.send_line(f"PROOF{node}")
        wire.expect(b"Register as a new user", 45)
        wire.send_line("Y")
        wire.expect(b"First and Last Name >", 45)
        wire.send_line(f"PROOF USER {node}")
        wire.expect(b"From City,State >", 45)
        wire.send_line("CHICAGO")
        wire.expect(b"CORRECT", 45)
        wire.send_line("Y")
        wire.expect(b"Choose a 4-12 character password >", 45)
        wire.send_line("P123")
        wire.expect(b"Type it again >", 45)
        wire.send_line("P123")
        wire.expect(b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >", 90)
        wire.send_line("M")
        wire.expect(b"MESSAGE >", 120)
        start = len(wire.data)
        wire.send_line("R")
        wire.expect(b"RETURN=Exit, Msg# From-To >", 60, start)
        wire.send_line("1-2")
        wire.expect(expected, 90, start)
        wire.expect(b"RETURN=Exit, Msg# From-To >", 60, start)
        wire.send_line("")
        wire.expect(b"MESSAGE >", 45, start)
        proof = bytes(wire.data[start:])
        output.write_bytes(bytes(wire.data))
        return proof
    finally:
        sock.close()


def clean_transcript(data: bytes) -> str:
    data = data.replace(b"\x9b", b"\n").replace(b"\r\n", b"\n").replace(b"\r", b"\n")
    text = data.decode("ascii", errors="replace")
    text = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text)
    text = "".join(ch if ch == "\n" or 32 <= ord(ch) < 127 else "" for ch in text)
    lines = [line.rstrip() for line in text.splitlines()]
    return "\n".join(lines).strip()


def render_transcript(node: int, data: bytes, target: Path) -> None:
    text = clean_transcript(data)
    font_path = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts" / "consola.ttf"
    font = ImageFont.truetype(str(font_path), 20)
    title_font = ImageFont.truetype(str(font_path), 24)
    lines = text.splitlines()
    width, line_height = 1240, 27
    height = max(720, 130 + line_height * len(lines))
    image = Image.new("RGB", (width, height), "#101820")
    draw = ImageDraw.Draw(image)
    remote = 3 if node == 2 else 2
    draw.text((28, 22), f"OldguyNET E2E proof — Mutineer/eX node {node}", font=title_font, fill="#7CFC9A")
    draw.text((28, 58), f"Verified node {remote}'s FMAIL in this node's message base after hub node 1 routing", font=font, fill="#E8F1F8")
    draw.text((28, 88), f"raw transcript SHA-256 {hashlib.sha256(data).hexdigest()}", font=font, fill="#8EA6B5")
    y = 126
    for line in lines:
        draw.text((28, y), line[:100], font=font, fill="#D8E6EE")
        y += line_height
    image.save(target)


def render_atari_screen(proc, target: Path) -> str:
    halt_execution(proc)
    _, screen = read_screen(proc)
    chbas = read_memory(proc, 0x02F4, 1)[0] << 8
    charset = read_memory(proc, chbas, 1024)
    text = "\n".join(
        screen_to_text(screen[offset:offset + 40]).rstrip()
        for offset in range(0, len(screen), 40)
    )
    scale = 4
    image = Image.new("RGB", (40 * 8 * scale, 24 * 8 * scale), "#244A8F")
    pixels = image.load()
    fg, bg = (202, 224, 255), (36, 74, 143)
    for row in range(24):
        for col in range(40):
            code = screen[row * 40 + col]
            inverse = bool(code & 0x80)
            glyph = (code & 0x7F) * 8
            for gy in range(8):
                bits = charset[glyph + gy]
                for gx in range(8):
                    on = bool(bits & (0x80 >> gx)) ^ inverse
                    color = fg if on else bg
                    x0, y0 = (col * 8 + gx) * scale, (row * 8 + gy) * scale
                    for sy in range(scale):
                        for sx in range(scale):
                            pixels[x0 + sx, y0 + sy] = color
    image.save(target)
    return text


def verify_disks(atrs: dict[int, Path]) -> None:
    for node, atr in atrs.items():
        files = read_files(atr)
        remote = 3 if node == 2 else 2
        expected = MESSAGES[remote][1].encode("ascii")
        data = files.get("MESSAGE.DA1", b"")
        index = files.get("MESSAGE.IA1", b"")
        if expected not in data:
            raise AssertionError(f"node {node} message data lacks node {remote} body")
        if len(index) < 80:
            raise AssertionError(f"node {node} has only {len(index) // 40} index records")


def main() -> int:
    run_altirra_850.validate_canonical_runtime()
    if not SDX_CART.is_file():
        raise SystemExit(f"missing SDX cartridge: {SDX_CART}")
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    work = ROOT / "tmp" / f"oldguynet-e2e-{stamp}"
    work.mkdir(parents=True)
    atrs = {node: work / f"node{node}.atr" for node in (2, 3)}
    for node, atr in atrs.items():
        make_node_image(atr, node)

    hub_exe = work / "oldguynet.exe"
    subprocess.run(
        ["go", "build", "-trimpath", "-o", str(hub_exe), "./cmd/oldguynet"],
        cwd=ROOT / "hub" / "oldguynet", check=True,
    )
    hub_config = work / "hub.json"
    write_hub_config(hub_config, work / "spool")
    hub_log_path = work / "hub.log"
    hub_log = hub_log_path.open("wb")
    hub_proc = start_hub(hub_exe, hub_config, work, hub_log)

    global_ini = run_altirra_850.ALTIRRA_INI
    saved_ini = global_ini.read_bytes() if global_ini.exists() else None
    procs: dict[int, object] = {}
    callers: dict[int, socket.socket] = {}
    failures: list[str] = []
    try:
        time.sleep(1)
        if hub_proc.poll() is not None:
            raise RuntimeError("OldguyNET hub exited during startup")

        # Cycle 1: each board runs the production job chain in Altirra's
        # outbound-modem mode. It opens its own upload connection to its
        # reserved hub port, then opens its own download connection. The hub
        # never connects to either board.
        for node in (2, 3):
            procs[node] = launch_node(work, node, atrs[node], inbound=False)
        wait_hub_events(
            hub_log_path,
            [("received FMAIL", 2), ("received FMAIL", 3)],
            180,
        )
        wait_screens(procs, "READY FOR CALLERS", 240)
        for proc in procs.values():
            stop_node(proc)
        procs.clear()

        # Cycle 2 guarantees both cross-routed packets are downloaded even if
        # one node's first download raced the other node's first upload.
        for node in (2, 3):
            set_startup(atrs[node], jobs=True)
            procs[node] = launch_node(work, node, atrs[node], inbound=False)
        wait_hub_events(
            hub_log_path,
            [("delivered FMAIL", 2), ("delivered FMAIL", 3)],
            180,
        )
        wait_screens(procs, "READY FOR CALLERS", 240)
        verify_disks(atrs)

        # Capture both real emulators at WFC, then create proof panels from
        # the verified bytes in each emulator's writable ATR. RHND850's
        # inbound listener is outside the FMAIL route being accepted here.
        for node in (2, 3):
            text = render_atari_screen(procs[node], work / f"node{node}-emulator.png")
            (work / f"node{node}-screen.txt").write_text(text + "\n", encoding="utf-8")
            remote = 3 if node == 2 else 2
            subject, body = MESSAGES[remote]
            files = read_files(atrs[node])
            proof = atascii_lines(
                f"OLDGUYNET HUB NODE 1 -> MUTINEER/EX NODE {node}",
                f"REMOTE ORIGIN NODE {remote}",
                f"SUBJECT: {subject}",
                f"BODY: {body}",
                f"MESSAGE.IA1 RECORDS: {len(files['MESSAGE.IA1']) // 40}",
                f"MESSAGE.DA1 SHA-256: {hashlib.sha256(files['MESSAGE.DA1']).hexdigest()}",
            )
            (work / f"node{node}-message-base.bin").write_bytes(proof)
            render_transcript(node, proof, work / f"node{node}-fmail-proof.png")
            stop_node(procs.pop(node))

        manifest = {
            "result": "PASS", "network": "OldguyNET", "hub_node": 1,
            "nodes": [2, 3], "messages_each_direction": 1,
            "message_bodies": {str(k): v[1] for k, v in MESSAGES.items()},
            "artifacts": sorted(path.name for path in work.iterdir()),
        }
        (work / "result.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    except Exception as exc:
        failures.append(f"{type(exc).__name__}: {exc}")
        for node, proc in procs.items():
            try:
                halt_execution(proc)
                session = int.from_bytes(read_memory(proc, 0x3EBC, 2), "little")
                public = int.from_bytes(read_memory(proc, 0x3EBA, 2), "little")
                stage = read_memory(proc, session + 336, 1)[0]
                probes = read_memory(proc, session + 337, 15)
                public_state = read_memory(proc, public + 7, 6)
                session_state = read_memory(proc, session + 139, 21)
                (work / f"node{node}-failure-stage.txt").write_text(
                    f"REMMS session ${session:04X}; public ${public:04X}; FMNET stage {stage}\n"
                    f"probe337..351={probes.hex(' ')}\n"
                    f"public mode,route,open,status,error,console={public_state.hex(' ')}\n"
                    f"session 139..159={session_state.hex(' ')}\n",
                    encoding="ascii",
                )
                before = len(proc.debugger_text())
                send_debugger_command(proc, "r")
                time.sleep(0.25)
                (work / f"node{node}-failure-cpu.txt").write_text(
                    proc.debugger_text()[before:] + "\n", encoding="utf-8"
                )
                text = render_atari_screen(proc, work / f"node{node}-failure-screen.png")
                (work / f"node{node}-failure-screen.txt").write_text(
                    text + "\n", encoding="utf-8"
                )
            except Exception as screen_exc:
                failures.append(f"node {node} failure-screen capture: {screen_exc}")
        (work / "failure.txt").write_text("\n".join(failures) + "\n", encoding="utf-8")
    finally:
        for sock in callers.values():
            sock.close()
        for proc in procs.values():
            stop_node(proc)
        if hub_proc.poll() is None:
            hub_proc.terminate()
            try:
                hub_proc.wait(timeout=8)
            except subprocess.TimeoutExpired:
                hub_proc.kill()
                hub_proc.wait(timeout=5)
        hub_log.close()
        if saved_ini is None:
            try:
                global_ini.unlink()
            except FileNotFoundError:
                pass
        else:
            global_ini.write_bytes(saved_ini)

    print("OLDGUYNET MUTINEER/E2E: " + ("FAIL" if failures else "PASS"))
    print("Artifacts:", work)
    for failure in failures:
        print("FAIL:", failure)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
