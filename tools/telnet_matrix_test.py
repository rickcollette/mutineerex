"""Telnet caller matrix: one boot, many hostile or unusual TCP callers.

Boots the SDX NHAND/FujiNet board once (same rig as sdx_telnet_test.py), then
places consecutive calls that each behave like a different client or failure:
port scans, drops at every stage, SyncTERM/PuTTY/NVT/ATASCII line endings,
telnet IAC traffic at login and mid-session, floods, control bytes in names,
bad passwords, an idle caller and a second simultaneous caller.

After every call the next caller must receive a clean HIT <RETURN>, and calls
that the board itself ends (logoff, bad password, idle) must have their TCP
connection closed by the board.  Run: python tools/telnet_matrix_test.py
Optional: --only name1,name2 to run a subset (the health calls always run).
"""
from __future__ import annotations

import argparse
import random
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sdx_telnet_test as base  # noqa: E402

run_altirra_850 = base.run_altirra_850
PROMPT = b"HIT <RETURN>"
MENU = b"A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >"
USER = "MATRIX"
PASSWORD = "M123"
IDLE_MINUTES = 1

SYNCTERM_OPEN = (b"\xff\xfd\x03\xff\xfb\x18\xff\xfb\x1f\xff\xfd\x01"
                 b"\xff\xfb\x00\xff\xfd\x00")
PUTTY_OPEN = (b"\xff\xfb\x1f\xff\xfb\x20\xff\xfb\x18\xff\xfb\x27"
              b"\xff\xfd\x01\xff\xfb\x03\xff\xfd\x03"
              # An unsolicited NAWS subnegotiation, 80x24.
              b"\xff\xfa\x1f\x00\x50\x00\x18\xff\xf0")


class Skip(Exception):
    pass


class Call:
    """One TCP caller with a transcript and line-ending policy."""

    def __init__(self, sock: socket.socket, eol: bytes = b"\r"):
        self.wire = base.Wire(sock)
        self.sock = sock
        self.eol = eol

    @property
    def data(self) -> bytearray:
        return self.wire.data

    def expect(self, marker: bytes, timeout: float = 45.0,
               start: int | None = None) -> None:
        self.wire.expect(marker, timeout, 0 if start is None else start)

    def mark(self) -> int:
        return len(self.wire.data)

    def raw(self, payload: bytes) -> None:
        self.sock.sendall(payload)

    def line(self, text: str | bytes = b"") -> None:
        if isinstance(text, str):
            text = text.encode("ascii")
        time.sleep(0.8)
        for byte in text:
            self.sock.sendall(bytes((byte,)))
            time.sleep(0.01)
        self.sock.sendall(self.eol)

    def expect_board_hangup(self, timeout: float) -> None:
        """The board, not the caller, must end this TCP session."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            self.sock.settimeout(min(2.0, max(0.1, deadline - time.monotonic())))
            try:
                chunk = self.sock.recv(4096)
            except socket.timeout:
                continue
            except OSError:
                return
            if not chunk:
                return
            self.wire.data.extend(chunk)
        raise AssertionError(
            f"board did not hang up within {timeout:.0f}s; last output "
            f"{bytes(self.data[-200:])!r}"
        )

    def close(self) -> None:
        try:
            self.sock.close()
        except OSError:
            pass


def dial(eol: bytes = b"\r", timeout: float = 240.0,
         wait_prompt: bool = True) -> Call:
    """Connect once the board is back at WFC and, by default, see the prompt.

    NHAND's listener is single-shot: keep the first accepted connection while
    the board finishes returning to WFC instead of redialling.
    """
    deadline = time.monotonic() + timeout
    while True:
        sock = base.connect(timeout=max(1.0, deadline - time.monotonic()))
        call = Call(sock, eol)
        if not wait_prompt:
            return call
        try:
            call.expect(PROMPT, max(1.0, deadline - time.monotonic()))
            return call
        except ConnectionError:
            call.close()
            if time.monotonic() >= deadline:
                raise
            time.sleep(1.0)


def answer_terminal(call: Call, ascii_mode: bool = True,
                    preamble: bytes = b"", eol_at_prompt: bytes | None = None
                    ) -> None:
    if preamble:
        call.raw(preamble)
    time.sleep(0.5)
    call.raw(eol_at_prompt if eol_at_prompt is not None else call.eol)
    if ascii_mode:
        call.expect(b"Do you require Line Feeds", 30.0)
        call.line("N") if call.eol == b"\x9b" else call.raw(b"N")
    call.expect(b"Enter your Handle >", 60.0)


def login(call: Call, name: str = USER, password: str = PASSWORD) -> None:
    call.line(name)
    call.expect(b"Password >", 45.0)
    call.line(password)
    call.expect(b"Welcome back", 45.0)
    call.expect(MENU, 120.0)


def logoff(call: Call) -> None:
    start = call.mark()
    call.line("G")
    call.expect(b"Any Comments", 30.0, start)
    call.raw(b"N")
    call.expect(b"Please call again", 30.0, start)
    call.expect_board_hangup(90.0)


# --------------------------------------------------------------- scenarios
# Each returns a short note.  Raising fails the scenario.

def s_port_scan(_: dict) -> str:
    call = dial(wait_prompt=False)
    call.close()
    return "connect + immediate close"


def s_drop_at_prompt(_: dict) -> str:
    call = dial()
    call.close()
    return "closed at HIT <RETURN>"


def s_syncterm_register(_: dict) -> str:
    call = dial()
    answer_terminal(call, preamble=SYNCTERM_OPEN)
    call.line(USER)
    call.expect(b"Register as a new user", 45.0)
    call.raw(b"Y")
    call.expect(b"First and Last Name >", 45.0)
    call.line("TEST CALLER")
    call.expect(b"From City,State >", 45.0)
    # A city with ANSI escapes or an ATASCII clear-screen is refused.
    start = call.mark()
    call.raw(b"\x1b[2J\x1b[5mCHI}\r")
    call.expect(b"From City,State >", 45.0, start)
    if b"CORRECT" in call.data[start:]:
        raise AssertionError("city with escape codes was accepted")
    call.line("CHICAGO,IL")
    call.expect(b"CORRECT", 45.0)
    call.raw(b"Y")
    call.expect(b"Choose a 4-12 character password >", 45.0)
    call.line(PASSWORD)
    call.expect(b"Type it again >", 45.0)
    call.line(PASSWORD)
    # This is the first account on an empty board, made by a remote caller:
    # it must not become the sysop.
    call.expect(b"Registered at access level 1", 60.0)
    call.expect(MENU, 120.0)
    if PROMPT in call.data[call.data.find(b"Enter your Handle"):]:
        raise AssertionError("HIT <RETURN> repainted after login")
    logoff(call)
    return ("IAC opening, escape city refused, first remote user level 1, "
            "logged off; board hung up")


def s_putty_crlf(_: dict) -> str:
    call = dial(eol=b"\r\n")
    answer_terminal(call, preamble=PUTTY_OPEN)
    login(call)
    logoff(call)
    return "IAC + SB NAWS opening, CR LF, login/logoff"


def s_nvt_crnul(_: dict) -> str:
    call = dial(eol=b"\r\x00")
    answer_terminal(call)
    login(call)
    logoff(call)
    return "CR NUL line ends, login/logoff"


def s_lf_only(_: dict) -> str:
    # Some Unix clients in line mode send LF only.  Detection needs CR, so
    # this caller must not wedge the board even if it never gets in.
    call = dial(eol=b"\n")
    call.raw(b"\n\n\n")
    time.sleep(3.0)
    call.close()
    return "LF-only caller dropped"


def s_atascii(_: dict) -> str:
    call = dial(eol=b"\x9b")
    answer_terminal(call, ascii_mode=False)
    # ATASCII input is not translated, so screen controls arrive raw:
    # clear-screen (125), delete (126) and inverse letters must be refused.
    start = call.mark()
    call.raw(b"AB}CD\x9b")
    call.expect(b"Enter your Handle >", 60.0, start)
    call.raw(b"\xcd\xc1\xcc\xcc\x9b")
    call.expect(b"Enter your Handle >", 60.0, call.mark())
    time.sleep(2.0)
    if b"is not a user" in call.data[start:]:
        raise AssertionError("ATASCII name with screen controls was accepted")
    login(call)
    logoff(call)
    return "ATASCII EOL terminal, screen-control names refused, login/logoff"


def s_flood_at_prompt(_: dict) -> str:
    call = dial()
    rng = random.Random(6507)
    call.raw(bytes(rng.randrange(256) for _ in range(4096)))
    time.sleep(5.0)
    call.close()
    return "4 KB random bytes at HIT <RETURN>, dropped"


def s_long_name(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    start = call.mark()
    call.raw(b"A" * 300 + b"\r")
    call.expect(b"is not a user of this BBS", 60.0, start)
    call.expect(b"Register as a new user", 30.0, start)
    call.raw(b"N")
    call.expect(b"Enter your Handle >", 60.0, start)
    call.close()
    return "300-byte name truncated, declined, dropped"


BAD_NAMES = [
    b"\x00\x1b[A\xff\xfd\x01\x7f\x08\x07ZZ\x9b\x7dQ\r",
    b"\x1b[2J\x1b[31mEVIL\r",   # ANSI clear screen + colour
    b"MAL\xc5ORY\r",             # inverse video / high byte
    b"SYSOP \r",                 # look-alike of the sysop
    b" SYSOP\r",
]


def s_control_name(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    first = call.mark()
    for bad in BAD_NAMES:
        start = call.mark()
        call.raw(bad)
        call.expect(b"Enter your Handle >", 60.0, start)
        time.sleep(3.0)   # let any extra prompts from split lines arrive
    if b"is not a user" in call.data[first:] or b"Password >" in call.data[first:]:
        raise AssertionError("a name with control bytes or edge spaces was accepted")
    start = call.mark()
    call.line("PLAIN NAME")
    call.expect(b"Register as a new user", 60.0, start)
    call.raw(b"N")
    call.expect(b"Enter your Handle >", 60.0, start)
    call.close()
    return f"{len(BAD_NAMES)} unsafe names refused, plain name still accepted, dropped"


def s_bad_password(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    call.line(USER)
    for _ in range(3):
        call.expect(b"Password >", 45.0, call.mark() - 20)
        call.line("XXXX")
        call.expect(b"WRONG PASSWORD", 45.0, call.mark() - 30)
    call.expect(b"Sorry, please call again", 45.0)
    call.expect_board_hangup(90.0)
    return "three bad passwords; board hung up"


def s_drop_mid_registration(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    call.line("DROPPER")
    call.expect(b"Register as a new user", 45.0)
    call.raw(b"Y")
    call.expect(b"First and Last Name >", 45.0)
    call.line("DROP TESTER")
    call.expect(b"From City,State >", 45.0)
    call.line("NOWHERE")
    call.expect(b"CORRECT", 45.0)
    call.raw(b"Y")
    call.expect(b"Choose a 4-12 character password >", 45.0)
    call.close()
    return "dropped at password choice"


def s_iac_mid_session(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    login(call)
    start = call.mark()
    # NOP, AYT and a window-resize NAWS, then a real command.
    call.raw(b"\xff\xf1\xff\xf6\xff\xfa\x1f\x00\x84\x00\x32\xff\xf0")
    time.sleep(2.0)
    call.line("?")
    call.expect(MENU, 60.0, start)
    logoff(call)
    return "IAC NOP/AYT/NAWS at main menu, then ?/logoff"


def s_busy_second_caller(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    login(call)
    second_note = "refused"
    try:
        second = socket.create_connection(("127.0.0.1", base.PORT), timeout=3.0)
    except OSError:
        second = None
    if second is not None:
        second.settimeout(8.0)
        try:
            extra = second.recv(256)
            second_note = f"accepted, got {extra[:40]!r}"
        except socket.timeout:
            second_note = "accepted, silent"
        except OSError:
            second_note = "accepted then closed"
        second.close()
    start = call.mark()
    call.line("?")
    call.expect(MENU, 60.0, start)
    call.close()
    return f"second caller {second_note}; first caller unaffected, dropped at menu"


def s_drop_in_module(_: dict) -> str:
    call = dial()
    answer_terminal(call)
    login(call)
    call.line("M")
    call.expect(b"MESSAGE >", 180.0)
    call.close()
    return "dropped inside MESSAGE module"


def s_idle_timeout(_: dict) -> str:
    call = dial()
    call.expect_board_hangup(IDLE_MINUTES * 60 + 60.0)
    return f"silent at prompt; board hung up after idle ({IDLE_MINUTES} min)"


def s_health(_: dict) -> str:
    call = dial()
    answer_terminal(call, preamble=SYNCTERM_OPEN)
    login(call)
    start = call.mark()
    call.line("?")
    call.expect(MENU, 60.0, start)
    logoff(call)
    return "full login, menu, logoff"


SCENARIOS = [
    ("port_scan", s_port_scan),
    ("drop_at_prompt", s_drop_at_prompt),
    ("syncterm_register", s_syncterm_register),
    ("putty_crlf", s_putty_crlf),
    ("nvt_crnul", s_nvt_crnul),
    ("lf_only", s_lf_only),
    ("atascii", s_atascii),
    ("flood_at_prompt", s_flood_at_prompt),
    ("long_name", s_long_name),
    ("control_name", s_control_name),
    ("bad_password", s_bad_password),
    ("drop_mid_registration", s_drop_mid_registration),
    ("iac_mid_session", s_iac_mid_session),
    ("busy_second_caller", s_busy_second_caller),
    ("drop_in_module", s_drop_in_module),
    ("idle_timeout", s_idle_timeout),
    ("health", s_health),
]
ALWAYS = {"syncterm_register", "health"}


def remms_state(proc) -> str:
    from altirra_debug import send_debugger_command  # type: ignore
    locator = base.read_memory(proc, 0x3EB0, 16)
    session = locator[12] | locator[13] << 8
    st = base.read_memory(proc, session, 162)
    before = len(proc.debugger_text())
    send_debugger_command(proc, "r")
    send_debugger_command(proc, "db 0x300 L12")
    send_debugger_command(proc, "db 0x1d0 L30")
    time.sleep(0.5)
    regs = proc.debugger_text()[before:].replace("\r", "").replace("\n", " / ")
    return (f"REMMS online={st[87]} physical={st[139]} connection={st[140]} "
            f"event={st[141]}/{st[142]} cio={st[143]} wfc={st[154]} "
            f"profile={st[157]} rings={st[160]}/{st[159]} || CPU {regs[:2500]}")


def console_text(proc) -> str:
    try:
        base.halt_execution(proc)
        _, screen = base.read_screen(proc)
        text = "\n".join(
            base.screen_to_text(screen[o:o + 40]) for o in range(0, len(screen), 40)
        )
        try:
            text += "\n" + remms_state(proc)
        except Exception as exc:
            text += f"\n(remms state unavailable: {exc})"
        # Resume so later calls still run.
        from altirra_debug import send_debugger_command  # type: ignore
        send_debugger_command(proc, "g")
        return " | ".join(line.rstrip() for line in text.splitlines() if line.strip())
    except Exception as exc:  # pragma: no cover - diagnostics only
        return f"(console unavailable: {exc})"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="")
    parser.add_argument("--bare", action="store_true",
                        help="with --only, skip the always-run health calls")
    args = parser.parse_args()
    wanted = {name for name in args.only.split(",") if name}
    if not args.bare:
        wanted |= ALWAYS
    scenarios = [(n, f) for n, f in SCENARIOS if not args.only or n in wanted]

    run_altirra_850.validate_canonical_runtime()
    work = base.ROOT / "tmp" / "mutinrex-telnet-matrix"
    work.mkdir(parents=True, exist_ok=True)
    atr = work / "matrix.atr"
    profile = work / "Altirra.ini"
    debug_log = work / "altirra.log"
    fujinet_config = work / "fujinet.ini"
    fujinet_log_path = work / "fujinet.log"
    hub_log_path = work / "netsiohub.log"

    # Same board as the TCP caller suite, with a one-minute idle hang-up.
    original_lines = base.atascii_lines

    def patched_lines(*lines):
        if lines and lines[0] == "MUTINREX CFG 1":
            lines = list(lines)
            lines[4] = str(IDLE_MINUTES)
        return original_lines(*lines)

    base.atascii_lines = patched_lines
    try:
        base.make_case(atr)
    finally:
        base.atascii_lines = original_lines
    base.write_fujinet_config(fujinet_config)
    run_altirra_850.write_profile(profile, base.PORT, inbound=True,
                                  serial_device="fujinet")
    global_ini = run_altirra_850.ALTIRRA_INI
    saved_ini = global_ini.read_bytes() if global_ini.exists() else None
    shutil.copy2(profile, global_ini)
    command = [
        str(run_altirra_850.ALTIRRA.resolve()), "/portable",
        "/cart", str(base.CART.resolve()), "/debug",
        "/debugcmd", ".logopen " + str(debug_log.resolve()),
        "/debugcmd", "g", "/bootrw", str(atr.resolve()),
    ]
    proc = fujinet_proc = hub_proc = None
    fujinet_log = hub_log = None
    results: list[tuple[str, bool, str, float]] = []
    try:
        hub_log = hub_log_path.open("wb")
        hub_proc = subprocess.Popen(
            [sys.executable, "-m", "netsiohub"], cwd=base.NETSIOHUB,
            stdout=hub_log, stderr=subprocess.STDOUT,
            creationflags=subprocess.CREATE_NO_WINDOW,
        )
        time.sleep(1.0)
        proc = run_altirra_850.launch_isolated(command, run_altirra_850.ALTIRRA.parent)
        fujinet_log = fujinet_log_path.open("wb")

        def start_fujinet():
            return subprocess.Popen(
                [str(base.FUJINET), "-c", str(fujinet_config), "-s", str(base.FUJINET_SD)],
                cwd=base.FUJINET.parent, stdout=fujinet_log,
                stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW,
            )

        fujinet_proc = start_fujinet()
        fujinet_proc = base.wait_for_log(
            fujinet_log_path, b"sio_status_channel() - BW: 0 C: 0",
            fujinet_proc, 240.0, restart=start_fujinet,
        )
        state: dict = {}
        board_alive = True
        for name, func in scenarios:
            if not board_alive:
                results.append((name, False, "skipped: board unreachable", 0.0))
                continue
            began = time.monotonic()
            try:
                note = func(state)
                results.append((name, True, note, time.monotonic() - began))
            except Exception as exc:
                detail = f"{type(exc).__name__}: {exc}"
                detail += " || console: " + console_text(proc)
                results.append((name, False, detail, time.monotonic() - began))
            print(f"[{results[-1][3]:6.1f}s] {'PASS' if results[-1][1] else 'FAIL'} "
                  f"{name}: {results[-1][2]}", flush=True)
            if fujinet_proc.poll() is not None:
                fujinet_proc = start_fujinet()
        # A final reachability check after the last scenario.
        try:
            dial(timeout=240.0).close()
            results.append(("final_prompt", True, "board answered after matrix", 0.0))
        except Exception as exc:
            results.append(("final_prompt", False,
                            f"{type(exc).__name__}: {exc} || console: {console_text(proc)}", 0.0))
    finally:
        if proc is not None:
            try:
                base.stop_process_tree(proc)
            finally:
                if proc.poll() is None:
                    proc.kill()
        for p in (fujinet_proc, hub_proc):
            if p is not None:
                p.terminate()
                try:
                    p.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    p.kill()
        for f in (fujinet_log, hub_log):
            if f is not None:
                f.close()
        if saved_ini is None:
            global_ini.unlink(missing_ok=True)
        else:
            global_ini.write_bytes(saved_ini)
    failed = [r for r in results if not r[1]]
    print("TELNET MATRIX: " + ("FAIL" if failed else "PASS")
          + f" ({len(results) - len(failed)}/{len(results)})")
    for name, ok, note, _ in failed:
        print(f"  FAIL {name}: {note}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
