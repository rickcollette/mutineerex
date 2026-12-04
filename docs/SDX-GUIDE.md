# SpartaDOS X build

The SDX release image is `disk/mutinrex-sdx-v<VERSION>.atr`. It uses SDFS 2.1
and contains the same BBS programs, data templates and screens as the EOS
image. The communication backends use their native SDX `.COM` names instead
of EOS `.sys` names:

| Backend | SDX command |
|---|---|
| Atari 850 (including WiModem232/32) | `RHND850.COM` |
| Full-handshake R-Verter | `RVRFULL.COM` |
| Two-wire R-Verter | `RVRTWOW.COM` |
| FujiNet N: | `NHAND.COM` |

The Atari-to-modem rate is fixed by the backend and is the same for AT
commands and connected data: 9600 baud for the 850, 19200 for R-Verter
(FujiNet has no serial line). Set the modem's serial port to that rate, or let
it autobaud, and keep it there after CONNECT; do not let the modem follow the
connection speed.

Load exactly one backend, then the matched REMMS core and WFC. For an Atari
850 with a WiModem232/32, use:

```text
D1:RHND850.COM
D1:REMMS.COM
D1:WFCLOAD.COM
```

For an R-Verter, for example:

```text
D1:RVRFULL.COM
D1:REMMS.COM
D1:WFCLOAD.COM
```

Use `RVRTWOW.COM` or `NHAND.COM` in the first line for those interfaces. If
the emulator or another SDX driver already provides R:, omit the first line.

Terminal mode is detected by `LOGIN.COM`, not by the selected SDX backend. At the
single `HIT <RETURN>` prompt, WFC reads the untranslated byte: `$9B` selects
native ATASCII graphics, while `$0D` or high-bit `$8D` selects ASCII. This
requires matched current copies of `REMMS.COM`, `WFCLOAD.COM`, `WFC.COM`,
`LOGIN.COM`, and `MAINBBS.COM`.

Run `CONFIG.COM` and `INIT.COM` before normal operation. CONFIG writes the
shared `BBS.CFG`. RDCONF detects `SDX.ENV` and writes an SDX-native
`AUTOEXEC.BAT`; it does not write EOS startup files. With RAM cache enabled,
every `RAMCACHE.CFG` source has an explicit `DO:` runtime target. Caller-session
modules and standard terminal screens from the configured System drive are selected;
WFC, configuration, scheduled-maintenance, and door programs stay on disk by
default, while WFCLOAD is cached as the startup entry;
other files are selected in RDCONF.
AUTOEXEC copies it to shell drive `O:`, displays the copy, and starts the
selected `.COM` backend, REMMS, and WFCLOAD from the System disk or RAM
locations. Before loading anything, the generated batch displays a `5 4 3 2 1`
maintenance countdown. Press any key during that window to consume the key and
drop to the SDX prompt; otherwise it announces that WFC is loading and startup
continues into the BBS. When RAM
cache is enabled, SDX's RAM-disk driver provides `O:`. AUTOEXEC uses that
volume directly and does not format it before copying the selected files.

Build both platform images without changing the current product version:

```powershell
python tools/build_all.py --bump none
```

The build validates both filesystems. The automated cold-boot and REMMS
runtime suites execute against both images; the SDX image receives
structural SDFS validation and contains the same compiled program binaries.
