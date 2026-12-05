#!/usr/bin/env python3
"""Protocol test for exmodem-altirra.exe without Altirra: plays the part of
exmodem.atdevice (V2 device-server protocol) and of a caller on TCP.

Checks: V2 handshake, AT/OK at the UART rate, bytes dropped at the wrong
rate or with MOTOR negated, DSR->INTERRUPT with MOTOR, RING/ATA/CONNECT with
DCD->PROCEED, data both ways, +++ATH and NO CARRIER.

  python tools/exmodem_altirra/fake_altirra_test.py [--exe PATH]"""
from __future__ import annotations

import argparse
import socket
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEVICE_PORT = 19997
CALL_PORT = 6400
NTSC = 1789773


class FakeDevice:
    def __init__(self, sock: socket.socket):
        self.s = sock
        self.s.settimeout(0.05)
        self.buf = bytearray()
        self.to_atari = bytearray()
        self.baud = None
        self.blocks = 0
        self.want = 6
        self.motor_on = False

    def packet(self, cmd: int, p1: int = 0, p2: int = 0) -> None:
        self.s.sendall(struct.pack("<BIiQ", cmd, p1 & 0xFFFFFFFF, p2, 0))

    def post(self, event: int, arg: int = 0) -> None:
        self.packet(8, event, arg)

    def send_bytes(self, data: bytes, baud: int = 19200) -> None:
        cpb = NTSC // baud
        for b in data:
            self.post(0x01, b | cpb << 8)

    def motor(self, on: bool) -> None:
        self.motor_on = on
        self.post(0x21 if on else 0x20)

    # PROCEED / INTERRUPT as exmodem.atdevice drives them: the firmware's
    # wishes (0x50), gated with MOTOR at its active level.
    def _active(self) -> bool:
        return self.motor_on == bool(self.want & 4)

    @property
    def proceed(self) -> bool:
        return self._active() and bool(self.want & 1)

    @property
    def interrupt(self) -> bool:
        return self._active() and bool(self.want & 2)

    def pump(self, seconds: float) -> None:
        end = time.monotonic() + seconds
        seg = bytearray(64)
        while time.monotonic() < end:
            try:
                chunk = self.s.recv(65536)
                if not chunk:
                    raise ConnectionError("host closed the device link")
                self.buf.extend(chunk)
            except socket.timeout:
                pass
            while self.buf:
                op = self.buf[0]
                if op == 0x01 and len(self.buf) >= 5:
                    del self.buf[:5]
                elif op == 0x0C and len(self.buf) >= 2:
                    assert self.buf[1] == 2, "expected V2 protocol"
                    del self.buf[:2]
                elif op == 0x07 and len(self.buf) >= 10:
                    _, idx, off, n = struct.unpack_from("<BBII", self.buf)
                    if len(self.buf) < 10 + n:
                        break
                    seg[off:off + n] = self.buf[10:10 + n]
                    del self.buf[:10 + n]
                elif op == 0x09 and len(self.buf) >= 9:
                    _, aux1, aux2 = struct.unpack_from("<BII", self.buf)
                    del self.buf[:9]
                    if aux1 == 0x101:
                        self.to_atari.extend(seg[:aux2])
                        self.blocks += 1
                        self.post(0x100)
                    elif aux1 == 0x80:
                        self.baud = aux2
                    elif aux1 == 0x50:
                        self.want = aux2
                else:
                    break

    def expect(self, text: bytes, seconds: float = 5.0) -> bytes:
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            if text in self.to_atari:
                break
            self.pump(0.05)
        got = bytes(self.to_atari)
        if text not in got:
            raise AssertionError(f"expected {text!r}, Atari got {got!r}")
        self.to_atari.clear()
        return got


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--exe", type=Path, default=ROOT / "build" / "exmodem" / "exmodem-altirra.exe")
    args = ap.parse_args()
    work = Path(tempfile.mkdtemp(prefix="exmodem-test-"))
    proc = subprocess.Popen([str(args.exe), "--port", str(DEVICE_PORT), "--flash", str(work / "flash.bin"), "-v"],
                            stdout=open(work / "host.log", "w"), stderr=subprocess.STDOUT)
    failures = []
    try:
        dev = None
        for _ in range(50):
            try:
                dev = FakeDevice(socket.create_connection(("127.0.0.1", DEVICE_PORT), timeout=1))
                break
            except OSError:
                time.sleep(0.1)
        if dev is None:
            raise RuntimeError("host never listened")
        dev.packet(4, 0, 0x7F000002)          # cold reset with V2 probe
        dev.post(0xFF)
        dev.motor(False)
        dev.pump(2.0)                          # let the modem "join Wi-Fi"
        assert dev.baud == 19200, f"baud {dev.baud}"
        assert dev.interrupt is False, "DSR asserted with MOTOR negated"

        def check(name, fn):
            try:
                fn()
                print("PASS", name)
            except Exception as exc:  # noqa: BLE001
                failures.append(name)
                print("FAIL", name, "-", exc)

        def at_ok():
            dev.motor(True)
            dev.pump(0.1)
            assert dev.interrupt is True, "DSR not asserted with MOTOR"
            dev.to_atari.clear()
            dev.send_bytes(b"AT\r")
            got = dev.expect(b"OK\r\n")
            assert got.startswith(b"AT\r"), f"no echo: {got!r}"

        def wrong_rate():
            dev.send_bytes(b"ATI\r", baud=9600)
            dev.pump(0.5)
            assert not dev.to_atari, f"9600-baud bytes answered: {bytes(dev.to_atari)!r}"
            dev.send_bytes(b"\r")
            dev.pump(0.3)
            dev.to_atari.clear()

        def motor_gate():
            dev.motor(False)
            dev.pump(0.1)
            assert dev.interrupt is False, "DSR still asserted"
            dev.send_bytes(b"ATI\r")
            dev.pump(0.3)
            dev.motor(True)
            dev.pump(0.3)
            assert not dev.to_atari, f"answered while MOTOR negated: {bytes(dev.to_atari)!r}"

        def ati():
            dev.send_bytes(b"ATI\r")
            got = dev.expect(b"OK\r\n")
            assert b"eX/MODEM" in got, got

        caller = None

        def ring_answer():
            nonlocal caller
            caller = socket.create_connection(("127.0.0.1", CALL_PORT), timeout=5)
            dev.expect(b"RING", 5)
            assert dev.proceed is False, "DCD asserted before answering"
            dev.send_bytes(b"ATA\r")
            dev.expect(b"CONNECT 19200", 5)
            dev.pump(0.1)
            assert dev.proceed is True, "DCD not asserted online"

        def data_both_ways():
            caller.sendall(b"hello atari")
            dev.expect(b"hello atari", 5)
            payload = bytes(range(256)) * 2
            dev.send_bytes(payload)
            got = bytearray()
            caller.settimeout(0.2)
            end = time.monotonic() + 10
            while len(got) < len(payload) and time.monotonic() < end:
                dev.pump(0.05)
                try:
                    got.extend(caller.recv(65536))
                except socket.timeout:
                    pass
            assert bytes(got) == payload, f"caller got {len(got)} of {len(payload)} bytes"

        def escape_hangup():
            dev.pump(1.2)
            dev.send_bytes(b"+++")
            dev.expect(b"OK", 4)
            dev.send_bytes(b"ATH\r")
            dev.expect(b"NO CARRIER", 4)
            dev.pump(0.1)
            assert dev.proceed is False, "DCD still asserted after ATH"
            caller.settimeout(2)
            try:   # the firmware hangs up with tcp_abort: a reset, not a FIN
                assert caller.recv(16) == b"", "caller not disconnected"
            except ConnectionResetError:
                pass

        def caller_hangs_up():
            c = socket.create_connection(("127.0.0.1", CALL_PORT), timeout=5)
            dev.expect(b"RING", 5)
            dev.send_bytes(b"ATA\r")
            dev.expect(b"CONNECT", 5)
            c.close()
            dev.expect(b"NO CARRIER", 5)

        def bbs_init_string():
            dev.to_atari.clear()
            dev.send_bytes(b"ATE0 Q0 V1 S2=255 S4=24 S7=15\r")
            got = dev.expect(b"\r\n", 3) + bytes(dev.to_atari)
            dev.pump(0.3)
            got += bytes(dev.to_atari)
            assert b"ERROR" not in got and b"OK" in got, f"init string: {got!r}"
            dev.to_atari.clear()
            dev.send_bytes(b"ATZ\r")   # S2=255 would disable +++ in later checks
            dev.expect(b"OK\r\n")

        def atz_while_ringing():
            c = socket.create_connection(("127.0.0.1", CALL_PORT), timeout=5)
            dev.expect(b"RING", 5)
            dev.to_atari.clear()
            dev.send_bytes(b"ATZ\r")
            got = dev.expect(b"\r\n", 3)
            dev.pump(0.3)
            got += bytes(dev.to_atari)
            assert b"ERROR" not in got and b"OK" in got, f"ATZ while ringing: {got!r}"
            dev.send_bytes(b"ATA\r")
            dev.expect(b"CONNECT", 5)
            c.close()
            dev.expect(b"NO CARRIER", 5)

        check("AT -> OK at 19200 with MOTOR, DSR on INTERRUPT", at_ok)
        check("9600-baud bytes are framing errors", wrong_rate)
        check("ignores the Atari while MOTOR is negated", motor_gate)
        check("ATI", ati)
        check("BBS init string with S4=24 answers OK", bbs_init_string)
        check("RING / ATA / CONNECT 19200, DCD on PROCEED", ring_answer)
        check("data both ways online", data_both_ways)
        check("+++ / ATH / NO CARRIER", escape_hangup)
        check("caller hang-up gives NO CARRIER", caller_hangs_up)
        check("ATZ while ringing answers OK and keeps the caller", atz_while_ringing)
    finally:
        proc.terminate()
        proc.wait(5)
    print(f"host log: {work / 'host.log'}")
    print("RESULT:", "FAIL " + ", ".join(failures) if failures else "PASS")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
