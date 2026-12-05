# Mutineer-eX Sysop Guide

This guide is for the system operator (sysop): what Mutineer-eX needs, how to
make the work disk, how to set the board up the first time, how to run
it every day and what to do when something goes wrong.

## 1. What you need

| Item | Notes |
|------|-------|
| Atari 8-bit computer with 48 KB or more, or an emulator | The exBASIC Studio emulator profile *Atari 800XL (NTSC)* is set up for Mutineer-eX |
| SpartaDOS X cartridge | Its DOS gives the D: device with NOTE and POINT (needed by the message and caller files), the `AUTOEXEC.BAT` start-up batch, the clock, and the O: RAM drive used by the optional cache |
| An SDFS 2.1 work disk | `disk/mutinrex-sdx-v<VERSION>.atr`, volume `MUTINREX` |
| An R: device | An Atari 850 using `RHND850.COM`, an R-Verter using `RVRFULL.COM`/`RVRTWOW.COM`, FujiNet using `NHAND.COM`, or a preloaded R: |
| A Hayes compatible modem | Real or emulated; Mutineer-eX sends `ATZ`, the init string, `ATA` to answer and drops DTR to hang up |
| A printer on P: (optional) | The activity log, as on the original board |

### The emulator setup in exBASIC Studio

The Studio profile *Atari 800XL (NTSC)* has an R: device in
`rverter` mode with a modem, listening on TCP port **9097** at 19200
baud. Use it with the SpartaDOS X cartridge. To call your board from the PC,
connect a telnet client to `localhost` port 9097 while Mutineer-eX is waiting
for a call: the emulated modem gives a RING, Mutineer-eX answers, and you see
the logon.

Mount `disk/mutinrex-sdx-v<VERSION>.atr` as drive 1 in the profile.

### The emulator setup in Altirra

An Atari 850 with a WiModem232/32 uses **850 + MODEM**. For an R-Verter
device select **R-VERTER FULL + MODEM** only when DTR and carrier wiring are
present; select **R-VERTER 2-WIRE + MODEM** for RX/TX-only hardware. For
FujiNet select **FUJINET**, which exposes an inbound TCP listener through the N: device.
CONFIG writes the corresponding `AUTOEXEC.BAT` startup commands and requires a
cold restart. Altirra's preloaded/high-level R: modes use **EXISTING R: / NONE**.

The old `RS232.COM` bootstrap remains on the disk for reference only; it did
not reliably continue into REMMS in automated testing. The supported Atari 850
handler is `RHND850.COM`.

If the board hangs up as soon as a caller connects, turn **Carrier watch**
off in CONFIG (see [CONFIG](#4-config-the-settings)): some modems and
emulators don't report the carrier detect line.

## 2. Building the work disk

From the project folder:

```
python tools/build.py
```

This compiles REMMS 1.10, the three REMMS communications drivers, the BBS,
maintenance and ExpressNet modules, bundled doors and administration programs, then writes the
SpartaDOS X work disk `disk/mutinrex-sdx-v<VERSION>.atr` (SDFS 2.1). The image uses the maximum 65,535-sector geometry
(about 16 MB) and leaves ample room for INIT's three 100-sector data areas.
The files:

| File | What it is |
|------|------------|
| `remms.com` | Full REMMS 1.10 resident modem routing and session-9 handoff |
| `RHND850.COM` | Resident R: handler for a real or emulated Atari 850 |
| `RVRFULL.COM` | R: driver for a full-handshake R-Verter at 19200 baud (`$1F` capabilities) |
| `RVRTWOW.COM` | R: driver for a two-wire R-Verter at 19200 baud (`$19` capabilities) |
| `NHAND.COM` | R: driver mapping REMMS R: operations to a FujiNet N: TCP listener |
| `TDAPE.COM` | Transient direct APETime helper from the matched REMMS source |
| `wfcload.com` | Prepares `WFCVIEW.DAT`, then starts the wait-for-call runtime |
| `wfc.com` | Lean wait-for-call dashboard and REMMS event loop |
| `wfcold.com` | Preserved legacy WFC, for manual recovery use |
| `login.com` | Terminal detection, login and registration after WFC answers |
| `mainbbs.com` | Main command loop |
| `message.com` | Message bases |
| `msgsave.com` | Small message-draft commit helper loaded after the full-screen editor |
| `mail.com` | Private user-to-user e-mail |
| `fse.com` | Native ATASCII full-screen editor loaded by `message.com` or `mail.com` |
| `jobs.com` | Scheduled message compaction/rotation and file-index maintenance |
| `fmail.com` | BBS Express! Pro ExpressNet-compatible packet preparation/import |
| `fmnet.com` | ExpressNet handshake, credentials and XMODEM-CRC transport helper |
| `files.com` | File bases and transfers |
| `doors.com` | Access-filtered door catalog and launcher |
| `bjack.com` | Blackjack game door with a session bankroll |
| `slots.com` | Lucky Slots three-reel game door |
| `config.com` | General, message-base and file-area administration (`CONFIG`); launches the specialized editors |
| `userconf.com` | User-account administration, launched by CONFIG's User Editor choice |
| `jobconf.com` | Scheduled-job time, task flags, rotation limit and FMail node editor |
| `init.com` | One-time creation of a new board (`INIT`) |
| `RS232.COM` | Legacy Atari 850 bootstrap retained for reference |
| `apetime.com` | Gets PC date/time from an APE, AspeQt or RespeQt SIO host; CONFIG checks whether it succeeded |
| `AUTOEXEC.BAT` | SpartaDOS X startup batch; INIT writes a minimal one and CONFIG/RDCONF replace it with the full BBS startup |
| `WELC.TXT` / `WELC.ATA` | ASCII/ATASCII welcome screens |
| `BULL.TXT` / `BULL.ATA` | Bulletin shown after logon and by main command B |
| `NEWU.TXT` / `NEWU.ATA` | New-user information |
| `FUNC.TXT` / `FUNC.ATA` | Main command list (main command ?) |
| `HELP.TXT` / `HELP.ATA` | Command help (main command H) |
| `MESGM.TXT` / `MESGM.ATA` | Message-area submenu (main command M) |
| `FILEM.TXT` / `FILEM.ATA` | File-area submenu (main command F) |
| `FILES.DAT` | Controlled download names and descriptions used by the categorized file list |
| `DOORS.DAT` | `KEY|LEVEL|NAME|PATH` door catalog on the data drive |
| `BJHI10.TXT`, `SLOTHI10.TXT` | Persistent top-ten game scores on the data drive |
| `TEST.TT1` | Sample level-1 tool/text download |

`python tools/build.py --no-disk` builds only the programs. Studio can
edit the source, but the BBS build must include `src/fixed_strings.asm`;
use the build script.

Building the disk again replaces it, and with it the messages, callers
and users on it. Keep a copy of a disk in use, or copy only the new
programs to it.

## 3. First-time setup

Do these steps once, in this order.

### Step 1: INIT

Type `D1:INIT.COM` at the SDX prompt and confirm the destructive warning. INIT is
only for a new board. It writes the default `D1:BBS.CFG` and a minimal
`D1:AUTOEXEC.BAT`, creates message base A as **GENERAL** at access level 1,
allocates 100 sectors for that base, creates a 100-sector `USERS.DAT`, and
allocates a 100-sector circular `CALLERS.DAT` plus `SYSTEM.MET`. `MAIL.DAT`
is created automatically when a caller first opens private e-mail.

Running INIT again replaces all message bases, users, private mail and caller
history on the default D1: drives. Routine administration never requires INIT.

### Step 2: CONFIG

Type `D1:CONFIG.COM`. Its main menu has six choices:

1. **General Config** — the basic BBS, modem, drive and startup settings.
2. **Message / FMail** — list, add, edit, clear or remove any A–Z base. Editing
   changes its name, description or minimum access level while retaining
   messages. Clear recreates the selected base and deletes its messages.
   **F FMail Bases** opens `FMCONF.COM`, where each configured base can be
   enabled or disabled for both ExpressNet export and import.
3. **File Areas** — register a file already copied to the downloads drive,
   assign its controlled name/category/type/level and description, edit the
   entry, or remove the entry and physical file.
4. **User Editor** — opens `USERCONF.COM` to list, create, fully edit,
   approve, ban or remove users. A banned user is stored at level 0 and
   cannot log in. Save changed General Config settings before opening it.
5. **Scheduled Jobs** — opens `JOBCONF.COM` to set the daily time, enabled
   jobs and message retention.
6. **RAMDISK Files** — opens `RDCONF.COM`.

In General Config, at least review **1 SYSOP**, **13 R DRIVER**, **16 CLOCK**, **17 RAM CACHE**, and the
four drive settings. Press **S** there to write `D1:BBS.CFG` and
`D1:AUTOEXEC.BAT` (through RDCONF). Cold-restart after changing item 13.
The authoritative `BBS.CFG` always stays on D1:. With RAM caching on, when
`BBS.CFG` is selected in RDCONF, startup also copies it to the RAM drive and
modules read the immutable `DO:BBS.CFG` working copy so each loaded module
does not rescan the 16 MB disk directory. Saving CONFIG takes effect in that
copy after the next cold restart.

### Step 3: the sysop account

Type `D1:REMMS.COM` then `D1:WFCLOAD.COM` (or restart the computer to let `AUTOEXEC.BAT` start them), and when the waiting screen
appears press **SELECT**: this logs you on at the keyboard (local mode).
Press RETURN; the Atari keyboard supplies native ATASCII RETURN 155, so local
mode selects the `.ATA` screens. Enter the sysop account name you set in
CONFIG, answer Y to register, and choose a 4–12 character password. The first
account made at the keyboard is stored at level 9. A caller who registers
first on an empty board gets level 1 like any other caller.

The configured sysop name can only be registered at the keyboard, never by a
caller. The configured account is always level 9 and cannot be downgraded.
Logged on with a level 9 account, you can moderate every message and file
and change user access levels with Z. CONFIG's User Editor can instead
create the sysop before the first BBS run; the first user it adds and the
configured sysop are stored at level 9.

Callers' names and cities may contain only printable characters (no escape
codes, Atari screen controls or inverse characters) and no space at either
end; the prompt is repeated until they type one.

## 4. CONFIG managers

### General Config

| # | Setting | Default | Meaning |
|---|---------|---------|---------|
| 1 | Sysop account | `SYSOP` | User name with sysop rights; also the name the Y (yell) command calls |
| 2 | Printer log | ON | Log the activity on P:. If the printer doesn't answer, the BBS turns the log off by itself and says so on the screen |
| 3 | Carrier watch | ON | The R: handler reports a lost carrier (error 139) and the BBS hangs up. Turn it off if the modem or emulator has no carrier detect |
| 4 | Idle hang-up | 5 minutes | Hang up when the caller types nothing for this long |
| 5 | Baud rate | Set by modem setup | Speed between the Atari and the modem, fixed by the R: backend chosen in item 13: 9600 for the 850, 19200 for R-Verter and FujiNet. It is the same for AT commands and connected data, so set the modem's serial port to that rate (or autobaud) |
| 6 | Modem init | `ATE0 Q0 V1 S2=255 S4=24 S7=15` | Sent after `ATZ` when the BBS starts waiting for a call; WFC then sends `ATS0=0` and `AT&D2` because the BBS answers calls itself and hangs up by dropping DTR. Keep echo off (`E0`) and textual result codes enabled (`Q0 V1`) |
| 7 | Download chunk | 1024 bytes | Bytes read from the disk at a time during a download |
| 8 | Legacy XMODEM buffer | 8 blocks | Retained in `BBS.CFG` for compatibility; native XMODEM/YMODEM overlays perform their own disk buffering |
| 9 | Users/callers drive | `D1:` | `SYSTEM.MET`, `USERS.DAT`, `CALLERS.DAT`, `MAIL.DAT` |
| 10 | Default messages path | `D1:` | Default for new bases and fallback for legacy boards without `AREAS.CFG` |
| 11 | System drive | `D1:` | Core BBS modules plus paired `.TXT` and `.ATA` versions of `WELC`, `BULL`, `FUNC`, `HELP`, `MESGM`, `FILEM`, `NEWU` |
| 12 | Downloads catalog/default | `D1:` | Central `FILES.DAT`, default file-area paths, and legacy fallback |
| 13 | Modem setup | EXISTING R: / NONE | 850 + MODEM selects RHND850 for an Atari 850 with an attached modem such as WiModem232/32. R-VERTER FULL + MODEM means DTR/carrier wiring; R-VERTER 2-WIRE + MODEM means RX/TX only; FUJINET means the N: TCP server. EXISTING R: / NONE means a handler is already loaded, or local-only use. Cold-restart after changing this setting. |
| 14 | Start the BBS | ON | `AUTOEXEC.BAT` starts the BBS, with the date and time of the selected clock source |
| 15 | Start with X | OFF | Direct start fits because the BBS uses field-sized strings. Turn this on to switch the SDX cartridge off and give the message/file buffer 8 KB more room. |
| 16 | Clock source | MANUAL | MANUAL asks at every BBS start; DOS CLOCK trusts the current SDX date/time (written by `AUTOEXEC.BAT` to `D1:BBSDATE.TXT`/`BBSTIME.TXT` with `DATE /T` and `TIME /T`); APETIME asks an APE-family SIO host; R-TIME 8 uses a persistent hardware/emulated RTC. |
| 17 | RAM cache | OFF | Uses SDX's RAM drive O. WFCLOAD plus the active caller-session modules and screens are the default RAM contents; other assets remain individually selectable. WFC itself, configuration, jobs, and doors stay on the System drive by default so the selection fits SDX's 999-sector O:. With this OFF, modules and screens load only from the System drive in item 11 and never probe the RAM drive. A selected `BBS.CFG` is cached per boot; its authoritative copy and all databases remain on D1. Modules use `DO:` CIO targets while the shell copies to `O:`. Altirra 1088K is verified. Cold-restart after saving. Database and download files remain on their configured disk drives. |

A storage path is written like `D1:` or `D2:`. Folders use uppercase 8.3
components, for example `D1:BBS>MESSAGES>`. CONFIG accepts `>` or `\`,
normalizes separators, creates missing components, and rejects wildcards,
commas, traversal, unsupported devices, unavailable disks, and paths longer
than 30 characters.

**D** restores defaults, **S** saves settings and startup, and **X** returns
to CONFIG's main menu. CONFIG itself does not initialize or erase the whole
board.

The BBS reads `BBS.CFG` when it starts. If the file is missing it uses
the defaults and says `NO D1:BBS.CFG, USING DEFAULTS`. Settings 9 and 10
must match the drives containing the files. Change and save drive settings
before using the other CONFIG managers on those drives.

### Message Bases

Each base uses an A–Z ID and a minimum access level from 1 through 9. Add
asks for its ID, name, description, level, path and sector allocation. Edit
also changes the path. CONFIG rebuilds a moved base, verifies its pointers,
commits `AREAS.CFG`, and only then removes the old three files. The rebuild
keeps names, access, message numbers, counts, high-number state and allocation
while compacting killed and superseded bodies. Clear deletes every message in
the chosen base and asks for its new allocation. Remove deletes the base.
**F FMail Bases** opens the FMail editor; its paged A–Z screen controls which
configured message bases participate in ExpressNet.

### File Areas

**P Edit Area Paths** configures Text, Games, Applications, Tools, Archivers,
and Unknown independently. CONFIG copies and byte-verifies every payload in a
moved area, commits the registry, and then deletes the source copies. A
conflict or copy failure leaves the old registry and files authoritative.

Copy a new file to the downloads default first, then choose **Add Copied
File**. CONFIG encodes it as `NAME.CTL` and moves it to the area derived from
its type/category. Edit moves the payload when its classification changes.
`FILES.DAT` stays on the downloads catalog path.

### Doors

Main command **D** loads the door menu. `DOORS.DAT` contains one door per
line in this form:

```
B|1|Blackjack Casino|BJACK.COM
S|1|Lucky Slots|SLOTS.COM
```

The fields are the selection key, minimum access level, display name and
program path. A filename without a drive is loaded from the RAM disk when
caching is enabled, then from D1:. Use a full path such as `D2:GAME.COM`
for a door stored elsewhere. Blackjack supplies a complete game: 100 starting credits, bets from
1 through 100, hit/stand/double, blackjack paying 3:2, and a dealer that
stands on 17. Lucky Slots accepts bets from 1 through 10 and pays for
cherries, triples, bells, bars and sevens. Each game starts a visit with
100 credits and saves the caller's highest bankroll in `BJHI10.TXT` or
`SLOTHI10.TXT`; only the best ten records are retained. See
`docs/MODULES.md` for the complete door contract.

### User Editor

New and Edit manage the complete three-line user record: name, city,
four-character password and level. Approve sets level 1; Ban sets level 0;
Remove deletes the record. The configured sysop cannot be banned or removed
and remains level 9; other level 9 accounts, user 1 included, can be changed.

## 5. Running the board

### Start-up on SpartaDOS X

SpartaDOS X runs `D1:AUTOEXEC.BAT` when the computer starts. INIT writes a
minimal one:

```
SET PATH=CAR:;D1:
D1:REMMS.COM
D1:WFCLOAD.COM
```

When CONFIG saves, RDCONF replaces it with the full startup for settings 13
to 17. Selecting RVRFULL with the DOS CLOCK source, for example, gives:

```
ECHO PRESS ANY KEY TO DROP TO DOS
ECHO STARTING MUTINEER-EX IN
SETERRNO 0
D1:BOOTWAIT.COM
IF NOT ERROR 170
D1:RVRFULL.COM
D1:REMMS.COM
SET DAYTIME=1
DATE /T >>D1:BBSDATE.TXT
TIME /T >>D1:BBSTIME.TXT
ECHO LOADING WFC...
D1:WFCLOAD.COM
FI
```

1. `BOOTWAIT.COM` shows a visible `5 4 3 2 1` maintenance countdown. Press
   any key to consume it and stay at the SDX prompt; with no input, startup
   announces that WFC is loading and continues into the BBS.
2. The selected backend loads: `RHND850.COM`, `RVRFULL.COM`, `RVRTWOW.COM`,
   or `NHAND.COM`. EXISTING R: / NONE writes no backend line. A backend
   change takes effect after a cold restart.
3. The default MANUAL mode writes no clock snapshot, so the BBS asks for
   `mm/dd/yyyy` and `hh:mm:ss`. Other modes add `DATE /T` and `TIME /T`.
   APETIME first runs `D1:APETIME.COM`; if its SIO host does not answer,
   the BBS falls back to the manual questions. R-TIME 8 requires the device
   to be present when SDX cold-starts.
4. `REMMS.COM` on the configured System drive installs the resident
   modem/session layer; `WFCLOAD.COM` prepares the dashboard on the Data
   drive and starts `WFC.COM` from the System drive or selected RAM cache.
   With setting 15 on, the WFCLOAD line is prefixed with `X`.

With RAM cache on, run CONFIG item 6 (`RAMDISK FILES`) to open `RDCONF.COM`.
It measures the installed O: volume, shows whether the selection fits, and
allows optional files or the `.COM`, `.ATA`, `.TXT`, `.V52`, `.RIP`, and
`.IG` groups to be toggled. Caller-session modules and their standard terminal
screens on the configured System drive are always selected. WFCLOAD is also
selected as the startup entry; WFC itself, configuration, jobs, and doors
remain on disk unless selected manually. SpartaDOS X's RAM-disk driver
provides shell drive `O:`; AUTOEXEC uses it directly without formatting it and
prints every copy as `COPYING source -> RAMDISK:file`. exBASIC BBS programs
reach the same drive through CIO as `DO:`, and `RAMCACHE.CFG` records that
destination for every selected file. With caching off, modules and screens
load from the configured System drive and never probe `O:`/`DO:`.
`WFCVIEW.DAT` always remains on the configured Data drive. A selected
executable or screen that is missing from RAM fails visibly instead of
silently falling back to D1; `BBS.CFG` alone falls back to its authoritative
D1 copy. Configured data, messages, and downloads drives are not changed. In
Altirra, select the 1088K memory configuration; this is verified to leave
enough extended RAM for the complete cache.

For Altirra, add an **R-Time 8** device to the active machine's device tree,
select R-TIME 8 in CONFIG item 16, save, and perform a cold reset. Merely
selecting the CONFIG option cannot create the emulated hardware. APETime is
for an APE, AspeQt or RespeQt SIO host and is not provided by Altirra's
normal virtual disk drives.

For an automatic source, the BBS reads the two files, deletes them and
starts without asking. With settings 13 and 14 both off, CONFIG deletes the
batch. CONFIG owns `AUTOEXEC.BAT` and rewrites it on every save: add your own
start-up commands to it again after saving, or start the BBS by hand.

### Starting by hand

Load the selected backend (for example `D1:RVRFULL.COM`), then type these
commands at the SDX prompt:

```
D1:REMMS.COM
D1:WFCLOAD.COM
```

Do not start two R: backends in one boot. If the R: handler is already
resident, use CONFIG item 13 EXISTING R: / NONE. The direct BBS start works with
the SDX cartridge mapped. Prefix the second command with `X ` only when you
want the larger message/file buffer.

If item 13 is NONE and no preloaded R: exists, WFC deliberately starts in
`OFFLINE / LOCAL LOGON ONLY` mode. SELECT still starts a keyboard session;
no physical REMMS serial entry point is called.

When the date files are missing, the BBS asks:

1. `Enter date mm/dd/yyyy` — for example `11/17/2026`. Only years
   `2000`–`2099` are accepted; a two-digit year read from DOS is displayed
   with the `20` prefix.
2. `Enter time hh:mm:ss` — 24 hour time, for example `20:15:00`.
3. `WORK DISK IN` — press RETURN when the disk with the data files is in
   the drive.

Load at most one backend `.COM` before starting REMMS. With a preloaded emulator handler, set
CONFIG item 13 to NONE and start REMMS followed by WFC.

The clock then runs from the computer's frame counter (50 or 60 per
second, PAL or NTSC is detected), and the date changes at midnight.

### Scheduled maintenance and FMail

CONFIG item 5 opens `JOBCONF.COM`. Set a 24-hour start time, select the
message, file-index, and FMail jobs, and set the number of active messages to
retain in each base. A retain
count of 0 compacts obsolete message bodies without rotating active messages.
The shipped schedule is 03:00 but is disabled until the sysop enables and
saves it.

WFC checks the schedule only while idle. At or after the configured time it
records that calendar date before leaving WFC, closes the modem device, and
loads `JOBS.COM`. Consequently, a restart later the same day does not repeat
the job. Message maintenance rewrites each base with active messages only and
keeps the newest configured count. File maintenance rebuilds `FILES.DAT` from
the controlled files found in the six registered file areas. FMail then runs
`FMAIL.COM` and `FMNET.COM` once per configured peer before returning to WFC.

Choose CONFIG item 2 and then **F FMail Bases**. `FMCONF.COM` provides the
complete FMail configuration: board name, location/host, local node number,
message-base participation, and list/add/edit/remove operations for up to
eight peers. Its base screen has two A–Z pages; select a configured base letter
to toggle it, then press **S**. A base marked ON can be exported and can receive
messages through a peer's import map. OFF prevents both directions.

`FMCONF.COM` writes this ATASCII `D1:FMAIL.CFG` representation:

```text
MUTINREX FMAIL 2
MY BOARD
CHICAGO, IL
1
100
23
45
SECRET
ATDT15551212,24554
ATDT15551212,24556
YYYYYYYYYYYYYYYYYYYYYYYYYY
ABCDEFGHIJKLMNOPQRSTUVWXYZ
```

The header is signature, local board name, location, and peer count (0–8).
Each peer has eight lines: peer node, the user number assigned by that peer,
the user number assigned locally to the peer, password (maximum 15
characters), download dial command, upload dial command, a 26-character A–Z
export mask, and a 26-character import map. For OldguyNET, both commands call
hub node 1: the download command targets the shared listener and the upload
command targets the listener reserved for this node. The hub never dials the
board. `Y` or `1` exports that local base. Each import-map position names the
local destination base for the corresponding remote base; use a nonletter
such as `-` to ignore it. Peer node numbers must be nonzero.
The editor retains the export-mask line for compatibility, but once
`FMBASE.CFG` exists, the Message Bases ON/OFF selections are authoritative.
Do not hand-edit either file during a job.

The link implements the BBS Express! Professional ExpressNet credential
frame, ACK/EOT negotiation, CRC request, native 128-byte XMODEM-CRC transfer, and
the native `M` message record. Source/path routing is preserved in
`FMAIL.RTE` to avoid echo loops. Mutineer-eX stores up to the first 16 chunks
of an imported message because its native message format has a 16-line limit.
`FMAIL.PTR`, `FMAIL.RTE`, `FMAIL.RUN`, `INCOMING.DAT`, and `X_node.DAT` are
managed by the modules and should not be edited while a job is running.

Compatibility follows the scheduled NETPREP/NETCALL/NETUPDT workflow in the
[original BBS Express! Professional manual](https://archive.org/details/bbs-express-professional-orion-micro-systems)
and the [wire format captured and tested against Pro 2.0b, 3.1c, and
5.0b](https://www.a8preservation.com/#/bbsexpress/bep-expressnet). Mutineer-eX
supports its native A–Z base range rather than Express! Pro's bases above 26.

### The waiting screen

The BBS hangs up the modem (drops DTR), resets it with `ATZ`, sends the
init string followed by `ATS0=0` and `AT&D2`, and shows the waiting screen.
WFC draws it in GRAPHICS 0, white on black, inside an ATASCII box frame;
the title, statistics and status sections are inverse video. The screen
includes:

```
nn MESSAGES, LAST MESSAGE # nn
TIME: hh:mm:ss   DATE: mm/dd/yyyy
SELECT = LOCAL LOGON   OPTION = QUIT
```

| Key | Action |
|-----|--------|
| SELECT | Log on at the keyboard (local mode), to use the board yourself or to register the sysop account. The modem is taken off hook (`AT H1 M0`) so callers get a busy line |
| OPTION | Takes the modem off hook, saves the counters and quits to DOS |
| (a call) | When the modem sends anything (RING), the BBS answers with `ATA` and starts the logon when the modem stops talking. If no connection comes in 60 seconds, it goes back to waiting |

If the R: device can't be opened, the screen says
`R: NOT READY, ONLY LOCAL LOGON WORKS`. If the modem does not answer, WFC
shows a NO MODEM state with the reason (`MODEM SILENT`, `NO OK FROM MODEM`,
`SERIAL OVERRUN` or `R: ERROR n`) and retries every 15 seconds.

### During a call

Everything the caller types appears on your screen, and you can type to
the caller at any moment too: your keys go to the BBS as if the caller
typed them.

* **Hold SELECT** until the BBS next asks the caller for a line (the
  menu prompt, for example) to start the **chat mode**. Both of you type;
  CTRL-X (by either) ends it and the caller is back at the menu.
* When a caller uses **Y** (yell), the BBS pages you for 30 seconds: the
  Atari beeps once a second and shows the caller's name, and the caller sees
  a dot for each beep. Press SELECT or START to chat; the caller can cancel
  the page with CTRL-X.
* Text screens (HELP, BULL, NEWU and the others) stop after each screenful
  at `--More-- RETURN, C=nonstop, X=quit`: RETURN, SPACE or Y shows the next
  page, C shows the rest without stopping, and X, N, Q or CTRL-X stops the
  file. CTRL-S pauses any display; the next key resumes it.
* In local mode, after reading a message the BBS asks `PRINT <Y/N>` to
  print it on the log printer.

The call ends when the caller uses G (good-bye), when the line is lost,
or after the idle time. The BBS then hangs up and waits for the next
call.

### The log

With the printer log on, P: gets a line for each event, as in the
original:

```
===== 11/17/26 ===== 20:15:00 =====
LOGGED ON name FROM city ON date AT time.  CALLER # n SECTOR # n
NEW USER name FROM city
MSG #:0012.  SUBJ:...  FROM:...  TO:...     (and the lines)
CHANGED MSG #:0012 BY name
KILLED MSG 0012 BY name
DL D1:FILE.TT1 20:31:02     (XDL, UP, XUP for the other transfers)
BAD PASSWORD FOR name AT time
LINE LOST AT time
LOGGED-OFF AT time
Error- n FILE name
```

The comments a caller leaves with G go to the log too.

## 6. Users

A caller logs on with a handle (3 to 20 characters) and a case-sensitive
password of **4 to 12 characters**. To register, a caller types `NEW` at the
handle prompt and picks a handle that is not taken, or types a handle not in
`USERS.DAT` and answers Y to *Register as a new user*. Either way the caller
gives a first/last name and city/state, checks the data, and chooses
the password twice. Three wrong passwords end the call.

`USERS.DAT` is a preallocated 100-sector, versioned text database with eleven
lines per user: full name, handle, city, password, level, last-login date/time,
and upload/download/message counters; `*` marks the end. Callers start at level
1; only the first account made at the keyboard and the configured sysop are
level 9. Use CONFIG's User Editor to list,
create, rename, edit, approve, ban or remove accounts. The editor maintains
the marker and allocation. Main command Z remains available to level-9
operators for quick access-level changes.

### Access levels

| Level | Role |
|-------|------|
| 9 | SysOp: unrestricted, including Z user-level maintenance |
| 8 | CoSysOp: moderates all messages and manages files, but cannot edit users |
| 2–7 | Regular approved levels; visible bases/files depend on their minimum-level digit |
| 1 | New, not yet approved; can use resources explicitly marked level 1 |
| 0 | Banned/disabled; the account remains reserved but cannot log in |

## 7. Messages

There can be up to 26 message bases, A through Z. From the main menu, M
opens the message area; J there lists and selects the bases allowed by
the caller's level. Every base consists of `MESSAGE.DIL`,
`MESSAGE.IIL` and `MESSAGE.MIL`, where I is its ID and L is its minimum
level—for example `MESSAGE.DA1`, `MESSAGE.IA1`, `MESSAGE.MA1`.

Users can read and post in every base visible to them. A message can be
modified or killed by its author; levels 8 and 9 can moderate any message.
A message has a subject, recipient (or ALL), and up to 16 lines.

Messages are numbered from 0001 up; a modified message keeps its number.

Each `MESSAGE.DIL` is filled from the start and does not grow: the BBS says
`MESSAGE FILE FULL, NOT SAVED` when there is no room. A killed or
modified message leaves its old text in the file (only the index
forgets it). Changing the base path or access level in CONFIG performs a
transactional rebuild and compacts those old bodies without changing active
message numbers. The current `MESSAGE.COM` remains the live message module.

Each index (`MESSAGE.IIL`) is loaded in memory when used, 40 bytes per
message; the free memory limits it to a few hundred messages.

## 8. Text screens and downloads

Every text screen has two independent files in `text/`. The `.txt` file
is plain ASCII for ASCII callers. The `.ata` file is native binary
ATASCII for Atari terminals and local mode. Edit `.txt` with any text
editor. To edit `.ata`, convert it to the readable brace notation, edit
that temporary file, and convert it back:

```
python tools/atascii.py totext text/WELC.ata welc-ata-edit.txt
python tools/atascii.py toatari welc-ata-edit.txt text/WELC.ata
```

Rebuild the disk afterward. Keep lines to 38 characters for 40-column
callers. CONFIG setting 11 must point to both versions.

In the temporary editable ATASCII representation, special characters
are written in braces:

| Write | For |
|-------|-----|
| `{7D}` | Any ATASCII code in hexadecimal: `{7D}` clear screen, `{FD}` buzzer, `{1C}`..`{1F}` cursor moves, `{12}` horizontal line... |
| `{12*38}` | A code repeated: 38 horizontal lines |
| `{i}TEXT{/i}` | Inverse video text |
| `{7B}`, `{7D}` | The characters `{` and `}` themselves |
| `{NOEOL}` | At the very end: the file has no final RETURN |

ATASCII graphics belong in `.ata`; use an ASCII alternative in `.txt`.
The BBS selects the version at the connection's `HIT <RETURN>` prompt. It
reads that byte raw: ATASCII `$9B` (155) selects `.ATA`; ASCII `$0D` (13) or
high-bit `$8D` (141) selects `.TXT`. Ordinary unrelated bytes before RETURN are
ignored. ASCII callers are then asked whether they require line feeds. The
detected choice is kept through every module load. Main command A can correct
it with a one-byte switch: `$9B` selects ATASCII and any other byte selects
ASCII.

Downloads use `NAME.CTL`, with a one-to-seven character name. C is category
(`G` game, `A` application, `T` tool, `R` archiver, `U` unknown), T is type
(`C` COM, `E` EXE, `X` XEX, `B` BAS, `T` text, `U` unknown), and L is the
minimum level. Thus `PACMAN.GC1` is a game/COM visible at level 1. Main
command F opens the file area; its F and D commands hide or reject files
above the caller's level. The file list starts with the Text Files view;
file-area command J selects Text Files, Games, Applications, Tools,
Archivers, or Unknown. Text type is exclusive; other files use their category,
so a text/tool file appears only under Text. Each table row shows the full controlled filename,
its category, and a description wrapped for 40 columns.

Descriptions are stored on the downloads drive in `FILES.DAT`, one record
per line in this form:

```
PACMAN.GC1|Pacman is a classic Atari 8-bit game.
```

Keep descriptions to 70 characters. Files without a record display
`No description available.` Levels 8 and 9 use U to upload and V to delete
controlled files; those commands add or remove the corresponding catalog
record automatically.

## 9. Troubleshooting

| Symptom | What to do |
|---------|------------|
| `CAN'T READ D1:SYSTEM.MET, ERROR 170` at the start | Run CONFIG and choose I, or check setting 9 (users/callers drive) |
| `NO D1:BBS.CFG, USING DEFAULTS` | Run CONFIG and save |
| `CONFIGURATION ERROR ... IN AREAS.CFG` | Restore a valid `D1:AREAS.CFG` or `D1:AREAS.BAK`. If both are corrupt, run CONFIG offline and correct the area paths. |
| WFC says `OFFLINE / LOCAL LOGON ONLY` | No R: handler is installed. SELECT starts a local keyboard session. With an Atari 850, select 850 + MODEM; otherwise choose an appropriate R-VERTER + MODEM setup or FUJINET and cold-restart. Use EXISTING R: / NONE only for a preloaded handler or local-only operation. |
| WFC shows NO MODEM (`MODEM SILENT`, `NO OK FROM MODEM`, `SERIAL OVERRUN` or `R: ERROR n`) | The R: backend loaded but the modem does not answer AT commands. Check power, cabling and the modem's serial rate (fixed by the backend, see item 5); WFC retries every 15 seconds |
| The modem answers but WFC remains at `RING 1` | Use the current `REMMS.COM` and `WFC.COM`. REMMS requires modem result codes; keep `Q0 V1` in CONFIG item 6 so the modem reports `CONNECT` in text form |
| `ERROR- 2` immediately when loading CONFIG | The disk has an older CONFIG.COM that used a 16 KB rewrite buffer; rebuild with `python tools/build.py` and copy the new program |
| `ERROR- 2` immediately when loading a BBS module | A custom build omitted `src/fixed_strings.asm` or was linked below REMMS; rebuild with `python tools/build.py` and copy all core modules, including `fse.com` |
| `ERROR 162 CREATING D1:CALLERS.DAT` during INIT | The disk is full, usually because an older INIT was run again without releasing the existing database chains. Use the current `INIT.COM`; it explicitly deletes `CALLERS.DAT`, `USERS.DAT`, `MAIL.DAT` and `SYSTEM.MET` before recreating them. |
| `ERROR 165 CREATING D1:AREAS.CFG` during INIT | SpartaDOS X 4.49e (fixed in 4.49f) cannot rename files from programs, so INIT 1.0.16 and older stop at this step. The current INIT writes `AREAS.CFG` directly, and CONFIG and the game doors copy the file instead whenever a rename fails. Use the current programs, or update SDX to 4.49f or later |
| `DIR` shows no files and `INIT` gives error 170 | Rebuild the disk with the current `tools/build.py`, then run `python tools/sdfs.py check disk/mutinrex-sdx-v<VERSION>.atr`; Mutineer-eX requires an SDFS 2.1 work disk |
| `DIR` gives a disk error | The work image is damaged. Rebuild it, or use `python tools/sdfs.py check` to identify directory, sector-map or bitmap corruption |
| `CAN'T OPEN R:` during a call | The R: device stopped answering; the call ends |
| The caller is dropped at once | Turn Carrier watch off in CONFIG |
| An ATASCII caller receives plain `.TXT` screens, or an ASCII caller receives ATASCII graphics | At `HIT <RETURN>`, verify that the terminal sends native `$9B` for ATASCII or `$0D`/`$8D` for ASCII. Main command A prompts for a one-byte correction: `$9B` means ATASCII and anything else means ASCII. If every client is wrong, update `WFC.COM`, `MAINBBS.COM`, and `REMMS.COM` together. |
| `SYSTEM ERROR --- TRY AGAIN.` | A required `.TXT` or `.ATA` screen is missing or a disk error; the log shows the error and filename |
| `PRINTER LOG OFF, ERROR 138` | No printer: the log is off until the next start. Set Printer log OFF in CONFIG to stop trying |
| `ERROR- 19` when loading the BBS | DOS or the R: handler uses memory where the program loads; type `MEM` to see MEMLO, then rebuild with a higher start address (`-S:` option, see MODDING.md) |
| `REMMS 1.10 / SESSION 9 NOT RESIDENT` immediately after loading a RAM-cached module | Update `REMMS.COM` and every BBS module together. Current modules use the protected resident locator at `$3EB0`. |
| Very few messages fit, `MESSAGE INDEX FULL` early | The BBS runs with the SDX cartridge on: turn setting 15 (Start with X) on |
| The BBS asks the date at every start | MANUAL is selected, or the automatic source failed. For APETIME, check the APE/AspeQt/RespeQt SIO connection; for R-TIME 8, add the RTC to the emulator/hardware and cold restart |
| The date is old after the machine was offline | Do not use DOS CLOCK unless SDX's clock is kept by a battery-backed source; without one it is volatile. Select MANUAL, APETIME, or R-TIME 8 in CONFIG item 16 and save |
| `MESSAGE FILE FULL` / `MESSAGE INDEX FULL` | See [Messages](#7-messages) |
| The clock is wrong after a long disk operation | The clock counts frames; anything that blocks for more than 9 minutes loses time. Restart to set it again |
