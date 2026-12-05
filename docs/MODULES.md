# REMMS module architecture

The live BBS uses separately compiled core exBASIC executables. WFCLOAD does
all database aggregation before the modem wait loop; login is a separate
module so WFC retains ample heap and display-list/DLI headroom under the
mapped SDX cartridge:

```
WFCLOAD -> WFC (wait) -> LOGIN -> MAINBBS -> MESSAGE -> MAINBBS
                                           \-> MBASE -> MESSAGE
                                           \-> MSGOPS -> MESSAGE
                                           \-> FSE -> MSGSAVE -> MESSAGE
                                      \-> MAIL    -> MAINBBS
                                           \-> FSE -> MAIL
                                      \-> FILES   -> MAINBBS
                                      \-> DOORS   -> MAINBBS
                                            \-> door -> DOORS

WFC (scheduled time, idle) -> JOBS -> FMAIL -> FMNET -> FMAIL -> WFCLOAD

Failed login and every normal module return route through WFCLOAD. The prior
valid snapshot is retained when preparation fails. Manual `WFC.COM` execution
is supported through its `WFC.SCR` and monochrome fallbacks.
```

During each scheduled FMAIL peer run, FMNET originates an upload connection
to that node's reserved OldguyNET hub listener and a download connection to
the hub's shared listener. WFC does not accept inbound FMAIL calls. The hub
never dials a BBS, and BBS nodes never connect directly to one another.

`RUN "D1:NAME.COM"` (or the explicit `DO:` RAM-cache target selected by
RDCONF) replaces the current executable. The modules are linked
at `$4000`, above REMMS 1.10 (`$1E00` through `$3CFE`). CONFIG and
INIT remain at `$2000`; run them before REMMS, or after quitting WFC and then
cold-restart before starting the BBS again.

## Startup

SpartaDOS X starts the board from `D1:AUTOEXEC.BAT` in this order:

```
D1:RVRFULL.COM     ; or RHND850/RVRTWOW/NHAND, or none for an existing R:
D1:REMMS.COM
D1:WFCLOAD.COM
```

INIT writes a minimal `AUTOEXEC.BAT` with only the REMMS and WFCLOAD lines;
RDCONF rewrites it with the selected backend, clock and RAM-cache commands.

CONFIG setting 17 enables the RAM cache on SDX's RAM drive O. Active caller-session modules
and their standard `.ATA`/`.TXT` screens are the bounded default cache contents.
WFC/WFC.SCR, configuration, jobs, FMail, and doors stay on the System drive
unless selected manually; WFCLOAD is cached as the startup entry;
the infrequent MBASE message-base selector and MSGOPS delete/modify overlay
also stay on the System drive while the reader-focused MESSAGE image is cached.
RDCONF selects additional individual files or whole `.COM`, `.ATA`, `.TXT`,
`.V52`, `.RIP`, and `.IG` groups. At cold startup, `AUTOEXEC.BAT` uses `COPY` to
populate the set and starts the module chain from RAM. With caching disabled,
the module chain and screens use the configured System drive without probing RAM.
Database, message, and file area storage stays on its configured physical
drive. The live message and file modules resolve `D1:AREAS.CFG` on each module
load; CONFIG and INIT are offline owners of registry updates and migrations.
SpartaDOS X exposes shell drive O through the D: CIO handler, so runtime
mappings use `DO:` while SDX shell commands use `O:`. With the cache enabled,
modules read `DO:BBS.CFG` and fall back to `D1:BBS.CFG` only for that file.
The module chain does not silently fall back to D1 if a cached copy is missing.
Use compatible PORTB/XE
extended RAM; Altirra 1088K is the verified configuration.

`tools/build.py` assembles REMMS from `RESOURCES/REMMS/src/remms_sdx.asm` with
the bundled `tools/mads.exe`. BBS modules discover the public ABI through the
16-byte `RLOC` locator at `$3EB0`, inside REMMS's MEMLO-protected allocation.
It publishes locator version, REMMS version, session contract and the
API/public/session/end pointers. Version 1.10 is also in the public block and
the session block identifies contract 9. The Mutineer-eX build uses exBASIC's
USR convention (arguments on the CPU stack, return in A/X), not Atari BASIC's
argument-count/FR0 convention.

There is no page-three discovery mirror. DOS and PBI executable loaders may
reuse that memory during a module handoff, so the protected locator is the
only supported discovery contract.

## Resident handoff

Caller state survives every `RUN` in REMMS's session block. Mutineer-eX uses the
documented fields for name, address, ATASCII/line-feed/expert modes, online
state, current message base, access level, user number, current app and next
app. Published BASIC scratch byte `+96` records Mutineer-eX local-login mode;
`+88` remains REMMS's console-snoop field. App IDs are:

| ID | Module |
|----|--------|
| 1 | WFC |
| 2 | LOGIN state inside WFC |
| 3 | MAINBBS |
| 4 | MESSAGE |
| 5 | FILES |
| 6 | DOORS |
| 7 | Active door program |
| 8 | ATASCII full-screen message editor |
| 9 | Private user-to-user e-mail |
| 10 | Message draft commit helper (`MSGSAVE`) |
| 11 | Scheduled maintenance runner (`JOBS`) |
| 12 | ExpressNet packet preparation/import (`FMAIL`) |
| 13 | ExpressNet credentials and XMODEM-CRC link helper (`FMNET`) |
| 14 | Message delete/modify actions (`MSGOPS`) |
| 15 | Message-base discovery and selection (`MBASE`) |

MESSAGE is physically source-separated, not merely call-graph separated.
Its cached image contains reading, scanning and new-draft launch code. MBASE
owns default-base discovery and the `J` command; MSGOPS owns `K` and `M`.
The initiating command is carried in Mutineer-eX private session byte `+330`,
and each helper returns to MESSAGE after completing its one action. This keeps
MESSAGE's startup heap below the mapped SDX cartridge ceiling (`$9C1F`).

### Terminal-mode handoff

WFC begins each call with `AMode = 32` only to keep the connection path raw;
that initial value is not treated as the detection result. At `HIT <RETURN>`,
`LoginCaller()` uses `GetRawChr()` so REMMS returns the original byte regardless
of the current `AMode`. Native ATASCII RETURN `$9B` (155) commits mode 32.
ASCII CR `$0D` (13), including high-bit `$8D` (141), commits mode 0 and leads
to the line-feed question. Ordinary unrelated pre-RETURN bytes are ignored.

The committed `AMode` and `LMode` values are stored at session offsets `+84`
and `+85`; every subsequently loaded module restores them before caller I/O.
Consequently `.ATA` versus `.TXT` selection and access to the ATASCII
full-screen editor remain stable across module loads. Main command `A` replaces
the stored mode for the rest of the call using one raw byte: `$9B` selects
ATASCII and any other byte selects ASCII.

WFC checks the job schedule only while no caller is active. At or after the
configured time it records the date before leaving WFC, closes R:, and loads
JOBS once for that calendar day. JOBS compacts/rotates message bases, rebuilds
the controlled-file index and optionally chains through FMAIL. FMAIL and FMNET
are separate images because the Atari module variable table is limited to 512
bytes; together they implement one FMail job. FMNET originates both hub
connections; WFC never diverts an incoming caller into FMAIL.

The date/time and circular caller-log pointer use an identical exBASIC
`COMMON` declaration in every module. Their cross-`RUN` values are resident,
not dependent on executable memory: the six clock bytes use session offsets
`+317..+322`, while `SYSTEM.MET`'s `CSect`, `CByte` and `CallNo` snapshot uses
the Mutineer control block at `+340..+346`. Identity and access are likewise
reloaded from REMMS on every module entry.

Normal caller I/O goes through REMMS-routed E:. REMMS owns the R: IOCB,
answers on `RING`, detects `CONNECT`/`NO CARRIER`, mirrors online output to
the Atari screen, and restores the caller route after a module load. After
negotiation, ordinary ASCII input uses REMMS translated text input, while
ATASCII input remains native. Raw input remains reserved for negotiation and
binary protocols. Native
XMODEM/YMODEM overlays occupy `$8900-$9C1F` only while a transfer is active
and select the remote-only route so binary bytes are not echoed locally.

Before every `RUN`, the shared loader prints `Loading MODULENAME...` and an
animated `| / - \` twiddler through the routed E: channel. Both the caller
and the local console therefore get visible feedback during module changes.
It then suspends the physical R: stream for the load. The new module keeps the
stream suspended through startup disk reads and resumes it at its first
`OpenModem()`, preventing concurrent network and disk SIO ownership.

## Door contract

`DOORS.COM` reads `DOORS.DAT` from the configured data drive. Each ATASCII
line is `KEY|LEVEL|NAME|PATH`, for example:

```
B|1|Blackjack Casino|BJACK.COM
S|1|Lucky Slots|SLOTS.COM
```

The key is one character, level is 1–9, name is displayed to the caller,
and path is either a full SDX path or a filename. A filename is searched on
the RAM disk first when caching is active, then on D1:. The module hides
entries above the caller's access level and checks the level again before
launching.

An Atari executable replaces its caller and normally returns to DOS, not to
the BBS. A returning Mutineer-eX door must attach to REMMS as app 7, use routed
E: for caller I/O, then `RunModule` `DOORS.COM` as app 6. See
`src/door_blackjack.bas` and `src/door_slots.bas` for complete interactive
games, and
`src/door_scores.bas` for their persistent top-ten implementation. A legacy executable without
this return chain can still be cataloged, but it exits to the SDX prompt
when it finishes.
